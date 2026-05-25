-- ============================================================================
-- V004__seed_data.sql
-- 类 Notion 多租户项目管理 SaaS 平台 - 种子数据
-- 版本: PostgreSQL 16
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. 权限定义
-- ============================================================================

-- 定义所有资源类型
DO $$
DECLARE
    -- 资源与操作定义
    resources RECORD;
BEGIN
    -- 清空现有权限（可选，用于重建）
    -- DELETE FROM permissions WHERE id IS NOT NULL;
    
    -- 工作空间权限
    INSERT INTO permissions (name, resource, action, description, category) VALUES
    ('workspace.read', 'workspace', 'read', '查看工作空间', 'workspace'),
    ('workspace.create', 'workspace', 'create', '创建工作空间', 'workspace'),
    ('workspace.update', 'workspace', 'update', '更新工作空间', 'workspace'),
    ('workspace.delete', 'workspace', 'delete', '删除工作空间', 'workspace'),
    ('workspace.settings', 'workspace', 'settings', '管理工作空间设置', 'workspace'),
    ('workspace.export', 'workspace', 'export', '导出工作空间', 'workspace'),
    ('workspace.archive', 'workspace', 'archive', '归档工作空间', 'workspace'),
    
    -- 成员管理权限
    ('member.read', 'member', 'read', '查看成员', 'member'),
    ('member.invite', 'member', 'invite', '邀请成员', 'member'),
    ('member.update', 'member', 'update', '更新成员', 'member'),
    ('member.remove', 'member', 'remove', '移除成员', 'member'),
    
    -- 页面权限
    ('page.read', 'page', 'read', '查看页面', 'page'),
    ('page.create', 'page', 'create', '创建页面', 'page'),
    ('page.update', 'page', 'update', '更新页面', 'page'),
    ('page.delete', 'page', 'delete', '删除页面', 'page'),
    ('page.restore', 'page', 'restore', '恢复页面', 'page'),
    ('page.move', 'page', 'move', '移动页面', 'page'),
    ('page.duplicate', 'page', 'duplicate', '复制页面', 'page'),
    ('page.publish', 'page', 'publish', '发布页面', 'page'),
    ('page.share', 'page', 'share', '分享页面', 'page'),
    ('page.comment', 'page', 'comment', '评论页面', 'page'),
    ('page.lock', 'page', 'lock', '锁定页面', 'page'),
    
    -- 块内容权限
    ('block.read', 'block', 'read', '查看块内容', 'block'),
    ('block.create', 'block', 'create', '创建块', 'block'),
    ('block.update', 'block', 'update', '更新块', 'block'),
    ('block.delete', 'block', 'delete', '删除块', 'block'),
    ('block.move', 'block', 'move', '移动块', 'block'),
    ('block.style', 'block', 'style', '样式块', 'block'),
    
    -- 数据库视图权限
    ('database.read', 'database', 'read', '查看数据库', 'database'),
    ('database.create', 'database', 'create', '创建数据库', 'database'),
    ('database.update', 'database', 'update', '更新数据库', 'database'),
    ('database.delete', 'database', 'delete', '删除数据库', 'database'),
    ('database.configure', 'database', 'configure', '配置数据库字段', 'database'),
    ('database.filter', 'database', 'filter', '筛选数据库', 'database'),
    ('database.sort', 'database', 'sort', '排序数据库', 'database'),
    
    -- 任务权限
    ('task.read', 'task', 'read', '查看任务', 'task'),
    ('task.create', 'task', 'create', '创建任务', 'task'),
    ('task.update', 'task', 'update', '更新任务', 'task'),
    ('task.delete', 'task', 'delete', '删除任务', 'task'),
    ('task.assign', 'task', 'assign', '分配任务', 'task'),
    ('task.complete', 'task', 'complete', '完成任务', 'task'),
    ('task.comment', 'task', 'comment', '评论任务', 'task'),
    
    -- 标签权限
    ('label.read', 'label', 'read', '查看标签', 'label'),
    ('label.create', 'label', 'create', '创建标签', 'label'),
    ('label.update', 'label', 'update', '更新标签', 'label'),
    ('label.delete', 'label', 'delete', '删除标签', 'label'),
    
    -- 文件权限
    ('file.read', 'file', 'read', '查看文件', 'file'),
    ('file.upload', 'file', 'upload', '上传文件', 'file'),
    ('file.delete', 'file', 'delete', '删除文件', 'file'),
    ('file.download', 'file', 'download', '下载文件', 'file'),
    
    -- 模板权限
    ('template.read', 'template', 'read', '查看模板', 'template'),
    ('template.create', 'template', 'create', '创建模板', 'template'),
    ('template.update', 'template', 'update', '更新模板', 'template'),
    ('template.delete', 'template', 'delete', '删除模板', 'template'),
    
    -- 评论权限
    ('comment.read', 'comment', 'read', '查看评论', 'comment'),
    ('comment.create', 'comment', 'create', '创建评论', 'comment'),
    ('comment.update', 'comment', 'update', '更新评论', 'comment'),
    ('comment.delete', 'comment', 'delete', '删除评论', 'comment'),
    ('comment.resolve', 'comment', 'resolve', '解决评论', 'comment'),
    
    -- 版本历史权限
    ('history.read', 'history', 'read', '查看历史', 'history'),
    ('history.restore', 'history', 'restore', '恢复版本', 'history'),
    
    -- 审计权限
    ('audit.read', 'audit', 'read', '查看审计日志', 'audit')
    ON CONFLICT (name) DO NOTHING;
    
