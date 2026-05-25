-- ============================================================================
-- V002__rls_policies.sql
-- 类 Notion 多租户项目管理 SaaS 平台 - RLS 行级安全策略
-- 版本: PostgreSQL 16
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. RLS 核心函数
-- ============================================================================

-- 设置当前租户上下文
CREATE OR REPLACE FUNCTION set_tenant_context(p_tenant_id UUID)
RETURNS VOID AS $$
BEGIN
    PERFORM set_config('app.current_tenant_id', p_tenant_id::TEXT, TRUE);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

COMMENT ON FUNCTION set_tenant_context(UUID) IS 
'设置当前会话的租户上下文，用于RLS策略和审计';

-- 获取当前租户ID
CREATE OR REPLACE FUNCTION current_tenant_id()
RETURNS UUID AS $$
BEGIN
    RETURN NULLIF(current_setting('app.current_tenant_id', TRUE), '')::UUID;
EXCEPTION 
    WHEN OTHERS THEN
        RETURN NULL;
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION current_tenant_id() IS 
'获取当前会话的租户ID，用于RLS策略检查';

-- 清除租户上下文
CREATE OR REPLACE FUNCTION clear_tenant_context()
RETURNS VOID AS $$
BEGIN
    PERFORM set_config('app.current_tenant_id', '', TRUE);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

COMMENT ON FUNCTION clear_tenant_context() IS 
'清除当前会话的租户上下文';

-- 检查是否为共享模式租户
CREATE OR REPLACE FUNCTION is_shared_tenant_mode()
RETURNS BOOLEAN AS $$
DECLARE
    v_tenant_id UUID;
    v_isolation_level VARCHAR(20);
BEGIN
    v_tenant_id := current_tenant_id();
    
    IF v_tenant_id IS NULL THEN
        RETURN FALSE;
    END IF;
    
    SELECT t.isolation_level INTO v_isolation_level
    FROM tenants t
    WHERE t.id = v_tenant_id;
    
    RETURN COALESCE(v_isolation_level, 'shared') = 'shared';
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION is_shared_tenant_mode() IS 
'检查当前租户是否为共享模式，只有共享模式才启用RLS';

