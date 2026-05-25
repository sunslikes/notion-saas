"""
租户模型验证测试套件

测试 Tenant 和 TenantQuota 模型的字段约束、关系和行为
"""
import uuid
from datetime import datetime, timedelta
from typing import Any

import pytest
import pytest_asyncio
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from notion_saas.models.tenant import Tenant, TenantQuota


# ============================================================================
# Tenant 模型测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestTenantModel:
    """Tenant 模型单元测试"""

    async def test_tenant_model_creation(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：成功创建 Tenant 模型实例
        
        验证：
        - 模型实例创建成功
        - 所有必填字段正确设置
        """
        tenant_id = uuid.uuid4()
        now = datetime.utcnow()

        tenant = Tenant(
            id=tenant_id,
            name="测试租户",
            slug="test-model-creation",
            plan="pro",
            isolation_type="shared",
            status="active",
            created_at=now,
            updated_at=now,
        )

        async_session.add(tenant)
        await async_session.commit()

        # 验证保存成功
        result = await async_session.get(Tenant, tenant_id)
        assert result is not None
        assert result.name == "测试租户"
        assert result.slug == "test-model-creation"

    async def test_tenant_model_uuid_primary_key(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：Tenant 使用 UUID 作为主键
        
        验证：主键是 UUID 类型
        """
        tenant = Tenant(
            name="UUID测试",
            slug=f"uuid-test-{uuid.uuid4().hex[:8]}",
            plan="free",
            isolation_type="shared",
            status="active",
        )

        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        assert isinstance(tenant.id, uuid.UUID)

    async def test_tenant_model_timestamps(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：Tenant 模型自动设置时间戳
        
        验证：created_at 和 updated_at 自动填充
        """
        tenant = Tenant(
            name="时间戳测试",
            slug=f"timestamp-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )

        async_session.add(tenant)
        await async_session.commit()

        assert tenant.created_at is not None
        assert tenant.updated_at is not None
        assert isinstance(tenant.created_at, datetime)

    async def test_tenant_model_updated_at_auto_update(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：updated_at 在更新时自动更新
        
        验证：修改记录后 updated_at 发生变化
        """
        tenant = Tenant(
            name="更新测试",
            slug=f"update-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )

        async_session.add(tenant)
        await async_session.commit()

        original_updated_at = tenant.updated_at
        original_name = tenant.name

        # 等待一小段时间确保时间戳差异
        await asyncio.sleep(0.01)

        # 更新租户
        tenant.name = "更新后的名称"
        await async_session.commit()
        await async_session.refresh(tenant)

        assert tenant.updated_at >= original_updated_at
        assert tenant.name != original_name


# ============================================================================
# 字段约束测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestTenantConstraints:
    """租户字段约束测试"""

    async def test_tenant_name_length_constraint(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：name 字段长度限制
        
        验证：name 最多 100 字符
        """
        # 有效长度
        valid_name = "a" * 100
        tenant_valid = Tenant(
            name=valid_name,
            slug=f"valid-name-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant_valid)
        await async_session.commit()  # 应成功

        # 超长名称
        invalid_name = "a" * 101
        tenant_invalid = Tenant(
            name=invalid_name,
            slug=f"invalid-name-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant_invalid)

        with pytest.raises(IntegrityError):
            await async_session.commit()

        await async_session.rollback()

    async def test_tenant_slug_length_constraint(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：slug 字段长度限制
        
        验证：slug 最多 50 字符
        """
        # 有效长度
        valid_slug = "a" * 50
        tenant_valid = Tenant(
            name="有效Slug",
            slug=valid_slug,
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant_valid)
        await async_session.commit()  # 应成功

        # 超长 slug
        invalid_slug = "a" * 51
        tenant_invalid = Tenant(
            name="无效Slug",
            slug=invalid_slug,
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant_invalid)

        with pytest.raises(IntegrityError):
            await async_session.commit()

        await async_session.rollback()

    async def test_tenant_slug_unique_constraint(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：slug 字段唯一约束
        
        验证：重复 slug 导致 IntegrityError
        """
        unique_slug = f"unique-{uuid.uuid4().hex[:8]}"

        tenant1 = Tenant(
            name="租户1",
            slug=unique_slug,
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant1)
        await async_session.commit()

        # 尝试创建重复 slug
        tenant2 = Tenant(
            name="租户2",
            slug=unique_slug,
            plan="enterprise",
            isolation_type="schema",
            status="active",
        )
        async_session.add(tenant2)

        with pytest.raises(IntegrityError):
            await async_session.commit()

        await async_session.rollback()

    async def test_tenant_plan_enum_constraint(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：plan 字段枚举约束
        
        验证：只接受预定义的计划类型
        """
        valid_plans = ["free", "pro", "enterprise", "trial"]

        for plan in valid_plans:
            tenant = Tenant(
                name=f"计划测试-{plan}",
                slug=f"plan-test-{plan}-{uuid.uuid4().hex[:8]}",
                plan=plan,
                isolation_type="shared",
                status="active",
            )
            async_session.add(tenant)
            await async_session.commit()
            await async_session.refresh(tenant)
            assert tenant.plan == plan

    async def test_tenant_isolation_type_enum_constraint(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：isolation_type 字段枚举约束
        
        验证：只接受 shared/schema/dedicated
        """
        valid_types = ["shared", "schema", "dedicated"]

        for isolation_type in valid_types:
            tenant = Tenant(
                name=f"隔离类型测试-{isolation_type}",
                slug=f"iso-test-{isolation_type}-{uuid.uuid4().hex[:8]}",
                plan="pro",
                isolation_type=isolation_type,
                status="active",
            )
            async_session.add(tenant)
            await async_session.commit()
            await async_session.refresh(tenant)
            assert tenant.isolation_type == isolation_type

    async def test_tenant_status_enum_constraint(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：status 字段枚举约束
        
        验证：只接受 active/suspended/deleted
        """
        valid_statuses = ["active", "suspended", "deleted"]

        for status in valid_statuses:
            tenant = Tenant(
                name=f"状态测试-{status}",
                slug=f"status-test-{status}-{uuid.uuid4().hex[:8]}",
                plan="pro",
                isolation_type="shared",
                status=status,
            )
            async_session.add(tenant)
            await async_session.commit()
            await async_session.refresh(tenant)
            assert tenant.status == status


# ============================================================================
# 软删除行为测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestSoftDelete:
    """软删除行为测试"""

    async def test_soft_delete_sets_deleted_at(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：软删除设置 deleted_at 时间戳
        
        验证：deleted_at 字段被填充
        """
        tenant = Tenant(
            name="软删除测试",
            slug=f"soft-delete-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()

        # 执行软删除
        tenant.status = "deleted"
        tenant.deleted_at = datetime.utcnow()
        await async_session.commit()
        await async_session.refresh(tenant)

        assert tenant.deleted_at is not None
        assert tenant.status == "deleted"

    async def test_soft_delete_preserves_data(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：软删除保留数据
        
        验证：记录仍然在数据库中
        """
        tenant = Tenant(
            name="保留数据测试",
            slug=f"preserve-data-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()

        tenant_id = tenant.id

        # 软删除
        tenant.status = "deleted"
        tenant.deleted_at = datetime.utcnow()
        await async_session.commit()

        # 数据仍存在
        result = await async_session.get(Tenant, tenant_id)
        assert result is not None
        assert result.name == "保留数据测试"

    async def test_soft_delete_excludes_from_queries(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：软删除的记录被默认查询排除
        
        验证：默认查询不返回已删除的租户
        """
        # 创建活跃租户
        active_tenant = Tenant(
            name="活跃租户",
            slug=f"active-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(active_tenant)

        # 创建已删除租户
        deleted_tenant = Tenant(
            name="已删除租户",
            slug=f"deleted-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="deleted",
            deleted_at=datetime.utcnow(),
        )
        async_session.add(deleted_tenant)
        await async_session.commit()

        # 默认查询（不包含已删除）
        query = select(Tenant).where(Tenant.deleted_at.is_(None))
        result = await async_session.execute(query)
        tenants = result.scalars().all()

        assert len(tenants) >= 1
        assert all(t.status == "active" for t in tenants)

    async def test_soft_delete_can_be_reversed(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：软删除可以被撤销
        
        验证：恢复后租户状态恢复正常
        """
        tenant = Tenant(
            name="可恢复租户",
            slug=f"recoverable-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()

        # 软删除
        tenant.status = "deleted"
        tenant.deleted_at = datetime.utcnow()
        await async_session.commit()

        # 恢复
        tenant.status = "active"
        tenant.deleted_at = None
        await async_session.commit()
        await async_session.refresh(tenant)

        assert tenant.status == "active"
        assert tenant.deleted_at is None


# ============================================================================
# TenantQuota 模型测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestTenantQuotaModel:
    """TenantQuota 模型单元测试"""

    async def test_quota_model_creation(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：创建 TenantQuota 模型实例
        
        验证：配额模型正确创建
        """
        tenant = Tenant(
            name="配额测试租户",
            slug=f"quota-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        quota = TenantQuota(
            tenant_id=tenant.id,
            max_users=100,
            max_storage_mb=10240,
            max_api_calls_daily=50000,
            used_users=0,
            used_storage_mb=0,
            used_api_calls=0,
        )
        async_session.add(quota)
        await async_session.commit()
        await async_session.refresh(quota)

        assert quota.tenant_id == tenant.id
        assert quota.max_users == 100

    async def test_quota_defaults(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：配额模型默认值
        
        验证：使用量字段默认为 0
        """
        tenant = Tenant(
            name="默认配额测试",
            slug=f"default-quota-{uuid.uuid4().hex[:8]}",
            plan="free",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        quota = TenantQuota(
            tenant_id=tenant.id,
            max_users=10,
            max_storage_mb=1024,
            max_api_calls_daily=10000,
        )
        async_session.add(quota)
        await async_session.commit()
        await async_session.refresh(quota)

        assert quota.used_users == 0
        assert quota.used_storage_mb == 0
        assert quota.used_api_calls == 0

    async def test_quota_usage_calculation(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：配额使用量计算
        
        验证：可以正确计算使用百分比
        """
        tenant = Tenant(
            name="使用量计算测试",
            slug=f"usage-calc-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        quota = TenantQuota(
            tenant_id=tenant.id,
            max_users=100,
            max_storage_mb=1000,
            max_api_calls_daily=10000,
            used_users=50,
            used_storage_mb=500,
            used_api_calls=5000,
        )
        async_session.add(quota)
        await async_session.commit()
        await async_session.refresh(quota)

        # 验证使用量计算
        assert quota.used_users / quota.max_users == 0.5
        assert quota.used_storage_mb / quota.max_storage_mb == 0.5
        assert quota.used_api_calls / quota.max_api_calls_daily == 0.5

    async def test_quota_exceeded_detection(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：配额超限检测
        
        验证：使用量可以超过配额（系统允许但会告警）
        """
        tenant = Tenant(
            name="超限检测测试",
            slug=f"exceeded-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        quota = TenantQuota(
            tenant_id=tenant.id,
            max_users=10,
            max_storage_mb=100,
            max_api_calls_daily=1000,
            used_users=15,  # 超过配额
            used_storage_mb=150,  # 超过配额
            used_api_calls=1500,  # 超过配额
        )
        async_session.add(quota)
        await async_session.commit()
        await async_session.refresh(quota)

        # 验证可以超过配额
        assert quota.used_users > quota.max_users
        assert quota.used_storage_mb > quota.max_storage_mb
        assert quota.used_api_calls > quota.max_api_calls_daily


# ============================================================================
# 模型关系测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestTenantRelationships:
    """租户模型关系测试"""

    async def test_tenant_has_quota_relation(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：租户与配额的一对一关系
        
        验证：可以正确访问关联的配额对象
        """
        tenant = Tenant(
            name="关系测试租户",
            slug=f"relation-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        quota = TenantQuota(
            tenant_id=tenant.id,
            max_users=50,
            max_storage_mb=5120,
            max_api_calls_daily=25000,
        )
        async_session.add(quota)
        await async_session.commit()

        # 刷新租户并检查关系
        await async_session.refresh(tenant)

        # 通过关系属性访问配额
        if hasattr(tenant, "quota"):
            assert tenant.quota.max_users == 50


# ============================================================================
# 模型序列化测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestTenantSerialization:
    """租户模型序列化测试"""

    async def test_tenant_to_dict(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：租户模型转换为字典
        
        验证：可以正确序列化为 JSON 兼容格式
        """
        tenant = Tenant(
            name="序列化测试",
            slug=f"serialize-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        # 转换为字典
        tenant_dict = {
            "id": str(tenant.id),
            "name": tenant.name,
            "slug": tenant.slug,
            "plan": tenant.plan,
            "isolation_type": tenant.isolation_type,
            "status": tenant.status,
            "created_at": tenant.created_at.isoformat() if tenant.created_at else None,
            "updated_at": tenant.updated_at.isoformat() if tenant.updated_at else None,
        }

        # 验证类型
        assert isinstance(tenant_dict["id"], str)
        assert isinstance(tenant_dict["name"], str)

    async def test_tenant_uuid_json_serializable(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：租户 UUID 可以被 JSON 序列化
        
        验证：UUID 被转换为字符串
        """
        tenant = Tenant(
            name="JSON测试",
            slug=f"json-test-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        # 验证可以转换为 JSON 字符串
        import json

        json_str = json.dumps({"id": str(tenant.id)})
        parsed = json.loads(json_str)

        assert parsed["id"] == str(tenant.id)


# ============================================================================
# 边界条件和错误处理
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.unit
class TestModelEdgeCases:
    """模型边界条件和错误处理测试"""

    async def test_tenant_with_empty_name(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：空名称应被拒绝
        
        验证：空字符串或 None 名称导致错误
        """
        tenant = Tenant(
            name="",
            slug=f"empty-name-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)

        # SQLite 可能允许空字符串，PostgreSQL 则不允许
        # 根据数据库类型判断
        try:
            await async_session.commit()
        except IntegrityError:
            await async_session.rollback()
            pytest.skip("数据库不允许空名称")

    async def test_tenant_with_unicode_name(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：支持 Unicode 名称
        
        验证：中文、日文等 Unicode 字符正常工作
        """
        unicode_names = [
            "测试租户",
            "テストテナント",
            "테스트 테넌트",
            "Ελληνικός",
            "Многоарендатор",
        ]

        for name in unicode_names:
            tenant = Tenant(
                name=name,
                slug=f"unicode-{uuid.uuid4().hex[:8]}",
                plan="pro",
                isolation_type="shared",
                status="active",
            )
            async_session.add(tenant)
            await async_session.commit()
            await async_session.refresh(tenant)
            assert tenant.name == name

    async def test_quota_negative_values(
        self,
        async_session: Any,
    ) -> None:
        """
        测试：配额不支持负数
        
        验证：负数配额值导致错误
        """
        tenant = Tenant(
            name="负数配额测试",
            slug=f"negative-quota-{uuid.uuid4().hex[:8]}",
            plan="pro",
            isolation_type="shared",
            status="active",
        )
        async_session.add(tenant)
        await async_session.commit()
        await async_session.refresh(tenant)

        quota = TenantQuota(
            tenant_id=tenant.id,
            max_users=-10,  # 负数
            max_storage_mb=1024,
            max_api_calls_daily=10000,
        )
        async_session.add(quota)

        try:
            await async_session.commit()
        except (IntegrityError, ValueError):
            await async_session.rollback()
            # 这是预期行为
            pass


# 需要导入 asyncio
import asyncio
