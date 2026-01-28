
-- ==========================================
-- 1. EXTENSÕES E LIMPEZA
-- ==========================================
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Descomente as linhas abaixo se precisar resetar o banco
-- DROP TABLE IF EXISTS audit_logs CASCADE;
-- DROP TABLE IF EXISTS customer_coupon_usage CASCADE;
-- DROP TABLE IF EXISTS showcase_orders CASCADE;
-- DROP TABLE IF EXISTS quotations CASCADE;
-- DROP TABLE IF EXISTS promotions CASCADE;
-- DROP TABLE IF EXISTS payment_methods CASCADE;
-- DROP TABLE IF EXISTS catalogs CASCADE;
-- DROP TABLE IF EXISTS products CASCADE;
-- DROP TABLE IF EXISTS subcategories CASCADE;
-- DROP TABLE IF EXISTS categories CASCADE;
-- DROP TABLE IF EXISTS companies CASCADE;
-- DROP TABLE IF EXISTS users CASCADE;

-- ==========================================
-- 2. FUNÇÕES DE INFRAESTRUTURA (BRIDGE UUID/INT8)
-- ==========================================

-- Retorna o ID numérico (int8) do usuário baseado no UUID da sessão do Supabase
CREATE OR REPLACE FUNCTION get_current_user_id()
RETURNS int8 AS $$
DECLARE
    v_user_id int8;
BEGIN
    SELECT id INTO v_user_id FROM users WHERE auth_id = auth.uid() LIMIT 1;
    RETURN v_user_id;
END;
$$ LANGUAGE plpgsql STABLE;

-- Gera IDs sequenciais por empresa (Multi-tenant numbering)
CREATE OR REPLACE FUNCTION get_next_id_by_user()
RETURNS TRIGGER AS $$
BEGIN
    EXECUTE format('SELECT coalesce(max(id), 0) + 1 FROM %I WHERE user_id = $1', TG_TABLE_NAME)
    INTO NEW.id
    USING NEW.user_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Função de Auditoria
CREATE OR REPLACE FUNCTION process_audit_log()
RETURNS TRIGGER AS $$
DECLARE
    v_internal_user_id int8;
BEGIN
    v_internal_user_id := get_current_user_id();
    IF (TG_OP = 'DELETE') THEN
        INSERT INTO audit_logs (user_id, action, table_name, record_id, old_data, created_at)
        VALUES (v_internal_user_id, 'DELETE', TG_TABLE_NAME, OLD.id, row_to_json(OLD), now());
        RETURN OLD;
    ELSIF (TG_OP = 'UPDATE') THEN
        INSERT INTO audit_logs (user_id, action, table_name, record_id, old_data, new_data, created_at)
        VALUES (v_internal_user_id, 'UPDATE', TG_TABLE_NAME, NEW.id, row_to_json(OLD), row_to_json(NEW), now());
        RETURN NEW;
    ELSIF (TG_OP = 'INSERT') THEN
        INSERT INTO audit_logs (user_id, action, table_name, record_id, new_data, created_at)
        VALUES (v_internal_user_id, 'INSERT', TG_TABLE_NAME, NEW.id, row_to_json(NEW), now());
        RETURN NEW;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- ==========================================
-- 3. TABELAS (PKs em int8)
-- ==========================================

CREATE TABLE users (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    auth_id uuid UNIQUE,
    owner_id int8 REFERENCES users(id),
    name TEXT NOT NULL,
    email TEXT UNIQUE NOT NULL,
    password TEXT NOT NULL,
    role TEXT CHECK (role IN ('admin', 'editor', 'viewer')) DEFAULT 'admin',
    status TEXT CHECK (status IN ('active', 'inactive')) DEFAULT 'active',
    photo TEXT,
    phone TEXT,
    permissions JSONB DEFAULT '{"products":"edit","customers":"edit","categories":"edit","promotions":"edit","catalogs":"edit","quotations":"edit"}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE companies (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    trading_name TEXT,
    document TEXT,
    whatsapp TEXT,
    instagram TEXT,
    email TEXT,
    zip_code TEXT,
    address TEXT,
    number TEXT,
    neighborhood TEXT,
    city TEXT,
    state TEXT,
    logo_url TEXT,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE(user_id)
);

