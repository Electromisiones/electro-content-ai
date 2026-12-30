#!/usr/bin/env bash
# Levanta un PostgreSQL temporal, aplica todas las migraciones dos veces (idempotencia) y corre las pruebas.
# Requiere los binarios de PostgreSQL 16+ (PG_BIN) y un usuario "postgres" del sistema.
set -euo pipefail
PG_BIN="${PG_BIN:-/usr/lib/postgresql/16/bin}"
D=$(mktemp -d); chown postgres "$D"
su postgres -c "$PG_BIN/initdb -D $D/data -A trust >/dev/null && $PG_BIN/pg_ctl -D $D/data -o '-p 5499 -k $D' -l $D/log start >/dev/null"
trap 'su postgres -c "$PG_BIN/pg_ctl -D $D/data stop -m fast >/dev/null"; rm -rf "$D"' EXIT
sleep 2
PSQL="psql -h $D -p 5499 -U postgres -v ON_ERROR_STOP=1 -q"
cd "$(dirname "$0")/.."
for pasada in 1 2; do
  for f in sql/migrations/*.sql; do $PSQL -f "$f" >/dev/null 2>&1 || { echo "FALLA $f (pasada $pasada)"; $PSQL -f "$f"; exit 1; }; done
  echo "Migraciones OK (pasada $pasada)"
done
for t in ${TESTS:-sql/tests/*.sql}; do $PSQL -f "$t" 2>&1 | sed -n -e 's/.*NOTICE:  //p' -e '/ERROR/p'; done