END $$;

-- ============================================================================
-- 2. 系统角色定义
-- ============================================================================

-- 2.1 系统内置角色
INSERT INTO roles (id, tenant_id, name, description, role_type, permission_level, color) VALUES
-- 租户级角色
('00000000-0000-0000-0000-000000000001', NULL, 'Tenant Owner', '租户所有者，拥有全部权限', 'system', 1000, '#EF4444'),
('00000000-0000-0000-0000-000000000002', NULL, 'Tenant Admin', '租户管理员，管理租户设置和用户', 'system', 900, '#F97316'),
('00000000-0000-0000-0000-000000000003', NULL, 'Tenant Member', '租户成员，基本访问权限', 'system', 100, '#3B82F6')
ON CONFLICT DO NOTHING;

-- 2.2 工作空间角色
INSERT INTO roles (id, tenant_id, name, description, role_type, permission_level, color) VALUES
('00000000-0000-0000-0000-000000000010', NULL, 'Workspace Owner', '工作空间所有者', 'workspace', 900, '#EF4444'),
('00000000-0000-0000-0000-000000000011', NULL, 'Workspace Admin', '工作空间管理员', 'workspace', 800, '#F97316'),
('00000000-0000-0000-0000-000000000012', NULL, 'Editor', '编辑者，可以创建和编辑内容', 'workspace', 500, '#10B981'),
('00000000-0000-0000-0000-000000000013', NULL, 'Member', '成员，可以查看和评论', 'workspace', 300, '#3B82F6'),
('00000000-0000-0000-0000-000000000014', NULL, 'Viewer', '访客，仅可查看', 'workspace', 100, '#6B7280'),
('00000000-0000-0000-0000-000000000015', NULL, 'Guest', '外部访客，受限访问', 'workspace', 50, '#9CA3AF')
ON CONFLICT DO NOTHING;

-- ============================================================================
-- 3. 角色权限关联
-- ============================================================================

-- 3.1 租户所有者 - 全部权限
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000001', id
FROM permissions
ON CONFLICT DO NOTHING;

-- 3.2 租户管理员 - 管理权限
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000002', id
FROM permissions
WHERE resource IN ('workspace', 'member', 'user', 'audit')
   OR name LIKE '%.read'
ON CONFLICT DO NOTHING;

-- 3.3 租户成员 - 基础权限
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000003', id
FROM permissions
WHERE name IN (
    'workspace.read',
    'member.read',
    'page.read', 'page.create', 'page.update', 'page.comment',
    'block.read', 'block.create', 'block.update',
    'task.read', 'task.create', 'task.update',
    'file.read', 'file.upload',
    'comment.read', 'comment.create', 'comment.update'
)
ON CONFLICT DO NOTHING;

-- 3.4 工作空间所有者 - 全部工作空间权限
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000010', id
FROM permissions
WHERE resource IN ('workspace', 'member', 'page', 'block', 'database', 'task', 'label', 'comment', 'history', 'template')
ON CONFLICT DO NOTHING;

