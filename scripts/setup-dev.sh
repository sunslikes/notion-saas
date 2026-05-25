#!/bin/bash
set -e

echo "=========================================="
echo "Notion-SaaS Development Environment Setup"
echo "=========================================="

command -v docker >/dev/null 2>&1 || { echo "Docker is required but not installed. Aborting."; exit 1; }
command -v docker-compose >/dev/null 2>&1 || { echo "Docker Compose is required but not installed. Aborting."; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "Python 3 is required but not installed. Aborting."; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

echo "Project directory: $PROJECT_DIR"
cd "$PROJECT_DIR"

echo ""
echo "Step 1: Starting Docker Compose services..."
docker-compose up -d

echo "Waiting for PostgreSQL to be ready..."
until docker exec notion-saas-postgres pg_isready -U notion_saas -d notion_saas > /dev/null 2>&1; do sleep 2; done
echo "PostgreSQL is ready!"

echo "Waiting for Redis to be ready..."
until docker exec notion-saas-redis redis-cli -a redis_dev_pass ping > /dev/null 2>&1; do sleep 2; done
echo "Redis is ready!"

echo ""
echo "Step 2: Installing Python dependencies..."
if command -v pip3 >/dev/null 2>&1; then
    pip3 install -e ".[dev]" || pip3 install -e .
else
    python3 -m pip install -e ".[dev]" || python3 -m pip install -e .
fi

echo ""
echo "Step 3: Installing Go dependencies..."
if command -v go >/dev/null 2>&1; then
    cd services/collab_gateway && go mod download; cd "$PROJECT_DIR"
fi

echo ""
echo "Step 4: Creating .env file..."
if [ ! -f ".env" ]; then
    cat > .env << EOF
APP_NAME=Notion-SaaS
ENVIRONMENT=development
DEBUG=true
DB_HOST=localhost
DB_PORT=5432
DB_USER=notion_saas
DB_PASSWORD=notion_saas_dev
DB_NAME=notion_saas
REDIS_HOST=localhost
REDIS_PORT=6379
REDIS_PASSWORD=redis_dev_pass
SECRET_KEY=dev-secret-key-change-in-production
EOF
    echo ".env file created!"
fi

echo ""
echo "=========================================="
echo "Setup Complete!"
echo "=========================================="
echo ""
echo "To start the services:"
echo "  make docker-up    # Start infrastructure"
echo "  make dev          # Start all services"
