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
SELECT cat.name, SUM(oi.quantity * oi.unit_price) AS revenue
FROM perf.orders o
JOIN perf.order_items oi ON oi.order_id = o.order_id
JOIN perf.products p ON p.product_id = oi.product_id
JOIN perf.categories cat ON cat.category_id = p.category_id
WHERE o.status = 'delivered'
  AND o.created_at >= TIMESTAMP '2024-01-01'
GROUP BY cat.name
ORDER BY revenue DESC;

EXPLAIN (ANALYZE, BUFFERS)
SELECT p.product_id, p.name, SUM(oi.quantity) AS sold
FROM perf.products p
JOIN perf.order_items oi ON oi.product_id = p.product_id
JOIN perf.orders o ON o.order_id = oi.order_id
WHERE o.status <> 'cancelled'
  AND p.category_id = 5
GROUP BY p.product_id, p.name
ORDER BY sold DESC
LIMIT 20;

EXPLAIN (ANALYZE, BUFFERS)
SELECT c.customer_id, c.full_name, SUM(o.total_amount) AS total
FROM perf.customers c
JOIN perf.orders o ON o.customer_id = c.customer_id
WHERE o.created_at >= TIMESTAMP '2024-01-01'
  AND o.status IN ('paid','shipped','delivered')
GROUP BY c.customer_id, c.full_name
HAVING SUM(o.total_amount) > 50000
ORDER BY total DESC
LIMIT 20;