-- 3.5 工作空间管理员
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000011', id
FROM permissions
WHERE resource IN ('workspace', 'member', 'page', 'block', 'database', 'task', 'label', 'comment', 'history', 'template')
AND action != 'delete'
ON CONFLICT DO NOTHING;

INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000011', id
FROM permissions
WHERE name IN ('workspace.delete', 'page.delete', 'task.delete', 'comment.delete')
ON CONFLICT DO NOTHING;

-- 3.6 编辑者
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000012', id
FROM permissions
WHERE name IN (
    -- 页面
    'page.read', 'page.create', 'page.update', 'page.move', 'page.duplicate', 'page.comment', 'page.lock',
    -- 块
    'block.read', 'block.create', 'block.update', 'block.delete', 'block.move', 'block.style',
    -- 数据库
    'database.read', 'database.filter', 'database.sort',
    -- 任务
    'task.read', 'task.create', 'task.update', 'task.complete', 'task.comment',
    -- 标签
    'label.read', 'label.create', 'label.update',
    -- 文件
    'file.read', 'file.upload',
    -- 评论
    'comment.read', 'comment.create', 'comment.update',
    -- 历史
    'history.read'
)
ON CONFLICT DO NOTHING;

-- 3.7 成员
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000013', id
FROM permissions
WHERE name IN (
    'page.read', 'page.create', 'page.update', 'page.comment',
    'block.read', 'block.create', 'block.update',
    'database.read', 'database.filter', 'database.sort',
    'task.read', 'task.update', 'task.comment',
    'label.read',
    'file.read', 'file.upload',
    'comment.read', 'comment.create', 'comment.update',
    'history.read'
)
ON CONFLICT DO NOTHING;

-- 3.8 访客
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000014', id
FROM permissions
WHERE name IN (
    'page.read', 'page.comment',
    'block.read',
    'database.read', 'database.filter', 'database.sort',
    'task.read', 'task.comment',
    'file.read',
    'comment.read', 'comment.create'
)
ON CONFLICT DO NOTHING;

-- 3.9 外部访客
INSERT INTO role_permissions (role_id, permission_id)
SELECT '00000000-0000-0000-0000-000000000015', id
FROM permissions
WHERE name IN (
    'page.read',
    'block.read',
    'file.read'
)
ON CONFLICT DO NOTHING;

-- ============================================================================
-- 4. 租户默认配额
-- ============================================================================

DO $$
DECLARE
    v_tenant_id UUID;
    v_plan RECORD;
BEGIN
    -- 为现有租户创建默认配额
    FOR v_tenant_id IN SELECT id FROM tenants LOOP
        -- 获取租户计划
        SELECT plan INTO v_plan FROM tenants WHERE id = v_tenant_id;
        
        -- 根据计划设置配额
        INSERT INTO tenant_quotas (tenant_id, quota_type, quota_limit, quota_used, warning_threshold, critical_threshold)
        VALUES 
            (v_tenant_id, 'users', 
                CASE v_plan.plan 
                    WHEN 'free' THEN 5 
                    WHEN 'basic' THEN 15 
                    WHEN 'pro' THEN 50 
                    WHEN 'enterprise' THEN 999999 
                END, 
                0, 80, 95),
            (v_tenant_id, 'storage_bytes', 
                CASE v_plan.plan 
                    WHEN 'free' THEN 5368709120      -- 5GB
                    WHEN 'basic' THEN 53687091200     -- 50GB
                    WHEN 'pro' THEN 536870912000      -- 500GB
                    WHEN 'enterprise' THEN 5368709120000  -- 5TB
                END, 
                0, 80, 95),
            (v_tenant_id, 'pages', 
                CASE v_plan.plan 
                    WHEN 'free' THEN 100 
                    WHEN 'basic' THEN 1000 
                    WHEN 'pro' THEN 10000 
                    WHEN 'enterprise' THEN 99999999 
                END, 
                0, 80, 95),
            (v_tenant_id, 'workspaces', 
                CASE v_plan.plan 
                    WHEN 'free' THEN 1 
                    WHEN 'basic' THEN 3 
                    WHEN 'pro' THEN 10 
                    WHEN 'enterprise' THEN 99999999 
                END, 
                0, 80, 95),
            (v_tenant_id, 'file_uploads', 
                CASE v_plan.plan 
                    WHEN 'free' THEN 100 
                    WHEN 'basic' THEN 1000 
                    WHEN 'pro' THEN 10000 
                    WHEN 'enterprise' THEN 99999999 
                END, 
                0, 80, 95)
        ON CONFLICT (tenant_id, quota_type) DO NOTHING;
    END LOOP;
