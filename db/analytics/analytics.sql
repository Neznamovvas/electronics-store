SELECT o.order_id,
       o.created_at::date                          AS order_date,
       o.status,
       c.full_name                                 AS customer,
       o.total_amount,
       COALESCE(SUM(p.amount), 0)                  AS paid_amount,
       COUNT(DISTINCT s.shipment_id)               AS shipments_count,
       MAX(s.shipment_status)                      AS last_shipment_status
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
LEFT JOIN payments p ON p.order_id = o.order_id
                    AND p.payment_status = 'completed'
LEFT JOIN shipments s ON s.order_id = o.order_id
GROUP BY o.order_id, o.created_at, o.status, c.full_name, o.total_amount
HAVING COALESCE(SUM(p.amount), 0) <> o.total_amount
    OR o.status IN ('shipped','delivered')
ORDER BY o.order_id;


SELECT c.customer_id,
       c.full_name,
       c.email,
       COUNT(DISTINCT o.order_id) AS delivered_orders
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
WHERE o.status = 'delivered'
  AND NOT EXISTS (
      SELECT 1 FROM reviews r WHERE r.customer_id = c.customer_id
  )
  AND EXISTS (
      SELECT 1 FROM customer_profiles cp
      WHERE cp.customer_id = c.customer_id
        AND cp.preferred_contact <> 'none'
  )
GROUP BY c.customer_id, c.full_name, c.email
ORDER BY delivered_orders DESC, c.customer_id;


SELECT cat.name                                        AS category,
       p.name                                          AS product,
       COALESCE(SUM(oi.quantity * oi.unit_price), 0)   AS revenue,
       COALESCE(SUM(oi.quantity), 0)                   AS qty_sold,
       ROW_NUMBER() OVER (PARTITION BY cat.category_id
                          ORDER BY COALESCE(SUM(oi.quantity * oi.unit_price), 0) DESC,
                                   p.product_id)       AS row_no,
       RANK() OVER (PARTITION BY cat.category_id
                    ORDER BY COALESCE(SUM(oi.quantity * oi.unit_price), 0) DESC)
                                                       AS revenue_rank,
       ROUND(100.0 * COALESCE(SUM(oi.quantity * oi.unit_price), 0)
             / NULLIF(SUM(SUM(oi.quantity * oi.unit_price))
                      OVER (PARTITION BY cat.category_id), 0), 2)
                                                       AS share_in_category_pct
FROM categories cat
JOIN products p ON p.category_id = cat.category_id
LEFT JOIN order_items oi ON oi.product_id = p.product_id
LEFT JOIN orders o ON o.order_id = oi.order_id
                   AND o.status <> 'cancelled'
GROUP BY cat.category_id, cat.name, p.product_id, p.name
ORDER BY category, revenue_rank, product;


WITH ordered AS (
    SELECT o.customer_id,
           o.order_id,
           o.created_at,
           o.status,
           o.total_amount,
           ROW_NUMBER() OVER (PARTITION BY o.customer_id
                              ORDER BY o.created_at, o.order_id) AS order_no
    FROM orders o
    WHERE o.status <> 'cancelled'
)
SELECT c.full_name,
       o.order_id,
       o.order_no,
       o.created_at::date                                      AS order_date,
       o.total_amount,
       o.created_at - LAG(o.created_at) OVER (PARTITION BY o.customer_id
                                              ORDER BY o.order_no) AS gap_from_prev,
       SUM(o.total_amount) OVER (PARTITION BY o.customer_id
                                 ORDER BY o.created_at, o.order_id
                                 ROWS BETWEEN UNBOUNDED PRECEDING
                                          AND CURRENT ROW)     AS running_total
FROM ordered o
JOIN customers c ON c.customer_id = o.customer_id
ORDER BY c.full_name, o.order_no;


SELECT p.product_id,
       p.name,
       p.stock_qty,
       cat.name AS category,
       (SELECT ROUND(AVG(p2.stock_qty), 1)
          FROM products p2
         WHERE p2.category_id = p.category_id) AS avg_stock_in_category
FROM products p
JOIN categories cat ON cat.category_id = p.category_id
WHERE p.stock_qty < (SELECT AVG(p2.stock_qty)
                       FROM products p2
                      WHERE p2.category_id = p.category_id)
  AND EXISTS (SELECT 1 FROM order_items oi WHERE oi.product_id = p.product_id)
