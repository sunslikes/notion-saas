-- ============================================================================
-- V003__indexes.sql
-- 类 Notion 多租户项目管理 SaaS 平台 - 索引优化
-- 版本: PostgreSQL 16
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. 联合索引优化（按查询场景设计）
-- ============================================================================

-- 1.1 租户管理索引
CREATE INDEX idx_tenant_quotas_usage 
    ON tenant_quotas(tenant_id, quota_type) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tenant_quotas_warning 
    ON tenant_quotas(quota_used, quota_limit) 
    WHERE deleted_at IS NULL 
    AND quota_used >= quota_limit * warning_threshold / 100;

COMMENT ON INDEX idx_tenant_quotas_usage IS 
'租户配额查询，用于配额检查和告警';

-- 1.2 用户与认证索引
CREATE INDEX idx_users_tenant_email_active 
    ON users(tenant_id, email) 
    WHERE deleted_at IS NULL AND status = 'active';

CREATE INDEX idx_users_oauth_lookup 
    ON users(oauth_provider, oauth_provider_id) 
    WHERE oauth_provider IS NOT NULL;

CREATE INDEX idx_users_login 
    ON users(tenant_id, email, password_hash) 
    WHERE deleted_at IS NULL AND status = 'active';

COMMENT ON INDEX idx_users_tenant_email_active IS 
'用户登录查询优化';
COMMENT ON INDEX idx_users_login IS 
'用户认证查询';

-- 1.3 角色与权限索引
CREATE INDEX idx_roles_tenant_active 
    ON roles(tenant_id, name) 
    WHERE deleted_at IS NULL AND tenant_id IS NOT NULL;

CREATE INDEX idx_role_permissions_lookup 
    ON role_permissions(role_id, permission_id);

CREATE INDEX idx_user_roles_with_scope 
    ON user_roles(user_id, scope_type, scope_id) 
    WHERE scope_id IS NOT NULL;

COMMENT ON INDEX idx_role_permissions_lookup IS 
'角色权限检查优化';

-- 1.4 工作空间索引
CREATE INDEX idx_workspaces_tenant_slug_active 
    ON workspaces(tenant_id, slug) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_workspaces_public 
    ON workspaces(is_public) 
    WHERE is_public = TRUE AND deleted_at IS NULL;

COMMENT ON INDEX idx_workspaces_tenant_slug_active IS 
'工作空间查找优化';

-- 1.5 工作空间成员索引
CREATE INDEX idx_workspace_members_user_active 
    ON workspace_members(user_id, workspace_id) 
    WHERE deleted_at IS NULL AND status = 'active';

CREATE INDEX idx_workspace_members_role 
    ON workspace_members(workspace_id, role) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_workspace_members_pending 
    ON workspace_members(workspace_id) 
    WHERE status = 'invited' AND deleted_at IS NULL;

COMMENT ON INDEX idx_workspace_members_user_active IS 
'用户参与的工作空间查询';
COMMENT ON INDEX idx_workspace_members_pending IS 
'待处理邀请查询';

-- ============================================================================
-- 2. 文档系统索引优化
-- ============================================================================

