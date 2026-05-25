"""Tenant API Tests."""

import pytest
from httpx import AsyncClient


@pytest.mark.asyncio
async def test_health_check(client: AsyncClient):
    """Test the health check endpoint."""
    response = await client.get("/health")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "healthy"
    assert data["service"] == "tenant-service"


@pytest.mark.asyncio
async def test_root_endpoint(client: AsyncClient):
    """Test the root endpoint."""
    response = await client.get("/")
    assert response.status_code == 200
    data = response.json()
    assert data["service"] == "Notion-SaaS Tenant Service"


@pytest.mark.asyncio
async def test_create_tenant(client: AsyncClient, tenant_data: dict):
    """Test creating a new tenant."""
    response = await client.post("/api/v1/tenants/", json=tenant_data)
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == tenant_data["name"]
    assert data["slug"] == tenant_data["slug"]
    assert data["status"] == "pending"


@pytest.mark.asyncio
async def test_create_tenant_duplicate_slug(client: AsyncClient, sample_tenant, tenant_data: dict):
    """Test creating a tenant with duplicate slug fails."""
    tenant_data["slug"] = sample_tenant.slug
    response = await client.post("/api/v1/tenants/", json=tenant_data)
    assert response.status_code == 409


@pytest.mark.asyncio
async def test_get_tenant(client: AsyncClient, sample_tenant):
    """Test getting a specific tenant by ID."""
    response = await client.get(f"/api/v1/tenants/{sample_tenant.id}")
    assert response.status_code == 200
    data = response.json()
    assert data["id"] == str(sample_tenant.id)


@pytest.mark.asyncio
async def test_get_tenant_by_slug(client: AsyncClient, sample_tenant):
    """Test getting a tenant by slug."""
    response = await client.get(f"/api/v1/tenants/slug/{sample_tenant.slug}")
    assert response.status_code == 200
    data = response.json()
    assert data["slug"] == sample_tenant.slug
