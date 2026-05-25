# Notion-SaaS: Multi-tenant Project Management Platform

> A Notion-like multi-tenant project management SaaS platform built with Python (FastAPI), Go, React, PostgreSQL, Redis, and Kubernetes.

## 🌟 Features

- **Multi-tenancy**: Full isolation with row-level security (RLS) and schema-per-tenant support
- **Real-time Collaboration**: WebSocket-based collaborative editing powered by Go services
- **Document Management**: Rich block-based documents with nested pages and databases
- **Authentication & Authorization**: JWT-based auth with RBAC permission model
- **Scalable Architecture**: Microservices design with Kubernetes-native deployment

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                         Client Layer                             │
│                     React + TypeScript                          │
└─────────────────────────────────────────────────────────────────┘
                                  │
                                  ▼
┌─────────────────────────────────────────────────────────────────┐
│                         API Gateway                              │
│                    (Kong / Traefik)                              │
└─────────────────────────────────────────────────────────────────┘
                                  │
        ┌─────────────────────────┼─────────────────────────┐
        ▼                         ▼                         ▼
┌───────────────┐       ┌───────────────┐       ┌───────────────┐
│ Tenant Service│       │ Auth Service   │       │Document Service│
│   (Python)    │       │   (Python)    │       │    (Python)    │
└───────────────┘       └───────────────┘       └───────────────┘
                                  │
                                  ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Collaboration Gateway                         │
│                         (Go + WebSocket)                         │
└─────────────────────────────────────────────────────────────────┘
```

## 🛠️ Tech Stack

| Layer | Technology |
|-------|------------|
| Frontend | React 18, TypeScript, TailwindCSS |
| Backend (Python) | FastAPI, SQLAlchemy 2.0, Pydantic v2 |
| Backend (Go) | Go 1.21+, gorilla/websocket |
| Database | PostgreSQL 15+ |
| Cache | Redis 7+ |
| Search | Elasticsearch 8+ |
| Container | Docker, Kubernetes |

## 🚀 Quick Start

```bash
# Start infrastructure
docker-compose up -d

# Install dependencies
make install

# Run services
make dev
```

## 📁 Project Structure

```
notion-saas/
├── services/                 # Microservices
│   ├── tenant_service/       # Tenant management (FastAPI)
│   ├── auth_service/         # Authentication & authorization
│   ├── document_service/     # Document management
│   └── collab_gateway/       # Real-time collaboration (Go)
├── packages/
│   └── shared/               # Shared libraries
├── infra/
│   ├── k8s/                  # Kubernetes manifests
│   └── sql/migrations/       # Database migrations
└── scripts/                 # Utility scripts
```

## 📄 License

MIT License - see [LICENSE](LICENSE) file.