ORDER BY cat.name, p.stock_qty;


SELECT p.product_id,
       p.name,
       COALESCE(SUM(m.quantity) FILTER (WHERE m.movement_type = 'incoming'), 0) AS incoming_qty,
       COALESCE(SUM(m.quantity) FILTER (WHERE m.movement_type = 'outgoing'), 0) AS outgoing_qty,
       COALESCE(SUM(m.quantity) FILTER (WHERE m.movement_type = 'writeoff'), 0) AS writeoff_qty,
       COALESCE(SUM(m.quantity) FILTER (WHERE m.movement_type = 'reserve'),  0) AS reserve_qty,
       COUNT(*) AS movements_count
FROM products p
LEFT JOIN stock_movements m ON m.product_id = p.product_id
GROUP BY p.product_id, p.name
HAVING COUNT(m.movement_id) > 0
ORDER BY movements_count DESC, p.product_id;


WITH line_stats AS (
    SELECT oi.order_id,
           oi.quantity * oi.unit_price AS line_revenue,
           o.created_at,
           p.category_id
    FROM order_items oi
    JOIN orders o   ON o.order_id   = oi.order_id
    JOIN products p ON p.product_id = oi.product_id
    WHERE o.status <> 'cancelled'
),
cat_month AS (
    SELECT cat.category_id,
           cat.name                             AS category,
           TO_CHAR(ls.created_at, 'YYYY-MM')    AS month,
           SUM(ls.line_revenue)                 AS revenue,
           COUNT(DISTINCT ls.order_id)          AS orders_count
    FROM line_stats ls
    JOIN categories cat ON cat.category_id = ls.category_id
    GROUP BY cat.category_id, cat.name, TO_CHAR(ls.created_at, 'YYYY-MM')
),
with_rank AS (
    SELECT cm.*,
           RANK() OVER (PARTITION BY cm.month ORDER BY cm.revenue DESC) AS rank_in_month,
           ROUND(100.0 * cm.revenue
                 / NULLIF(SUM(cm.revenue) OVER (PARTITION BY cm.month), 0), 2)
                                                      AS share_in_month_pct,
           LAG(cm.revenue) OVER (PARTITION BY cm.category_id
                                 ORDER BY cm.month)   AS prev_month_revenue
    FROM cat_month cm
)
SELECT month,
       category,
       revenue,
       orders_count,
       rank_in_month,
       share_in_month_pct,
       prev_month_revenue,
       CASE WHEN prev_month_revenue IS NULL THEN NULL
            ELSE ROUND(100.0 * (revenue - prev_month_revenue)
                       / NULLIF(prev_month_revenue, 0), 2)
       END AS mom_change_pct
FROM with_rank
ORDER BY month, rank_in_month;


WITH base AS (
    SELECT o.customer_id,
           MAX(o.created_at)               AS last_order_at,
           COUNT(*)                        AS orders_count,
           SUM(o.total_amount)             AS total_spent
    FROM orders o
    WHERE o.status <> 'cancelled'
    GROUP BY o.customer_id
),
scored AS (
    SELECT b.*,
           DATE_PART('day', TIMESTAMP '2026-04-01' - b.last_order_at) AS recency_days,
           NTILE(4) OVER (ORDER BY DATE_PART('day', TIMESTAMP '2026-04-01' - b.last_order_at)) AS r_score,
           NTILE(4) OVER (ORDER BY b.orders_count DESC) AS f_score,
           NTILE(4) OVER (ORDER BY b.total_spent DESC)  AS m_score
    FROM base b
)
SELECT c.customer_id,
       c.full_name,
       s.last_order_at::date,
       s.recency_days,
       s.orders_count,
       s.total_spent,
       s.r_score,
       s.f_score,
       s.m_score,
       CASE
           WHEN s.r_score <= 1 AND s.f_score <= 1 AND s.m_score <= 1 THEN 'VIP'
           WHEN s.m_score <= 2 AND s.f_score <= 2                    THEN 'Perspective'
           WHEN s.r_score >= 3                                       THEN 'At risk'
           ELSE 'Regular'
       END AS segment
FROM scored s
JOIN customers c ON c.customer_id = s.customer_id
ORDER BY s.m_score, s.f_score, s.r_score;