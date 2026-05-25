.PHONY: help install dev test docker-up docker-down

help:
	@echo "Notion-SaaS Development Commands"
	@echo "================================="
	@echo "install           Install dependencies"
	@echo "dev               Run all services in development mode"
	@echo "test              Run tests with coverage"
	@echo "docker-up         Start infrastructure with Docker Compose"
	@echo "docker-down       Stop infrastructure"

install:
	pip install -e ".[dev]"
	cd services/collab_gateway && go mod download

dev:
	uvicorn services.tenant_service.main:app --reload --port 8001 & \
	uvicorn services.auth_service.main:app --reload --port 8002 & \
	uvicorn services.document_service.main:app --reload --port 8003 & \
	wait

run-tenant-service:
	uvicorn services.tenant_service.main:app --reload --port 8001

run-auth-service:
	uvicorn services.auth_service.main:app --reload --port 8002

run-document-service:
	uvicorn services.document_service.main:app --reload --port 8003

run-collab-gateway:
	cd services/collab_gateway && go run main.go

test:
	pytest -v --cov=. --cov-report=term-missing

docker-up:
	docker-compose up -d

docker-down:
	docker-compose down

clean:
	find . -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
	find . -type f -name "*.pyc" -delete
