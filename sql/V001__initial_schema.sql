-- ============================================================================
-- V001__initial_schema.sql
-- 类 Notion 多租户项目管理 SaaS 平台 - 初始建表脚本
-- 版本: PostgreSQL 16
-- 创建时间: 2024
-- ============================================================================

BEGIN;

-- ============================================================================
-- 扩展启用
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";  -- 模糊搜索支持

-- ============================================================================
-- 1. 租户管理模块
-- ============================================================================

-- 租户信息表
CREATE TABLE tenants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(255) NOT NULL,
    slug VARCHAR(100) NOT NULL UNIQUE,
    logo_url TEXT,
    isolation_level VARCHAR(20) NOT NULL DEFAULT 'shared'
        CHECK (isolation_level IN ('shared', 'schema', 'instance')),
    plan VARCHAR(20) NOT NULL DEFAULT 'free'
        CHECK (plan IN ('free', 'basic', 'pro', 'enterprise')),
    max_users INT DEFAULT 5,
    max_storage_bytes BIGINT DEFAULT 5368709120,
    max_pages INT DEFAULT 100,
    max_workspaces INT DEFAULT 3,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'suspended', 'cancelled', 'trial')),
    trial_ends_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

COMMENT ON TABLE tenants IS '租户信息表，多租户隔离的顶层单元';
COMMENT ON COLUMN tenants.isolation_level IS '隔离级别：shared(RLS)、schema(独立Schema)、instance(独立实例)';
COMMENT ON COLUMN tenants.plan IS '订阅计划：free、basic、pro、enterprise';

-- 租户配额表
CREATE TABLE tenant_quotas (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    quota_type VARCHAR(50) NOT NULL,
    quota_limit BIGINT NOT NULL,
    quota_used BIGINT NOT NULL DEFAULT 0,
    warning_threshold INT DEFAULT 80,
    critical_threshold INT DEFAULT 95,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_tenant_quota_type UNIQUE (tenant_id, quota_type),
    CONSTRAINT chk_quota_positive CHECK (quota_used >= 0 AND quota_limit > 0)
);

COMMENT ON TABLE tenant_quotas IS '租户资源配额表，用于配额监控和告警';

-- 租户订阅表
CREATE TABLE tenant_subscriptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    plan VARCHAR(20) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'past_due', 'cancelled', 'trialing')),
    billing_cycle VARCHAR(20) NOT NULL DEFAULT 'monthly'
        CHECK (billing_cycle IN ('monthly', 'yearly')),
    current_period_start TIMESTAMPTZ NOT NULL,
    current_period_end TIMESTAMPTZ NOT NULL,
    external_subscription_id VARCHAR(255),
    payment_method VARCHAR(50),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

COMMENT ON TABLE tenant_subscriptions IS '租户订阅和账单信息';

-- 租户隔离配置表
CREATE TABLE tenant_isolation_config (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    schema_name VARCHAR(63),
    instance_host VARCHAR(255),
    instance_port INT DEFAULT 5432,
    instance_database VARCHAR(63),
    pool_size INT DEFAULT 10,
    max_overflow INT DEFAULT 20,
    backup_enabled BOOLEAN DEFAULT FALSE,
    backup_retention_days INT DEFAULT 30,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

COMMENT ON TABLE tenant_isolation_config IS '租户隔离配置，存储Schema/实例隔离相关信息';

-- ============================================================================
-- 2. 用户与认证模块
-- ============================================================================

-- 用户表
CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    email VARCHAR(255) NOT NULL,
    password_hash VARCHAR(255),
    full_name VARCHAR(255) NOT NULL,
    avatar_url TEXT,
    phone VARCHAR(50),
    locale VARCHAR(10) DEFAULT 'en-US',
    timezone VARCHAR(50) DEFAULT 'UTC',
    user_type VARCHAR(20) NOT NULL DEFAULT 'member'
        CHECK (user_type IN ('owner', 'admin', 'member', 'guest')),
    is_email_verified BOOLEAN DEFAULT FALSE,
    is_mfa_enabled BOOLEAN DEFAULT FALSE,
    mfa_secret VARCHAR(255),
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'invited', 'suspended', 'deleted')),
    oauth_provider VARCHAR(50),
    oauth_provider_id VARCHAR(255),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    last_login_at TIMESTAMPTZ,
    CONSTRAINT uq_users_tenant_email UNIQUE (tenant_id, email)
);