END $$;

-- ============================================================================
-- 5. 示例数据（可选，用于测试）
-- ============================================================================

-- 创建一个测试租户
INSERT INTO tenants (id, name, slug, plan, status, isolation_level)
VALUES (
    'a0000000-0000-0000-0000-000000000001',
    'Demo Organization',
    'demo-org',
    'pro',
    'active',
    'shared'
) ON CONFLICT (slug) DO NOTHING;

-- 创建测试用户
INSERT INTO users (id, tenant_id, email, password_hash, full_name, user_type, status, is_email_verified)
VALUES
    ('b0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001', 
     'owner@demo.com', '$2b$12$dummy_hash_for_demo', 'Demo Owner', 'owner', 'active', TRUE),
    ('b0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000001', 
     'admin@demo.com', '$2b$12$dummy_hash_for_demo', 'Demo Admin', 'admin', 'active', TRUE),
    ('b0000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-000000000001', 
     'member@demo.com', '$2b$12$dummy_hash_for_demo', 'Demo Member', 'member', 'active', TRUE)
ON CONFLICT (tenant_id, email) DO NOTHING;

-- 为测试用户分配角色
INSERT INTO user_roles (user_id, role_id)
SELECT id, '00000000-0000-0000-0000-000000000001'
FROM users WHERE email = 'owner@demo.com'
ON CONFLICT DO NOTHING;

INSERT INTO user_roles (user_id, role_id)
SELECT id, '00000000-0000-0000-0000-000000000002'
FROM users WHERE email = 'admin@demo.com'
ON CONFLICT DO NOTHING;

INSERT INTO user_roles (user_id, role_id)
SELECT id, '00000000-0000-0000-0000-000000000003'
FROM users WHERE email = 'member@demo.com'
ON CONFLICT DO NOTHING;

-- 创建测试工作空间
INSERT INTO workspaces (id, tenant_id, name, slug, status)
VALUES ('c0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000001', 
        'Getting Started', 'getting-started', 'active')
ON CONFLICT (tenant_id, slug) DO NOTHING;

-- 添加工作空间成员
INSERT INTO workspace_members (workspace_id, user_id, tenant_id, role, status, joined_at)
SELECT 
    'c0000000-0000-0000-0000-000000000001',
    u.id,
    'a0000000-0000-0000-0000-000000000001',
    'owner',
    'active',
    NOW()
FROM users u WHERE u.tenant_id = 'a0000000-0000-0000-0000-000000000001'
ON CONFLICT (workspace_id, user_id) DO NOTHING;

-- 创建示例页面
INSERT INTO pages (id, tenant_id, workspace_id, title, created_by, properties)
VALUES (
    'd0000000-0000-0000-0000-000000000001',
    'a0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000001',
    'Welcome to NotionClone',
    'b0000000-0000-0000-0000-000000000001',
    '{"icon": "👋", "color": "blue"}'::jsonb
)
ON CONFLICT DO NOTHING;

-- 创建示例块
INSERT INTO blocks (id, tenant_id, page_id, workspace_id, block_type, content, position)
VALUES (
    'e0000000-0000-0000-0000-000000000001',
    'a0000000-0000-0000-0000-000000000001',
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000001',
    'heading_1',
    '{"text": "Getting Started", "style": {}}'::jsonb,
    0
),
(
    'e0000000-0000-0000-0000-000000000002',
    'a0000000-0000-0000-0000-000000000001',
    'd0000000-0000-0000-0000-000000000001',
    'c0000000-0000-0000-0000-000000000001',
    'paragraph',
    '{"text": "This is a demo page to get you started with NotionClone.", "style": {}}'::jsonb,
    1
)
ON CONFLICT DO NOTHING;

-- ============================================================================
-- 6. 视图和函数（用于查询优化）
-- ============================================================================

