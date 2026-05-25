# 类 Notion 多租户项目管理 SaaS 平台 - 数据库 Schema 设计

## 一、架构概述

### 1.1 多租户隔离模型

本系统采用**混合多租户隔离模型**，支持三种隔离级别：

| 计划级别 | 隔离模型 | 实现方式 | 适用场景 |
|---------|---------|---------|---------|
| 免费版/基础版 | 共享数据库 | `tenant_id` 列 + PostgreSQL RLS | 成本敏感的小团队 |
| 专业版 | Schema 隔离 | 同一 PG 实例，独立 Schema | 中型团队，数据隔离需求 |
| 企业版 | 实例隔离 | 独立 PostgreSQL 实例 | 大型企业，合规要求 |

### 1.2 技术选型

- **数据库**: PostgreSQL 16
- **主键策略**: UUID v7 (时间有序，支持分布式)
- **ORM**: SQLAlchemy 2.0 async
- **迁移工具**: Alembic
- **行级安全**: PostgreSQL RLS (Row-Level Security)

---

## 二、Schema 设计总览

### 2.1 模块划分

```
┌─────────────────────────────────────────────────────────────────┐
│                        租户管理层                               │
│  ┌──────────┐ ┌─────────────┐ ┌────────────────┐ ┌─────────────┐│
│  │ tenants  │ │tenant_quotas│ │tenant_subscri │ │isolation_cfg││
│  └──────────┘ └─────────────┘ └────────────────┘ └─────────────┘│
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                       用户与认证层                               │
│  ┌──────────┐ ┌──────────┐ ┌────────────┐ ┌───────────────────┐ │
│  │  users   │ │  roles   │ │permissions │ │  role_permissions │ │
│  └──────────┘ └──────────┘ └────────────┘ └───────────────────┘ │
│                    ┌────────────────┐                           │
│                    │  user_roles    │                           │
│                    └────────────────┘                           │
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                       工作空间层                                 │
│         ┌──────────────┐      ┌──────────────────┐              │
│         │  workspaces  │◄────►│workspace_members │              │
│         └──────────────┘      └──────────────────┘              │
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                       文档系统层                                 │
│  ┌──────────┐ ┌──────────┐ ┌─────────────┐ ┌──────────────┐     │
│  │  pages   │ │  blocks  │ │page_versions│ │  comments    │     │
│  └──────────┘ └──────────┘ └─────────────┘ └──────────────┘     │
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                       任务管理层                                 │
│  ┌──────────┐ ┌──────────┐ ┌────────────┐ ┌──────────────────┐  │
│  │  tasks   │ │  labels  │ │ task_labels│ │task_dependencies │  │
│  └──────────┘ └──────────┘ └────────────┘ └──────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                      数据库视图层                                │
│  ┌──────────┐ ┌─────────────┐ ┌─────────────────┐ ┌────────────┐│
│  │ db_views │ │custom_fields│ │field_values     │ │view_configs││
│  └──────────┘ └─────────────┘ └─────────────────┘ └────────────┘│
└─────────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────────┐
│                       其他模块                                   │
│     ┌──────────┐  ┌──────────────┐  ┌────────────┐             │
│     │  files   │  │notifications │  │ audit_logs │             │
│     └──────────┘  └──────────────┘  └────────────┘             │
└─────────────────────────────────────────────────────────────────┘
```

---

## 三、核心表结构

### 3.1 租户管理模块

#### tenants - 租户信息表

| 字段 | 类型 | 约束 | 说明 |
|-----|------|------|-----|
| id | UUID | PK | 主键 |
| name | VARCHAR(255) | NOT NULL | 租户名称 |
| slug | VARCHAR(100) | UNIQUE | URL标识 |
| isolation_level | VARCHAR(20) | DEFAULT 'shared' | 隔离级别 |
| plan | VARCHAR(20) | DEFAULT 'free' | 订阅计划 |
| max_users | INT | DEFAULT 5 | 最大用户数 |
| max_storage_bytes | BIGINT | DEFAULT 5GB | 最大存储 |
| status | VARCHAR(20) | DEFAULT 'active' | 状态 |
| created_at | TIMESTAMPTZ | NOW() | 创建时间 |
| updated_at | TIMESTAMPTZ | NOW() | 更新时间 |
| deleted_at | TIMESTAMPTZ | NULL | 软删除 |

