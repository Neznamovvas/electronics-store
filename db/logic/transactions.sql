BEGIN;

CREATE OR REPLACE FUNCTION fn_reserve_stock(
    p_product_id INT,
    p_qty        INT
) RETURNS BOOLEAN
AS $$
DECLARE
    v_stock INT;
BEGIN
    IF p_qty IS NULL OR p_qty <= 0 THEN
        RAISE EXCEPTION 'Invalid quantity %', p_qty;
    END IF;

    SELECT stock_qty INTO v_stock
      FROM products
     WHERE product_id = p_product_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product % not found', p_product_id;
    END IF;

    IF v_stock < p_qty THEN
        RETURN FALSE;
    END IF;

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE PROCEDURE sp_place_and_pay_order(
    p_customer_id      INT,
    p_delivery_address VARCHAR,
    p_items            JSONB,
    p_payment_method   VARCHAR,
    INOUT p_order_id   INT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_item     JSONB;
    v_product  INT;
    v_qty      INT;
    v_price    NUMERIC(12,2);
    v_total    NUMERIC(12,2) := 0;
    v_pay_id   BIGINT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM customers WHERE customer_id = p_customer_id) THEN
        RAISE EXCEPTION 'Customer % not found', p_customer_id;
    END IF;
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Order must contain at least one item';
    END IF;
    IF p_payment_method NOT IN ('card','cash','bank_transfer','wallet') THEN
        RAISE EXCEPTION 'Unsupported payment method %', p_payment_method;
    END IF;

    INSERT INTO orders (customer_id, status, delivery_address, total_amount)
    VALUES (p_customer_id, 'new', p_delivery_address, 0)
    RETURNING order_id INTO p_order_id;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_product := (v_item ->> 'product_id')::INT;
        v_qty     := (v_item ->> 'quantity')::INT;

        IF NOT fn_reserve_stock(v_product, v_qty) THEN
            RAISE EXCEPTION 'Not enough stock for product % (requested %)',
                v_product, v_qty;
        END IF;

        SELECT price INTO v_price FROM products WHERE product_id = v_product;

        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (p_order_id, v_product, v_qty, v_price);

        v_total := v_total + v_qty * v_price;

        INSERT INTO stock_movements (product_id, movement_type, quantity,
                                     reference_order, comment)
        VALUES (v_product, 'outgoing', v_qty, p_order_id,
                'Списание по заказу ' || p_order_id);
    END LOOP;

    INSERT INTO payments (order_id, amount, method, payment_status)
    VALUES (p_order_id, v_total, p_payment_method, 'completed')
    RETURNING payment_id INTO v_pay_id;

    UPDATE orders SET status = 'paid' WHERE order_id = p_order_id;

    INSERT INTO shipments (order_id, carrier, shipment_status)
    VALUES (p_order_id, 'CDEK', 'preparing');

    IF fn_order_total(p_order_id) <> v_total THEN
        RAISE EXCEPTION 'Total mismatch for order %: calc=% db=%',
            p_order_id, v_total, fn_order_total(p_order_id);
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION fn_place_and_pay_order(
    p_customer_id      INT,
    p_delivery_address VARCHAR,
    p_items            JSONB,
    p_payment_method   VARCHAR
) RETURNS INT
AS $$
DECLARE
    v_order_id INT;
    v_item     JSONB;
    v_product  INT;
    v_qty      INT;
    v_price    NUMERIC(12,2);
    v_total    NUMERIC(12,2) := 0;
    v_pay_id   BIGINT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM customers WHERE customer_id = p_customer_id) THEN
        RAISE EXCEPTION 'Customer % not found', p_customer_id;
    END IF;
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Order must contain at least one item';
    END IF;
    IF p_payment_method NOT IN ('card','cash','bank_transfer','wallet') THEN
        RAISE EXCEPTION 'Unsupported payment method %', p_payment_method;
    END IF;

    INSERT INTO orders (customer_id, status, delivery_address, total_amount)
    VALUES (p_customer_id, 'new', p_delivery_address, 0)
    RETURNING order_id INTO v_order_id;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_product := (v_item ->> 'product_id')::INT;
        v_qty     := (v_item ->> 'quantity')::INT;

        IF NOT fn_reserve_stock(v_product, v_qty) THEN
            RAISE EXCEPTION 'Not enough stock for product % (requested %)',
                v_product, v_qty;
        END IF;

        SELECT price INTO v_price FROM products WHERE product_id = v_product;

        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (v_order_id, v_product, v_qty, v_price);

        v_total := v_total + v_qty * v_price;

        INSERT INTO stock_movements (product_id, movement_type, quantity,
                                     reference_order, comment)
        VALUES (v_product, 'outgoing', v_qty, v_order_id,
                'Списание по заказу ' || v_order_id);
    END LOOP;

    INSERT INTO payments (order_id, amount, method, payment_status)
    VALUES (v_order_id, v_total, p_payment_method, 'completed')
    RETURNING payment_id INTO v_pay_id;

    UPDATE orders SET status = 'paid' WHERE order_id = v_order_id;

    INSERT INTO shipments (order_id, carrier, shipment_status)
    VALUES (v_order_id, 'CDEK', 'preparing');

    RETURN v_order_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE PROCEDURE sp_return_order(
    p_order_id INT,
    p_reason   TEXT DEFAULT 'Возврат покупателем'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status   VARCHAR(20);
    v_customer INT;
    v_total    NUMERIC(12,2);
    r          RECORD;
    v_bonus    INT;
BEGIN
    SELECT status, customer_id, total_amount
      INTO v_status, v_customer, v_total
      FROM orders
     WHERE order_id = p_order_id
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % not found', p_order_id;
    END IF;
    IF v_status <> 'delivered' THEN
        RAISE EXCEPTION 'Only delivered order can be returned (order % is %)',
            p_order_id, v_status;
    END IF;

    FOR r IN SELECT product_id, quantity
               FROM order_items
              WHERE order_id = p_order_id LOOP
        INSERT INTO stock_movements (product_id, movement_type, quantity,
                                     reference_order, comment)
        VALUES (r.product_id, 'incoming', r.quantity, p_order_id, p_reason);
    END LOOP;

    UPDATE payments
       SET payment_status = 'refunded'
     WHERE order_id = p_order_id
       AND payment_status = 'completed';

    UPDATE shipments
       SET shipment_status = 'returned'
     WHERE order_id = p_order_id;

    v_bonus := FLOOR(v_total * 0.05)::INT;
    UPDATE customer_profiles
       SET bonus_points = GREATEST(bonus_points - v_bonus, 0)
     WHERE customer_id = v_customer;

    UPDATE orders SET status = 'cancelled' WHERE order_id = p_order_id;
END;
$$;

COMMIT;