-- 创建工作空间统计视图
CREATE OR REPLACE VIEW workspace_stats AS
SELECT 
    w.id AS workspace_id,
    w.tenant_id,
    w.name AS workspace_name,
    COUNT(DISTINCT p.id) FILTER (WHERE p.deleted_at IS NULL) AS total_pages,
    COUNT(DISTINCT t.id) FILTER (WHERE t.deleted_at IS NULL) AS total_tasks,
    COUNT(DISTINCT wm.user_id) FILTER (WHERE wm.deleted_at IS NULL) AS total_members,
    MAX(p.last_edited_at) AS last_activity_at
FROM workspaces w
LEFT JOIN pages p ON p.workspace_id = w.id
LEFT JOIN tasks t ON t.workspace_id = w.id
LEFT JOIN workspace_members wm ON wm.workspace_id = w.id
WHERE w.deleted_at IS NULL
GROUP BY w.id, w.tenant_id, w.name;

COMMENT ON VIEW workspace_stats IS 
'工作空间统计信息视图，用于仪表板展示';

-- 创建用户活动统计视图
CREATE OR REPLACE VIEW user_activity_stats AS
SELECT 
    u.id AS user_id,
    u.tenant_id,
    u.full_name,
    COUNT(DISTINCT p.id) AS pages_created,
    COUNT(DISTINCT b.id) AS blocks_created,
    COUNT(DISTINCT c.id) AS comments_made,
    MAX(u.last_login_at) AS last_login
FROM users u
LEFT JOIN pages p ON p.created_by = u.id AND p.deleted_at IS NULL
LEFT JOIN blocks b ON b.created_at::date = u.created_at::date AND b.deleted_at IS NULL
LEFT JOIN comments c ON c.created_by = u.id AND c.deleted_at IS NULL
WHERE u.deleted_at IS NULL
GROUP BY u.id, u.tenant_id, u.full_name;

COMMENT ON VIEW user_activity_stats IS 
'用户活动统计视图';

-- 创建任务统计视图
CREATE OR REPLACE VIEW task_stats AS
SELECT 
    t.workspace_id,
    t.status,
    t.priority,
    COUNT(*) AS task_count,
    AVG(EXTRACT(EPOCH FROM (t.completed_at - t.created_at)) / 3600) FILTER (WHERE t.completed_at IS NOT NULL) AS avg_completion_hours
FROM tasks t
WHERE t.deleted_at IS NULL
GROUP BY t.workspace_id, t.status, t.priority;

COMMENT ON VIEW task_stats IS 
'任务统计视图，用于看板分析';

-- ============================================================================
-- 7. 常用查询函数
-- ============================================================================

