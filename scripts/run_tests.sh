set -euo pipefail

DB="${PGDATABASE:-coursework}"
HOST="${PGHOST:-localhost}"
USER="${PGUSER:-postgres}"
PASS="${PGPASSWORD:-postgres}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"

export PGPASSWORD="$PASS"

run() {
    echo "==> SQL: $(basename "$1")"
    psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f "$1"
}

run "$DIR/db/tests/constraints_test.sql"
run "$DIR/db/tests/business_test.sql"
run "$DIR/db/tests/transactions_atomicity_test.sql"
run "$DIR/db/tests/analytics_expected_test.sql"

echo "==> pytest"
pytest "$DIR/app/tests" -q

echo "ALL TESTS PASSED"