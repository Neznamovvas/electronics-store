BEGIN;

DROP SCHEMA IF EXISTS perf CASCADE;
CREATE SCHEMA perf;

CREATE TABLE perf.customers (
    customer_id SERIAL PRIMARY KEY,
    email       VARCHAR(255) NOT NULL UNIQUE,
    full_name   VARCHAR(200) NOT NULL,
    created_at  TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE perf.categories (
    category_id SERIAL PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE perf.manufacturers (
    manufacturer_id SERIAL PRIMARY KEY,
    name            VARCHAR(150) NOT NULL UNIQUE,
    country         VARCHAR(80)  NOT NULL
);

CREATE TABLE perf.products (
    product_id      SERIAL PRIMARY KEY,
    name            VARCHAR(200) NOT NULL,
    category_id     INT NOT NULL REFERENCES perf.categories(category_id),
    manufacturer_id INT NOT NULL REFERENCES perf.manufacturers(manufacturer_id),
    price           NUMERIC(12,2) NOT NULL,
    stock_qty       INT NOT NULL DEFAULT 0,
    sku             VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE perf.orders (
    order_id         SERIAL PRIMARY KEY,
    customer_id      INT NOT NULL REFERENCES perf.customers(customer_id),
    status           VARCHAR(20) NOT NULL,
    delivery_address VARCHAR(300) NOT NULL,
    created_at       TIMESTAMP NOT NULL,
    total_amount     NUMERIC(12,2) NOT NULL DEFAULT 0
);

CREATE TABLE perf.order_items (
    order_id    INT NOT NULL REFERENCES perf.orders(order_id) ON DELETE CASCADE,
    product_id  INT NOT NULL REFERENCES perf.products(product_id),
    quantity    INT NOT NULL,
    unit_price  NUMERIC(12,2) NOT NULL,
    PRIMARY KEY (order_id, product_id)
);

INSERT INTO perf.categories (name)
SELECT 'Категория ' || g FROM generate_series(1, 12) AS g;

INSERT INTO perf.manufacturers (name, country)
SELECT 'Производитель ' || g,
       (ARRAY['США','Китай','Германия','Япония','Корея'])[1 + (g % 5)]
FROM generate_series(1, 25) AS g;

INSERT INTO perf.customers (email, full_name, created_at)
SELECT 'perf_user' || g || '@example.com',
       'Perf User ' || g,
       TIMESTAMP '2024-01-01' + (g || ' minutes')::interval
FROM generate_series(1, 20000) AS g;

INSERT INTO perf.products (name, category_id, manufacturer_id, price, stock_qty, sku)
SELECT 'Perf Product ' || g,
       1 + (g % 12),
       1 + (g % 25),
       (100 + (g * 37) % 150000)::numeric(12,2),
       (g * 13) % 500,
       'PERF-' || LPAD(g::text, 6, '0')
FROM generate_series(1, 5000) AS g;

INSERT INTO perf.orders (customer_id, status, delivery_address, created_at, total_amount)
SELECT 1 + (g % 20000),
       (ARRAY['new','paid','shipped','delivered','cancelled'])[1 + (g % 5)],
       'Адрес ' || g,
       TIMESTAMP '2024-01-01' + (g || ' minutes')::interval,
       0
FROM generate_series(1, 60000) AS g;

INSERT INTO perf.order_items (order_id, product_id, quantity, unit_price)
SELECT g,
       1 + (g % 5000),
       1 + (g % 5),
       (100 + (g * 37) % 150000)::numeric(12,2)
FROM generate_series(1, 60000) AS g;

UPDATE perf.orders o
   SET total_amount = sub.total
  FROM (SELECT order_id, SUM(quantity * unit_price) AS total
          FROM perf.order_items GROUP BY order_id) sub
 WHERE o.order_id = sub.order_id;

ANALYZE perf.customers;
ANALYZE perf.categories;
ANALYZE perf.manufacturers;
ANALYZE perf.products;
ANALYZE perf.orders;
ANALYZE perf.order_items;

COMMIT;

SELECT (SELECT COUNT(*) FROM perf.customers)
     + (SELECT COUNT(*) FROM perf.categories)
     + (SELECT COUNT(*) FROM perf.manufacturers)
     + (SELECT COUNT(*) FROM perf.products)
     + (SELECT COUNT(*) FROM perf.orders)
     + (SELECT COUNT(*) FROM perf.order_items) AS perf_total_rows;