\timing off
\set ON_ERROR_STOP off

BEGIN;
SAVEPOINT s;
INSERT INTO customers (email, full_name) VALUES ('bad-email', 'Test');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO customers (email, full_name) VALUES ('dup@example.com', 'A');
INSERT INTO customers (email, full_name) VALUES ('dup@example.com', 'B');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO products (name, category_id, manufacturer_id, price, stock_qty, sku)
VALUES ('Bad price', 1, 1, -10, 1, 'TEST-NEG-PRICE');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO products (name, category_id, manufacturer_id, price, stock_qty, sku)
VALUES ('Bad stock', 1, 1, 100, -1, 'TEST-NEG-STOCK');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO orders (customer_id, status, delivery_address)
VALUES (999999, 'new', 'Addr');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO orders (customer_id, status, delivery_address)
VALUES (1, 'unknown', 'Addr');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
UPDATE orders SET total_amount = -1 WHERE order_id = 1;
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
VALUES (1, 1, 0, 100);
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
VALUES (1, 1, 1, 0);
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO payments (order_id, amount, method, payment_status)
VALUES ((SELECT order_id FROM orders WHERE status = 'cancelled' LIMIT 1),
        100, 'card', 'completed');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
UPDATE orders SET status = 'paid' WHERE order_id = 1 AND status = 'delivered';
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT o.order_id, p.product_id, p.stock_qty + 1000, p.price
FROM orders o, products p
WHERE o.status = 'new' AND p.product_id = 1
LIMIT 1;
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO stock_movements (product_id, movement_type, quantity)
VALUES (1, 'outgoing', 100000000);
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO reviews (product_id, customer_id, rating, comment)
SELECT 1, 1, 5, 'no purchase'
WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    WHERE oi.product_id = 1 AND o.customer_id = 1 AND o.status = 'delivered'
);
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
UPDATE v_products_in_stock SET stock_qty = 0 WHERE sku = 'APP-MBA-M3';
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO v_products_in_stock (name, category_id, manufacturer_id, price, stock_qty, sku)
VALUES ('Zero Stock', 1, 1, 100, 0, 'TEST-ZERO-STOCK');
ROLLBACK TO SAVEPOINT s;

SAVEPOINT s;
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
VALUES (1, 1, 1, 100);
ROLLBACK TO SAVEPOINT s;

ROLLBACK;