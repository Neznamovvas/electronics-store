\timing off

BEGIN;

SELECT COUNT(*) AS customers_before FROM customers;

INSERT INTO customers (email, full_name, phone)
VALUES ('biz_test@example.com', 'Бизнес Тест', '+79990000001')
RETURNING customer_id;

UPDATE customers SET full_name = 'Бизнес Тест 2'
WHERE email = 'biz_test@example.com';

DELETE FROM customers WHERE email = 'biz_test@example.com';

SELECT COUNT(*) AS customers_after_crud FROM customers;

DO $$
DECLARE
    v_order INT;
    v_stock_before INT;
    v_stock_after INT;
BEGIN
    SELECT stock_qty INTO v_stock_before FROM products WHERE product_id = 1;
    CALL sp_create_order(
        1, 'Москва, бизнес-тест 1',
        '[{"product_id":1,"quantity":1}]'::jsonb,
        v_order
    );
    SELECT stock_qty INTO v_stock_after FROM products WHERE product_id = 1;
    RAISE NOTICE 'sp_create_order: order_id=%, stock % -> %',
        v_order, v_stock_before, v_stock_after;
    IF v_stock_after <> v_stock_before - 1 THEN
        RAISE EXCEPTION 'stock mismatch after sp_create_order';
    END IF;
END $$;

DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_place_and_pay_order(
        1, 'Москва, бизнес-тест 2',
        '[{"product_id":4,"quantity":2}]'::jsonb,
        'card',
        v_order
    );
    RAISE NOTICE 'sp_place_and_pay_order: order_id=%', v_order;
    IF NOT EXISTS (
        SELECT 1 FROM orders WHERE order_id = v_order AND status = 'paid'
    ) THEN
        RAISE EXCEPTION 'order not paid';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM payments WHERE order_id = v_order AND payment_status = 'completed'
    ) THEN
        RAISE EXCEPTION 'payment not created';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM shipments WHERE order_id = v_order
    ) THEN
        RAISE EXCEPTION 'shipment not created';
    END IF;
END $$;

DO $$
DECLARE
    v_order INT;
BEGIN
    SELECT order_id INTO v_order
    FROM orders
    WHERE delivery_address = 'Москва, бизнес-тест 2'
    ORDER BY order_id DESC LIMIT 1;
    CALL sp_cancel_order(v_order);
    IF NOT EXISTS (
        SELECT 1 FROM orders WHERE order_id = v_order AND status = 'cancelled'
    ) THEN
        RAISE EXCEPTION 'order not cancelled';
    END IF;
END $$;

DO $$
DECLARE
    v_order INT;
BEGIN
    SELECT order_id INTO v_order
    FROM orders
    WHERE status = 'delivered'
    ORDER BY order_id DESC LIMIT 1;
    CALL sp_return_order(v_order, 'Тестовый возврат');
    IF NOT EXISTS (
        SELECT 1 FROM orders WHERE order_id = v_order AND status = 'cancelled'
    ) THEN
        RAISE EXCEPTION 'return: status not changed';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM payments WHERE order_id = v_order AND payment_status = 'refunded'
    ) THEN
        RAISE EXCEPTION 'return: payment not refunded';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM shipments WHERE order_id = v_order AND shipment_status = 'returned'
    ) THEN
        RAISE EXCEPTION 'return: shipment not returned';
    END IF;
END $$;

ROLLBACK;