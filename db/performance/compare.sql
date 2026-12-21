SELECT relname,
       pg_size_pretty(pg_relation_size(oid)) AS table_size,
       pg_size_pretty(pg_total_relation_size(oid) - pg_relation_size(oid)) AS indexes_size,
       pg_size_pretty(pg_total_relation_size(oid)) AS total_size
FROM pg_class
WHERE relnamespace = 'perf'::regnamespace
  AND relkind IN ('r','i')
ORDER BY pg_total_relation_size(oid) DESC;

SELECT indexrelname,
       relname AS table_name,
       pg_size_pretty(pg_relation_size(indexrelid)) AS index_size,
       idx_scan,
       idx_tup_read,
       idx_tup_fetch
FROM pg_stat_user_indexes
WHERE schemaname = 'perf'
ORDER BY pg_relation_size(indexrelid) DESC;