SELECT format('CREATE ROLE app_user LOGIN PASSWORD %L', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_user')
\gexec

SELECT format('ALTER ROLE app_user WITH LOGIN PASSWORD %L', :'app_password')
WHERE EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_user')
\gexec

GRANT CONNECT ON DATABASE coursework TO app_user;
GRANT USAGE ON SCHEMA public TO app_user;

GRANT SELECT ON
    categories,
    manufacturers
TO app_user;

GRANT SELECT, INSERT, UPDATE, DELETE ON
    customers,
    products,
    orders,
    order_items
TO app_user;

GRANT SELECT, INSERT, UPDATE, DELETE ON
    stock_movements,
    payments,
    shipments,
    reviews,
    customer_profiles,
    order_status_history,
    mv_refresh_flags
TO app_user;

GRANT INSERT ON audit_log TO app_user;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_user;

GRANT EXECUTE ON PROCEDURE sp_create_order(INT, VARCHAR, JSONB, INT) TO app_user;
GRANT EXECUTE ON PROCEDURE sp_cancel_order(INT) TO app_user;
GRANT EXECUTE ON PROCEDURE sp_place_and_pay_order(INT, VARCHAR, JSONB, VARCHAR, INT) TO app_user;
GRANT EXECUTE ON PROCEDURE sp_return_order(INT, TEXT) TO app_user;

GRANT EXECUTE ON FUNCTION fn_order_total(INT) TO app_user;
GRANT EXECUTE ON FUNCTION fn_customer_rfm(DATE) TO app_user;
GRANT EXECUTE ON FUNCTION fn_refresh_daily_revenue() TO app_user;
GRANT EXECUTE ON FUNCTION fn_place_and_pay_order(INT, VARCHAR, JSONB, VARCHAR) TO app_user;
GRANT EXECUTE ON FUNCTION fn_reserve_stock(INT, INT) TO app_user;

ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT ON TABLES TO app_user;

REVOKE ALL ON audit_log FROM app_user;
GRANT INSERT ON audit_log TO app_user;
REVOKE DELETE ON audit_log FROM app_user;