-- 2.1 页面索引
CREATE INDEX idx_pages_workspace_list 
    ON pages(workspace_id, deleted_at, last_edited_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_pages_workspace_position 
    ON pages(workspace_id, parent_id, position) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_pages_workspace_tree 
    ON pages(workspace_id, parent_id, id) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_pages_published 
    ON pages(is_published, deleted_at) 
    WHERE is_published = TRUE;

CREATE INDEX idx_pages_created_by_list 
    ON pages(created_by, deleted_at, last_edited_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_pages_accessible 
    ON pages(workspace_id, access_mode, deleted_at) 
    WHERE deleted_at IS NULL;

-- 页面全文搜索索引
CREATE INDEX idx_pages_title_gin 
    ON pages USING gin(to_tsvector('english', title));

CREATE INDEX idx_pages_title_trgm 
    ON pages USING gin(title gin_trgm_ops);

COMMENT ON INDEX idx_pages_workspace_list IS 
'工作空间页面列表查询（分页排序）';
COMMENT ON INDEX idx_pages_workspace_position IS 
'页面拖拽排序查询';
COMMENT ON INDEX idx_pages_workspace_tree IS 
'页面树形结构查询';
COMMENT ON INDEX idx_pages_published IS 
'公开页面查询';
COMMENT ON INDEX idx_pages_title_gin IS 
'页面标题全文搜索';

-- 2.2 块索引
CREATE INDEX idx_blocks_page_list 
    ON blocks(page_id, parent_id, position) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_blocks_page_tree 
    ON blocks(page_id, parent_id, id) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_blocks_type 
    ON blocks(page_id, block_type) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_blocks_updated 
    ON blocks(page_id, updated_at DESC) 
    WHERE deleted_at IS NULL;

-- 块内容全文搜索索引
CREATE INDEX idx_blocks_content_gin 
    ON blocks USING gin(to_tsvector('english', content::text));

CREATE INDEX idx_blocks_content_trgm 
    ON blocks USING gin(content gin_trgm_ops);

COMMENT ON INDEX idx_blocks_page_list IS 
'页面块列表查询';
COMMENT ON INDEX idx_blocks_content_gin IS 
'块内容全文搜索';

-- 2.3 页面版本索引
CREATE INDEX idx_page_versions_page_version 
    ON page_versions(page_id, version_number DESC);

CREATE INDEX idx_page_versions_created 
    ON page_versions(created_by, created_at DESC);

CREATE INDEX idx_page_versions_recent 
    ON page_versions(page_id, created_at DESC) 
    WHERE deleted_at IS NULL;

COMMENT ON INDEX idx_page_versions_page_version IS 
'页面版本历史查询';

-- 2.4 评论索引
CREATE INDEX idx_comments_page_list 
    ON comments(page_id, created_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_comments_block_list 
    ON comments(block_id, created_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_comments_root_thread 
    ON comments(root_id, created_at ASC) 
    WHERE root_id IS NOT NULL AND deleted_at IS NULL;

CREATE INDEX idx_comments_user 
    ON comments(created_by, created_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_comments_unresolved 
    ON comments(page_id, is_resolved) 
    WHERE deleted_at IS NULL AND is_resolved = FALSE;

COMMENT ON INDEX idx_comments_page_list IS 
'页面评论列表查询';
COMMENT ON INDEX idx_comments_unresolved IS 
'未解决评论查询';

-- ============================================================================
-- 3. 任务管理索引优化
-- ============================================================================

-- 3.1 任务索引
CREATE INDEX idx_tasks_workspace_list 
    ON tasks(workspace_id, status, deleted_at, last_edited_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tasks_workspace_status 
    ON tasks(workspace_id, status) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tasks_assignee_list 
    ON tasks(assignee_id, status, deleted_at, due_date ASC NULLS LAST) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tasks_assignee_status 
    ON tasks(assignee_id, status) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tasks_due_soon 
    ON tasks(assignee_id, due_date) 
    WHERE deleted_at IS NULL 
    AND status NOT IN ('done', 'cancelled') 
    AND due_date IS NOT NULL;

CREATE INDEX idx_tasks_overdue 
    ON tasks(status, due_date) 
    WHERE deleted_at IS NULL 
    AND due_date < NOW() 
    AND status NOT IN ('done', 'cancelled');

CREATE INDEX idx_tasks_parent 
    ON tasks(parent_task_id) 
    WHERE parent_task_id IS NOT NULL AND deleted_at IS NULL;

CREATE INDEX idx_tasks_board 
    ON tasks(workspace_id, status, priority, assignee_id) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tasks_calendar 
    ON tasks(workspace_id, start_date, due_date) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_tasks_reporter 
    ON tasks(reporter_id, created_at DESC) 
    WHERE deleted_at IS NULL;

COMMENT ON INDEX idx_tasks_workspace_list IS 
'工作空间任务列表（看板视图优化）';
COMMENT ON INDEX idx_tasks_assignee_list IS 
'用户任务列表（我的任务）';
COMMENT ON INDEX idx_tasks_due_soon IS 
'即将到期任务查询';
COMMENT ON INDEX idx_tasks_overdue IS 
'逾期任务查询';

-- 3.2 标签索引
CREATE INDEX idx_labels_workspace_active 
    ON labels(workspace_id, name) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_labels_color 
    ON labels(workspace_id, color) 
    WHERE deleted_at IS NULL;

COMMENT ON INDEX idx_labels_workspace_active IS 
'工作空间标签列表';

-- 3.3 任务标签索引
CREATE INDEX idx_task_labels_task 
    ON task_labels(task_id) 
    WHERE task_id IN (SELECT id FROM tasks WHERE deleted_at IS NULL);

CREATE INDEX idx_task_labels_label_tasks 
    ON task_labels(label_id, task_id);

COMMENT ON INDEX idx_task_labels_label_tasks IS 
'按标签筛选任务';

-- 3.4 任务依赖索引
CREATE INDEX idx_task_dependencies_blocking_active 
    ON task_dependencies(blocking_task_id) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_task_dependencies_blocked_active 
    ON task_dependencies(blocked_task_id) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_task_dependencies_type 
    ON task_dependencies(blocking_task_id, blocked_task_id, dependency_type) 
    WHERE deleted_at IS NULL;

COMMENT ON INDEX idx_task_dependencies_blocking_active IS 
'任务阻塞关系查询';
COMMENT ON INDEX idx_task_dependencies_blocked_active IS 
'任务被依赖查询';

-- ============================================================================
-- 4. 数据库视图索引优化
-- ============================================================================

-- 4.1 自定义字段索引
CREATE INDEX idx_custom_fields_db_view_order 
    ON custom_fields(db_view_id, order_index) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_custom_fields_type 
    ON custom_fields(db_view_id, field_type) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_custom_fields_lookup 
    ON custom_fields(workspace_id, field_type, name) 
    WHERE deleted_at IS NULL;

COMMENT ON INDEX idx_custom_fields_db_view_order IS 
'数据库视图字段排序';

-- 4.2 自定义字段值索引
CREATE INDEX idx_custom_field_values_lookup 
    ON custom_field_values(field_id, row_id);

CREATE INDEX idx_custom_field_values_row 
    ON custom_field_values(db_view_id, row_id);

CREATE INDEX idx_custom_field_values_filter 
    ON custom_field_values(field_id, (value->>'value')::text) 
    WHERE field_id IN (
        SELECT id FROM custom_fields 
        WHERE field_type IN ('text', 'select', 'number')
    );

COMMENT ON INDEX idx_custom_field_values_row IS 
'行记录完整字段查询';

-- 4.3 数据库视图配置索引
CREATE INDEX idx_db_view_configs_user 
    ON db_view_configs(user_id) 
    WHERE user_id IS NOT NULL;

CREATE INDEX idx_db_view_configs_type 
    ON db_view_configs(db_view_id, config_type);

COMMENT ON INDEX idx_db_view_configs_user IS 
'用户视图配置查询';

-- ============================================================================
-- 5. 文件管理索引优化
-- ============================================================================

CREATE INDEX idx_files_tenant_list 
    ON files(tenant_id, created_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_files_type 
    ON files(tenant_id, mime_type) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_files_expires 
    ON files(expires_at) 
    WHERE expires_at IS NOT NULL 
    AND status = 'active';

CREATE INDEX idx_files_reference 
    ON files(reference_count) 
    WHERE reference_count = 0 AND status = 'active';

CREATE INDEX idx_files_hash 
    ON files(hash) 
    WHERE hash IS NOT NULL;

CREATE INDEX idx_files_uploaded 
    ON files(uploaded_by, created_at DESC) 
    WHERE deleted_at IS NULL;

COMMENT ON INDEX idx_files_expires IS 
'临时文件过期查询';
COMMENT ON INDEX idx_files_reference IS 
'无引用文件查询（垃圾回收）';

-- ============================================================================
-- 6. 通知索引优化
-- ============================================================================

CREATE INDEX idx_notifications_user_unread 
    ON notifications(user_id, is_read, created_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_notifications_user_type 
    ON notifications(user_id, notification_type, created_at DESC) 
    WHERE deleted_at IS NULL;

CREATE INDEX idx_notifications_unread_count 
    ON notifications(user_id) 
    WHERE is_read = FALSE AND deleted_at IS NULL;

CREATE INDEX idx_notifications_object 
    ON notifications(object_type, object_id) 
    WHERE object_id IS NOT NULL AND deleted_at IS NULL;

COMMENT ON INDEX idx_notifications_user_unread IS 
'用户未读通知查询';
COMMENT ON INDEX idx_notifications_unread_count IS 
'未读通知计数';

-- ============================================================================
-- 7. 审计日志索引优化
-- ============================================================================

CREATE INDEX idx_audit_logs_tenant_time 
    ON audit_logs(tenant_id, created_at DESC);

CREATE INDEX idx_audit_logs_workspace_time 
    ON audit_logs(workspace_id, created_at DESC) 
    WHERE workspace_id IS NOT NULL;

CREATE INDEX idx_audit_logs_resource 
    ON audit_logs(resource_type, resource_id, created_at DESC);

CREATE INDEX idx_audit_logs_actor 
    ON audit_logs(actor_type, actor_id, created_at DESC) 
    WHERE actor_id IS NOT NULL;

CREATE INDEX idx_audit_logs_action 
    ON audit_logs(action, created_at DESC);

CREATE INDEX idx_audit_logs_request 
    ON audit_logs(request_id) 
    WHERE request_id IS NOT NULL;

COMMENT ON INDEX idx_audit_logs_tenant_time IS 
'租户审计日志时间范围查询';

-- ============================================================================
-- 8. 部分索引（软删除优化）
-- ============================================================================

-- 软删除表的清理查询优化
CREATE INDEX idx_pages_deleted 
    ON pages(deleted_at) 
    WHERE deleted_at IS NOT NULL;

CREATE INDEX idx_blocks_deleted 
    ON blocks(deleted_at) 
    WHERE deleted_at IS NOT NULL;

CREATE INDEX idx_tasks_deleted 
    ON tasks(deleted_at) 
    WHERE deleted_at IS NOT NULL;

CREATE INDEX idx_workspaces_deleted 
    ON workspaces(deleted_at) 
    WHERE deleted_at IS NOT NULL;

CREATE INDEX idx_users_deleted 
    ON users(deleted_at) 
    WHERE deleted_at IS NOT NULL;

COMMENT ON INDEX idx_pages_deleted IS 
'软删除数据清理查询';

-- ============================================================================
-- 9. 唯一约束索引（确保唯一性）
-- ============================================================================

-- 用户邮箱唯一性（按租户）
CREATE UNIQUE INDEX uq_users_tenant_email_active 
    ON users(tenant_id, email) 
    WHERE deleted_at IS NULL AND status != 'deleted';

-- 页面Slug唯一性（按工作空间）
CREATE UNIQUE INDEX uq_pages_workspace_slug 
    ON pages(workspace_id, (properties->>'slug')) 
    WHERE deleted_at IS NULL AND properties ? 'slug';

-- 标签名唯一性（按工作空间）
CREATE UNIQUE INDEX uq_labels_workspace_name 
    ON labels(workspace_id, lower(name)) 
    WHERE deleted_at IS NULL;

-- ============================================================================
-- 10. 表达式索引
-- ============================================================================

-- 任务到期状态表达式索引
CREATE INDEX idx_tasks_due_status 
    ON tasks(workspace_id) 
    WHERE status NOT IN ('done', 'cancelled') 
    AND due_date IS NOT NULL;

-- 评论时间表达式索引
CREATE INDEX idx_comments_time_bucket 
    ON comments(workspace_id, date_trunc('day', created_at)) 
    WHERE deleted_at IS NULL;

-- 页面编辑时间表达式索引
CREATE INDEX idx_pages_edited_today 
    ON pages(workspace_id) 
    WHERE last_edited_at >= CURRENT_DATE;

COMMIT;

-- ============================================================================
-- 索引维护建议
-- ============================================================================

/*
-- 定期执行 ANALYZE 以更新统计信息
ANALYZE;

-- 监控索引使用情况
SELECT 
    schemaname,
    tablename,
    indexname,
    idx_scan,
    idx_tup_read,
    idx_tup_fetch
FROM pg_stat_user_indexes
ORDER BY idx_scan DESC;

-- 查找未使用的索引
SELECT 
    schemaname,
    tablename,
    indexname
FROM pg_stat_user_indexes
WHERE idx_scan = 0
AND indexname NOT LIKE '%_pkey'
ORDER BY tablename;

-- 索引大小统计
SELECT 
    tablename,
    indexname,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
ORDER BY pg_relation_size(indexrelid) DESC;
*/

-- ============================================================================
-- 迁移回滚脚本
-- ============================================================================
-- ROLLBACK;
-- 
-- -- 删除索引（按创建顺序逆序）
-- DROP INDEX IF EXISTS idx_pages_edited_today;
-- DROP INDEX IF EXISTS idx_comments_time_bucket;
-- DROP INDEX IF EXISTS idx_tasks_due_status;
-- DROP INDEX IF EXISTS uq_labels_workspace_name;
-- DROP INDEX IF EXISTS uq_pages_workspace_slug;
-- DROP INDEX IF EXISTS uq_users_tenant_email_active;
-- DROP INDEX IF EXISTS idx_users_deleted;
-- DROP INDEX IF EXISTS idx_workspaces_deleted;
-- DROP INDEX IF EXISTS idx_tasks_deleted;
-- DROP INDEX IF EXISTS idx_blocks_deleted;
-- DROP INDEX IF EXISTS idx_pages_deleted;
-- -- ... 其他索引
