\timing off

SELECT name, country FROM manufacturers WHERE name = 'Apple';

SELECT COUNT(*) AS laptops_count
FROM products
WHERE category_id = (SELECT category_id FROM categories WHERE name = 'Ноутбуки');

SELECT SUM(oi.quantity * oi.unit_price) AS order1_total
FROM order_items oi
WHERE oi.order_id = 1;

SELECT COUNT(*) AS delivered_orders
FROM orders
WHERE status = 'delivered';

SELECT COUNT(*) AS products_without_sales
FROM products p
WHERE NOT EXISTS (SELECT 1 FROM order_items oi WHERE oi.product_id = p.product_id);

SELECT COUNT(*) AS customers_with_orders
FROM customers c
WHERE EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.customer_id);

WITH expected AS (
    SELECT (SELECT COUNT(*) FROM manufacturers WHERE name = 'Apple') AS apple_cnt,
           (SELECT COUNT(*) FROM products WHERE category_id =
                (SELECT category_id FROM categories WHERE name = 'Ноутбуки')) AS laptops_cnt,
           (SELECT COUNT(*) FROM orders WHERE status = 'delivered') AS delivered_cnt,
           (SELECT COUNT(*) FROM customers) AS customers_cnt,
           (SELECT COUNT(*) FROM products) AS products_cnt
)
SELECT apple_cnt = 1 AS apple_ok,
       laptops_cnt = 31 AS laptops_ok,
       delivered_cnt = 94 AS delivered_ok,
       customers_cnt = 300 AS customers_ok,
       products_cnt = 120 AS products_ok
FROM expected;

SELECT CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END AS no_negative_stock
FROM products WHERE stock_qty < 0;

SELECT CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END AS no_orphan_items
FROM order_items oi
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.order_id = oi.order_id);

SELECT CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END AS totals_consistent
FROM orders o
WHERE o.total_amount <> COALESCE(
    (SELECT SUM(quantity * unit_price) FROM order_items oi WHERE oi.order_id = o.order_id), 0
);

SELECT CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'FAIL' END AS no_invalid_emails
FROM customers
WHERE email !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$';