#!/usr/bin/env bash
set -euo pipefail

DB="${PGDATABASE:-coursework}"
PRODUCT_ID="${PRODUCT_ID:-1}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$DIR"

export MSYS_NO_PATHCONV=1

run_psql() {
    docker compose exec -T db psql -U postgres -d "$DB" "$@"
}

echo "==> Подготовка: остаток товара $PRODUCT_ID = 1"
run_psql -c "UPDATE products SET stock_qty = 1 WHERE product_id = $PRODUCT_ID;"

echo "==> Сценарий 1: конкурентное списание без FOR UPDATE"
run_psql <<SQL > /tmp/s1.out 2>&1 &
BEGIN;
SELECT stock_qty FROM products WHERE product_id = $PRODUCT_ID;
SELECT pg_sleep(2);
UPDATE products SET stock_qty = stock_qty - 1 WHERE product_id = $PRODUCT_ID;
COMMIT;
SQL
PID1=$!

run_psql <<SQL > /tmp/s2.out 2>&1 &
BEGIN;
SELECT stock_qty FROM products WHERE product_id = $PRODUCT_ID;
SELECT pg_sleep(2);
UPDATE products SET stock_qty = stock_qty - 1 WHERE product_id = $PRODUCT_ID;
COMMIT;
SQL
PID2=$!

wait $PID1 || echo "session1 finished with error"
wait $PID2 || echo "session2 finished with error"

echo "--- session1 output ---"; cat /tmp/s1.out
echo "--- session2 output ---"; cat /tmp/s2.out
echo "--- stock after scenario 1 ---"
run_psql -c "SELECT product_id, stock_qty FROM products WHERE product_id = $PRODUCT_ID;"

echo "==> Подготовка: снова остаток = 1"
run_psql -c "UPDATE products SET stock_qty = 1 WHERE product_id = $PRODUCT_ID;"

echo "==> Сценарий 2: конкурентное оформление с FOR UPDATE"
run_psql <<SQL > /tmp/c1.out 2>&1 &
BEGIN;
SELECT fn_place_and_pay_order(
    1, 'Москва, конкурентный адрес 1',
    '[{"product_id":$PRODUCT_ID,"quantity":1}]'::jsonb,
    'card'
);
COMMIT;
SQL
PID1=$!

run_psql <<SQL > /tmp/c2.out 2>&1 &
BEGIN;
SELECT pg_sleep(1);
SELECT fn_place_and_pay_order(
    1, 'Москва, конкурентный адрес 2',
    '[{"product_id":$PRODUCT_ID,"quantity":1}]'::jsonb,
    'card'
);
COMMIT;
SQL
PID2=$!

wait $PID1 || echo "session1 finished with error"
wait $PID2 || echo "session2 finished with error"

echo "--- c1 output ---"; cat /tmp/c1.out
echo "--- c2 output ---"; cat /tmp/c2.out
echo "--- stock after scenario 2 ---"
run_psql -c "SELECT product_id, stock_qty FROM products WHERE product_id = $PRODUCT_ID;"

echo "==> Готово."