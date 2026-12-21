DROP TABLE IF EXISTS audit_log CASCADE;
DROP TABLE IF EXISTS order_status_history CASCADE;
DROP TABLE IF EXISTS payments CASCADE;
DROP TABLE IF EXISTS shipments CASCADE;
DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS customer_profiles CASCADE;
DROP TABLE IF EXISTS reviews CASCADE;
DROP TABLE IF EXISTS stock_movements CASCADE;
DROP TABLE IF EXISTS products CASCADE;
DROP TABLE IF EXISTS manufacturers CASCADE;
DROP TABLE IF EXISTS categories CASCADE;
DROP TABLE IF EXISTS customers CASCADE;

CREATE TABLE customers (
    customer_id   SERIAL       PRIMARY KEY,
    email         VARCHAR(255) NOT NULL UNIQUE,
    full_name     VARCHAR(200) NOT NULL,
    phone         VARCHAR(30),
    created_at    TIMESTAMP    NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_customers_email CHECK (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')
);

CREATE TABLE customer_profiles (
    customer_id       INT          PRIMARY KEY
                                   REFERENCES customers(customer_id)
                                   ON DELETE CASCADE ON UPDATE CASCADE,
    birth_date        DATE,
    loyalty_level     VARCHAR(20)  NOT NULL DEFAULT 'basic',
    bonus_points      INT          NOT NULL DEFAULT 0,
    preferred_contact VARCHAR(20)  NOT NULL DEFAULT 'email',
    CONSTRAINT chk_profiles_level CHECK
        (loyalty_level IN ('basic','silver','gold','platinum')),
    CONSTRAINT chk_profiles_points CHECK (bonus_points >= 0),
    CONSTRAINT chk_profiles_contact CHECK
        (preferred_contact IN ('email','phone','sms','none')),
    CONSTRAINT chk_profiles_birth CHECK
        (birth_date IS NULL OR birth_date < CURRENT_DATE)
);

CREATE TABLE categories (
    category_id  SERIAL       PRIMARY KEY,
    name         VARCHAR(100) NOT NULL UNIQUE,
    description  TEXT
);

CREATE TABLE manufacturers (
    manufacturer_id SERIAL       PRIMARY KEY,
    name            VARCHAR(150) NOT NULL UNIQUE,
    country         VARCHAR(80)  NOT NULL
);

CREATE TABLE products (
    product_id      SERIAL        PRIMARY KEY,
    name            VARCHAR(200)  NOT NULL,
    category_id     INT           NOT NULL REFERENCES categories(category_id)
                                  ON DELETE RESTRICT ON UPDATE CASCADE,
    manufacturer_id INT           NOT NULL REFERENCES manufacturers(manufacturer_id)
                                  ON DELETE RESTRICT ON UPDATE CASCADE,
    price           NUMERIC(12,2) NOT NULL,
    stock_qty       INT           NOT NULL DEFAULT 0,
    sku             VARCHAR(50)   NOT NULL UNIQUE,
    CONSTRAINT chk_products_price     CHECK (price > 0),
    CONSTRAINT chk_products_stock     CHECK (stock_qty >= 0),
    CONSTRAINT uq_products_name_manuf UNIQUE (name, manufacturer_id)
);

CREATE TABLE stock_movements (
    movement_id     BIGSERIAL     PRIMARY KEY,
    product_id      INT           NOT NULL REFERENCES products(product_id)
                                  ON DELETE RESTRICT ON UPDATE CASCADE,
    movement_type   VARCHAR(20)   NOT NULL,
    quantity        INT           NOT NULL,
    movement_date   TIMESTAMP     NOT NULL DEFAULT NOW(),
    reference_order INT           NULL,
    comment         TEXT,
    CONSTRAINT chk_mov_type CHECK
        (movement_type IN ('incoming','outgoing','reserve','release','writeoff')),
    CONSTRAINT chk_mov_qty CHECK (quantity > 0)
);

CREATE TABLE orders (
    order_id         SERIAL        PRIMARY KEY,
    customer_id      INT           NOT NULL REFERENCES customers(customer_id)
                                   ON DELETE RESTRICT ON UPDATE CASCADE,
    status           VARCHAR(20)   NOT NULL DEFAULT 'new',
    delivery_address VARCHAR(300)  NOT NULL,
    created_at       TIMESTAMP     NOT NULL DEFAULT NOW(),
    total_amount     NUMERIC(12,2) NOT NULL DEFAULT 0,
    CONSTRAINT chk_orders_status CHECK
        (status IN ('new','paid','shipped','delivered','cancelled')),
    CONSTRAINT chk_orders_total  CHECK (total_amount >= 0)
);

CREATE TABLE order_items (
    order_id    INT           NOT NULL REFERENCES orders(order_id)
                              ON DELETE CASCADE ON UPDATE CASCADE,
    product_id  INT           NOT NULL REFERENCES products(product_id)
                              ON DELETE RESTRICT ON UPDATE CASCADE,
    quantity    INT           NOT NULL,
    unit_price  NUMERIC(12,2) NOT NULL,
    PRIMARY KEY (order_id, product_id),
    CONSTRAINT chk_items_qty   CHECK (quantity > 0),
    CONSTRAINT chk_items_price CHECK (unit_price > 0)
);

CREATE TABLE payments (
    payment_id      BIGSERIAL     PRIMARY KEY,
    order_id        INT           NOT NULL REFERENCES orders(order_id)
                                  ON DELETE CASCADE ON UPDATE CASCADE,
    payment_date    TIMESTAMP     NOT NULL DEFAULT NOW(),
    amount          NUMERIC(12,2) NOT NULL,
    method          VARCHAR(20)   NOT NULL,
    payment_status  VARCHAR(20)   NOT NULL DEFAULT 'pending',
    CONSTRAINT chk_pay_amount CHECK (amount > 0),
    CONSTRAINT chk_pay_method CHECK
        (method IN ('card','cash','bank_transfer','wallet')),
    CONSTRAINT chk_pay_status CHECK
        (payment_status IN ('pending','completed','failed','refunded'))
);

CREATE TABLE shipments (
    shipment_id     BIGSERIAL     PRIMARY KEY,
    order_id        INT           NOT NULL REFERENCES orders(order_id)
                                  ON DELETE CASCADE ON UPDATE CASCADE,
    shipped_at      TIMESTAMP     NULL,
    delivered_at    TIMESTAMP     NULL,
    carrier         VARCHAR(100)  NOT NULL,
    tracking_number VARCHAR(100),
    shipment_status VARCHAR(20)   NOT NULL DEFAULT 'preparing',
    CONSTRAINT chk_ship_status CHECK
        (shipment_status IN ('preparing','in_transit','delivered','returned')),
    CONSTRAINT chk_ship_dates CHECK
        (delivered_at IS NULL OR shipped_at IS NULL OR delivered_at >= shipped_at)
);

CREATE TABLE reviews (
    review_id    BIGSERIAL   PRIMARY KEY,
    product_id   INT         NOT NULL REFERENCES products(product_id)
                             ON DELETE CASCADE ON UPDATE CASCADE,
    customer_id  INT         NOT NULL REFERENCES customers(customer_id)
                             ON DELETE CASCADE ON UPDATE CASCADE,
    rating       SMALLINT    NOT NULL,
    comment      TEXT,
    created_at   TIMESTAMP   NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5),
    CONSTRAINT uq_review_product_customer UNIQUE (product_id, customer_id)
);