COMMENT ON TABLE users IS '用户表，存储租户下的所有用户';
COMMENT ON COLUMN users.tenant_id IS '租户ID，用于数据隔离';
COMMENT ON COLUMN users.oauth_provider IS 'OAuth提供商：google、github、microsoft';

-- 角色表
CREATE TABLE roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID,
    name VARCHAR(100) NOT NULL,
    description TEXT,
    role_type VARCHAR(20) NOT NULL DEFAULT 'custom'
        CHECK (role_type IN ('system', 'workspace', 'custom')),
    permission_level INT DEFAULT 0,
    color VARCHAR(7) DEFAULT '#6B7280',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_roles_tenant_name UNIQUE (tenant_id, name) DEFERRABLE INITIALLY DEFERRED
);

COMMENT ON TABLE roles IS '角色表，tenant_id为NULL表示系统内置角色';

-- 权限表
CREATE TABLE permissions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(100) NOT NULL UNIQUE,
    resource VARCHAR(50) NOT NULL,
    action VARCHAR(50) NOT NULL,
    description TEXT,
    category VARCHAR(50) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE permissions IS '权限定义表，按resource:action格式命名';

-- 角色权限关联表
CREATE TABLE role_permissions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_id UUID NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    permission_id UUID NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_role_permission UNIQUE (role_id, permission_id)
);

-- 用户角色关联表
CREATE TABLE user_roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role_id UUID NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    scope_type VARCHAR(50),
    scope_id UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_user_role_scope UNIQUE (user_id, role_id, scope_type, scope_id)
);

COMMENT ON TABLE user_roles IS '用户角色关联表，支持范围级角色';

-- ============================================================================
-- 3. 工作空间模块
-- ============================================================================

-- 工作空间表
CREATE TABLE workspaces (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    name VARCHAR(255) NOT NULL,
    slug VARCHAR(100) NOT NULL,
    description TEXT,
    icon VARCHAR(10) DEFAULT '📁',
    color VARCHAR(7) DEFAULT '#3B82F6',
    sidebar_collapsed BOOLEAN DEFAULT FALSE,
    default_page_id UUID,
    features JSONB DEFAULT '{}',
    settings JSONB DEFAULT '{}',
    is_public BOOLEAN DEFAULT FALSE,
    max_pages INT DEFAULT 1000,
    max_members INT DEFAULT 50,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_workspaces_tenant_slug UNIQUE (tenant_id, slug)
);

COMMENT ON TABLE workspaces IS '工作空间表，团队协作的顶级容器';

