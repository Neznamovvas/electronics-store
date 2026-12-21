-- =============================================================
-- Демонстрация и проверка серверной логики (п. 4)
-- =============================================================
BEGIN;

-- 0. Подготовка: запомним исходный остаток товара 1
SELECT product_id, stock_qty INTO TEMP TABLE t_before
FROM products WHERE product_id = 1;

-- 1. Успешное создание заказа через процедуру
DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_create_order(
        1,
        'Москва, тестовый адрес 1',
        '[{"product_id":1,"quantity":2},{"product_id":4,"quantity":1}]'::jsonb,
        v_order
    );
    RAISE NOTICE 'Created order_id = %', v_order;
END $$;

-- 2. Проверка: остаток товара 1 уменьшился на 2
SELECT p.product_id, p.stock_qty, t.stock_qty AS before_stock,
       t.stock_qty - p.stock_qty AS delta
FROM products p JOIN t_before t USING (product_id)
WHERE p.product_id = 1;

-- 3. Проверка: аудит зафиксировал изменения orders/products
SELECT table_name, operation, row_pk, changed_at
FROM audit_log
ORDER BY audit_id DESC
LIMIT 10;

-- 4. Ошибка: попытка создать заказ с количеством больше остатка
DO $$
DECLARE
    v_order INT;
BEGIN
    CALL sp_create_order(
        1, 'Москва, тестовый адрес 2',
        '[{"product_id":1,"quantity":999999}]'::jsonb, v_order
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Expected error: %', SQLERRM;
END $$;

-- 5. Отмена заказа (с возвратом остатка через движение incoming)
DO $$
DECLARE
    v_order INT;
BEGIN
    SELECT order_id INTO v_order
    FROM orders WHERE delivery_address = 'Москва, тестовый адрес 1'
    ORDER BY order_id DESC LIMIT 1;
    CALL sp_cancel_order(v_order);
    RAISE NOTICE 'Cancelled order_id = %', v_order;
END $$;

-- 6. Проверка: остаток вернулся
SELECT p.product_id, p.stock_qty, t.stock_qty AS before_stock
FROM products p JOIN t_before t USING (product_id)
WHERE p.product_id = 1;

-- 7. Ошибка: отзыв без покупки
DO $$
BEGIN
    INSERT INTO reviews(product_id, customer_id, rating, comment)
    VALUES (1, 999, 5, 'Отзыв без покупки');
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Expected error: %', SQLERRM;
END $$;

-- 8. RFM-функция
SELECT * FROM fn_customer_rfm(DATE '2026-04-01') LIMIT 10;

ROLLBACK;  -- тестовые изменения не фиксируем в основной БД