#### tenant_quotas - 租户配额表

记录租户资源使用情况，用于配额监控。

#### tenant_subscriptions - 订阅表

存储订阅计划和账单信息。

### 3.2 用户与认证模块

#### users - 用户表

| 字段 | 类型 | 约束 | 说明 |
|-----|------|------|-----|
| id | UUID | PK | 主键 |
| tenant_id | UUID | NOT NULL | 租户ID |
| email | VARCHAR(255) | NOT NULL | 邮箱 |
| password_hash | VARCHAR(255) | | 密码哈希 |
| full_name | VARCHAR(255) | NOT NULL | 全名 |
| user_type | VARCHAR(20) | DEFAULT 'member' | 用户类型 |
| status | VARCHAR(20) | DEFAULT 'active' | 状态 |
| ... | | | |

#### roles - 角色表

支持系统级和工作空间级角色：
- `tenant_id = NULL`: 系统内置角色
- `role_type`: system / workspace / custom

#### permissions - 权限表

按 `resource:action` 格式定义，如：
- `workspace.read`, `workspace.create`
- `page.read`, `page.update`, `page.delete`
- `task.create`, `task.assign`

### 3.3 文档系统模块

#### pages - 页面表

| 字段 | 类型 | 说明 |
|-----|------|-----|
| id | UUID | 主键 |
| tenant_id | UUID | 租户ID |
| workspace_id | UUID | 工作空间ID |
| parent_id | UUID | 父页面ID |
| title | TEXT | 页面标题 |
| properties | JSONB | Notion属性 |
| is_published | BOOLEAN | 是否发布 |
| access_mode | VARCHAR(20) | 访问模式 |

#### blocks - 块表

文档内容的原子单元，支持多种块类型：
- `paragraph`, `heading_1/2/3`
- `todo`, `toggle`, `callout`
- `code`, `image`, `video`
- `table`, `database`

```json
// content 示例
{
  "text": "Hello World",
  "style": {"bold": true, "color": "blue"}
}
```

### 3.4 任务管理模块

#### tasks - 任务表

| 字段 | 类型 | 说明 |
|-----|------|-----|
| status | VARCHAR(50) | todo/in_progress/done |
| priority | VARCHAR(20) | urgent/high/medium/low |
| assignee_id | UUID | 负责人 |
| due_date | TIMESTAMPTZ | 截止日期 |
| progress | INT | 进度 0-100 |

#### task_dependencies - 依赖关系

支持 `blocks`, `blocked_by`, `related_to` 关系。

### 3.5 数据库视图模块 (Notion Database)

#### db_views - 数据库视图

特殊页面类型，支持多种视图：
- `table` - 表格视图
- `board` - 看板视图
- `calendar` - 日历视图
- `gallery` - 画廊视图
- `list` - 列表视图

#### custom_fields - 自定义字段

支持的字段类型：
```
title, text, number, select, multi_select,
date, checkbox, url, email, phone,
person, file, relation, formula, rollup
```

---

## 四、RLS 策略设计

### 4.1 核心函数

```sql
-- 设置租户上下文
CREATE OR REPLACE FUNCTION set_tenant_context(p_tenant_id UUID)
RETURNS VOID AS $$
BEGIN
    PERFORM set_config('app.current_tenant_id', p_tenant_id::TEXT, TRUE);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 获取当前租户ID
CREATE OR REPLACE FUNCTION current_tenant_id()
RETURNS UUID AS $$
BEGIN
    RETURN NULLIF(current_setting('app.current_tenant_id', TRUE), '')::UUID;
END;
$$ LANGUAGE plpgsql STABLE;
```

### 4.2 RLS 策略示例

```sql
-- pages 表的 RLS 策略
ALTER TABLE pages ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_pages ON pages
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

ALTER TABLE pages FORCE ROW LEVEL SECURITY;
```

### 4.3 应用层集成

