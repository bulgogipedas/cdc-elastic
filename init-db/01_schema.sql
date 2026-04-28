CREATE TABLE IF NOT EXISTS categories (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    slug        VARCHAR(100) NOT NULL UNIQUE,
    created_at  TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS products (
    id            SERIAL PRIMARY KEY,
    name          VARCHAR(255) NOT NULL,
    description   TEXT,
    price         NUMERIC(12, 2) NOT NULL,
    category_id   INTEGER REFERENCES categories(id),
    sku           VARCHAR(100) UNIQUE,
    image_url     VARCHAR(500),
    is_active     BOOLEAN DEFAULT TRUE,
    created_at    TIMESTAMPTZ DEFAULT NOW(),
    updated_at    TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE products
    ADD COLUMN IF NOT EXISTS category_name VARCHAR(100),
    ADD COLUMN IF NOT EXISTS stock_quantity INTEGER DEFAULT 0;

CREATE TABLE IF NOT EXISTS stock (
    id          SERIAL PRIMARY KEY,
    product_id  INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE UNIQUE,
    quantity    INTEGER NOT NULL DEFAULT 0,
    warehouse   VARCHAR(50) DEFAULT 'main',
    updated_at  TIMESTAMPTZ DEFAULT NOW()
);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'stock_product_id_fkey'
    ) THEN
        ALTER TABLE stock DROP CONSTRAINT stock_product_id_fkey;
    END IF;
    ALTER TABLE stock
        ADD CONSTRAINT stock_product_id_fkey
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE;
END
$$;

CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION set_product_category_name()
RETURNS TRIGGER AS $$
BEGIN
    SELECT name INTO NEW.category_name
    FROM categories
    WHERE id = NEW.category_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION sync_product_stock_quantity()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        UPDATE products
        SET stock_quantity = 0
        WHERE id = OLD.product_id;
        RETURN OLD;
    END IF;

    UPDATE products
    SET stock_quantity = NEW.quantity
    WHERE id = NEW.product_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_products_updated_at ON products;
CREATE TRIGGER trg_products_updated_at
    BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

DROP TRIGGER IF EXISTS trg_products_category_name ON products;
CREATE TRIGGER trg_products_category_name
    BEFORE INSERT OR UPDATE OF category_id ON products
    FOR EACH ROW EXECUTE FUNCTION set_product_category_name();

DROP TRIGGER IF EXISTS trg_stock_updated_at ON stock;
CREATE TRIGGER trg_stock_updated_at
    BEFORE UPDATE ON stock
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

DROP TRIGGER IF EXISTS trg_stock_sync_products ON stock;
CREATE TRIGGER trg_stock_sync_products
    AFTER INSERT OR UPDATE OR DELETE ON stock
    FOR EACH ROW EXECUTE FUNCTION sync_product_stock_quantity();

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'dbz_publication') THEN
        CREATE PUBLICATION dbz_publication FOR TABLE categories, products, stock;
    END IF;
END
$$;

INSERT INTO categories (name, slug) VALUES
    ('Sepatu', 'sepatu'),
    ('Baju', 'baju'),
    ('Elektronik', 'elektronik'),
    ('Tas', 'tas'),
    ('Aksesoris', 'aksesoris'),
    ('Olahraga', 'olahraga'),
    ('Kecantikan', 'kecantikan'),
    ('Rumah', 'rumah')
ON CONFLICT (slug) DO NOTHING;
