"""
pytest 配置文件 - 共享 fixtures 和测试设置

为租户管理模块提供异步测试基础设施
"""
import asyncio
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timedelta
from typing import AsyncGenerator, Generator
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
import pytest_asyncio
from fastapi import FastAPI
from fastapi.testclient import TestClient
from httpx import ASGITransport, AsyncClient
from sqlalchemy import event
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.pool import NullPool

# 应用导入 - 需要根据实际项目结构调整
from notion_saas.models.base import Base
from notion_saas.models.tenant import Tenant, TenantQuota
from notion_saas.schemas.tenant import (
    TenantCreate,
    TenantUpdate,
    TenantQuotaUpdate,
    IsolationStrategyUpdate,
)
from notion_saas.services.tenant_service import TenantService
from notion_saas.api.v1.tenant import router as tenant_router


# ============================================================================
# 测试数据库配置
# ============================================================================

# 使用 SQLite 进行测试（内存数据库，高速测试）
TEST_DATABASE_URL = "sqlite+aiosqlite:///:memory:"

# PostgreSQL 测试配置（集成测试使用）
# TEST_DATABASE_URL = "postgresql+asyncpg://test:test@localhost:5432/test_db"


@pytest.fixture(scope="session")
def event_loop() -> Generator[asyncio.AbstractEventLoop, None, None]:
    """创建会话级别的事件循环"""
    loop = asyncio.new_event_loop()
    yield loop
    loop.close()


@pytest_asyncio.fixture(scope="function")
async def test_engine() -> AsyncGenerator[AsyncEngine, None]:
    """
    创建测试数据库引擎
    
    每个测试函数使用独立的引擎，支持并发测试隔离
    """
    engine = create_async_engine(
        TEST_DATABASE_URL,
        echo=False,  # 设置 True 可查看 SQL 日志
        poolclass=NullPool,  # 内存数据库不使用连接池
    )

    # 创建所有表
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    yield engine

    # 清理：删除所有表
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)

    await engine.dispose()


@pytest_asyncio.fixture(scope="function")
async def async_session(
    test_engine: AsyncEngine,
) -> AsyncGenerator[AsyncSession, None]:
    """
    创建异步数据库会话
    
    提供事务回滚机制，确保每个测试独立
    """
    async_session_factory = async_sessionmaker(
        bind=test_engine,
        expire_on_commit=False,
        autoflush=False,
        autocommit=False,
    )

    async with async_session_factory() as session:
        # 开启嵌套事务
        await session.begin_nested()

        @event.listens_for(session.sync_session, "after_transaction_end")
        def end_savepoint(session, transaction):
            """自动重新创建 savepoint"""
            nonlocal nested
            if (
                not nested
                and transaction.nested
                and not transaction._parent.nested
            ):
                session.sync_session.expire_all()
                nested = True

        nested = True

        yield session

        # 回滚事务，保证测试隔离
        await session.rollback()
        await session.close()


# ============================================================================
# FastAPI 应用和测试客户端
# ============================================================================

@pytest_asyncio.fixture(scope="function")
async def app(
    async_session: AsyncSession,
) -> AsyncGenerator[FastAPI, None]:
    """
    创建测试用 FastAPI 应用
    
    使用依赖注入覆盖真实服务
    """
    from notion_saas.dependencies import get_db, get_current_user

    test_app = FastAPI(title="Test Tenant Management API")

    async def override_get_db():
        yield async_session

    async def override_get_current_user():
        """Mock 当前用户（管理员）"""
        from notion_saas.models.user import User
        return User(
            id=uuid.uuid4(),
            email="admin@test.com",
            is_tenant_admin=True,
            tenant_id=None,
        )

    test_app.dependency_overrides[get_db] = override_get_db
    test_app.dependency_overrides[get_current_user] = override_get_current_user

    # 注册路由
    test_app.include_router(tenant_router, prefix="/api/v1", tags=["tenants"])

    yield test_app


