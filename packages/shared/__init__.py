"""Shared utilities package."""

from packages.shared.config import settings
from packages.shared.database import get_db, get_tenant_db, current_tenant_id
from packages.shared.auth import (
    verify_password, hash_password, create_access_token,
    decode_token, get_current_user, require_permission,
    get_permissions_for_role,
)

__all__ = [
    "settings",
    "get_db",
    "get_tenant_db",
    "current_tenant_id",
    "verify_password",
    "hash_password",
    "create_access_token",
    "decode_token",
    "get_current_user",
    "require_permission",
    "get_permissions_for_role",
]