-- 获取用户可访问的工作空间
CREATE OR REPLACE FUNCTION get_accessible_workspaces(p_user_id UUID)
RETURNS TABLE (
    workspace_id UUID,
    workspace_name VARCHAR(255),
    role VARCHAR(50),
    workspace_icon VARCHAR(10)
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        w.id,
        w.name,
        wm.role,
        w.icon
    FROM workspaces w
    INNER JOIN workspace_members wm ON wm.workspace_id = w.id
    WHERE wm.user_id = p_user_id
        AND wm.status = 'active'
        AND w.status = 'active'
        AND w.deleted_at IS NULL
        AND wm.deleted_at IS NULL
    ORDER BY wm.joined_at DESC;
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION get_accessible_workspaces IS 
'获取用户可访问的工作空间列表';

-- 获取页面及其子页面
CREATE OR REPLACE FUNCTION get_page_tree(p_workspace_id UUID, p_parent_id UUID DEFAULT NULL)
RETURNS TABLE (
    id UUID,
    title TEXT,
    parent_id UUID,
    icon VARCHAR(10),
    position INT,
    depth INT,
    has_children BOOLEAN
) AS $$
WITH RECURSIVE page_tree AS (
    -- 基础查询
    SELECT 
        p.id,
        p.title,
        p.parent_id,
        p.icon,
        p.position,
        0 AS depth
    FROM pages p
    WHERE p.workspace_id = p_workspace_id
        AND p.parent_id IS NOT DISTINCT FROM p_parent_id
        AND p.deleted_at IS NULL
    
    UNION ALL
    
    -- 递归查询子页面
    SELECT 
        p.id,
        p.title,
        p.parent_id,
        p.icon,
        p.position,
        pt.depth + 1
    FROM pages p
    INNER JOIN page_tree pt ON pt.id = p.parent_id
    WHERE p.workspace_id = p_workspace_id
        AND p.deleted_at IS NULL
)
SELECT 
    pt.id,
    pt.title,
    pt.parent_id,
    pt.icon,
    pt.position,
    pt.depth,
    EXISTS (
        SELECT 1 FROM pages child 
        WHERE child.parent_id = pt.id 
        AND child.deleted_at IS NULL
    ) AS has_children
FROM page_tree pt
ORDER BY pt.depth, pt.position;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION get_page_tree IS 
'获取页面树形结构，支持递归子页面';

-- 获取用户待办任务
CREATE OR REPLACE FUNCTION get_user_todo_tasks(p_user_id UUID)
RETURNS TABLE (
    task_id UUID,
    title VARCHAR(500),
    status VARCHAR(50),
    priority VARCHAR(20),
    due_date TIMESTAMPTZ,
    workspace_id UUID,
    workspace_name VARCHAR(255)
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        t.id,
        t.title,
        t.status,
        t.priority,
        t.due_date,
        w.id AS workspace_id,
        w.name AS workspace_name
    FROM tasks t
    INNER JOIN workspaces w ON w.id = t.workspace_id
    WHERE t.assignee_id = p_user_id
        AND t.status NOT IN ('done', 'cancelled')
        AND t.deleted_at IS NULL
    ORDER BY 
        CASE WHEN t.due_date IS NULL THEN 1 ELSE 0 END,
        t.due_date ASC NULLS LAST,
        CASE t.priority 
            WHEN 'urgent' THEN 1 
            WHEN 'high' THEN 2 
            WHEN 'medium' THEN 3 
            WHEN 'low' THEN 4 
            ELSE 5 
        END;
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION get_user_todo_tasks IS 
'获取用户待办任务列表';

COMMIT;

-- ============================================================================
-- 迁移回滚脚本
-- ============================================================================
-- ROLLBACK;
-- 
-- -- 删除视图
-- DROP VIEW IF EXISTS task_stats;
-- DROP VIEW IF EXISTS user_activity_stats;
-- DROP VIEW IF EXISTS workspace_stats;
-- 
-- -- 删除函数
-- DROP FUNCTION IF EXISTS get_user_todo_tasks(UUID);
-- DROP FUNCTION IF EXISTS get_page_tree(UUID, UUID);
-- DROP FUNCTION IF EXISTS get_accessible_workspaces(UUID);
-- 
-- -- 删除示例数据
-- DELETE FROM blocks WHERE tenant_id = 'a0000000-0000-0000-0000-000000000001';
-- DELETE FROM pages WHERE tenant_id = 'a0000000-0000-0000-0000-000000000001';
-- DELETE FROM workspace_members WHERE tenant_id = 'a0000000-0000-0000-0000-000000000001';
-- DELETE FROM workspaces WHERE tenant_id = 'a0000000-0000-0000-0000-000000000001';
-- DELETE FROM users WHERE tenant_id = 'a0000000-0000-0000-0000-000000000001';
-- DELETE FROM tenants WHERE id = 'a0000000-0000-0000-0000-000000000001';
-- 
-- -- 删除角色权限关联
-- DELETE FROM role_permissions 
-- WHERE role_id IN (
--     '00000000-0000-0000-0000-000000000001',
--     '00000000-0000-0000-0000-000000000002',
--     '00000000-0000-0000-0000-000000000003',
--     '00000000-0000-0000-0000-000000000010',
--     '00000000-0000-0000-0000-000000000011',
--     '00000000-0000-0000-0000-000000000012',
--     '00000000-0000-0000-0000-000000000013',
--     '00000000-0000-0000-0000-000000000014',
--     '00000000-0000-0000-0000-000000000015'
-- );
-- 
-- -- 删除角色
-- DELETE FROM roles 
-- WHERE id IN (
--     '00000000-0000-0000-0000-000000000001',
--     '00000000-0000-0000-0000-000000000002',
--     '00000000-0000-0000-0000-000000000003',
--     '00000000-0000-0000-0000-000000000010',
--     '00000000-0000-0000-0000-000000000011',
--     '00000000-0000-0000-0000-000000000012',
--     '00000000-0000-0000-0000-000000000013',
--     '00000000-0000-0000-0000-000000000014',
--     '00000000-0000-0000-0000-000000000015'
-- );
-- 
-- -- 删除权限
-- DELETE FROM permissions;
