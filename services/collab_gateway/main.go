package main

import (
	"context"
	"encoding/json"
	"flag"
	"log"
	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"github.com/redis/go-redis/v9"
)

var (
	addr          = flag.String("addr", ":8080", "http service address")
	redisAddr     = flag.String("redis", "localhost:6379", "redis address")
	redisPassword = flag.String("redis-password", "redis_dev_pass", "redis password")
)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 1024,
	CheckOrigin: func(r *http.Request) bool { return true },
}

type Client struct {
	ID       string
	TenantID string
	UserID   string
	DocID    string
	Conn     *websocket.Conn
	Send     chan []byte
	Hub      *Hub
}

type Message struct {
	Type      string          `json:"type"`
	DocID     string          `json:"doc_id"`
	UserID    string          `json:"user_id"`
	Content   json.RawMessage `json:"content,omitempty"`
	Timestamp time.Time       `json:"timestamp"`
}

type Hub struct {
	rooms      map[string]map[*Client]bool
	register   chan *Client
	unregister chan *Client
	mu         sync.RWMutex
	redis      *redis.Client
}

func NewHub(redisAddr, redisPassword string) *Hub {
	return &Hub{
		rooms:      make(map[string]map[*Client]bool),
		register:   make(chan *Client),
		unregister: make(chan *Client),
		redis:      redis.NewClient(&redis.Options{Addr: redisAddr, Password: redisPassword, DB: 0}),
	}
}

func (h *Hub) Run() {
	for {
		select {
		case client := <-h.register:
			h.mu.Lock()
			if _, ok := h.rooms[client.DocID]; !ok {
				h.rooms[client.DocID] = make(map[*Client]bool)
			}
			h.rooms[client.DocID][client] = true
			h.mu.Unlock()
			log.Printf("Client %s joined document %s", client.ID, client.DocID)

		case client := <-h.unregister:
			h.mu.Lock()
			if clients, ok := h.rooms[client.DocID]; ok {
				if _, ok := clients[client]; ok {
					delete(clients, client)
					close(client.Send)
					if len(clients) == 0 {
						delete(h.rooms, client.DocID)
					}
				}
			}
			h.mu.Unlock()
		}
	}
}

func (h *Hub) broadcastToRoom(docID string, msg Message, except *Client) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	data, _ := json.Marshal(msg)
	for client := range h.rooms[docID] {
		if client != except {
			select {
			case client.Send <- data:
			default:
				close(client.Send)
				delete(h.rooms[docID], client)
			}
		}
	}
}

func handleWebSocket(hub *Hub, w http.ResponseWriter, r *http.Request) {
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("WebSocket upgrade error: %v", err)
		return
	}

	docID := r.URL.Query().Get("doc_id")
	userID := r.URL.Query().Get("user_id")
	tenantID := r.URL.Query().Get("tenant_id")

	if docID == "" || userID == "" {
		conn.Close()
		return
	}

	client := &Client{
		ID:       userID + "-" + docID,
		TenantID: tenantID,
		UserID:   userID,
		DocID:    docID,
		Conn:     conn,
		Send:     make(chan []byte, 256),
		Hub:      hub,
	}

	hub.register <- client
	go client.writePump()
	go client.readPump()
}

func (c *Client) writePump() {
	ticker := time.NewTicker(30 * time.Second)
	defer func() { ticker.Stop(); c.Conn.Close() }()

	for {
		select {
		case message, ok := <-c.Send:
			c.Conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if !ok {
				c.Conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.Conn.WriteMessage(websocket.TextMessage, message); err != nil {
				return
			}
		case <-ticker.C:
			c.Conn.SetWriteDeadline(time.Now().Add(10 * time.Second))
			if err := c.Conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

func (c *Client) readPump() {
	defer func() { c.Hub.unregister <- c; c.Conn.Close() }()
	c.Conn.SetReadLimit(512 * 1024)
	c.Conn.SetReadDeadline(time.Now().Add(60 * time.Second))
	c.Conn.SetPongHandler(func(string) error {
		c.Conn.SetReadDeadline(time.Now().Add(60 * time.Second))
		return nil
	})

	for {
		_, message, err := c.Conn.ReadMessage()
		if err != nil {
			break
		}
		var msg Message
		if err := json.Unmarshal(message, &msg); err != nil {
			continue
		}
		msg.DocID = c.DocID
		msg.UserID = c.UserID
		msg.Timestamp = time.Now()
		c.Hub.broadcastToRoom(c.DocID, msg, c)
	}
}

func healthHandler(w http.ResponseWriter, r *http.Request) {
	json.NewEncoder(w).Encode(map[string]string{"status": "healthy", "service": "collab-gateway"})
}

func main() {
	flag.Parse()
	hub := NewHub(*redisAddr, *redisPassword)
	go hub.Run()
	if err := hub.redis.Ping(context.Background()).Err(); err != nil {
		log.Printf("Warning: Redis connection failed: %v", err)
	}

	http.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) { handleWebSocket(hub, w, r) })
	http.HandleFunc("/health", healthHandler)
	log.Printf("Collaboration Gateway starting on %s", *addr)
	http.ListenAndServe(*addr, nil)
}
