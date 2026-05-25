"""Tenant CRUD API Routes."""

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession

from services.tenant_service.models.tenant import Tenant, TenantUser
from services.tenant_service.schemas.tenant import (
    TenantCreate, TenantUpdate, TenantResponse, TenantListResponse, TenantStats,
)
from packages.shared.database import get_db
from packages.shared.auth import require_permission


router = APIRouter()


@router.post("/", response_model=TenantResponse, status_code=status.HTTP_201_CREATED)
async def create_tenant(tenant_data: TenantCreate, db: AsyncSession = Depends(get_db)) -> Tenant:
    stmt = select(Tenant).where(Tenant.slug == tenant_data.slug)
    result = await db.execute(stmt)
    existing = result.scalar_one_or_none()
    
    if existing:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=f"Tenant with slug '{tenant_data.slug}' already exists")
    
    tenant = Tenant(
        name=tenant_data.name,
        slug=tenant_data.slug,
        email=tenant_data.email,
        phone=tenant_data.phone,
        logo_url=tenant_data.logo_url,
        primary_color=tenant_data.primary_color,
        status="pending",
    )
    
    db.add(tenant)
    await db.commit()
    await db.refresh(tenant)
    return tenant


@router.get("/", response_model=TenantListResponse)
async def list_tenants(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    search: Optional[str] = Query(None),
    status_filter: Optional[str] = Query(None, alias="status"),
    tier: Optional[str] = Query(None),
    db: AsyncSession = Depends(get_db),
    current_user: dict = Depends(require_permission("tenants:read")),
) -> TenantListResponse:
    stmt = select(Tenant).where(Tenant.deleted_at.is_(None))
    
    if search:
        stmt = stmt.where(Tenant.name.ilike(f"%{search}%") | Tenant.email.ilike(f"%{search}%"))
    if status_filter:
        stmt = stmt.where(Tenant.status == status_filter)
    if tier:
        stmt = stmt.where(Tenant.tier == tier)
    
    count_stmt = select(func.count()).select_from(stmt.subquery())
    total_result = await db.execute(count_stmt)
    total = total_result.scalar()
    
    offset = (page - 1) * page_size
    stmt = stmt.offset(offset).limit(page_size).order_by(Tenant.created_at.desc())
    result = await db.execute(stmt)
    tenants = result.scalars().all()
    
    pages = (total + page_size - 1) // page_size if total > 0 else 1
    
    return TenantListResponse(
        items=[TenantResponse.model_validate(t) for t in tenants],
        total=total, page=page, page_size=page_size, pages=pages,
    )


@router.get("/{tenant_id}", response_model=TenantResponse)
async def get_tenant(tenant_id: UUID, db: AsyncSession = Depends(get_db), current_user: dict = Depends(require_permission("tenants:read"))) -> Tenant:
    stmt = select(Tenant).where(Tenant.id == tenant_id)
    result = await db.execute(stmt)
    tenant = result.scalar_one_or_none()
    
    if not tenant:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Tenant with ID {tenant_id} not found")
    return tenant


@router.get("/slug/{slug}", response_model=TenantResponse)
async def get_tenant_by_slug(slug: str, db: AsyncSession = Depends(get_db)) -> Tenant:
    stmt = select(Tenant).where(Tenant.slug == slug)
    result = await db.execute(stmt)
    tenant = result.scalar_one_or_none()
    
    if not tenant:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Tenant with slug '{slug}' not found")
    return tenant


@router.patch("/{tenant_id}", response_model=TenantResponse)
async def update_tenant(tenant_id: UUID, tenant_data: TenantUpdate, db: AsyncSession = Depends(get_db), current_user: dict = Depends(require_permission("tenants:write"))) -> Tenant:
    stmt = select(Tenant).where(Tenant.id == tenant_id)
    result = await db.execute(stmt)
    tenant = result.scalar_one_or_none()
    
    if not tenant:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Tenant with ID {tenant_id} not found")
    
    update_data = tenant_data.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(tenant, field, value)
    
    await db.commit()
    await db.refresh(tenant)
    return tenant


@router.delete("/{tenant_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_tenant(tenant_id: UUID, db: AsyncSession = Depends(get_db), current_user: dict = Depends(require_permission("tenants:delete"))) -> None:
    stmt = select(Tenant).where(Tenant.id == tenant_id)
    result = await db.execute(stmt)
    tenant = result.scalar_one_or_none()
    
    if not tenant:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Tenant with ID {tenant_id} not found")
    
    from datetime import datetime, timezone
    tenant.deleted_at = datetime.now(timezone.utc)
    tenant.status = "deleted"
    await db.commit()


@router.get("/{tenant_id}/stats", response_model=TenantStats)
async def get_tenant_stats(tenant_id: UUID, db: AsyncSession = Depends(get_db), current_user: dict = Depends(require_permission("tenants:read"))) -> TenantStats:
    tenant_stmt = select(Tenant).where(Tenant.id == tenant_id)
    tenant_result = await db.execute(tenant_stmt)
    if not tenant_result.scalar_one_or_none():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Tenant with ID {tenant_id} not found")
    
    user_count_stmt = select(func.count()).select_from(TenantUser).where(TenantUser.tenant_id == tenant_id)
    user_result = await db.execute(user_count_stmt)
    total_users = user_result.scalar()
    
    active_users_stmt = select(func.count()).select_from(TenantUser).where(TenantUser.tenant_id == tenant_id, TenantUser.is_active == True)
    active_result = await db.execute(active_users_stmt)
    active_users = active_result.scalar()
    
    return TenantStats(total_users=total_users, active_users=active_users, total_documents=0, total_storage_bytes=0, storage_used_gb=0.0, api_requests_this_month=0)
