CREATE INDEX idx_perf_orders_status_created
    ON perf.orders (status, created_at DESC);

CREATE INDEX idx_perf_orders_customer_created
    ON perf.orders (customer_id, created_at)
    INCLUDE (total_amount, status);

CREATE INDEX idx_perf_order_items_order
    ON perf.order_items (order_id)
    INCLUDE (product_id, quantity, unit_price);

CREATE INDEX idx_perf_order_items_product
    ON perf.order_items (product_id)
    INCLUDE (quantity);

CREATE INDEX idx_perf_products_category
    ON perf.products (category_id);

CREATE INDEX idx_perf_orders_delivered_only
    ON perf.orders (created_at DESC, customer_id)
    WHERE status = 'delivered';

CREATE INDEX idx_perf_orders_active
    ON perf.orders (customer_id, created_at)
    WHERE status IN ('paid','shipped','delivered');

CREATE INDEX idx_perf_customers_name_lower
    ON perf.customers (LOWER(full_name));

ANALYZE perf.orders;
ANALYZE perf.order_items;
ANALYZE perf.products;
ANALYZE perf.customers;