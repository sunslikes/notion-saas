"""Pydantic Schemas for Tenant Service."""

from datetime import datetime
from typing import Optional
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator


class TenantBase(BaseModel):
    name: str = Field(..., min_length=1, max_length=255)
    email: EmailStr
    phone: Optional[str] = Field(None, max_length=50)
    logo_url: Optional[str] = None
    primary_color: str = Field(default="#000000", pattern=r"^#[0-9A-Fa-f]{6}$")
    
    @field_validator("name")
    @classmethod
    def name_must_not_be_empty(cls, v: str) -> str:
        if not v.strip():
            raise ValueError("Name cannot be empty or whitespace")
        return v.strip()


class TenantCreate(TenantBase):
    slug: str = Field(..., min_length=3, max_length=100, pattern=r"^[a-z0-9][a-z0-9-]*[a-z0-9]$")
    
    @field_validator("slug")
    @classmethod
    def slug_must_be_valid(cls, v: str) -> str:
        if not v.islower():
            raise ValueError("Slug must be lowercase")
        if v.startswith("-") or v.endswith("-"):
            raise ValueError("Slug cannot start or end with hyphen")
        return v


class TenantUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=255)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    logo_url: Optional[str] = None
    primary_color: Optional[str] = Field(None, pattern=r"^#[0-9A-Fa-f]{6}$")
    settings: Optional[dict] = None


class TenantResponse(TenantBase):
    model_config = ConfigDict(from_attributes=True)
    
    id: UUID
    slug: str
    tier: str
    max_users: int
    max_storage_gb: int
    features: dict = Field(default_factory=dict)
    status: str
    is_verified: bool
    settings: dict = Field(default_factory=dict)
    metadata: Optional[dict] = None
    created_at: datetime
    updated_at: datetime
    deleted_at: Optional[datetime] = None


class TenantListResponse(BaseModel):
    items: list[TenantResponse]
    total: int
    page: int
    page_size: int
    pages: int


class TenantStats(BaseModel):
    total_users: int
    active_users: int
    total_documents: int
    total_storage_bytes: int
    storage_used_gb: float
    api_requests_this_month: int
