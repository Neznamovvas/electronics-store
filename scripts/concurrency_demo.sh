set -euo pipefail

DB="${PGDATABASE:-coursework}"
PRODUCT_ID="${PRODUCT_ID:-1}"
SQL_DIR="${SQL_DIR:-/tmp/cw_conc}"
mkdir -p "$SQL_DIR"

echo "==> Подготовка: выставляем остаток товара $PRODUCT_ID = 1"
psql -d "$DB" -c "UPDATE products SET stock_qty = 1 WHERE product_id = $PRODUCT_ID;"

echo "==> Сценарий 1: конкурентное списание без FOR UPDATE"
cat > "$SQL_DIR/s1.sql" <<SQL
BEGIN;
SELECT stock_qty FROM products WHERE product_id = $PRODUCT_ID;
SELECT pg_sleep(2);
UPDATE products SET stock_qty = stock_qty - 1 WHERE product_id = $PRODUCT_ID;
COMMIT;
SQL

cat > "$SQL_DIR/s2.sql" <<SQL
BEGIN;
SELECT stock_qty FROM products WHERE product_id = $PRODUCT_ID;
SELECT pg_sleep(2);
UPDATE products SET stock_qty = stock_qty - 1 WHERE product_id = $PRODUCT_ID;
COMMIT;
SQL

psql -d "$DB" -f "$SQL_DIR/s1.sql" > "$SQL_DIR/s1.out" 2>&1 &
PID1=$!
psql -d "$DB" -f "$SQL_DIR/s2.sql" > "$SQL_DIR/s2.out" 2>&1 &
PID2=$!
wait $PID1 || echo "session1 finished with error"
wait $PID2 || echo "session2 finished with error"

echo "--- session1 output ---"; cat "$SQL_DIR/s1.out"
echo "--- session2 output ---"; cat "$SQL_DIR/s2.out"
echo "--- stock after scenario 1 ---"
psql -d "$DB" -c "SELECT product_id, stock_qty FROM products WHERE product_id = $PRODUCT_ID;"

echo "==> Подготовка: снова остаток = 1"
psql -d "$DB" -c "UPDATE products SET stock_qty = 1 WHERE product_id = $PRODUCT_ID;"

echo "==> Сценарий 2: конкурентное оформление с FOR UPDATE"
cat > "$SQL_DIR/c1.sql" <<SQL
BEGIN;
SELECT fn_place_and_pay_order(
    1, 'Москва, конкурентный адрес 1',
    '[{"product_id":$PRODUCT_ID,"quantity":1}]'::jsonb,
    'card'
);
COMMIT;
SQL

cat > "$SQL_DIR/c2.sql" <<SQL
BEGIN;
SELECT pg_sleep(1);
SELECT fn_place_and_pay_order(
    1, 'Москва, конкурентный адрес 2',
    '[{"product_id":$PRODUCT_ID,"quantity":1}]'::jsonb,
    'card'
);
COMMIT;
SQL

psql -d "$DB" -f "$SQL_DIR/c1.sql" > "$SQL_DIR/c1.out" 2>&1 &
PID1=$!
psql -d "$DB" -f "$SQL_DIR/c2.sql" > "$SQL_DIR/c2.out" 2>&1 &
PID2=$!
wait $PID1 || echo "session1 finished with error"
wait $PID2 || echo "session2 finished with error"

echo "--- c1 output ---"; cat "$SQL_DIR/c1.out"
echo "--- c2 output ---"; cat "$SQL_DIR/c2.out"
echo "--- stock after scenario 2 ---"
psql -d "$DB" -c "SELECT product_id, stock_qty FROM products WHERE product_id = $PRODUCT_ID;"

echo "==> Готово. Ожидается: в сценарии 2 ровно один заказ успешен, второй получил ошибку 'Not enough stock'."