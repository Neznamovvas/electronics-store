BEGIN;

CREATE OR REPLACE FUNCTION fn_apply_stock_movement()
RETURNS TRIGGER AS $$
DECLARE
    v_stock INT;
BEGIN
    IF NEW.movement_type = 'incoming' THEN
        UPDATE products
           SET stock_qty = stock_qty + NEW.quantity
         WHERE product_id = NEW.product_id;
    ELSIF NEW.movement_type IN ('outgoing','writeoff') THEN
        SELECT stock_qty INTO v_stock
          FROM products WHERE product_id = NEW.product_id FOR UPDATE;
        IF NEW.quantity > v_stock THEN
            RAISE EXCEPTION 'Cannot % % units of product %: stock is %',
                NEW.movement_type, NEW.quantity, NEW.product_id, v_stock;
        END IF;
        UPDATE products
           SET stock_qty = stock_qty - NEW.quantity
         WHERE product_id = NEW.product_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_apply_stock_movement ON stock_movements;
CREATE TRIGGER trg_apply_stock_movement
BEFORE INSERT ON stock_movements
FOR EACH ROW EXECUTE FUNCTION fn_apply_stock_movement();

CREATE OR REPLACE FUNCTION fn_review_requires_purchase()
RETURNS TRIGGER AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM order_items oi
        JOIN orders o ON o.order_id = oi.order_id
        WHERE oi.product_id = NEW.product_id
          AND o.customer_id = NEW.customer_id
          AND o.status = 'delivered'
    ) THEN
        RAISE EXCEPTION
            'Customer % has no delivered order with product %',
            NEW.customer_id, NEW.product_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_review_requires_purchase ON reviews;
CREATE TRIGGER trg_review_requires_purchase
BEFORE INSERT ON reviews
FOR EACH ROW EXECUTE FUNCTION fn_review_requires_purchase();

CREATE OR REPLACE FUNCTION fn_accrue_bonus_on_delivery()
RETURNS TRIGGER AS $$
DECLARE
    v_bonus INT;
BEGIN
    IF OLD.status <> 'delivered' AND NEW.status = 'delivered' THEN
        v_bonus := FLOOR(NEW.total_amount * 0.05)::INT;
        INSERT INTO customer_profiles (customer_id, bonus_points)
        VALUES (NEW.customer_id, v_bonus)
        ON CONFLICT (customer_id)
        DO UPDATE SET bonus_points = customer_profiles.bonus_points + EXCLUDED.bonus_points;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_accrue_bonus_on_delivery ON orders;
CREATE TRIGGER trg_accrue_bonus_on_delivery
AFTER UPDATE OF status ON orders
FOR EACH ROW EXECUTE FUNCTION fn_accrue_bonus_on_delivery();

COMMIT;