CREATE TABLE categories (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE subcategories (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    category_id int8 NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE products (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category_id int8 REFERENCES categories(id) ON DELETE SET NULL,
    subcategory_ids int8[] DEFAULT '{}',
    name TEXT NOT NULL,
    description TEXT,
    price NUMERIC(12, 2) NOT NULL DEFAULT 0,
    sku TEXT,
    stock INTEGER DEFAULT 0,
    subcategory_stock JSONB DEFAULT '{}'::jsonb,
    images TEXT[] DEFAULT '{}',
    status TEXT DEFAULT 'active',
    stock_history JSONB DEFAULT '[]'::jsonb,
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE catalogs (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    slug TEXT NOT NULL,
    description TEXT,
    cover_image TEXT,
    logo_url TEXT,
    primary_color TEXT DEFAULT '#4f46e5',
    product_ids int8[] DEFAULT '{}',
    cover_title TEXT,
    cover_subtitle TEXT,
    title_font_size TEXT DEFAULT 'lg',
    subtitle_font_size TEXT DEFAULT 'md',
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE(user_id, slug)
);

CREATE TABLE customers (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    email TEXT,
    phone TEXT,
    password TEXT,
    document TEXT,
    city TEXT,
    state TEXT,
    address TEXT,
    number TEXT,
    neighborhood TEXT,
    zip_code TEXT,
    notes TEXT,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE payment_methods (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    fee_percentage NUMERIC(5, 2) DEFAULT 0,
    fixed_fee NUMERIC(10, 2) DEFAULT 0,
    show_in_cart BOOLEAN DEFAULT true,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE promotions (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code TEXT NOT NULL,
    discount_type TEXT CHECK (discount_type IN ('percentage', 'fixed')),
    discount_value NUMERIC(10, 2) NOT NULL,
    min_order_value NUMERIC(10, 2) DEFAULT 0,
    usage_limit INTEGER DEFAULT 0,
    usage_count INTEGER DEFAULT 0,
    show_on_home BOOLEAN DEFAULT false,
    expiry_date TIMESTAMPTZ,
    status TEXT DEFAULT 'active',
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE quotations (
    id int8 NOT NULL,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_name TEXT NOT NULL,
    client_phone TEXT,
    seller_name TEXT,
    items JSONB DEFAULT '[]'::jsonb,
    total NUMERIC(12, 2) DEFAULT 0,
    status TEXT DEFAULT 'waiting',
    quotation_date DATE DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ DEFAULT now(),
    PRIMARY KEY (id, user_id)
);

CREATE TABLE showcase_orders (
    id int8 NOT NULL,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    customer_id int8 REFERENCES customers(id) ON DELETE SET NULL,
    client_name TEXT NOT NULL,
    client_phone TEXT NOT NULL,
    items JSONB DEFAULT '[]'::jsonb,
    total NUMERIC(12, 2) DEFAULT 0,
    status TEXT DEFAULT 'waiting',
    payment_method_name TEXT,
    coupon_code TEXT,
    created_at TIMESTAMPTZ DEFAULT now(),
    PRIMARY KEY (id, user_id)
);

CREATE TABLE audit_logs (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 REFERENCES users(id) ON DELETE SET NULL,
    action TEXT NOT NULL,
    table_name TEXT NOT NULL,
    record_id int8 NOT NULL,
    old_data JSONB,
    new_data JSONB,
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE customer_coupon_usage (
    id int8 PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    user_id int8 NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    customer_id int8 NOT NULL REFERENCES customers(id) ON DELETE CASCADE,
    promotion_id int8 NOT NULL REFERENCES promotions(id) ON DELETE CASCADE,
    used_at TIMESTAMPTZ DEFAULT now()
);

-- ==========================================
-- 4. GATILHOS (TRIGGERS)
-- ==========================================

CREATE TRIGGER trg_seq_quotations BEFORE INSERT ON quotations FOR EACH ROW EXECUTE FUNCTION get_next_id_by_user();
CREATE TRIGGER trg_seq_showcase_orders BEFORE INSERT ON showcase_orders FOR EACH ROW EXECUTE FUNCTION get_next_id_by_user();

CREATE TRIGGER trg_audit_products AFTER INSERT OR UPDATE OR DELETE ON products FOR EACH ROW EXECUTE FUNCTION process_audit_log();
CREATE TRIGGER trg_audit_quotations AFTER INSERT OR UPDATE OR DELETE ON quotations FOR EACH ROW EXECUTE FUNCTION process_audit_log();
CREATE TRIGGER trg_audit_showcase AFTER INSERT OR UPDATE OR DELETE ON showcase_orders FOR EACH ROW EXECUTE FUNCTION process_audit_log();

-- ==========================================
-- 5. SEGURANÇA (RLS)
-- ==========================================

ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE subcategories ENABLE ROW LEVEL SECURITY;
ALTER TABLE customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE showcase_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE quotations ENABLE ROW LEVEL SECURITY;
ALTER TABLE catalogs ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment_methods ENABLE ROW LEVEL SECURITY;
ALTER TABLE promotions ENABLE ROW LEVEL SECURITY;
ALTER TABLE companies ENABLE ROW LEVEL SECURITY;

-- Política de Acesso Multi-empresa (Baseada na ponte get_current_user_id)
CREATE POLICY "Acesso Multi-tenant" ON products FOR ALL
USING (user_id = get_current_user_id() OR user_id IN (SELECT id FROM users WHERE owner_id = get_current_user_id()));

CREATE POLICY "Acesso Empresa" ON companies FOR ALL USING (user_id = get_current_user_id());
CREATE POLICY "Acesso Categorias" ON categories FOR ALL USING (user_id = get_current_user_id());
CREATE POLICY "Acesso Clientes" ON customers FOR ALL USING (user_id = get_current_user_id());
CREATE POLICY "Acesso Pedidos" ON showcase_orders FOR ALL USING (user_id = get_current_user_id());
CREATE POLICY "Acesso Orcamentos" ON quotations FOR ALL USING (user_id = get_current_user_id());

-- Permitir leitura pública de catálogos e seus produtos (para a vitrine)
CREATE POLICY "Leitura Pública Catálogos" ON catalogs FOR SELECT USING (status = 'active');
CREATE POLICY "Leitura Pública Produtos" ON products FOR SELECT USING (status = 'active');

-- ==========================================
-- 6. RPCs (FUNÇÕES REMOTAS)
-- ==========================================

-- Registro Seguro (Vincula Email/Senha do Frontend à tabela de Usuários)
CREATE OR REPLACE FUNCTION register_user_secure(name_in TEXT, email_in TEXT, pass_in TEXT)
RETURNS VOID AS $$
BEGIN
    INSERT INTO users (name, email, password, role, status)
    VALUES (name_in, email_in, pass_in, 'admin', 'active');
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Login Administrativo
CREATE OR REPLACE FUNCTION login_user(email_input TEXT, password_input TEXT)
RETURNS SETOF users AS $$
BEGIN
    RETURN QUERY 
    SELECT * FROM users 
    WHERE email = email_input 
    AND password = password_input
    AND status = 'active';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Login Cliente Vitrine
CREATE OR REPLACE FUNCTION login_showcase_customer(p_email TEXT, p_password TEXT, p_owner_id int8)
RETURNS SETOF customers AS $$
BEGIN
    RETURN QUERY 
    SELECT * FROM customers 
    WHERE email = p_email 
    AND password = p_password 
    AND user_id = p_owner_id
    AND status = 'active';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Criar Membro de Equipe
CREATE OR REPLACE FUNCTION create_team_member(p_name TEXT, p_email TEXT, p_password TEXT, p_admin_id int8, p_permissions JSONB)
RETURNS VOID AS $$
BEGIN
    INSERT INTO users (name, email, password, owner_id, role, permissions)
    VALUES (p_name, p_email, p_password, p_admin_id, 'editor', p_permissions);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
