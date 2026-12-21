BEGIN;
DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_place_and_pay_order(
        1,
        'Москва, ул. Тестовая, 1',
        '[{"product_id":1,"quantity":1},{"product_id":4,"quantity":2}]'::jsonb,
        'card',
        v_order
    );
    RAISE NOTICE 'Order placed & paid: order_id=%', v_order;
END $$;

SELECT o.order_id, o.status, o.total_amount,
       (SELECT COUNT(*) FROM order_items WHERE order_id = o.order_id) AS items,
       (SELECT COUNT(*) FROM payments WHERE order_id = o.order_id AND payment_status='completed') AS paid,
       (SELECT COUNT(*) FROM shipments WHERE order_id = o.order_id) AS shipments
FROM orders o
WHERE o.delivery_address = 'Москва, ул. Тестовая, 1'
ORDER BY o.order_id DESC LIMIT 1;

COMMIT;


BEGIN;
CREATE TEMP TABLE t_state_before AS
SELECT (SELECT COUNT(*) FROM orders)         AS orders_cnt,
       (SELECT COUNT(*) FROM order_items)    AS items_cnt,
       (SELECT COUNT(*) FROM payments)       AS pay_cnt,
       (SELECT COUNT(*) FROM shipments)      AS ship_cnt,
       (SELECT stock_qty FROM products WHERE product_id = 1) AS stock_p1;

DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_place_and_pay_order(
        1,
        'Москва, ул. Ошибочная, 1',
        '[{"product_id":1,"quantity":1},{"product_id":2,"quantity":999999}]'::jsonb,
        'card',
        v_order
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Expected failure: %', SQLERRM;
END $$;

-- Проверяем, что ничего не изменилось (полный откат)
SELECT
    (SELECT COUNT(*) FROM orders)      = s.orders_cnt AS orders_ok,
    (SELECT COUNT(*) FROM order_items) = s.items_cnt  AS items_ok,
    (SELECT COUNT(*) FROM payments)    = s.pay_cnt    AS pay_ok,
    (SELECT COUNT(*) FROM shipments)   = s.ship_cnt   AS ship_ok,
    (SELECT stock_qty FROM products WHERE product_id = 1) = s.stock_p1 AS stock_ok
FROM t_state_before s;

ROLLBACK; 

DO $$
DECLARE
    v_attempt INT := 0;
    v_done    BOOLEAN := FALSE;
    v_order   INT;
BEGIN
    WHILE NOT v_done AND v_attempt < 3 LOOP
        v_attempt := v_attempt + 1;
        BEGIN
            SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
            CALL sp_place_and_pay_order(
                1,
                'Москва, ул. Конкурентная, 1',
                '[{"product_id":1,"quantity":1}]'::jsonb,
                'card',
                v_order
            );
            v_done := TRUE;
        EXCEPTION
            WHEN serialization_failure OR deadlock_detected THEN
                RAISE NOTICE 'Conflict on attempt %: % (retry)',
                    v_attempt, SQLSTATE;
            WHEN OTHERS THEN
                RAISE NOTICE 'Non-retryable error: %', SQLERRM;
                v_done := TRUE;
        END;
    END LOOP;
END $$;