\timing on

EXPLAIN (ANALYZE, BUFFERS)
SELECT o.order_id, o.created_at, o.total_amount, c.full_name
FROM perf.orders o
JOIN perf.customers c ON c.customer_id = o.customer_id
WHERE o.status = 'delivered'
  AND o.created_at >= TIMESTAMP '2024-01-15'
  AND o.created_at <  TIMESTAMP '2024-02-15'
ORDER BY o.created_at DESC
LIMIT 50;

EXPLAIN (ANALYZE, BUFFERS)
WITH delivered_orders AS (
    SELECT o.order_id
    FROM perf.orders o
    WHERE o.status = 'delivered'
      AND o.created_at >= TIMESTAMP '2024-01-01'
)
SELECT cat.name, SUM(oi.quantity * oi.unit_price) AS revenue
FROM delivered_orders d
JOIN perf.order_items oi ON oi.order_id = d.order_id
JOIN perf.products p ON p.product_id = oi.product_id
JOIN perf.categories cat ON cat.category_id = p.category_id
GROUP BY cat.name
ORDER BY revenue DESC;

EXPLAIN (ANALYZE, BUFFERS)
WITH cat_products AS (
    SELECT product_id, name
    FROM perf.products
    WHERE category_id = 5
)
SELECT p.product_id, p.name, SUM(oi.quantity) AS sold
FROM cat_products p
JOIN perf.order_items oi ON oi.product_id = p.product_id
JOIN perf.orders o ON o.order_id = oi.order_id
WHERE o.status <> 'cancelled'
GROUP BY p.product_id, p.name
ORDER BY sold DESC
LIMIT 20;
