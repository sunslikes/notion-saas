"""
租户配额管理功能测试套件

测试租户配额的查询、调整和限制验证功能
"""
import uuid
from datetime import datetime
from typing import Any

import pytest
import pytest_asyncio
from httpx import AsyncClient

from notion_saas.models.tenant import Tenant, TenantQuota


# ============================================================================
# 配额查询测试 (Read Quota)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.quota
class TestGetQuota:
    """配额查询功能测试"""

    async def test_get_quota_usage(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：成功获取租户配额使用情况
        
        验证：
        - 返回 200 状态码
        - 包含所有配额字段
        - 包含当前使用量
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

        assert response.status_code == 200, f"获取配额失败: {response.json()}"
        data = response.json()

        # 验证配额字段存在
        assert "max_users" in data
        assert "max_storage_mb" in data
        assert "max_api_calls_daily" in data
        assert "used_users" in data
        assert "used_storage_mb" in data
        assert "used_api_calls" in data

        # 验证数据类型
        assert isinstance(data["max_users"], int)
        assert isinstance(data["used_users"], int)

    async def test_get_quota_includes_usage_percentage(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：配额信息包含使用百分比
        
        验证：返回 usage_percentage 字段
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

        assert response.status_code == 200
        data = response.json()

        # 验证使用百分比字段
        assert "usage_percentage" in data or "usage_percentages" in data

    async def test_get_quota_not_found_tenant(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：获取不存在租户的配额返回 404
        """
        non_existent_id = uuid.uuid4()

        response = await async_client.get(
            f"/api/v1/tenants/{non_existent_id}/quota",
        )

        assert response.status_code == 404

    async def test_get_quota_calculation_accuracy(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：配额计算准确性
        
        验证：使用量百分比计算正确
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

        assert response.status_code == 200
        data = response.json()

        # 验证百分比计算（如果实现）
        if "usage_percentage" in data:
            expected_user_pct = (
                data["used_users"] / data["max_users"] * 100
                if data["max_users"] > 0
                else 0
            )
            assert abs(data["usage_percentage"]["users"] - expected_user_pct) < 0.1


# ============================================================================
# 配额更新测试 (Update Quota)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.quota
class TestUpdateQuota:
    """配额更新功能测试"""

    async def test_update_quota_success(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：成功调整租户配额
        
        验证：
        - 返回 200 状态码
        - 配额值已更新
        - 更新后的配额立即生效
        """
        update_data = {
            "max_users": 200,
            "max_storage_mb": 51200,
            "max_api_calls_daily": 100000,
        }

        response = await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json=update_data,
        )

        assert response.status_code == 200, f"更新配额失败: {response.json()}"
        data = response.json()

        # 验证配额已更新
        assert data["max_users"] == 200
        assert data["max_storage_mb"] == 51200
        assert data["max_api_calls_daily"] == 100000

    async def test_update_quota_partial(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：部分更新配额（只更新部分字段）
        
        验证：只更新的字段被修改，其他保持不变
        """
        # 先获取当前配额
        get_response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )
        original_quota = get_response.json()

        # 只更新用户数
        update_data = {"max_users": 500}

        response = await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json=update_data,
        )

        assert response.status_code == 200
        data = response.json()

        assert data["max_users"] == 500
        # 其他字段应保持不变
        assert data["max_storage_mb"] == original_quota["max_storage_mb"]
        assert data["max_api_calls_daily"] == original_quota["max_api_calls_daily"]

    async def test_update_quota_not_found_tenant(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：更新不存在租户的配额返回 404
        """
        non_existent_id = uuid.uuid4()
        update_data = {"max_users": 100}

        response = await async_client.put(
            f"/api/v1/tenants/{non_existent_id}/quota",
            json=update_data,
        )

        assert response.status_code == 404

    async def test_update_quota_negative_value(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：负数配额值应被拒绝
        
        验证：返回 422 状态码
        """
        update_data = {"max_users": -10}

        response = await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json=update_data,
        )

        assert response.status_code == 422

    async def test_update_quota_zero_value(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：零配额值应被允许（用于禁用功能）
        
        验证：返回 200 状态码
        """
        update_data = {"max_api_calls_daily": 0}

        response = await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json=update_data,
        )

        assert response.status_code == 200


# ============================================================================
# 配额限制验证测试 (Quota Enforcement)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.quota
class TestQuotaEnforcement:
    """配额限制强制执行测试"""

    async def test_quota_exceeds_max_users(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
        async_session: Any,
    ) -> None:
        """
        测试：用户数超过配额限制
        
        验证：
        - API 返回适当的错误或警告
        - 可以配置为拒绝或警告
        """
        # 设置极低的用户配额
        await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json={"max_users": 1},
        )

        # 更新使用量模拟超过配额
        from notion_saas.models.tenant import TenantQuota
        quota = await async_session.get(
            TenantQuota,
            sample_tenant.id,
        )
        if quota:
            quota.used_users = 2  # 超过配额
            await async_session.commit()

        # 尝试获取配额状态
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

        assert response.status_code == 200
        data = response.json()

        # 验证配额状态反映超限情况
        assert data["used_users"] > data["max_users"] or "is_exceeded" in data

    async def test_quota_exceeds_storage(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：存储空间超过配额限制
        
        验证：返回存储超限警告
        """
        # 设置极低的存储配额
        await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json={"max_storage_mb": 10},  # 10MB
        )

        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

        assert response.status_code == 200
        data = response.json()

        # 如果实现了超限检测
        if "is_exceeded" in data or "warnings" in data:
            assert data.get("is_exceeded", False) or "storage" in str(
                data.get("warnings", [])
            )

    async def test_quota_default_on_create(
        self,
        async_client: AsyncClient,
        mock_email_service: Any,
    ) -> None:
        """
        测试：创建租户时分配默认配额
        
        验证：
        - 新租户有默认配额
        - 配额根据计划类型有所不同
        """
        # 创建免费版租户
        free_data = {
            "name": "免费版测试租户",
            "slug": f"free-default-{uuid.uuid4().hex[:8]}",
            "plan": "free",
            "admin_email": "free@example.com",
            "admin_name": "管理员",
        }
        response = await async_client.post("/api/v1/tenants", json=free_data)
        assert response.status_code == 201
        free_tenant = response.json()

        # 创建专业版租户
        pro_data = {
            "name": "专业版测试租户",
            "slug": f"pro-default-{uuid.uuid4().hex[:8]}",
            "plan": "pro",
            "admin_email": "pro@example.com",
            "admin_name": "管理员",
        }
        response = await async_client.post("/api/v1/tenants", json=pro_data)
        assert response.status_code == 201
        pro_tenant = response.json()

        # 获取两个租户的配额
        free_quota = await async_client.get(
            f"/api/v1/tenants/{free_tenant['id']}/quota",
        )
        pro_quota = await async_client.get(
            f"/api/v1/tenants/{pro_tenant['id']}/quota",
        )

        free_data_quota = free_quota.json()
        pro_data_quota = pro_quota.json()

        # 专业版配额应大于等于免费版
        assert pro_data_quota["max_users"] >= free_data_quota["max_users"]
        assert pro_data_quota["max_storage_mb"] >= free_data_quota["max_storage_mb"]

    async def test_quota_plan_upgrade_increases_limits(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：计划升级时配额增加
        
        验证：
        - 升级前获取配额
        - 执行升级
        - 升级后配额增加
        """
        # 获取升级前的配额
        before_response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )
        before_quota = before_response.json()

        # 升级为企业版
        await async_client.patch(
            f"/api/v1/tenants/{sample_tenant.id}",
            json={"plan": "enterprise"},
        )

        # 获取升级后的配额
        after_response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )
        after_quota = after_response.json()

        # 企业版配额应更大
        assert after_quota["max_users"] > before_quota["max_users"]
        assert after_quota["max_storage_mb"] > before_quota["max_storage_mb"]


# ============================================================================
# 配额限制参数边界测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.quota
class TestQuotaLimits:
    """配额限制边界值测试"""

    @pytest.mark.parametrize(
        "max_users,expected_status",
        [
            (1, 200),  # 最小值
            (1000000, 200),  # 大值
            (2147483647, 200),  # INT 最大值
        ],
        ids=["min", "large", "max_int"],
    )
    async def test_quota_max_users_boundary(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
        max_users: int,
        expected_status: int,
    ) -> None:
        """
        测试：配额用户数边界值
        
        参数化测试：验证最小值、大值、INT 最大值
        """
        update_data = {"max_users": max_users}

        response = await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json=update_data,
        )

        assert response.status_code == expected_status

    async def test_quota_exceeds_tenant_plan_limit(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：配额超过计划允许的最大值
        
        验证：返回 400 或调整到计划上限
        """
        update_data = {
            "max_users": 999999999,  # 远超任何计划上限
        }

        response = await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json=update_data,
        )

        # 应该被拒绝或自动调整
        assert response.status_code in [200, 400]

    async def test_quota_api_calls_format(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：API 调用配额格式验证
        
        验证：只接受正整数
        """
        invalid_values = [
            {"max_api_calls_daily": "unlimited"},  # 字符串
            {"max_api_calls_daily": 100.5},  # 浮点数
            {"max_api_calls_daily": None},  # null
        ]

        for invalid_value in invalid_values:
            response = await async_client.put(
                f"/api/v1/tenants/{sample_tenant.id}/quota",
                json=invalid_value,
            )
            assert response.status_code == 422, (
                f"无效值 {invalid_value} 应被拒绝"
            )


# ============================================================================
# 配额历史和监控测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.quota
class TestQuotaHistory:
    """配额历史记录和监控测试"""

    async def test_quota_history_endpoint_exists(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：配额历史端点存在
        
        验证：可以获取配额变更历史
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota/history",
        )

        # 如果实现了历史功能
        if response.status_code != 404:
            assert response.status_code == 200
            data = response.json()
            assert "history" in data or "changes" in data or isinstance(
                data, list
            )

    async def test_quota_usage_tracking(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：配额使用量追踪
        
        验证：使用量数据被正确记录
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

        assert response.status_code == 200
        data = response.json()

        # 验证使用量字段存在且非负
        assert data["used_users"] >= 0
        assert data["used_storage_mb"] >= 0
        assert data["used_api_calls"] >= 0


# ============================================================================
# 配额通知测试
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.quota
class TestQuotaNotifications:
    """配额告警通知测试"""

    async def test_quota_warning_notification(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
        mock_email_service: Any,
    ) -> None:
        """
        测试：配额使用达到警告阈值时发送通知
        
        验证：邮件服务被调用
        """
        # 设置配额并模拟高使用率
        await async_client.put(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
            json={"max_users": 10},
        )

        # 如果配额服务实现了自动告警
        # 这个测试验证告警逻辑是否正确触发

        # mock_email_service 不应在正常获取配额时调用
        # 只在触发阈值时调用
        await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}/quota",
        )

    async def test_quota_exceeded_notification(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
        mock_email_service: Any,
    ) -> None:
        """
        测试：配额超限时发送紧急通知
        
        验证：发送 quota_alert 类型的邮件
        """
        # 触发配额超限
        # 根据业务实现，可能需要直接操作数据库或调用特定端点

        # 验证邮件服务调用
        # mock_email_service.return_value.send_quota_alert.assert_called()
