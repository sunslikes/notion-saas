"""Tenant Business Logic Service."""

from typing import Optional
from uuid import UUID

from sqlalchemy import select, func, and_, or_
from sqlalchemy.ext.asyncio import AsyncSession

from services.tenant_service.models.tenant import Tenant, TenantUser
from services.tenant_service.schemas.tenant import TenantCreate, TenantUpdate


class TenantService:
    """Business logic for tenant management."""
    
    def __init__(self, db: AsyncSession):
        self.db = db
    
    async def create_tenant(self, tenant_data: TenantCreate) -> Tenant:
        """Create a new tenant with default settings."""
        # Set default features based on tier
        features = self._get_default_features("free")
        
        tenant = Tenant(
            name=tenant_data.name,
            slug=tenant_data.slug,
            email=tenant_data.email,
            phone=tenant_data.phone,
            logo_url=tenant_data.logo_url,
            primary_color=tenant_data.primary_color,
            tier="free",
            max_users=5,
            max_storage_gb=5,
            features=features,
            status="pending",
        )
        
        self.db.add(tenant)
        await self.db.commit()
        await self.db.refresh(tenant)
        
        return tenant
    
    async def get_tenant_by_id(self, tenant_id: UUID) -> Optional[Tenant]:
        """Get a tenant by ID."""
        stmt = select(Tenant).where(Tenant.id == tenant_id)
        result = await self.db.execute(stmt)
        return result.scalar_one_or_none()
    
    async def get_tenant_by_slug(self, slug: str) -> Optional[Tenant]:
        """Get a tenant by slug."""
        stmt = select(Tenant).where(Tenant.slug == slug)
        result = await self.db.execute(stmt)
        return result.scalar_one_or_none()
    
    async def update_tenant(
        self,
        tenant_id: UUID,
        tenant_data: TenantUpdate,
    ) -> Optional[Tenant]:
        """Update a tenant's information."""
        tenant = await self.get_tenant_by_id(tenant_id)
        if not tenant:
            return None
        
        update_data = tenant_data.model_dump(exclude_unset=True)
        for field, value in update_data.items():
            setattr(tenant, field, value)
        
        await self.db.commit()
        await self.db.refresh(tenant)
        
        return tenant
    
    async def delete_tenant(self, tenant_id: UUID) -> bool:
        """Soft delete a tenant."""
        tenant = await self.get_tenant_by_id(tenant_id)
        if not tenant:
            return False
        
        from datetime import datetime, timezone
        tenant.deleted_at = datetime.now(timezone.utc)
        tenant.status = "deleted"
        
        await self.db.commit()
        return True
    
    async def list_tenants(
        self,
        page: int = 1,
        page_size: int = 20,
        search: Optional[str] = None,
        status: Optional[str] = None,
        tier: Optional[str] = None,
    ) -> tuple[list[Tenant], int]:
        """List tenants with filtering and pagination."""
        stmt = select(Tenant).where(Tenant.deleted_at.is_(None))
        
        # Apply filters
        if search:
            stmt = stmt.where(
                or_(
                    Tenant.name.ilike(f"%{search}%"),
                    Tenant.email.ilike(f"%{search}%"),
                )
            )
        if status:
            stmt = stmt.where(Tenant.status == status)
        if tier:
            stmt = stmt.where(Tenant.tier == tier)
        
        # Get total count
        count_stmt = select(func.count()).select_from(stmt.subquery())
        total_result = await self.db.execute(count_stmt)
        total = total_result.scalar()
        
        # Apply pagination
        offset = (page - 1) * page_size
        stmt = stmt.offset(offset).limit(page_size).order_by(Tenant.created_at.desc())
        
        result = await self.db.execute(stmt)
        tenants = result.scalars().all()
        
        return list(tenants), total
    
    async def upgrade_tenant_tier(
        self,
        tenant_id: UUID,
        new_tier: str,
    ) -> Optional[Tenant]:
        """Upgrade a tenant's subscription tier."""
        tenant = await self.get_tenant_by_id(tenant_id)
        if not tenant:
            return None
        
        tier_limits = {
            "free": {"max_users": 5, "max_storage_gb": 5},
            "starter": {"max_users": 20, "max_storage_gb": 50},
            "pro": {"max_users": 100, "max_storage_gb": 200},
            "enterprise": {"max_users": 1000, "max_storage_gb": 1000},
        }
        
        if new_tier in tier_limits:
            tenant.tier = new_tier
            tenant.max_users = tier_limits[new_tier]["max_users"]
            tenant.max_storage_gb = tier_limits[new_tier]["max_storage_gb"]
            tenant.features = self._get_default_features(new_tier)
        
        await self.db.commit()
        await self.db.refresh(tenant)
        
        return tenant
    
    def _get_default_features(self, tier: str) -> dict:
        """Get default features for a tier."""
        all_features = {
            "real_time_collab": True,
            "offline_sync": False,
            "export": True,
            "api_access": False,
            "custom_domain": False,
            "sso": False,
            "audit_logs": False,
            "priority_support": False,
        }
        
        tier_features = {
            "free": ["real_time_collab"],
            "starter": ["real_time_collab", "export"],
            "pro": ["real_time_collab", "export", "api_access"],
            "enterprise": list(all_features.keys()),
        }
        
        features = all_features.copy()
        enabled = tier_features.get(tier, [])
        return {k: k in enabled for k in features}


class TenantUserService:
    """Business logic for tenant user management."""
    
    def __init__(self, db: AsyncSession):
        self.db = db
    
    async def add_user_to_tenant(
        self,
        tenant_id: UUID,
        user_id: UUID,
        role: str = "member",
        invited_by: Optional[UUID] = None,
    ) -> TenantUser:
        """Add a user to a tenant."""
        tenant_user = TenantUser(
            tenant_id=tenant_id,
            user_id=user_id,
            role=role,
            invited_by=invited_by,
        )
        
        self.db.add(tenant_user)
        await self.db.commit()
        await self.db.refresh(tenant_user)
        
        return tenant_user
    
    async def get_user_tenants(self, user_id: UUID) -> list[TenantUser]:
        """Get all tenants a user belongs to."""
        stmt = select(TenantUser).where(
            and_(
                TenantUser.user_id == user_id,
                TenantUser.is_active == True,
            )
        )
        result = await self.db.execute(stmt)
        return list(result.scalars().all())
    
    async def update_user_role(
        self,
        tenant_id: UUID,
        user_id: UUID,
        new_role: str,
    ) -> Optional[TenantUser]:
        """Update a user's role in a tenant."""
        stmt = select(TenantUser).where(
            and_(
                TenantUser.tenant_id == tenant_id,
                TenantUser.user_id == user_id,
            )
        )
        result = await self.db.execute(stmt)
        tenant_user = result.scalar_one_or_none()
        
        if not tenant_user:
            return None
        
        tenant_user.role = new_role
        await self.db.commit()
        await self.db.refresh(tenant_user)
        
        return tenant_user
    
    async def remove_user_from_tenant(
        self,
        tenant_id: UUID,
        user_id: UUID,
    ) -> bool:
        """Remove a user from a tenant."""
        stmt = select(TenantUser).where(
            and_(
                TenantUser.tenant_id == tenant_id,
                TenantUser.user_id == user_id,
            )
        )
        result = await self.db.execute(stmt)
        tenant_user = result.scalar_one_or_none()
        
        if not tenant_user:
            return False
        
        tenant_user.is_active = False
        await self.db.commit()
        
        return True
