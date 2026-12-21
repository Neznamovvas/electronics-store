#!/usr/bin/env bash
set -euo pipefail

DB="${PGDATABASE:-coursework}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$DIR"

export MSYS_NO_PATHCONV=1

run_psql() {
    docker compose exec -T db psql -U postgres -d "$DB" "$@"
}

echo "==> 1. perf data"
run_psql -v ON_ERROR_STOP=1 -f /db/performance/perf_data.sql

echo "==> 2. queries BEFORE indexes"
run_psql -f /db/performance/indexes_before.sql | tee "$DIR/perf_before.txt"

echo "==> 3. create indexes"
run_psql -v ON_ERROR_STOP=1 -f /db/performance/indexes.sql

echo "==> 4. queries AFTER indexes"
run_psql -f /db/performance/queries_after.sql | tee "$DIR/perf_after.txt"

echo "==> 5. write impact"
run_psql -v ON_ERROR_STOP=1 -f /db/performance/write_impact.sql

echo "==> 6. sizes and stats"
run_psql -f /db/performance/compare.sql

echo "==> Done. Compare $DIR/perf_before.txt vs $DIR/perf_after.txt"