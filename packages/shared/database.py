"""Multi-tenant Database Connection Management."""

import logging
from contextvars import ContextVar
from typing import AsyncGenerator, Optional
from uuid import UUID

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, async_sessionmaker, create_async_engine

logger = logging.getLogger(__name__)

current_tenant_id: ContextVar[Optional[UUID]] = ContextVar("current_tenant_id", default=None)
engine: Optional[AsyncEngine] = None
async_session_factory: Optional[async_sessionmaker] = None


def get_database_url() -> str:
    from packages.shared.config import settings
    return (
        f"postgresql+asyncpg://{settings.DB_USER}:{settings.DB_PASSWORD}"
        f"@{settings.DB_HOST}:{settings.DB_PORT}/{settings.DB_NAME}"
    )


def create_engine() -> AsyncEngine:
    return create_async_engine(
        get_database_url(),
        echo=False,
        pool_size=20,
        max_overflow=10,
        pool_pre_ping=True,
        pool_recycle=3600,
    )


def create_session_factory() -> async_sessionmaker:
    global engine
    if engine is None:
        engine = create_engine()
    return async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False, autocommit=False, autoflush=False)


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    global async_session_factory
    if async_session_factory is None:
        async_session_factory = create_session_factory()
    async with async_session_factory() as session:
        try:
            yield session
            await session.commit()
        except Exception:
            await session.rollback()
            raise


async def get_tenant_db(tenant_id: UUID) -> AsyncGenerator[AsyncSession, None]:
    global async_session_factory
    if async_session_factory is None:
        async_session_factory = create_session_factory()
    token = current_tenant_id.set(tenant_id)
    try:
        async with async_session_factory() as session:
            await session.execute(text(f"SET app.current_tenant_id = '{tenant_id}'"))
            yield session
            await session.commit()
    finally:
        current_tenant_id.reset(token)


def get_current_tenant_id() -> Optional[UUID]:
    return current_tenant_id.get()


def set_current_tenant_id(tenant_id: UUID) -> None:
    current_tenant_id.set(tenant_id)


def create_tenant_schemas() -> None:
    logger.info("Initializing tenant schemas...")