@pytest_asyncio.fixture(scope="function")
async def async_client(app: FastAPI) -> AsyncGenerator[AsyncClient, None]:
    """
    创建异步 HTTP 测试客户端
    
    使用 httpx.AsyncClient 模拟 API 请求
    """
    async with AsyncClient(
        transport=ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        yield client


# ============================================================================
# 服务层 Fixtures
# ============================================================================

@pytest_asyncio.fixture
async def tenant_service(async_session: AsyncSession) -> TenantService:
    """
    创建租户服务实例
    
    使用测试数据库会话
    """
    return TenantService(session=async_session)


# ============================================================================
# 测试数据 Fixtures
# ============================================================================

@pytest.fixture
def sample_tenant_data() -> dict:
    """提供创建租户的示例数据"""
    return {
        "name": "测试租户",
        "slug": f"test-tenant-{uuid.uuid4().hex[:8]}",
        "plan": "pro",
        "admin_email": "admin@example.com",
        "admin_name": "测试管理员",
    }


@pytest.fixture
def sample_tenant_data_enterprise() -> dict:
    """提供企业版租户数据"""
    return {
        "name": "企业租户",
        "slug": f"enterprise-tenant-{uuid.uuid4().hex[:8]}",
        "plan": "enterprise",
        "admin_email": "enterprise@example.com",
        "admin_name": "企业管理员",
    }


@pytest.fixture
def sample_quota_data() -> dict:
    """提供默认配额数据"""
    return {
        "max_users": 100,
        "max_storage_mb": 10240,
        "max_api_calls_daily": 50000,
    }


@pytest_asyncio.fixture
async def sample_tenant(
    async_session: AsyncSession,
    sample_tenant_data: dict,
) -> Tenant:
    """
    创建示例租户并存入数据库
    
    供测试使用的基础数据
    """
    tenant = Tenant(
        id=uuid.uuid4(),
        name=sample_tenant_data["name"],
        slug=sample_tenant_data["slug"],
        plan=sample_tenant_data["plan"],
        isolation_type="shared",
        status="active",
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow(),
    )
    async_session.add(tenant)

    # 创建默认配额
    quota = TenantQuota(
        id=uuid.uuid4(),
        tenant_id=tenant.id,
        max_users=10,
        max_storage_mb=1024,
        max_api_calls_daily=10000,
        used_users=0,
        used_storage_mb=0,
        used_api_calls=0,
    )
    async_session.add(quota)

    await async_session.commit()
    await async_session.refresh(tenant)

    return tenant


@pytest_asyncio.fixture
async def sample_tenant_2(
    async_session: AsyncSession,
) -> Tenant:
    """
    创建第二个示例租户（用于跨租户测试）
    """
    tenant = Tenant(
        id=uuid.uuid4(),
        name="租户 B",
        slug=f"tenant-b-{uuid.uuid4().hex[:8]}",
        plan="pro",
        isolation_type="shared",
        status="active",
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow(),
    )
    async_session.add(tenant)

    quota = TenantQuota(
        id=uuid.uuid4(),
        tenant_id=tenant.id,
        max_users=20,
        max_storage_mb=2048,
        max_api_calls_daily=20000,
        used_users=0,
        used_storage_mb=0,
        used_api_calls=0,
    )
    async_session.add(quota)

    await async_session.commit()
    await async_session.refresh(tenant)

    return tenant


@pytest_asyncio.fixture
def mock_email_service() -> Generator[MagicMock, None, None]:
    """
    Mock 邮件服务
    
    防止测试时发送真实邮件
    """
    with patch("notion_saas.services.notification.EmailService") as mock:
        instance = mock.return_value
        instance.send_tenant_welcome = AsyncMock(return_value=True)
        instance.send_quota_alert = AsyncMock(return_value=True)
        instance.send_isolation_migration_complete = AsyncMock(
            return_value=True
        )
        yield mock


@pytest.fixture
def auth_headers_admin() -> dict:
    """管理员认证头（用于 API 测试）"""
    return {
        "Authorization": "Bearer mock-admin-token",
        "X-Tenant-ID": "admin",
    }


@pytest.fixture
def auth_headers_tenant(sample_tenant: Tenant) -> dict:
    """租户用户认证头"""
    return {
        "Authorization": "Bearer mock-tenant-token",
        "X-Tenant-ID": str(sample_tenant.id),
    }


# ============================================================================
# Schema Fixtures（用于 API 请求验证）
# ============================================================================

@pytest.fixture
def tenant_create_schema(sample_tenant_data: dict) -> TenantCreate:
    """租户创建 Schema"""
    return TenantCreate(**sample_tenant_data)


@pytest.fixture
def tenant_update_schema() -> TenantUpdate:
    """租户更新 Schema"""
    return TenantUpdate(name="更新后的租户名称", plan="enterprise")


@pytest.fixture
def quota_update_schema() -> TenantQuotaUpdate:
    """配额更新 Schema"""
    return TenantQuotaUpdate(
        max_users=200,
        max_storage_mb=51200,
    )


@pytest.fixture
def isolation_update_schema() -> IsolationStrategyUpdate:
    """隔离策略更新 Schema"""
    return IsolationStrategyUpdate(isolation_type="schema")


# ============================================================================
# 辅助工具函数
# ============================================================================

def generate_unique_slug(prefix: str = "tenant") -> str:
    """生成唯一的租户 slug"""
    return f"{prefix}-{uuid.uuid4().hex[:12]}"


def create_test_tenant_dict(**overrides) -> dict:
    """创建测试租户数据的工厂函数"""
    base = {
        "name": "测试租户",
        "slug": generate_unique_slug(),
        "plan": "pro",
        "admin_email": "test@example.com",
        "admin_name": "测试管理员",
    }
    base.update(overrides)
    return base


# ============================================================================
# 数据库状态断言辅助
# ============================================================================

@pytest.fixture
def assert_tenant_exists(async_session: AsyncSession):
    """断言租户存在于数据库"""

    async def _assert(tenant_id: uuid.UUID) -> Tenant:
        from notion_saas.models.tenant import Tenant

        result = await async_session.get(Tenant, tenant_id)
        assert result is not None, f"租户 {tenant_id} 不存在"
        return result

    return _assert


@pytest.fixture
def assert_tenant_not_exists(async_session: AsyncSession):
    """断言租户不存在于数据库（软删除后）"""

    async def _assert(tenant_id: uuid.UUID) -> None:
        from notion_saas.models.tenant import Tenant

        result = await async_session.get(Tenant, tenant_id)
        assert result is None or result.deleted_at is not None, (
            f"租户 {tenant_id} 尚未被软删除"
        )

    return _assert