CREATE TABLE order_status_history (
    history_id  BIGSERIAL   PRIMARY KEY,
    order_id    INT         NOT NULL REFERENCES orders(order_id)
                            ON DELETE CASCADE ON UPDATE CASCADE,
    old_status  VARCHAR(20),
    new_status  VARCHAR(20) NOT NULL,
    changed_at  TIMESTAMP   NOT NULL DEFAULT NOW()
);

CREATE TABLE audit_log (
    audit_id    BIGSERIAL    PRIMARY KEY,
    table_name  VARCHAR(100) NOT NULL,
    operation   VARCHAR(10)  NOT NULL,
    row_pk      TEXT         NOT NULL,
    changed_at  TIMESTAMP    NOT NULL DEFAULT NOW(),
    db_user     VARCHAR(100) NOT NULL DEFAULT current_user,
    old_data    JSONB,
    new_data    JSONB,
    CONSTRAINT chk_audit_op CHECK (operation IN ('INSERT','UPDATE','DELETE'))
);

CREATE INDEX idx_products_category     ON products(category_id);
CREATE INDEX idx_products_manufacturer ON products(manufacturer_id);
CREATE INDEX idx_orders_customer       ON orders(customer_id);
CREATE INDEX idx_orders_status         ON orders(status);
CREATE INDEX idx_orders_created        ON orders(created_at);
CREATE INDEX idx_items_product         ON order_items(product_id);
CREATE INDEX idx_payments_order        ON payments(order_id);
CREATE INDEX idx_shipments_order       ON shipments(order_id);
CREATE INDEX idx_movements_product     ON stock_movements(product_id);
CREATE INDEX idx_reviews_product       ON reviews(product_id);
CREATE INDEX idx_history_order         ON order_status_history(order_id);
CREATE INDEX idx_audit_table_time      ON audit_log(table_name, changed_at DESC);
CREATE INDEX idx_audit_pk              ON audit_log(table_name, row_pk);

