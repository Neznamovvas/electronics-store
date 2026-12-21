\timing on

DROP TABLE IF EXISTS t_write_results;
CREATE TEMP TABLE t_write_results (
    stage   TEXT,
    op      TEXT,
    ms      NUMERIC
);

DO $$
DECLARE
    t0 TIMESTAMP;
    t1 TIMESTAMP;
    i  INT;
BEGIN
    t0 := clock_timestamp();
    FOR i IN 1..2000 LOOP
        INSERT INTO perf.orders (customer_id, status, delivery_address, created_at)
        VALUES (1 + (i % 20000), 'new', 'bench insert ' || i,
                TIMESTAMP '2024-03-01' + (i || ' seconds')::interval);
    END LOOP;
    t1 := clock_timestamp();
    INSERT INTO t_write_results VALUES ('with_indexes', 'insert_2000_orders',
        EXTRACT(EPOCH FROM (t1 - t0)) * 1000);
END $$;

DO $$
DECLARE
    t0 TIMESTAMP;
    t1 TIMESTAMP;
BEGIN
    t0 := clock_timestamp();
    UPDATE perf.orders
       SET status = 'paid'
     WHERE order_id IN (
         SELECT order_id FROM perf.orders
          WHERE status = 'new'
          ORDER BY order_id DESC
          LIMIT 1000
     );
    t1 := clock_timestamp();
    INSERT INTO t_write_results VALUES ('with_indexes', 'update_1000_orders',
        EXTRACT(EPOCH FROM (t1 - t0)) * 1000);
END $$;

DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT c.relname
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'perf'
          AND c.relkind = 'i'
          AND c.relname LIKE 'idx_perf_%'
    LOOP
        EXECUTE format('DROP INDEX perf.%I', r.relname);
    END LOOP;
END $$;

DO $$
DECLARE
    t0 TIMESTAMP;
    t1 TIMESTAMP;
    i  INT;
BEGIN
    t0 := clock_timestamp();
    FOR i IN 1..2000 LOOP
        INSERT INTO perf.orders (customer_id, status, delivery_address, created_at)
        VALUES (1 + (i % 20000), 'new', 'bench insert noidx ' || i,
                TIMESTAMP '2024-04-01' + (i || ' seconds')::interval);
    END LOOP;
    t1 := clock_timestamp();
    INSERT INTO t_write_results VALUES ('without_indexes', 'insert_2000_orders',
        EXTRACT(EPOCH FROM (t1 - t0)) * 1000);
END $$;

DO $$
DECLARE
    t0 TIMESTAMP;
    t1 TIMESTAMP;
BEGIN
    t0 := clock_timestamp();
    UPDATE perf.orders
       SET status = 'paid'
     WHERE order_id IN (
         SELECT order_id FROM perf.orders
          WHERE status = 'new'
          ORDER BY order_id DESC
          LIMIT 1000
     );
    t1 := clock_timestamp();
    INSERT INTO t_write_results VALUES ('without_indexes', 'update_1000_orders',
        EXTRACT(EPOCH FROM (t1 - t0)) * 1000);
END $$;

SELECT stage, op, ROUND(ms, 2) AS ms
FROM t_write_results
ORDER BY op, stage;