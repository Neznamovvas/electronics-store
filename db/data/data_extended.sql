BEGIN;


INSERT INTO customers (email, full_name, phone)
SELECT 'user' || g || '@example.com',
       'Покупатель ' || g,
       '+7900' || LPAD(g::text, 7, '0')
FROM generate_series(26, 300) AS g
ON CONFLICT (email) DO NOTHING;

INSERT INTO customer_profiles (customer_id, birth_date, loyalty_level,
                               bonus_points, preferred_contact)
SELECT c.customer_id,
       DATE '1980-01-01' + ((c.customer_id * 37) % 9000),
       CASE (c.customer_id % 4)
           WHEN 0 THEN 'basic'
           WHEN 1 THEN 'silver'
           WHEN 2 THEN 'gold'
           ELSE 'platinum'
       END,
       (c.customer_id * 13) % 5000,
       CASE (c.customer_id % 4)
           WHEN 0 THEN 'email'
           WHEN 1 THEN 'phone'
           WHEN 2 THEN 'sms'
           ELSE 'none'
       END
FROM customers c
ON CONFLICT (customer_id) DO NOTHING;


INSERT INTO products (name, category_id, manufacturer_id, price, stock_qty, sku)
SELECT 'Товар ' || g,
       1 + (g % 4),
       1 + (g % 4),
       (500 + (g * 137) % 150000)::numeric(12,2),
       5 + (g * 7) % 100,
       'EXT-' || LPAD(g::text, 5, '0')
FROM generate_series(21, 120) AS g
ON CONFLICT (sku) DO NOTHING;

INSERT INTO orders (customer_id, status, delivery_address, created_at, total_amount)
SELECT 1 + ((g * 17) % 300),
       (ARRAY['new','paid','shipped','delivered','cancelled'])[1 + (g % 5)],
       'Адрес доставки № ' || g || ', ул. Тестовая, ' || (g % 100 + 1),
       TIMESTAMP '2025-01-01 00:00:00' + (g || ' hours')::interval,
       0
FROM generate_series(38, 400) AS g
ON CONFLICT DO NOTHING;

DO $$
DECLARE
    r RECORD;
    v_product INT;
    v_qty INT;
BEGIN
    FOR r IN SELECT order_id FROM orders WHERE order_id >= 38 LOOP
        v_product := 1 + (r.order_id % 120);
        v_qty := 1 + (r.order_id % 3);
        BEGIN
            INSERT INTO order_items (order_id, product_id, quantity, unit_price)
            SELECT r.order_id, p.product_id, v_qty, p.price
            FROM products p WHERE p.product_id = v_product
            ON CONFLICT (order_id, product_id) DO NOTHING;
        EXCEPTION WHEN OTHERS THEN
            NULL;
        END;
    END LOOP;
END $$;

INSERT INTO payments (order_id, payment_date, amount, method, payment_status)
SELECT o.order_id,
       o.created_at + INTERVAL '10 minutes',
       o.total_amount,
       (ARRAY['card','cash','bank_transfer','wallet'])[1 + (o.order_id % 4)],
       'completed'
FROM orders o
WHERE o.status IN ('paid','shipped','delivered')
  AND o.total_amount > 0
  AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.order_id);


INSERT INTO shipments (order_id, shipped_at, delivered_at, carrier,
                       tracking_number, shipment_status)
SELECT o.order_id,
       o.created_at + INTERVAL '1 day',
       CASE WHEN o.status = 'delivered'
            THEN o.created_at + INTERVAL '3 days' ELSE NULL END,
       (ARRAY['CDEK','Boxberry','DHL','Почта России'])[1 + (o.order_id % 4)],
       'TRK-' || LPAD(o.order_id::text, 8, '0'),
       CASE WHEN o.status = 'delivered' THEN 'delivered' ELSE 'in_transit' END
FROM orders o
WHERE o.status IN ('shipped','delivered')
  AND NOT EXISTS (SELECT 1 FROM shipments s WHERE s.order_id = o.order_id);

INSERT INTO stock_movements (product_id, movement_type, quantity, comment)
SELECT p.product_id, 'incoming', p.stock_qty + 10,
       'Начальное поступление (расширенный набор)'
FROM products p
WHERE NOT EXISTS (
    SELECT 1 FROM stock_movements m
    WHERE m.product_id = p.product_id AND m.movement_type = 'incoming'
);

INSERT INTO reviews (product_id, customer_id, rating, comment)
SELECT 1 + (g % 120),
       1 + (g % 300),
       1 + (g % 5),
       'Отзыв № ' || g
FROM generate_series(1, 500) AS g
ON CONFLICT (product_id, customer_id) DO NOTHING;

COMMIT;

SELECT 'customers'          AS table_name, COUNT(*) AS cnt FROM customers
UNION ALL SELECT 'customer_profiles', COUNT(*) FROM customer_profiles
UNION ALL SELECT 'categories',        COUNT(*) FROM categories
UNION ALL SELECT 'manufacturers',     COUNT(*) FROM manufacturers
UNION ALL SELECT 'products',          COUNT(*) FROM products
UNION ALL SELECT 'stock_movements',   COUNT(*) FROM stock_movements
UNION ALL SELECT 'orders',            COUNT(*) FROM orders
UNION ALL SELECT 'order_items',       COUNT(*) FROM order_items
UNION ALL SELECT 'payments',          COUNT(*) FROM payments
UNION ALL SELECT 'shipments',         COUNT(*) FROM shipments
UNION ALL SELECT 'reviews',           COUNT(*) FROM reviews;