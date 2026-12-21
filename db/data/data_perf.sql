BEGIN;

CREATE SCHEMA IF NOT EXISTS perf;

DROP TABLE IF EXISTS perf.order_items CASCADE;
DROP TABLE IF EXISTS perf.orders CASCADE;
DROP TABLE IF EXISTS perf.products CASCADE;
DROP TABLE IF EXISTS perf.customers CASCADE;

CREATE TABLE perf.customers (
    customer_id SERIAL PRIMARY KEY,
    email       VARCHAR(255) NOT NULL UNIQUE,
    full_name   VARCHAR(200) NOT NULL
);

CREATE TABLE perf.products (
    product_id  SERIAL PRIMARY KEY,
    name        VARCHAR(200) NOT NULL,
    price       NUMERIC(12,2) NOT NULL
);

CREATE TABLE perf.orders (
    order_id    SERIAL PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES perf.customers(customer_id),
    status      VARCHAR(20) NOT NULL,
    created_at  TIMESTAMP NOT NULL,
    total_amount NUMERIC(12,2) NOT NULL DEFAULT 0
);

CREATE TABLE perf.order_items (
    order_id    INT NOT NULL REFERENCES perf.orders(order_id) ON DELETE CASCADE,
    product_id  INT NOT NULL REFERENCES perf.products(product_id),
    quantity    INT NOT NULL,
    unit_price  NUMERIC(12,2) NOT NULL,
    PRIMARY KEY (order_id, product_id)
);

INSERT INTO perf.customers (email, full_name)
SELECT 'perf_user' || g || '@example.com', 'Perf User ' || g
FROM generate_series(1, 10000) AS g;

INSERT INTO perf.products (name, price)
SELECT 'Perf Product ' || g, (100 + (g % 5000))::numeric(12,2)
FROM generate_series(1, 1000) AS g;

INSERT INTO perf.orders (customer_id, status, created_at, total_amount)
SELECT 1 + (g % 10000),
       (ARRAY['new','paid','shipped','delivered','cancelled'])[1 + (g % 5)],
       TIMESTAMP '2024-01-01' + (g || ' minutes')::interval,
       0
FROM generate_series(1, 50000) AS g;

INSERT INTO perf.order_items (order_id, product_id, quantity, unit_price)
SELECT g,
       1 + (g % 1000),
       1 + (g % 5),
       (100 + (g % 5000))::numeric(12,2)
FROM generate_series(1, 50000) AS g;

ANALYZE perf.customers;
ANALYZE perf.products;
ANALYZE perf.orders;
ANALYZE perf.order_items;

COMMIT;

SELECT (SELECT COUNT(*) FROM perf.customers)
     + (SELECT COUNT(*) FROM perf.products)
     + (SELECT COUNT(*) FROM perf.orders)
     + (SELECT COUNT(*) FROM perf.order_items) AS perf_total_rows;