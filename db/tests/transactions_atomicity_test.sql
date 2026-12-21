\timing off

BEGIN;

CREATE TEMP TABLE t_atomicity AS
SELECT (SELECT COUNT(*) FROM orders) AS orders_cnt,
       (SELECT COUNT(*) FROM order_items) AS items_cnt,
       (SELECT COUNT(*) FROM payments) AS pay_cnt,
       (SELECT COUNT(*) FROM shipments) AS ship_cnt,
       (SELECT COUNT(*) FROM stock_movements) AS mov_cnt,
       (SELECT stock_qty FROM products WHERE product_id = 1) AS stock_p1;

DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_place_and_pay_order(
        1, 'Москва, атомарность-ошибка',
        '[{"product_id":1,"quantity":1},{"product_id":2,"quantity":999999}]'::jsonb,
        'card',
        v_order
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'expected error: %', SQLERRM;
END $$;

SELECT CASE WHEN
    (SELECT COUNT(*) FROM orders) = s.orders_cnt
    AND (SELECT COUNT(*) FROM order_items) = s.items_cnt
    AND (SELECT COUNT(*) FROM payments) = s.pay_cnt
    AND (SELECT COUNT(*) FROM shipments) = s.ship_cnt
    AND (SELECT COUNT(*) FROM stock_movements) = s.mov_cnt
    AND (SELECT stock_qty FROM products WHERE product_id = 1) = s.stock_p1
THEN 'OK: full rollback'
ELSE 'FAIL: partial changes detected'
END AS atomicity_check
FROM t_atomicity s;

DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_place_and_pay_order(
        1, 'Москва, атомарность-успех',
        '[{"product_id":1,"quantity":1}]'::jsonb,
        'card',
        v_order
    );
    RAISE NOTICE 'success order_id=%', v_order;
END $$;

SELECT
    (SELECT COUNT(*) FROM orders) > s.orders_cnt AS orders_increased,
    (SELECT COUNT(*) FROM payments) > s.pay_cnt AS payments_increased,
    (SELECT COUNT(*) FROM shipments) > s.ship_cnt AS shipments_increased,
    (SELECT stock_qty FROM products WHERE product_id = 1) = s.stock_p1 - 1 AS stock_decreased
FROM t_atomicity s;

ROLLBACK;