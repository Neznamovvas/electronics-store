BEGIN;

CREATE TABLE IF NOT EXISTS audit_log (
    audit_id    BIGSERIAL   PRIMARY KEY,
    table_name  VARCHAR(100) NOT NULL,
    operation   VARCHAR(10)  NOT NULL,
    row_pk      TEXT         NOT NULL,
    changed_at  TIMESTAMP    NOT NULL DEFAULT NOW(),
    db_user     VARCHAR(100) NOT NULL DEFAULT current_user,
    old_data    JSONB,
    new_data    JSONB,
    CONSTRAINT chk_audit_op CHECK (operation IN ('INSERT','UPDATE','DELETE'))
);

CREATE INDEX IF NOT EXISTS idx_audit_table_time
    ON audit_log (table_name, changed_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_pk
    ON audit_log (table_name, row_pk);

CREATE OR REPLACE FUNCTION fn_audit_row()
RETURNS TRIGGER AS $$
DECLARE
    v_pk   TEXT;
    v_old  JSONB;
    v_new  JSONB;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_pk  := to_jsonb(NEW) ->> TG_ARGV[0];
        v_old := NULL;
        v_new := to_jsonb(NEW);
    ELSIF TG_OP = 'UPDATE' THEN
        v_pk  := to_jsonb(NEW) ->> TG_ARGV[0];
        v_old := to_jsonb(OLD);
        v_new := to_jsonb(NEW);
    ELSIF TG_OP = 'DELETE' THEN
        v_pk  := to_jsonb(OLD) ->> TG_ARGV[0];
        v_old := to_jsonb(OLD);
        v_new := NULL;
    END IF;

    INSERT INTO audit_log (table_name, operation, row_pk, old_data, new_data)
    VALUES (TG_TABLE_NAME, TG_OP, v_pk, v_old, v_new);

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_audit_products ON products;
CREATE TRIGGER trg_audit_products
AFTER INSERT OR UPDATE OR DELETE ON products
FOR EACH ROW EXECUTE FUNCTION fn_audit_row('product_id');

DROP TRIGGER IF EXISTS trg_audit_orders ON orders;
CREATE TRIGGER trg_audit_orders
AFTER INSERT OR UPDATE OR DELETE ON orders
FOR EACH ROW EXECUTE FUNCTION fn_audit_row('order_id');

COMMIT;