-- 工作空间成员表
CREATE TABLE workspace_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL,
    user_id UUID NOT NULL,
    tenant_id UUID NOT NULL,
    role VARCHAR(50) NOT NULL DEFAULT 'member'
        CHECK (role IN ('owner', 'admin', 'editor', 'member', 'viewer', 'guest')),
    notification_preferences JSONB DEFAULT '{"all": true, "mentions": true}',
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'invited', 'removed')),
    invited_at TIMESTAMPTZ DEFAULT NOW(),
    joined_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_workspace_member UNIQUE (workspace_id, user_id),
    CONSTRAINT fk_workspace_members_workspace 
        FOREIGN KEY (workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE,
    CONSTRAINT fk_workspace_members_user 
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

COMMENT ON TABLE workspace_members IS '工作空间成员表';

-- ============================================================================
-- 4. 文档系统模块
-- ============================================================================

-- 页面表
CREATE TABLE pages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    workspace_id UUID NOT NULL,
    parent_id UUID,
    parent_type VARCHAR(20) DEFAULT 'page'
        CHECK (parent_type IN ('page', 'workspace')),
    position INT DEFAULT 0,
    title TEXT NOT NULL DEFAULT '',
    icon VARCHAR(10),
    icon_type VARCHAR(20),
    cover_url TEXT,
    properties JSONB DEFAULT '{}',
    is_template BOOLEAN DEFAULT FALSE,
    is_published BOOLEAN DEFAULT FALSE,
    published_at TIMESTAMPTZ,
    access_mode VARCHAR(20) DEFAULT 'workspace'
        CHECK (access_mode IN ('private', 'workspace', 'public')),
    is_locked BOOLEAN DEFAULT FALSE,
    locked_by UUID REFERENCES users(id),
    locked_at TIMESTAMPTZ,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    last_edited_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by UUID NOT NULL REFERENCES users(id),
    last_edited_by UUID REFERENCES users(id),
    editor_ids UUID[] DEFAULT '{}',
    CONSTRAINT fk_pages_workspace 
        FOREIGN KEY (workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE,
    CONSTRAINT fk_pages_parent 
        FOREIGN KEY (parent_id) REFERENCES pages(id) ON DELETE SET NULL
);

COMMENT ON TABLE pages IS '页面表，Notion风格的块级文档';
COMMENT ON COLUMN pages.properties IS '页面属性JSON，存储数据库视图列等';

-- 块表
CREATE TABLE blocks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    page_id UUID NOT NULL,
    workspace_id UUID NOT NULL,
    parent_id UUID,
    parent_type VARCHAR(20) DEFAULT 'page'
        CHECK (parent_type IN ('page', 'block')),
    position INT DEFAULT 0,
    block_type VARCHAR(50) NOT NULL,
    content JSONB NOT NULL DEFAULT '{}',
    meta JSONB DEFAULT '{}',
    styles JSONB DEFAULT '{}',
    is_collapsed BOOLEAN DEFAULT FALSE,
    has_draft BOOLEAN DEFAULT FALSE,
    draft_content JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT fk_blocks_page 
        FOREIGN KEY (page_id) REFERENCES pages(id) ON DELETE CASCADE,
    CONSTRAINT fk_blocks_parent 
        FOREIGN KEY (parent_id) REFERENCES blocks(id) ON DELETE CASCADE
);

COMMENT ON TABLE blocks IS '块表，页面的原子内容单元';
COMMENT ON COLUMN blocks.block_type IS '块类型：paragraph、heading_1、todo、callout、code等';

-- 页面版本表
CREATE TABLE page_versions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    page_id UUID NOT NULL,
    version_number INT NOT NULL,
    title TEXT,
    snapshot JSONB NOT NULL,
    block_snapshot JSONB,
    change_summary TEXT,
    change_count INT DEFAULT 0,
    created_by UUID NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_page_version_number UNIQUE (page_id, version_number),
    CONSTRAINT fk_page_versions_page 
        FOREIGN KEY (page_id) REFERENCES pages(id) ON DELETE CASCADE
);

COMMENT ON TABLE page_versions IS '页面历史版本快照';

-- 评论表
CREATE TABLE comments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    page_id UUID,
    block_id UUID,
    workspace_id UUID NOT NULL,
    parent_id UUID,
    root_id UUID,
    content TEXT NOT NULL,
    content_html TEXT,
    is_resolved BOOLEAN DEFAULT FALSE,
    is_deleted BOOLEAN DEFAULT FALSE,
    created_by UUID NOT NULL REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT fk_comments_page 
        FOREIGN KEY (page_id) REFERENCES pages(id) ON DELETE CASCADE,
    CONSTRAINT fk_comments_block 
        FOREIGN KEY (block_id) REFERENCES blocks(id) ON DELETE CASCADE,
    CONSTRAINT fk_comments_parent 
        FOREIGN KEY (parent_id) REFERENCES comments(id) ON DELETE CASCADE
);