```python
# SQLAlchemy 集成示例
async def get_session_with_tenant(tenant_id: UUID):
    engine = create_engine(DATABASE_URL)
    async with engine.connect() as conn:
        await conn.execute(text("SET app.current_tenant_id = :tenant_id"),
                          {"tenant_id": str(tenant_id)})
        yield conn
```

---

## 五、索引优化策略

### 5.1 索引设计原则

| 场景 | 索引策略 |
|-----|---------|
| 租户隔离 | `(tenant_id)` 或 `(tenant_id, ...)` |
| 列表查询 | `(workspace_id, status, created_at)` |
| 全文搜索 | `GIN` 索引 on `to_tsvector()` |
| 外键关联 | 自动创建（PG默认） |

### 5.2 关键索引示例

```sql
-- 页面列表查询（分页）
CREATE INDEX idx_pages_workspace_list 
    ON pages(workspace_id, deleted_at, last_edited_at DESC) 
    WHERE deleted_at IS NULL;

-- 任务看板查询
CREATE INDEX idx_tasks_board 
    ON tasks(workspace_id, status, priority, assignee_id) 
    WHERE deleted_at IS NULL;

-- 全文搜索
CREATE INDEX idx_pages_title_gin 
    ON pages USING gin(to_tsvector('english', title));

CREATE INDEX idx_blocks_content_gin 
    ON blocks USING gin(to_tsvector('english', content::text));

-- 软删除优化
CREATE INDEX idx_pages_deleted 
    ON pages(deleted_at) WHERE deleted_at IS NOT NULL;
```

---

## 六、迁移脚本清单

| 文件 | 描述 | 主要内容 |
|-----|------|---------|
| `V001__initial_schema.sql` | 初始建表 | 所有表结构、基础索引、触发器 |
| `V002__rls_policies.sql` | RLS 策略 | 行级安全策略、辅助函数 |
| `V003__indexes.sql` | 索引优化 | 联合索引、全文索引、部分索引 |
| `V004__seed_data.sql` | 种子数据 | 系统角色、权限定义、视图函数 |

---

## 七、命名规范

| 规范 | 示例 |
|-----|-----|
| 表名 | 复数名词，下划线分隔 `workspace_members` |
| 列名 | 小写下划线 `created_at`, `tenant_id` |
| 主键 | `id` (UUID) |
| 外键 | `{table}_id` `user_id`, `page_id` |
| 索引 | `idx_{table}_{columns}` |
| 唯一约束 | `uq_{table}_{columns}` |
| 时间戳 | `_at` 后缀 |
| 软删除 | `deleted_at` |

---

## 八、软删除模式

所有业务表使用 `deleted_at TIMESTAMPTZ` 实现软删除：

```sql
-- 查询活跃数据
SELECT * FROM pages WHERE deleted_at IS NULL;

-- 查询已删除数据
SELECT * FROM pages WHERE deleted_at IS NOT NULL;

-- 定期清理（建议 cron job）
DELETE FROM pages WHERE deleted_at < NOW() - INTERVAL '30 days';
```

---

## 九、附录

### A. 字段类型速查

| 类型 | PostgreSQL | 说明 |
|-----|-----------|-----|
| UUID主键 | `UUID` | gen_random_uuid() |
| 时间戳 | `TIMESTAMPTZ` | 带时区 |
| 大文本 | `TEXT` | 无长度限制 |
| JSON | `JSONB` | 二进制JSON，支持索引 |
| 数组 | `UUID[]` | PostgreSQL数组 |

### B. CHECK 约束

```sql
-- 任务进度
CHECK (progress >= 0 AND progress <= 100)

-- 订阅状态
CHECK (status IN ('active', 'past_due', 'cancelled', 'trialing'))

-- 文件大小
CHECK (file_size > 0 AND file_size < 10737418240)  -- < 10GB
```

### C. 外键策略

| 关系 | ON DELETE | 原因 |
|-----|----------|-----|
| 租户 → 子表 | CASCADE | 租户删除时清理所有数据 |
| 页面 → 块 | CASCADE | 页面删除时清理内容 |
| 用户 → 任务(负责人) | SET NULL | 保留任务记录 |
