BEGIN;

CREATE OR REPLACE PROCEDURE sp_create_order(
    p_customer_id       INT,
    p_delivery_address  VARCHAR,
    p_items             JSONB,
    INOUT p_order_id    INT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_item      JSONB;
    v_product   INT;
    v_qty       INT;
    v_price     NUMERIC(12,2);
    v_stock     INT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM customers WHERE customer_id = p_customer_id) THEN
        RAISE EXCEPTION 'Customer % not found', p_customer_id;
    END IF;

    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Order must contain at least one item';
    END IF;

    INSERT INTO orders (customer_id, status, delivery_address, total_amount)
    VALUES (p_customer_id, 'new', p_delivery_address, 0)
    RETURNING order_id INTO p_order_id;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_product := (v_item ->> 'product_id')::INT;
        v_qty     := (v_item ->> 'quantity')::INT;

        IF v_qty IS NULL OR v_qty <= 0 THEN
            RAISE EXCEPTION 'Invalid quantity for product %', v_product;
        END IF;

        SELECT price, stock_qty INTO v_price, v_stock
          FROM products
         WHERE product_id = v_product;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Product % not found', v_product;
        END IF;

        IF v_qty > v_stock THEN
            RAISE EXCEPTION 'Not enough stock for product %: requested %, available %',
                v_product, v_qty, v_stock;
        END IF;

        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        VALUES (p_order_id, v_product, v_qty, v_price);

        INSERT INTO stock_movements (product_id, movement_type, quantity,
                                     reference_order, comment)
        VALUES (v_product, 'outgoing', v_qty, p_order_id,
                'Списание по заказу ' || p_order_id);
    END LOOP;
END;
$$;

CREATE OR REPLACE PROCEDURE sp_cancel_order(p_order_id INT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR(20);
    r        RECORD;
BEGIN
    SELECT status INTO v_status
      FROM orders
     WHERE order_id = p_order_id
       FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % not found', p_order_id;
    END IF;
    IF v_status NOT IN ('new','paid','shipped') THEN
        RAISE EXCEPTION 'Order % cannot be cancelled in status %', p_order_id, v_status;
    END IF;

    FOR r IN SELECT product_id, quantity
               FROM order_items
              WHERE order_id = p_order_id LOOP
        INSERT INTO stock_movements (product_id, movement_type, quantity,
                                     reference_order, comment)
        VALUES (r.product_id, 'incoming', r.quantity, p_order_id,
                'Возврат при отмене заказа ' || p_order_id);
    END LOOP;

    UPDATE orders SET status = 'cancelled' WHERE order_id = p_order_id;
END;
$$;

CREATE OR REPLACE FUNCTION fn_customer_rfm(p_as_of DATE DEFAULT CURRENT_DATE)
RETURNS TABLE(
    customer_id   INT,
    recency_days  INT,
    orders_count  BIGINT,
    total_spent   NUMERIC,
    r_score       INT,
    f_score       INT,
    m_score       INT
) AS $$
WITH base AS (
    SELECT o.customer_id,
           MAX(o.created_at)   AS last_order_at,
           COUNT(*)            AS orders_count,
           SUM(o.total_amount) AS total_spent
    FROM orders o
    WHERE o.status <> 'cancelled'
    GROUP BY o.customer_id
)
SELECT b.customer_id,
       (p_as_of - b.last_order_at::date)::INT AS recency_days,
       b.orders_count,
       b.total_spent,
       NTILE(4) OVER (ORDER BY (p_as_of - b.last_order_at::date))::INT,
       NTILE(4) OVER (ORDER BY b.orders_count DESC)::INT,
       NTILE(4) OVER (ORDER BY b.total_spent DESC)::INT
FROM base b;
$$ LANGUAGE sql STABLE;

CREATE OR REPLACE FUNCTION fn_order_total(p_order_id INT)
RETURNS NUMERIC AS $$
    SELECT COALESCE(SUM(quantity * unit_price), 0)
      FROM order_items
     WHERE order_id = p_order_id;
$$ LANGUAGE sql STABLE;

COMMIT;