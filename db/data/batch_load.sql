BEGIN;

DROP TABLE IF EXISTS stg_products CASCADE;
CREATE TABLE stg_products (
    row_no        SERIAL PRIMARY KEY,
    name          TEXT,
    category_name TEXT,
    manuf_name    TEXT,
    price         TEXT,
    stock_qty     TEXT,
    sku           TEXT
);

DROP TABLE IF EXISTS load_errors CASCADE;
CREATE TABLE load_errors (
    error_id   BIGSERIAL PRIMARY KEY,
    batch_name VARCHAR(100) NOT NULL,
    row_no     INT,
    error_msg  TEXT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE FUNCTION fn_load_products(p_batch_name VARCHAR)
RETURNS INT AS $$
DECLARE
    r          RECORD;
    v_cat_id   INT;
    v_man_id   INT;
    v_price    NUMERIC(12,2);
    v_stock    INT;
    v_loaded   INT := 0;
BEGIN
    FOR r IN SELECT * FROM stg_products ORDER BY row_no LOOP
        BEGIN
            IF r.name IS NULL OR btrim(r.name) = '' THEN
                RAISE EXCEPTION 'empty name';
            END IF;
            IF r.sku IS NULL OR btrim(r.sku) = '' THEN
                RAISE EXCEPTION 'empty sku';
            END IF;
            v_price := r.price::NUMERIC(12,2);
            IF v_price <= 0 THEN
                RAISE EXCEPTION 'price must be > 0 (got %)', v_price;
            END IF;
            v_stock := r.stock_qty::INT;
            IF v_stock < 0 THEN
                RAISE EXCEPTION 'stock_qty must be >= 0 (got %)', v_stock;
            END IF;

            SELECT category_id INTO v_cat_id
              FROM categories WHERE name = r.category_name;
            IF v_cat_id IS NULL THEN
                RAISE EXCEPTION 'unknown category: %', r.category_name;
            END IF;

            SELECT manufacturer_id INTO v_man_id
              FROM manufacturers WHERE name = r.manuf_name;
            IF v_man_id IS NULL THEN
                RAISE EXCEPTION 'unknown manufacturer: %', r.manuf_name;
            END IF;

            INSERT INTO products (name, category_id, manufacturer_id,
                                  price, stock_qty, sku)
            VALUES (r.name, v_cat_id, v_man_id, v_price, v_stock, r.sku)
            ON CONFLICT (sku) DO NOTHING;

            IF FOUND THEN
                v_loaded := v_loaded + 1;
            ELSE
                RAISE EXCEPTION 'duplicate sku: %', r.sku;
            END IF;

        EXCEPTION WHEN OTHERS THEN
            INSERT INTO load_errors(batch_name, row_no, error_msg)
            VALUES (p_batch_name, r.row_no, SQLERRM);
        END;
    END LOOP;
    RETURN v_loaded;
END;
$$ LANGUAGE plpgsql;

INSERT INTO stg_products (name, category_name, manuf_name, price, stock_qty, sku) VALUES
('Batch Good 1',  'Ноутбуки',   'Apple',   '1000.00', '10', 'BATCH-001'),
('Batch Good 2',  'Смартфоны',  'Samsung', '2000.00', '5',  'BATCH-002'),
('',              'Ноутбуки',   'Apple',   '1000.00', '10', 'BATCH-003'),
('Batch Bad Price','Ноутбуки',  'Apple',   '-5.00',   '10', 'BATCH-004'),
('Batch Bad Cat', 'Нет такой',  'Apple',   '1000.00', '10', 'BATCH-005'),
('Batch Good 1',  'Ноутбуки',   'Apple',   '1000.00', '10', 'BATCH-001'),
('Batch Bad Stock','Ноутбуки',  'Apple',   '1000.00', '-3', 'BATCH-006'),
('Batch Bad Manuf','Ноутбуки',  'NoSuch',  '1000.00', '10', 'BATCH-007');

SELECT fn_load_products('demo_batch_1') AS loaded_rows;

SELECT stage, row_no, error_msg FROM (
    SELECT 'error' AS stage, row_no, error_msg FROM load_errors
    UNION ALL
    SELECT 'loaded', NULL, 'sku=' || sku FROM products WHERE sku LIKE 'BATCH-%'
) t
ORDER BY stage, row_no;

SELECT COUNT(*) AS errors_count FROM load_errors;
SELECT COUNT(*) AS loaded_count FROM products WHERE sku LIKE 'BATCH-%';

COMMIT;