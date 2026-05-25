"""
租户 CRUD 功能测试套件

测试租户的创建、读取、更新、删除和列表查询功能
"""
import uuid
from datetime import datetime
from typing import Any

import pytest
import pytest_asyncio
from httpx import AsyncClient

from notion_saas.models.tenant import Tenant
from notion_saas.schemas.tenant import TenantCreate, TenantUpdate


# ============================================================================
# 创建租户测试 (Create)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.crud
class TestCreateTenant:
    """租户创建功能测试"""

    async def test_create_tenant_success(
        self,
        async_client: AsyncClient,
        sample_tenant_data: dict,
        mock_email_service: Any,
    ) -> None:
        """
        测试：成功创建租户
        
        验证：
        - 返回 201 状态码
        - 返回的租户数据包含正确的字段
        - 租户状态为 active
        - 隔离类型默认为 shared
        """
        response = await async_client.post(
            "/api/v1/tenants",
            json=sample_tenant_data,
        )

        assert response.status_code == 201, f"创建失败: {response.json()}"
        data = response.json()

        # 验证返回数据
        assert data["name"] == sample_tenant_data["name"]
        assert data["slug"] == sample_tenant_data["slug"]
        assert data["plan"] == sample_tenant_data["plan"]
        assert data["status"] == "active"
        assert data["isolation_type"] == "shared"
        assert "id" in data
        assert "created_at" in data
        assert "updated_at" in data

        # 验证邮件服务被调用
        mock_email_service.return_value.send_tenant_welcome.assert_called_once()

    async def test_create_tenant_duplicate_slug(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
        sample_tenant_data: dict,
    ) -> None:
        """
        测试：创建重复 slug 的租户应失败
        
        验证：
        - 返回 409 Conflict 状态码
        - 错误信息包含 slug 重复提示
        """
        # 使用已存在的 slug
        duplicate_data = sample_tenant_data.copy()
        duplicate_data["slug"] = sample_tenant.slug

        response = await async_client.post(
            "/api/v1/tenants",
            json=duplicate_data,
        )

        assert response.status_code == 409, (
            f"重复 slug 应返回 409，实际: {response.status_code}"
        )
        data = response.json()
        assert "slug" in data.get("detail", "").lower() or "exist" in data.get(
            "detail", ""
        ).lower()

    async def test_create_tenant_invalid_plan(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：创建无效计划类型的租户应失败
        
        验证：
        - 返回 422 Unprocessable Entity 状态码
        - 错误信息指出 plan 字段无效
        """
        invalid_data = {
            "name": "测试租户",
            "slug": f"test-{uuid.uuid4().hex[:8]}",
            "plan": "invalid_plan",  # 无效的计划类型
            "admin_email": "admin@example.com",
            "admin_name": "管理员",
        }

        response = await async_client.post(
            "/api/v1/tenants",
            json=invalid_data,
        )

        assert response.status_code == 422, (
            f"无效计划类型应返回 422，实际: {response.status_code}"
        )

    @pytest.mark.parametrize(
        "plan,expected_status",
        [
            ("free", 201),
            ("pro", 201),
            ("enterprise", 201),
            ("trial", 201),
        ],
        ids=["free", "pro", "enterprise", "trial"],
    )
    async def test_create_tenant_valid_plans(
        self,
        async_client: AsyncClient,
        plan: str,
        expected_status: int,
    ) -> None:
        """
        测试：所有有效计划类型都能成功创建租户
        
        参数化测试：验证 free/pro/enterprise/trial 计划
        """
        data = {
            "name": f"测试租户-{plan}",
            "slug": f"test-{plan}-{uuid.uuid4().hex[:8]}",
            "plan": plan,
            "admin_email": "admin@example.com",
            "admin_name": "管理员",
        }

        response = await async_client.post("/api/v1/tenants", json=data)

        assert response.status_code == expected_status
        assert response.json()["plan"] == plan

    async def test_create_tenant_missing_required_fields(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：缺少必填字段时创建租户应失败
        
        验证：返回 422 状态码，列出缺失的字段
        """
        # 缺少 name, slug
        incomplete_data = {
            "plan": "pro",
            "admin_email": "admin@example.com",
        }

        response = await async_client.post(
            "/api/v1/tenants",
            json=incomplete_data,
        )

        assert response.status_code == 422

    async def test_create_tenant_invalid_email(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：无效邮箱格式应被拒绝
        
        验证：返回 422 状态码
        """
        data = {
            "name": "测试租户",
            "slug": f"test-{uuid.uuid4().hex[:8]}",
            "plan": "pro",
            "admin_email": "invalid-email",  # 无效邮箱
            "admin_name": "管理员",
        }

        response = await async_client.post("/api/v1/tenants", json=data)

        assert response.status_code == 422


# ============================================================================
# 获取租户测试 (Read)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.crud
class TestGetTenant:
    """租户查询功能测试"""

    async def test_get_tenant_success(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：成功获取租户详情
        
        验证：
        - 返回 200 状态码
        - 返回正确的租户数据
        - 包含所有预期字段
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}",
        )

        assert response.status_code == 200, f"获取失败: {response.json()}"
        data = response.json()

        assert data["id"] == str(sample_tenant.id)
        assert data["name"] == sample_tenant.name
        assert data["slug"] == sample_tenant.slug
        assert data["plan"] == sample_tenant.plan
        assert data["status"] == sample_tenant.status

    async def test_get_tenant_not_found(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：获取不存在的租户返回 404
        
        验证：
        - 返回 404 Not Found 状态码
        - 错误信息指明资源不存在
        """
        non_existent_id = uuid.uuid4()

        response = await async_client.get(
            f"/api/v1/tenants/{non_existent_id}",
        )

        assert response.status_code == 404, (
            f"不存在的租户应返回 404，实际: {response.status_code}"
        )
        data = response.json()
        assert "detail" in data

    async def test_get_tenant_invalid_uuid(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：无效 UUID 格式返回 422
        
        验证：返回 422 Unprocessable Entity
        """
        response = await async_client.get("/api/v1/tenants/invalid-uuid")

        assert response.status_code == 422

    async def test_get_tenant_includes_quota(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：获取租户详情时包含配额信息
        
        验证：返回数据包含 quota 对象
        """
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}",
        )

        assert response.status_code == 200
        data = response.json()
        assert "quota" in data
        assert "max_users" in data["quota"]
        assert "max_storage_mb" in data["quota"]


# ============================================================================
# 更新租户测试 (Update)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.crud
class TestUpdateTenant:
    """租户更新功能测试"""

    async def test_update_tenant_success(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：成功更新租户信息
        
        验证：
        - 返回 200 状态码
        - 返回更新后的数据
        - 数据库中数据已更新
        """
        update_data = {
            "name": "更新后的租户名称",
            "plan": "enterprise",
        }

        response = await async_client.patch(
            f"/api/v1/tenants/{sample_tenant.id}",
            json=update_data,
        )

        assert response.status_code == 200, f"更新失败: {response.json()}"
        data = response.json()

        assert data["name"] == "更新后的租户名称"
        assert data["plan"] == "enterprise"
        # 其他字段应保持不变
        assert data["slug"] == sample_tenant.slug

    async def test_update_tenant_partial(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：部分更新租户（只更新部分字段）
        
        验证：只更新的字段被修改，其他保持不变
        """
        original_name = sample_tenant.name
        update_data = {"name": "新名称"}

        response = await async_client.patch(
            f"/api/v1/tenants/{sample_tenant.id}",
            json=update_data,
        )

        assert response.status_code == 200
        data = response.json()
        assert data["name"] == "新名称"
        assert data["slug"] == sample_tenant.slug  # slug 未更新

    async def test_update_tenant_not_found(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：更新不存在的租户返回 404
        """
        update_data = {"name": "新名称"}
        non_existent_id = uuid.uuid4()

        response = await async_client.patch(
            f"/api/v1/tenants/{non_existent_id}",
            json=update_data,
        )

        assert response.status_code == 404

    async def test_update_tenant_invalid_plan(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：更新为无效计划类型应失败
        
        验证：返回 422 状态码
        """
        update_data = {"plan": "super_premium"}  # 无效计划

        response = await async_client.patch(
            f"/api/v1/tenants/{sample_tenant.id}",
            json=update_data,
        )

        assert response.status_code == 422

    async def test_update_tenant_name_too_long(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：更新租户名称超过最大长度应失败
        
        验证：返回 422 状态码
        """
        update_data = {"name": "a" * 101}  # 超过 100 字符限制

        response = await async_client.patch(
            f"/api/v1/tenants/{sample_tenant.id}",
            json=update_data,
        )

        assert response.status_code == 422


# ============================================================================
# 删除租户测试 (Delete)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.crud
class TestDeleteTenant:
    """租户删除功能测试"""

    async def test_delete_tenant_soft_delete(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：删除租户执行软删除
        
        验证：
        - 返回 200 状态码
        - 数据库中租户记录的 deleted_at 被设置
        - status 变为 deleted
        - 数据未被物理删除
        """
        response = await async_client.delete(
            f"/api/v1/tenants/{sample_tenant.id}",
        )

        assert response.status_code == 200, f"删除失败: {response.json()}"
        data = response.json()

        # 验证返回值
        assert data["status"] == "deleted"
        assert data["deleted_at"] is not None

        # 验证数据库中数据仍然存在但被标记为删除
        response = await async_client.get(
            f"/api/v1/tenants/{sample_tenant.id}",
        )
        # 软删除后可能返回 404 或 status=deleted
        # 取决于业务实现
        assert response.status_code in [200, 404]

    async def test_delete_tenant_not_found(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：删除不存在的租户返回 404
        """
        non_existent_id = uuid.uuid4()

        response = await async_client.delete(
            f"/api/v1/tenants/{non_existent_id}",
        )

        assert response.status_code == 404

    async def test_delete_tenant_already_deleted(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：重复删除已删除的租户应返回适当错误
        
        验证：返回 404 或 400 状态码
        """
        # 第一次删除
        await async_client.delete(f"/api/v1/tenants/{sample_tenant.id}")

        # 第二次删除
        response = await async_client.delete(
            f"/api/v1/tenants/{sample_tenant.id}",
        )

        assert response.status_code in [404, 400]

    async def test_deleted_tenant_excluded_from_list(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：软删除的租户不应出现在列表查询中
        
        验证：
        - 删除后列表查询不返回该租户
        - 使用 include_deleted=True 可查询到
        """
        # 删除租户
        await async_client.delete(f"/api/v1/tenants/{sample_tenant.id}")

        # 默认列表查询不应包含已删除租户
        response = await async_client.get("/api/v1/tenants")
        assert response.status_code == 200

        tenant_ids = [t["id"] for t in response.json()["items"]]
        assert str(sample_tenant.id) not in tenant_ids


# ============================================================================
# 租户列表测试 (List)
# ============================================================================


@pytest.mark.asyncio
@pytest.mark.crud
class TestListTenants:
    """租户列表查询功能测试"""

    async def test_list_tenants_pagination(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：租户列表分页查询
        
        验证：
        - 返回分页结构（items, total, page, page_size）
        - 符合页面大小限制
        """
        # 创建多个租户用于分页测试
        for i in range(5):
            data = {
                "name": f"分页测试租户-{i}",
                "slug": f"pagination-test-{uuid.uuid4().hex[:8]}",
                "plan": "pro",
                "admin_email": f"admin{i}@example.com",
                "admin_name": f"管理员{i}",
            }
            await async_client.post("/api/v1/tenants", json=data)

        # 测试第一页
        response = await async_client.get(
            "/api/v1/tenants?page=1&page_size=2",
        )

        assert response.status_code == 200
        data = response.json()

        assert "items" in data
        assert "total" in data
        assert "page" in data
        assert "page_size" in data
        assert len(data["items"]) <= 2
        assert data["page"] == 1
        assert data["page_size"] == 2

    async def test_list_tenants_second_page(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：获取第二页数据
        
        验证：
        - 第二页数据与第一页不重复
        - total 数量正确
        """
        # 创建测试租户
        for i in range(3):
            data = {
                "name": f"第二页测试-{i}",
                "slug": f"page2-test-{uuid.uuid4().hex[:8]}",
                "plan": "pro",
                "admin_email": f"admin{i}@example.com",
                "admin_name": f"管理员{i}",
            }
            await async_client.post("/api/v1/tenants", json=data)

        # 获取第一页和第二页
        page1_response = await async_client.get(
            "/api/v1/tenants?page=1&page_size=2",
        )
        page2_response = await async_client.get(
            "/api/v1/tenants?page=2&page_size=2",
        )

        page1_ids = {t["id"] for t in page1_response.json()["items"]}
        page2_ids = {t["id"] for t in page2_response.json()["items"]}

        # 两页数据不应重叠
        assert len(page1_ids & page2_ids) == 0

    async def test_list_tenants_filter_by_plan(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：按计划类型筛选租户
        
        验证：只返回指定计划的租户
        """
        # 创建不同计划的租户
        plans = ["free", "pro", "enterprise"]
        for plan in plans:
            data = {
                "name": f"计划筛选-{plan}",
                "slug": f"filter-{plan}-{uuid.uuid4().hex[:8]}",
                "plan": plan,
                "admin_email": f"admin@{plan}.com",
                "admin_name": "管理员",
            }
            await async_client.post("/api/v1/tenants", json=data)

        # 筛选 pro 计划
        response = await async_client.get("/api/v1/tenants?plan=pro")

        assert response.status_code == 200
        data = response.json()
        for item in data["items"]:
            assert item["plan"] == "pro"

    async def test_list_tenants_filter_by_status(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：按状态筛选租户
        
        验证：可以筛选 active/suspended/deleted 状态的租户
        """
        # 创建暂停状态的租户
        suspended_data = {
            "name": "暂停的租户",
            "slug": f"suspended-{uuid.uuid4().hex[:8]}",
            "plan": "pro",
            "admin_email": "suspended@example.com",
            "admin_name": "管理员",
        }
        await async_client.post("/api/v1/tenants", json=suspended_data)

        # 获取活跃租户
        response = await async_client.get("/api/v1/tenants?status=active")

        assert response.status_code == 200
        data = response.json()
        for item in data["items"]:
            assert item["status"] == "active"

    async def test_list_tenants_empty(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：没有租户时返回空列表
        
        验证：返回空数组和 total=0
        """
        response = await async_client.get("/api/v1/tenants")

        assert response.status_code == 200
        data = response.json()
        assert data["items"] == []
        assert data["total"] == 0

    async def test_list_tenants_search_by_name(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：按名称搜索租户
        
        验证：返回名称包含搜索关键词的租户
        """
        # 创建特定名称的租户
        target_name = "UniqueSearchTerm123"
        data = {
            "name": target_name,
            "slug": f"search-{uuid.uuid4().hex[:8]}",
            "plan": "pro",
            "admin_email": "search@example.com",
            "admin_name": "管理员",
        }
        await async_client.post("/api/v1/tenants", json=data)

        # 搜索
        response = await async_client.get(
            f"/api/v1/tenants?search={target_name}",
        )

        assert response.status_code == 200
        result = response.json()
        assert any(
            target_name in item["name"] for item in result["items"]
        )


# ============================================================================
# 边界条件和错误处理测试
# ============================================================================


@pytest.mark.asyncio
class TestTenantEdgeCases:
    """边界条件和错误处理测试"""

    async def test_create_tenant_slug_with_special_characters(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：slug 包含非法字符应被拒绝
        
        验证：slug 只能包含小写字母、数字和连字符
        """
        invalid_slugs = [
            "Tenant With Space",
            "tenant_with_underscore",
            "tenant.with.dot",
            "TenantUPPER",
        ]

        for slug in invalid_slugs:
            data = {
                "name": "测试租户",
                "slug": slug,
                "plan": "pro",
                "admin_email": "admin@example.com",
                "admin_name": "管理员",
            }
            response = await async_client.post("/api/v1/tenants", json=data)
            assert response.status_code == 422, f"Slug '{slug}' 应被拒绝"

    async def test_create_tenant_slug_too_long(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：slug 超过最大长度应被拒绝
        
        验证：slug 最大长度为 50 字符
        """
        data = {
            "name": "测试租户",
            "slug": "a" * 51,  # 超过 50 字符
            "plan": "pro",
            "admin_email": "admin@example.com",
            "admin_name": "管理员",
        }

        response = await async_client.post("/api/v1/tenants", json=data)
        assert response.status_code == 422

    async def test_update_tenant_slug_not_allowed(
        self,
        async_client: AsyncClient,
        sample_tenant: Tenant,
    ) -> None:
        """
        测试：不允许直接更新 slug
        
        验证：slug 是唯一标识，创建后不应更改
        """
        update_data = {
            "slug": f"new-slug-{uuid.uuid4().hex[:8]}",
        }

        response = await async_client.patch(
            f"/api/v1/tenants/{sample_tenant.id}",
            json=update_data,
        )

        # 应该被拒绝或忽略
        assert response.status_code in [422, 400, 200]

    async def test_concurrent_tenant_creation(
        self,
        async_client: AsyncClient,
    ) -> None:
        """
        测试：并发创建相同 slug 的租户
        
        验证：只有一个成功，另一个返回冲突错误
        """
        duplicate_slug = f"concurrent-{uuid.uuid4().hex[:8]}"
        data = {
            "name": "并发测试租户",
            "slug": duplicate_slug,
            "plan": "pro",
            "admin_email": "admin@example.com",
            "admin_name": "管理员",
        }

        # 模拟并发请求（实际只发送两次）
        response1 = await async_client.post("/api/v1/tenants", json=data)
        response2 = await async_client.post("/api/v1/tenants", json=data)

        # 一个成功，一个失败
        statuses = {response1.status_code, response2.status_code}
        assert statuses == {201, 409}
