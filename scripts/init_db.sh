#!/usr/bin/env bash
set -euo pipefail

DB="${PGDATABASE:-coursework}"
HOST="${PGHOST:-localhost}"
USER="${PGUSER:-postgres}"
PASS="${PGPASSWORD:-postgres}"
APP_PASS="${APP_USER_PASSWORD:-app_password}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"

export PGPASSWORD="$PASS"

run() {
    psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f "$1"
}

run "$DIR/db/schema/schema.sql"
run "$DIR/db/data/data.sql"
run "$DIR/db/data/data_extended.sql"
run "$DIR/db/migrations/migration_001.sql"
run "$DIR/db/logic/audit.sql"
run "$DIR/db/logic/functions_procedures.sql"
run "$DIR/db/logic/triggers.sql"
run "$DIR/db/logic/transactions.sql"
run "$DIR/db/analytics/analytics.sql"
run "$DIR/db/analytics/views_analytics.sql"
psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 \
     -v app_password="$APP_PASS" -f "$DIR/db/security/roles.sql"

echo "DB initialized: $DB"