CREATE OR REPLACE FUNCTION fn_recalc_order_total()
RETURNS TRIGGER AS $$
DECLARE
    v_order_id INT := COALESCE(NEW.order_id, OLD.order_id);
BEGIN
    UPDATE orders
       SET total_amount = COALESCE(
              (SELECT SUM(quantity * unit_price)
                 FROM order_items
                WHERE order_id = v_order_id), 0)
     WHERE order_id = v_order_id;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_recalc_order_total ON order_items;
CREATE TRIGGER trg_recalc_order_total
AFTER INSERT OR UPDATE OR DELETE ON order_items
FOR EACH ROW EXECUTE FUNCTION fn_recalc_order_total();

CREATE OR REPLACE FUNCTION fn_payment_check_order_status()
RETURNS TRIGGER AS $$
DECLARE
    v_status VARCHAR(20);
BEGIN
    SELECT status INTO v_status FROM orders WHERE order_id = NEW.order_id;
    IF v_status = 'cancelled' THEN
        RAISE EXCEPTION 'Cannot add payment to cancelled order %', NEW.order_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_payment_check_order_status ON payments;
CREATE TRIGGER trg_payment_check_order_status
BEFORE INSERT OR UPDATE ON payments
FOR EACH ROW EXECUTE FUNCTION fn_payment_check_order_status();

CREATE OR REPLACE FUNCTION fn_order_item_check_stock()
RETURNS TRIGGER AS $$
DECLARE
    v_stock INT;
BEGIN
    SELECT stock_qty INTO v_stock FROM products WHERE product_id = NEW.product_id;
    IF NEW.quantity > v_stock THEN
        RAISE EXCEPTION 'Not enough stock for product %: requested %, available %',
            NEW.product_id, NEW.quantity, v_stock;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_order_item_check_stock ON order_items;
CREATE TRIGGER trg_order_item_check_stock
BEFORE INSERT OR UPDATE ON order_items
FOR EACH ROW EXECUTE FUNCTION fn_order_item_check_stock();

CREATE OR REPLACE FUNCTION fn_order_status_transition()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status = NEW.status THEN
        RETURN NEW;
    END IF;
    IF OLD.status = 'new' AND NEW.status IN ('paid','cancelled') THEN
        RETURN NEW;
    ELSIF OLD.status = 'paid' AND NEW.status IN ('shipped','cancelled') THEN
        RETURN NEW;
    ELSIF OLD.status = 'shipped' AND NEW.status IN ('delivered','cancelled') THEN
        RETURN NEW;
    ELSIF OLD.status = 'delivered' AND NEW.status = 'cancelled' THEN
        RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Invalid status transition % -> %', OLD.status, NEW.status;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_order_status_transition ON orders;
CREATE TRIGGER trg_order_status_transition
BEFORE UPDATE OF status ON orders
FOR EACH ROW EXECUTE FUNCTION fn_order_status_transition();

CREATE OR REPLACE FUNCTION fn_log_order_status()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO order_status_history(order_id, old_status, new_status)
        VALUES (NEW.order_id, OLD.status, NEW.status);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_log_order_status ON orders;
CREATE TRIGGER trg_log_order_status
AFTER UPDATE OF status ON orders
FOR EACH ROW EXECUTE FUNCTION fn_log_order_status();