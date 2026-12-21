CREATE OR REPLACE VIEW v_order_summary AS
SELECT o.order_id,
       o.created_at::date                 AS order_date,
       o.status,
       c.customer_id,
       c.full_name                        AS customer,
       c.email,
       o.total_amount,
       COUNT(DISTINCT oi.product_id)      AS items_count,
       COALESCE(SUM(oi.quantity), 0)      AS total_units,
       COALESCE(SUM(p.amount), 0)         AS paid_amount,
       MAX(s.shipment_status)             AS shipment_status,
       MAX(s.tracking_number)             AS tracking_number
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
LEFT JOIN order_items oi ON oi.order_id = o.order_id
LEFT JOIN payments p ON p.order_id = o.order_id
                    AND p.payment_status = 'completed'
LEFT JOIN shipments s ON s.order_id = o.order_id
GROUP BY o.order_id, o.created_at, o.status, c.customer_id,
         c.full_name, c.email, o.total_amount;

CREATE OR REPLACE VIEW v_category_analytics AS
SELECT cat.category_id,
       cat.name                                 AS category,
       COUNT(DISTINCT p.product_id)             AS products_count,
       ROUND(AVG(p.price), 2)                   AS avg_price,
       COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS revenue,
       COALESCE(SUM(oi.quantity), 0)            AS units_sold,
       ROUND(AVG(r.rating), 2)                  AS avg_rating,
       COUNT(DISTINCT r.review_id)              AS reviews_count
FROM categories cat
JOIN products p ON p.category_id = cat.category_id
LEFT JOIN order_items oi ON oi.product_id = p.product_id
LEFT JOIN orders o ON o.order_id = oi.order_id AND o.status <> 'cancelled'
LEFT JOIN reviews r ON r.product_id = p.product_id
GROUP BY cat.category_id, cat.name;

CREATE OR REPLACE VIEW v_products_in_stock AS
SELECT product_id,
       name,
       category_id,
       manufacturer_id,
       price,
       stock_qty,
       sku
FROM products
WHERE stock_qty > 0
WITH CHECK OPTION;

DROP MATERIALIZED VIEW IF EXISTS mv_daily_category_revenue;
CREATE MATERIALIZED VIEW mv_daily_category_revenue AS
SELECT o.created_at::date                   AS day,
       cat.category_id,
       cat.name                             AS category,
       SUM(oi.quantity * oi.unit_price)     AS revenue,
       COUNT(DISTINCT o.order_id)           AS orders_count,
       SUM(oi.quantity)                     AS units_sold
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p ON p.product_id = oi.product_id
JOIN categories cat ON cat.category_id = p.category_id
WHERE o.status <> 'cancelled'
GROUP BY o.created_at::date, cat.category_id, cat.name;

CREATE UNIQUE INDEX uq_mv_daily_cat ON mv_daily_category_revenue (day, category_id);

CREATE OR REPLACE FUNCTION fn_refresh_daily_revenue()
RETURNS VOID AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_daily_category_revenue;
END;
$$ LANGUAGE plpgsql;

CREATE TABLE IF NOT EXISTS mv_refresh_flags (
    mv_name    VARCHAR(100) PRIMARY KEY,
    is_stale   BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMP NOT NULL DEFAULT NOW()
);

INSERT INTO mv_refresh_flags (mv_name)
VALUES ('mv_daily_category_revenue')
ON CONFLICT (mv_name) DO NOTHING;

CREATE OR REPLACE FUNCTION fn_mark_mv_stale()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE mv_refresh_flags
       SET is_stale = TRUE
     WHERE mv_name = 'mv_daily_category_revenue';
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_mark_mv_stale_orders ON orders;
CREATE TRIGGER trg_mark_mv_stale_orders
AFTER INSERT OR UPDATE OR DELETE ON orders
FOR EACH STATEMENT EXECUTE FUNCTION fn_mark_mv_stale();

DROP TRIGGER IF EXISTS trg_mark_mv_stale_items ON order_items;
CREATE TRIGGER trg_mark_mv_stale_items
AFTER INSERT OR UPDATE OR DELETE ON order_items
FOR EACH STATEMENT EXECUTE FUNCTION fn_mark_mv_stale();

CREATE OR REPLACE FUNCTION fn_refresh_if_stale()
RETURNS BOOLEAN AS $$
DECLARE
    v_stale BOOLEAN;
BEGIN
    SELECT is_stale INTO v_stale
      FROM mv_refresh_flags
     WHERE mv_name = 'mv_daily_category_revenue';
    IF v_stale THEN
        REFRESH MATERIALIZED VIEW CONCURRENTLY mv_daily_category_revenue;
        UPDATE mv_refresh_flags
           SET is_stale = FALSE, updated_at = NOW()
         WHERE mv_name = 'mv_daily_category_revenue';
        RETURN TRUE;
    END IF;
    RETURN FALSE;
END;
$$ LANGUAGE plpgsql;