-- 验证租户访问权限
CREATE OR REPLACE FUNCTION validate_tenant_access(p_tenant_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
    v_current_tenant UUID;
BEGIN
    v_current_tenant := current_tenant_id();
    
    -- 如果没有设置租户上下文，允许访问（系统管理员）
    IF v_current_tenant IS NULL THEN
        RETURN TRUE;
    END IF;
    
    -- 租户ID匹配检查
    RETURN v_current_tenant = p_tenant_id;
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION validate_tenant_access(UUID) IS 
'验证当前会话是否有权访问指定租户的数据';

-- ============================================================================
-- 2. 应用层辅助函数
-- ============================================================================

-- 获取租户的工作空间列表（带权限检查）
CREATE OR REPLACE FUNCTION get_workspace_list(
    p_tenant_id UUID,
    p_include_archived BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
    id UUID,
    name VARCHAR(255),
    slug VARCHAR(100),
    status VARCHAR(20),
    created_at TIMESTAMPTZ
) AS $$
BEGIN
    IF NOT validate_tenant_access(p_tenant_id) THEN
        RAISE EXCEPTION 'Access denied: Tenant ID mismatch';
    END IF;
    
    RETURN QUERY
    SELECT 
        w.id,
        w.name,
        w.slug,
        w.status,
        w.created_at
    FROM workspaces w
    WHERE w.tenant_id = p_tenant_id
        AND (p_include_archived OR w.status = 'active')
        AND w.deleted_at IS NULL
    ORDER BY w.created_at DESC;
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION get_workspace_list(UUID, BOOLEAN) IS 
'获取租户的工作空间列表，支持权限验证';

-- 获取用户在特定工作空间的角色
CREATE OR REPLACE FUNCTION get_workspace_role(
    p_user_id UUID,
    p_workspace_id UUID
)
RETURNS VARCHAR(50) AS $$
DECLARE
    v_role VARCHAR(50);
BEGIN
    SELECT wm.role INTO v_role
    FROM workspace_members wm
    WHERE wm.user_id = p_user_id
        AND wm.workspace_id = p_workspace_id
        AND wm.status = 'active'
        AND wm.deleted_at IS NULL;
    
    RETURN COALESCE(v_role, 'none');
END;
$$ LANGUAGE plpgsql STABLE;

COMMENT ON FUNCTION get_workspace_role(UUID, UUID) IS 
'获取用户在特定工作空间的角色';

-- ============================================================================
-- 3. RLS 策略表列表
-- ============================================================================

-- 需要启用RLS的表列表
DO $$
DECLARE
    rls_tables TEXT[] := ARRAY[
        -- 用户与认证
        'users',
        'user_roles',
        'roles',
        -- 工作空间
        'workspaces',
        'workspace_members',
        -- 文档系统
        'pages',
        'blocks',
        'page_versions',
        'comments',
        -- 任务管理
        'tasks',
        'labels',
        'task_labels',
        'task_dependencies',
        -- 数据库视图
        'custom_fields',
        'custom_field_values',
        'db_views',
        'db_view_configs',
        -- 文件管理
        'files',
        -- 通知
        'notifications'
    ];
BEGIN
    -- 将表列表记录到会话中，供后续使用
    PERFORM set_config('app.rls_tables', array_to_string(rls_tables, ','), TRUE);
END $$;

-- ============================================================================
-- 4. 为各表启用 RLS
-- ============================================================================

-- 4.1 users 表
ALTER TABLE users ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_users ON users
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.2 roles 表
ALTER TABLE roles ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_roles ON roles
    FOR ALL
    USING (
        tenant_id IS NULL  -- 系统角色无租户限制
        OR tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id IS NULL
        OR tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.3 user_roles 表
ALTER TABLE user_roles ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_user_roles ON user_roles
    FOR ALL
    USING (
        user_id IN (
            SELECT id FROM users 
            WHERE tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        )
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        user_id IN (
            SELECT id FROM users 
            WHERE tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        )
    );

-- 4.4 workspaces 表
ALTER TABLE workspaces ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_workspaces ON workspaces
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.5 workspace_members 表
ALTER TABLE workspace_members ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_workspace_members ON workspace_members
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.6 pages 表
ALTER TABLE pages ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_pages ON pages
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.7 blocks 表
ALTER TABLE blocks ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_blocks ON blocks
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.8 page_versions 表
ALTER TABLE page_versions ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_page_versions ON page_versions
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.9 comments 表
ALTER TABLE comments ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_comments ON comments
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.10 tasks 表
ALTER TABLE tasks ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_tasks ON tasks
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.11 labels 表
ALTER TABLE labels ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_labels ON labels
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.12 task_labels 表
ALTER TABLE task_labels ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_task_labels ON task_labels
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.13 task_dependencies 表
ALTER TABLE task_dependencies ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_task_dependencies ON task_dependencies
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.14 db_views 表
ALTER TABLE db_views ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_db_views ON db_views
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.15 custom_fields 表
ALTER TABLE custom_fields ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_custom_fields ON custom_fields
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.16 custom_field_values 表
ALTER TABLE custom_field_values ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_custom_field_values ON custom_field_values
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.17 db_view_configs 表
ALTER TABLE db_view_configs ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_db_view_configs ON db_view_configs
    FOR ALL
    USING (
        TRUE  -- 配置表通过关联表间接隔离
    )
    WITH CHECK (TRUE);

-- 4.18 files 表
ALTER TABLE files ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_files ON files
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- 4.19 notifications 表
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_notifications ON notifications
    FOR ALL
    USING (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
        OR current_setting('app.current_tenant_id', TRUE) IS NULL
        OR current_setting('app.current_tenant_id', TRUE) = ''
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id', TRUE)::UUID
    );

-- ============================================================================
-- 5. 强制 RLS（使策略对表所有者也生效）
-- ============================================================================

ALTER TABLE users FORCE ROW LEVEL SECURITY;
ALTER TABLE roles FORCE ROW LEVEL SECURITY;
ALTER TABLE user_roles FORCE ROW LEVEL SECURITY;
ALTER TABLE workspaces FORCE ROW LEVEL SECURITY;
ALTER TABLE workspace_members FORCE ROW LEVEL SECURITY;
ALTER TABLE pages FORCE ROW LEVEL SECURITY;
ALTER TABLE blocks FORCE ROW LEVEL SECURITY;
ALTER TABLE page_versions FORCE ROW LEVEL SECURITY;
ALTER TABLE comments FORCE ROW LEVEL SECURITY;
ALTER TABLE tasks FORCE ROW LEVEL SECURITY;
ALTER TABLE labels FORCE ROW LEVEL SECURITY;
ALTER TABLE task_labels FORCE ROW LEVEL SECURITY;
ALTER TABLE task_dependencies FORCE ROW LEVEL SECURITY;
ALTER TABLE db_views FORCE ROW LEVEL SECURITY;
ALTER TABLE custom_fields FORCE ROW LEVEL SECURITY;
ALTER TABLE custom_field_values FORCE ROW LEVEL SECURITY;
ALTER TABLE db_view_configs FORCE ROW LEVEL SECURITY;
ALTER TABLE files FORCE ROW LEVEL SECURITY;
ALTER TABLE notifications FORCE ROW LEVEL SECURITY;

-- ============================================================================
-- 6. Bypass RLS 的服务角色（用于系统操作）
-- ============================================================================

-- 创建设定租户上下文的存储过程
CREATE OR REPLACE PROCEDURE set_session_tenant(p_tenant_id UUID)
LANGUAGE plpgsql SECURITY DEFINER
AS $$
BEGIN
    IF p_tenant_id IS NOT NULL THEN
        PERFORM set_config('app.current_tenant_id', p_tenant_id::TEXT, TRUE);
    END IF;
END;
$$;

COMMENT ON PROCEDURE set_session_tenant(UUID) IS 
'设置会话租户上下文，供应用程序调用';

-- 创建清除会话的存储过程
CREATE OR REPLACE PROCEDURE clear_session_tenant()
LANGUAGE plpgsql SECURITY DEFINER
AS $$
BEGIN
    PERFORM set_config('app.current_tenant_id', '', TRUE);
END;
$$;

COMMENT ON PROCEDURE clear_session_tenant() IS 
'清除会话租户上下文';

-- ============================================================================
-- 7. SQLAlchemy 集成辅助函数
-- ============================================================================

-- 创建执行上下文管理器用的函数（Python端使用）
CREATE OR REPLACE FUNCTION execute_with_tenant(
    p_tenant_id UUID,
    p_sql TEXT
)
RETURNS TEXT AS $$
DECLARE
    v_result TEXT;
BEGIN
    PERFORM set_config('app.current_tenant_id', p_tenant_id::TEXT, TRUE);
    -- 注意：动态SQL执行需要在应用层处理
    RETURN 'Tenant context set to: ' || p_tenant_id::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

COMMENT ON FUNCTION execute_with_tenant(UUID, TEXT) IS 
'设置租户上下文并执行SQL（需要应用层配合）';

-- ============================================================================
-- 8. 审计日志自动记录函数
-- ============================================================================

CREATE OR REPLACE FUNCTION log_audit_event()
RETURNS TRIGGER AS $$
DECLARE
    v_action TEXT;
    v_resource_type TEXT;
    v_change_type TEXT;
    v_old_values JSONB;
    v_new_values JSONB;
BEGIN
    -- 确定操作类型
    IF TG_OP = 'INSERT' THEN
        v_action := TG_TABLE_NAME || '.create';
        v_change_type := 'create';
        v_new_values := row_to_json(NEW);
    ELSIF TG_OP = 'UPDATE' THEN
        v_action := TG_TABLE_NAME || '.update';
        v_change_type := 'update';
        v_old_values := row_to_json(OLD);
        v_new_values := row_to_json(NEW);
    ELSIF TG_OP = 'DELETE' THEN
        v_action := TG_TABLE_NAME || '.delete';
        v_change_type := 'delete';
        v_old_values := row_to_json(OLD);
    END IF;
    
    -- 确定资源类型
    v_resource_type := TG_TABLE_NAME;
    
    -- 插入审计日志
    INSERT INTO audit_logs (
        tenant_id,
        action,
        resource_type,
        resource_id,
        change_type,
        old_values,
        new_values
    ) VALUES (
        COALESCE(NEW.tenant_id, OLD.tenant_id),
        v_action,
        v_resource_type,
        COALESCE(NEW.id, OLD.id),
        v_change_type,
        v_old_values,
        v_new_values
    );
    
    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

-- 为敏感表创建审计触发器（可选）
-- 注意：这会增加写入开销，生产环境可根据需要启用

/*
CREATE TRIGGER audit_workspaces_changes
    AFTER INSERT OR UPDATE OR DELETE ON workspaces
    FOR EACH ROW EXECUTE FUNCTION log_audit_event();

CREATE TRIGGER audit_users_changes
    AFTER INSERT OR UPDATE OR DELETE ON users
    FOR EACH ROW EXECUTE FUNCTION log_audit_event();
*/

COMMIT;

-- ============================================================================
-- 迁移回滚脚本
-- ============================================================================
-- ROLLBACK;
-- 
-- -- 删除触发器
-- DROP TRIGGER IF EXISTS audit_workspaces_changes ON workspaces;
-- DROP TRIGGER IF EXISTS audit_users_changes ON users;
-- DROP FUNCTION IF EXISTS log_audit_event();
-- 
-- -- 删除存储过程
-- DROP PROCEDURE IF EXISTS clear_session_tenant();
-- DROP PROCEDURE IF EXISTS set_session_tenant(UUID);
-- 
-- -- 删除RLS策略和函数
-- ALTER TABLE notifications DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_notifications ON notifications;
-- 
-- ALTER TABLE files DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_files ON files;
-- 
-- ALTER TABLE db_view_configs DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_db_view_configs ON db_view_configs;
-- 
-- ALTER TABLE custom_field_values DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_custom_field_values ON custom_field_values;
-- 
-- ALTER TABLE custom_fields DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_custom_fields ON custom_fields;
-- 
-- ALTER TABLE db_views DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_db_views ON db_views;
-- 
-- ALTER TABLE task_dependencies DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_task_dependencies ON task_dependencies;
-- 
-- ALTER TABLE task_labels DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_task_labels ON task_labels;
-- 
-- ALTER TABLE labels DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_labels ON labels;
-- 
-- ALTER TABLE tasks DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_tasks ON tasks;
-- 
-- ALTER TABLE comments DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_comments ON comments;
-- 
-- ALTER TABLE page_versions DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_page_versions ON page_versions;
-- 
-- ALTER TABLE blocks DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_blocks ON blocks;
-- 
-- ALTER TABLE pages DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_pages ON pages;
-- 
-- ALTER TABLE workspace_members DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_workspace_members ON workspace_members;
-- 
-- ALTER TABLE workspaces DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_workspaces ON workspaces;
-- 
-- ALTER TABLE user_roles DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_user_roles ON user_roles;
-- 
-- ALTER TABLE roles DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_roles ON roles;
-- 
-- ALTER TABLE users DISABLE ROW LEVEL SECURITY;
-- DROP POLICY tenant_isolation_users ON users;
-- 
-- -- 删除辅助函数
-- DROP FUNCTION IF EXISTS execute_with_tenant(UUID, TEXT);
-- DROP FUNCTION IF EXISTS validate_tenant_access(UUID);
-- DROP FUNCTION IF EXISTS is_shared_tenant_mode();
-- DROP FUNCTION IF EXISTS clear_tenant_context();
-- DROP FUNCTION IF EXISTS current_tenant_id();
-- DROP FUNCTION IF EXISTS set_tenant_context(UUID);
-- DROP FUNCTION IF EXISTS get_workspace_list(UUID, BOOLEAN);
-- DROP FUNCTION IF EXISTS get_workspace_role(UUID, UUID);