COMMENT ON TABLE comments IS '评论表，支持页面评论和块级评论';

-- ============================================================================
-- 5. 任务管理模块
-- ============================================================================

-- 任务表
CREATE TABLE tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    workspace_id UUID NOT NULL,
    title VARCHAR(500) NOT NULL,
    description TEXT,
    description_html TEXT,
    status VARCHAR(50) NOT NULL DEFAULT 'todo'
        CHECK (status IN ('todo', 'in_progress', 'in_review', 'done', 'cancelled', 'backlog')),
    priority VARCHAR(20) DEFAULT 'medium'
        CHECK (priority IN ('urgent', 'high', 'medium', 'low', 'none')),
    task_type VARCHAR(50) DEFAULT 'task'
        CHECK (task_type IN ('task', 'bug', 'story', 'epic')),
    assignee_id UUID REFERENCES users(id),
    reporter_id UUID REFERENCES users(id),
    due_date TIMESTAMPTZ,
    start_date TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    estimated_hours DECIMAL(10, 2),
    logged_hours DECIMAL(10, 2) DEFAULT 0,
    progress INT DEFAULT 0 CHECK (progress >= 0 AND progress <= 100),
    parent_task_id UUID REFERENCES tasks(id) ON DELETE SET NULL,
    status_task VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status_task IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT fk_tasks_workspace 
        FOREIGN KEY (workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE,
    CONSTRAINT fk_tasks_assignee 
        FOREIGN KEY (assignee_id) REFERENCES users(id) ON DELETE SET NULL,
    CONSTRAINT fk_tasks_reporter 
        FOREIGN KEY (reporter_id) REFERENCES users(id) ON DELETE SET NULL
);

COMMENT ON TABLE tasks IS '任务表，支持看板、列表等多种视图';

