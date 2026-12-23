# Оптимизация производительности (п. 6)

Набор данных: схема `perf`, 145 037 записей. Замеры: `EXPLAIN (ANALYZE, BUFFERS)` до и после индексов.

| Запрос | До (план / время) | После (план / время) | Ускорение | Комментарий |
|---|---|---|---|---|
| Q1: доставленные заказы за период + `LIMIT 50` | `Parallel Seq Scan` + `Sort`, 14.384 ms, hit=1371 | `Index Scan idx_perf_orders_delivered_only` + `Memoize`, 0.500 ms, hit=154 | ≈28.8× | Частичный индекс + ранний выход по `LIMIT` |
| Q2: выручка по категориям | `Seq Scan orders` + 3×`Hash Join` + `HashAggregate`, 49.452 ms, hit=1624 | `Bitmap Index Scan` + `Bitmap Heap Scan`, 43.657 ms, hit=1034 | ≈1.13× | Выборка ~20% строк, `order_items` всё ещё `Seq Scan` |
| Q3: топ-20 товаров категории | `Seq Scan products` + `Seq Scan order_items` + 5004×`Index Scan orders_pkey`, 37.537 ms, hit=25457 | `Bitmap Index Scan idx_perf_products_category` + `Seq Scan order_items`, 36.690 ms, hit=22322 | ≈1.02× | Узкое место — `order_items` и 5004 обращения к `orders_pkey` |

| Операция записи | С индексами, ms | Без индексов, ms | Накладные расходы |
|---|---|---|---|
| INSERT 2000 orders | 75.45 | 45.74 | +65.0% |
| UPDATE 1000 orders | 32.22 | 19.48 | +65.4% |

Индексы (`db/performance/indexes.sql`): составной `(status, created_at DESC)`, частичные `WHERE status='delivered'` и `WHERE status IN ('paid','shipped','delivered')`, покрывающие с `INCLUDE`, btree по `category_id`, по выражению `LOWER(full_name)`.

Вывод: индексы дают ~29× ускорение для Q1, умеренный или нулевой эффект для Q2–Q3 (объясняется селективностью), стоимость записи растёт ~на 65%. Частичные и покрывающие индексы снижают накладные расходы. Воспроизведение: `bash scripts/benchmark.sh` (результаты сохраняются в `perf_before.txt` и `perf_after.txt`).