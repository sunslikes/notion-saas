-- Notion-SaaS Database Initialization Script

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

DO $$ BEGIN
    CREATE TYPE tenant_tier AS ENUM ('free', 'starter', 'pro', 'enterprise');
EXCEPTION WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE tenant_status AS ENUM ('active', 'suspended', 'pending', 'deleted');
EXCEPTION WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE tenant_role AS ENUM ('owner', 'admin', 'member', 'guest');
EXCEPTION WHEN duplicate_object THEN null;
END $$;

CREATE TABLE IF NOT EXISTS public.tenants (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(255) NOT NULL,
    slug VARCHAR(100) UNIQUE NOT NULL,
    email VARCHAR(255) NOT NULL,
    phone VARCHAR(50),
    logo_url TEXT,
    primary_color VARCHAR(7) DEFAULT '#000000',
    tier tenant_tier DEFAULT 'free',
    max_users INTEGER DEFAULT 5,
    max_storage_gb INTEGER DEFAULT 5,
    features JSONB DEFAULT '{}',
    status tenant_status DEFAULT 'pending',
    is_verified BOOLEAN DEFAULT FALSE,
    settings JSONB DEFAULT '{}',
    metadata JSONB,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    deleted_at TIMESTAMP WITH TIME ZONE
);

CREATE TABLE IF NOT EXISTS public.tenant_users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
    user_id UUID NOT NULL,
    role tenant_role DEFAULT 'member',
    is_active BOOLEAN DEFAULT TRUE,
    invited_by UUID,
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(tenant_id, user_id)
);

CREATE INDEX IF NOT EXISTS ix_tenants_slug ON public.tenants(slug);
CREATE INDEX IF NOT EXISTS ix_tenants_status ON public.tenants(status);
CREATE INDEX IF NOT EXISTS ix_tenant_users_user_id ON public.tenant_users(user_id);

ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tenant_users ENABLE ROW LEVEL SECURITY;

INSERT INTO public.tenants (name, slug, email, status, is_verified)
VALUES ('Demo Tenant', 'demo', 'demo@notion-saas.org', 'active', true)
ON CONFLICT (slug) DO NOTHING;

GRANT USAGE ON SCHEMA public TO notion_saas;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO notion_saas;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO notion_saas;