-- 标签表
CREATE TABLE labels (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    workspace_id UUID NOT NULL,
    name VARCHAR(100) NOT NULL,
    color VARCHAR(7) NOT NULL DEFAULT '#3B82F6',
    description TEXT,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_labels_workspace_name UNIQUE (workspace_id, name),
    CONSTRAINT fk_labels_workspace 
        FOREIGN KEY (workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE
);

COMMENT ON TABLE labels IS '标签表，用于任务分类';

-- 任务标签关联表
CREATE TABLE task_labels (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    task_id UUID NOT NULL,
    label_id UUID NOT NULL,
    tenant_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_task_label UNIQUE (task_id, label_id),
    CONSTRAINT fk_task_labels_task 
        FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE,
    CONSTRAINT fk_task_labels_label 
        FOREIGN KEY (label_id) REFERENCES labels(id) ON DELETE CASCADE
);

-- 任务依赖关系表
CREATE TABLE task_dependencies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    blocking_task_id UUID NOT NULL,
    blocked_task_id UUID NOT NULL,
    dependency_type VARCHAR(20) DEFAULT 'blocks'
        CHECK (dependency_type IN ('blocks', 'blocked_by', 'related_to', 'duplicates')),
    CONSTRAINT uq_task_dependency UNIQUE (blocking_task_id, blocked_task_id),
    CONSTRAINT fk_task_dependencies_blocking 
        FOREIGN KEY (blocking_task_id) REFERENCES tasks(id) ON DELETE CASCADE,
    CONSTRAINT fk_task_dependencies_blocked 
        FOREIGN KEY (blocked_task_id) REFERENCES tasks(id) ON DELETE CASCADE,
    CONSTRAINT chk_no_self_dependency 
        CHECK (blocking_task_id != blocked_task_id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

COMMENT ON TABLE task_dependencies IS '任务依赖关系，支持阻塞、被阻塞、相关、重复等关系';

-- ============================================================================
-- 6. 数据库视图模块 (Notion Database)
-- ============================================================================

-- 数据库视图表
CREATE TABLE db_views (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    workspace_id UUID NOT NULL,
    page_id UUID NOT NULL REFERENCES pages(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL DEFAULT 'Default',
    view_type VARCHAR(50) NOT NULL DEFAULT 'table'
        CHECK (view_type IN ('table', 'board', 'calendar', 'gallery', 'list')),
    config JSONB DEFAULT '{}',
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT fk_db_views_workspace 
        FOREIGN KEY (workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE
);

COMMENT ON TABLE db_views IS '数据库视图表，Notion Database是一种特殊页面类型';

-- 自定义字段表
CREATE TABLE custom_fields (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    workspace_id UUID NOT NULL,
    db_view_id UUID NOT NULL,
    name VARCHAR(100) NOT NULL,
    field_type VARCHAR(50) NOT NULL
        CHECK (field_type IN (
            'title', 'text', 'number', 'select', 'multi_select',
            'date', 'checkbox', 'url', 'email', 'phone',
            'person', 'file', 'relation', 'formula', 'rollup',
            'created_time', 'last_edited_time', 'created_by'
        )),
    config JSONB DEFAULT '{}',
    options JSONB,
    formula_expression TEXT,
    relation_config JSONB,
    width INT DEFAULT 200,
    visible BOOLEAN DEFAULT TRUE,
    order_index INT DEFAULT 0,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT fk_custom_fields_db_view 
        FOREIGN KEY (db_view_id) REFERENCES db_views(id) ON DELETE CASCADE
);

COMMENT ON TABLE custom_fields IS '自定义字段表，定义数据库视图的列';

-- 自定义字段值表
CREATE TABLE custom_field_values (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    db_view_id UUID NOT NULL,
    row_id UUID NOT NULL,
    field_id UUID NOT NULL,
    value JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_field_value_row UNIQUE (field_id, row_id),
    CONSTRAINT fk_field_values_field 
        FOREIGN KEY (field_id) REFERENCES custom_fields(id) ON DELETE CASCADE,
    CONSTRAINT fk_field_values_db_view 
        FOREIGN KEY (db_view_id) REFERENCES db_views(id) ON DELETE CASCADE
);

COMMENT ON TABLE custom_field_values IS '自定义字段值表，存储数据库视图行的字段值';

-- 数据库视图配置表
CREATE TABLE db_view_configs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    db_view_id UUID NOT NULL,
    user_id UUID,
    config_type VARCHAR(50) NOT NULL,
    config_data JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_db_view_configs_view 
        FOREIGN KEY (db_view_id) REFERENCES db_views(id) ON DELETE CASCADE,
    CONSTRAINT fk_db_view_configs_user 
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT uq_db_view_config_type_user UNIQUE (db_view_id, user_id, config_type)
);

COMMENT ON TABLE db_view_configs IS '数据库视图用户配置，如列宽、筛选、排序';

-- ============================================================================
-- 7. 文件管理模块
-- ============================================================================

-- 文件表
CREATE TABLE files (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    original_name VARCHAR(255) NOT NULL,
    file_name VARCHAR(255) NOT NULL,
    file_path VARCHAR(1000) NOT NULL,
    file_size BIGINT NOT NULL,
    mime_type VARCHAR(100) NOT NULL,
    file_extension VARCHAR(20),
    width INT,
    height INT,
    duration INT,
    hash VARCHAR(64),
    uploaded_by UUID NOT NULL REFERENCES users(id),
    upload_source VARCHAR(50) DEFAULT 'upload'
        CHECK (upload_source IN ('upload', 'url', 'clipboard')),
    cdn_url TEXT,
    thumbnail_url TEXT,
    reference_count INT DEFAULT 0,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'uploading', 'failed', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ
);

COMMENT ON TABLE files IS '文件管理表，支持图片、视频、文档等';
COMMENT ON COLUMN files.reference_count IS '引用计数，为0时可被垃圾回收';

-- ============================================================================
-- 8. 通知模块
-- ============================================================================

-- 通知表
CREATE TABLE notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(255) NOT NULL,
    content TEXT,
    notification_type VARCHAR(50) NOT NULL
        CHECK (notification_type IN (
            'mention', 'comment', 'task_assigned', 'task_due',
            'page_shared', 'page_commented', 'invitation',
            'system', 'update'
        )),
    object_type VARCHAR(50),
    object_id UUID,
    object_name VARCHAR(255),
    triggered_by UUID REFERENCES users(id),
    triggered_by_name VARCHAR(255),
    is_read BOOLEAN DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    status VARCHAR(20) NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'archived', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

COMMENT ON TABLE notifications IS '通知表，存储用户的所有通知';

-- ============================================================================
-- 9. 审计模块
-- ============================================================================

-- 审计日志表
CREATE TABLE audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    action VARCHAR(100) NOT NULL,
    resource_type VARCHAR(50) NOT NULL,
    resource_id UUID,
    resource_name VARCHAR(255),
    actor_type VARCHAR(20) NOT NULL DEFAULT 'user'
        CHECK (actor_type IN ('user', 'system', 'api', 'webhook')),
    actor_id UUID,
    actor_ip INET,
    actor_user_agent TEXT,
    change_type VARCHAR(20)
        CHECK (change_type IN ('create', 'update', 'delete', 'access')),
    old_values JSONB,
    new_values JSONB,
    change_summary TEXT,
    workspace_id UUID REFERENCES workspaces(id) ON DELETE SET NULL,
    request_id VARCHAR(100),
    session_id VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE audit_logs IS '审计日志表，记录所有关键操作';
COMMENT ON COLUMN audit_logs.actor_ip IS '操作者IP地址';

-- ============================================================================
-- 10. 基础索引（必需索引，与表一起创建）
-- ============================================================================

-- tenants 索引
CREATE INDEX idx_tenants_slug ON tenants(slug);
CREATE INDEX idx_tenants_status ON tenants(status);

-- tenant_quotas 索引
CREATE INDEX idx_tenant_quotas_tenant ON tenant_quotas(tenant_id);

-- tenant_subscriptions 索引
CREATE INDEX idx_subscriptions_tenant ON tenant_subscriptions(tenant_id);
CREATE INDEX idx_subscriptions_period_end ON tenant_subscriptions(current_period_end);

-- tenant_isolation_config 索引
CREATE INDEX idx_isolation_config_tenant ON tenant_isolation_config(tenant_id);

-- users 索引
CREATE INDEX idx_users_tenant ON users(tenant_id);
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_status ON users(status);

-- roles 索引
CREATE INDEX idx_roles_tenant ON roles(tenant_id);
CREATE INDEX idx_roles_type ON roles(role_type);

-- permissions 索引
CREATE INDEX idx_permissions_resource ON permissions(resource);

-- role_permissions 索引
CREATE INDEX idx_role_permissions_role ON role_permissions(role_id);

-- user_roles 索引
CREATE INDEX idx_user_roles_user ON user_roles(user_id);

-- workspaces 索引
CREATE INDEX idx_workspaces_tenant ON workspaces(tenant_id);

-- workspace_members 索引
CREATE INDEX idx_workspace_members_workspace ON workspace_members(workspace_id);
CREATE INDEX idx_workspace_members_user ON workspace_members(user_id);
CREATE INDEX idx_workspace_members_tenant ON workspace_members(tenant_id);

-- pages 索引
CREATE INDEX idx_pages_tenant ON pages(tenant_id);
CREATE INDEX idx_pages_workspace ON pages(workspace_id);
CREATE INDEX idx_pages_parent ON pages(parent_id);
CREATE INDEX idx_pages_created_by ON pages(created_by);

-- blocks 索引
CREATE INDEX idx_blocks_tenant ON blocks(tenant_id);
CREATE INDEX idx_blocks_page ON blocks(page_id);
CREATE INDEX idx_blocks_parent ON blocks(parent_id);

-- page_versions 索引
CREATE INDEX idx_page_versions_page ON page_versions(page_id);

-- comments 索引
CREATE INDEX idx_comments_tenant ON comments(tenant_id);
CREATE INDEX idx_comments_page ON comments(page_id);
CREATE INDEX idx_comments_block ON comments(block_id);
CREATE INDEX idx_comments_created_by ON comments(created_by);

-- tasks 索引
CREATE INDEX idx_tasks_tenant ON tasks(tenant_id);
CREATE INDEX idx_tasks_workspace ON tasks(workspace_id);
CREATE INDEX idx_tasks_status ON tasks(status);
CREATE INDEX idx_tasks_assignee ON tasks(assignee_id);
CREATE INDEX idx_tasks_parent ON tasks(parent_task_id);

-- labels 索引
CREATE INDEX idx_labels_tenant ON labels(tenant_id);
CREATE INDEX idx_labels_workspace ON labels(workspace_id);

-- task_labels 索引
CREATE INDEX idx_task_labels_task ON task_labels(task_id);
CREATE INDEX idx_task_labels_label ON task_labels(label_id);

-- task_dependencies 索引
CREATE INDEX idx_task_dependencies_blocking ON task_dependencies(blocking_task_id);
CREATE INDEX idx_task_dependencies_blocked ON task_dependencies(blocked_task_id);

-- db_views 索引
CREATE INDEX idx_db_views_tenant ON db_views(tenant_id);
CREATE INDEX idx_db_views_workspace ON db_views(workspace_id);

-- custom_fields 索引
CREATE INDEX idx_custom_fields_tenant ON custom_fields(tenant_id);
CREATE INDEX idx_custom_fields_db_view ON custom_fields(db_view_id);

-- custom_field_values 索引
CREATE INDEX idx_custom_field_values_tenant ON custom_field_values(tenant_id);
CREATE INDEX idx_custom_field_values_db_view ON custom_field_values(db_view_id);

-- db_view_configs 索引
CREATE INDEX idx_db_view_configs_view ON db_view_configs(db_view_id);

-- files 索引
CREATE INDEX idx_files_tenant ON files(tenant_id);
CREATE INDEX idx_files_uploaded_by ON files(uploaded_by);
CREATE INDEX idx_files_status ON files(status);

-- notifications 索引
CREATE INDEX idx_notifications_tenant ON notifications(tenant_id);
CREATE INDEX idx_notifications_user ON notifications(user_id);

-- audit_logs 索引
CREATE INDEX idx_audit_logs_tenant ON audit_logs(tenant_id);
CREATE INDEX idx_audit_logs_workspace ON audit_logs(workspace_id);
CREATE INDEX idx_audit_logs_action ON audit_logs(action);
CREATE INDEX idx_audit_logs_created ON audit_logs(created_at DESC);

-- ============================================================================
-- 11. 触发器：自动更新时间戳
-- ============================================================================

CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 为所有表添加更新触发器
CREATE TRIGGER update_tenants_updated_at
    BEFORE UPDATE ON tenants
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_tenant_quotas_updated_at
    BEFORE UPDATE ON tenant_quotas
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_tenant_subscriptions_updated_at
    BEFORE UPDATE ON tenant_subscriptions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_tenant_isolation_config_updated_at
    BEFORE UPDATE ON tenant_isolation_config
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_users_updated_at
    BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_roles_updated_at
    BEFORE UPDATE ON roles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_permissions_updated_at
    BEFORE UPDATE ON permissions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_workspaces_updated_at
    BEFORE UPDATE ON workspaces
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_workspace_members_updated_at
    BEFORE UPDATE ON workspace_members
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_pages_updated_at
    BEFORE UPDATE ON pages
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_blocks_updated_at
    BEFORE UPDATE ON blocks
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_comments_updated_at
    BEFORE UPDATE ON comments
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_tasks_updated_at
    BEFORE UPDATE ON tasks
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_labels_updated_at
    BEFORE UPDATE ON labels
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_db_views_updated_at
    BEFORE UPDATE ON db_views
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_custom_fields_updated_at
    BEFORE UPDATE ON custom_fields
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_custom_field_values_updated_at
    BEFORE UPDATE ON custom_field_values
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_db_view_configs_updated_at
    BEFORE UPDATE ON db_view_configs
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_files_updated_at
    BEFORE UPDATE ON files
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_notifications_updated_at
    BEFORE UPDATE ON notifications
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

COMMIT;

-- ============================================================================
-- 迁移回滚脚本
-- ============================================================================
-- ROLLBACK;
-- 
-- DROP TRIGGER IF EXISTS update_notifications_updated_at ON notifications;
-- DROP TRIGGER IF EXISTS update_files_updated_at ON files;
-- DROP TRIGGER IF EXISTS update_db_view_configs_updated_at ON db_view_configs;
-- DROP TRIGGER IF EXISTS update_custom_field_values_updated_at ON custom_field_values;
-- DROP TRIGGER IF EXISTS update_custom_fields_updated_at ON custom_fields;
-- DROP TRIGGER IF EXISTS update_db_views_updated_at ON db_views;
-- DROP TRIGGER IF EXISTS update_labels_updated_at ON labels;
-- DROP TRIGGER IF EXISTS update_tasks_updated_at ON tasks;
-- DROP TRIGGER IF EXISTS update_comments_updated_at ON comments;
-- DROP TRIGGER IF EXISTS update_blocks_updated_at ON blocks;
-- DROP TRIGGER IF EXISTS update_pages_updated_at ON pages;
-- DROP TRIGGER IF EXISTS update_workspace_members_updated_at ON workspace_members;
-- DROP TRIGGER IF EXISTS update_workspaces_updated_at ON workspaces;
-- DROP TRIGGER IF EXISTS update_permissions_updated_at ON permissions;
-- DROP TRIGGER IF EXISTS update_roles_updated_at ON roles;
-- DROP TRIGGER IF EXISTS update_users_updated_at ON users;
-- DROP TRIGGER IF EXISTS update_tenant_isolation_config_updated_at ON tenant_isolation_config;
-- DROP TRIGGER IF EXISTS update_tenant_subscriptions_updated_at ON tenant_subscriptions;
-- DROP TRIGGER IF EXISTS update_tenant_quotas_updated_at ON tenant_quotas;
-- DROP TRIGGER IF EXISTS update_tenants_updated_at ON tenants;
-- 
-- DROP FUNCTION IF EXISTS update_updated_at();
-- 
-- DROP TABLE IF EXISTS audit_logs;
-- DROP TABLE IF EXISTS notifications;
-- DROP TABLE IF EXISTS files;
-- DROP TABLE IF EXISTS db_view_configs;
-- DROP TABLE IF EXISTS custom_field_values;
-- DROP TABLE IF EXISTS custom_fields;
-- DROP TABLE IF EXISTS db_views;
-- DROP TABLE IF EXISTS task_dependencies;
-- DROP TABLE IF EXISTS task_labels;
-- DROP TABLE IF EXISTS labels;
-- DROP TABLE IF EXISTS tasks;
-- DROP TABLE IF EXISTS comments;
-- DROP TABLE IF EXISTS page_versions;
-- DROP TABLE IF EXISTS blocks;
-- DROP TABLE IF EXISTS pages;
-- DROP TABLE IF EXISTS workspace_members;
-- DROP TABLE IF EXISTS workspaces;
-- DROP TABLE IF EXISTS user_roles;
-- DROP TABLE IF EXISTS role_permissions;
-- DROP TABLE IF EXISTS permissions;
-- DROP TABLE IF EXISTS roles;
-- DROP TABLE IF EXISTS users;
-- DROP TABLE IF EXISTS tenant_isolation_config;
-- DROP TABLE IF EXISTS tenant_subscriptions;
-- DROP TABLE IF EXISTS tenant_quotas;
-- DROP TABLE IF EXISTS tenants;
