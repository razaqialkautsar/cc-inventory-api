#!/usr/bin/env bash
# Query langsung ke RDS dari EC2 memakai konfigurasi service (tanpa mengetik password).
#
#   sudo bash scripts/db-query.sh items         # isi tabel items
#   sudo bash scripts/db-query.sh tls           # status TLS koneksi + tes koneksi tanpa TLS
#   sudo bash scripts/db-query.sh sql "SELECT COUNT(*) FROM items"

set -euo pipefail
ENV_FILE="${ENV_FILE:-/etc/inventory-api/inventory-api.env}"
if [ "$(id -u)" -ne 0 ]; then echo "Jalankan dengan sudo"; exit 1; fi

set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a
export MYSQL_PWD="$DB_PASSWORD"
TLS_ARGS=(--ssl --ssl-ca="$DB_SSL_CA" --ssl-verify-server-cert)
run() { mysql "${TLS_ARGS[@]}" -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" --table "$DB_NAME" -e "$1"; }

case "${1:-items}" in
  items)
    echo "RDS: $DB_HOST / $DB_NAME"
    run "SELECT * FROM items ORDER BY id; SELECT COUNT(*) AS total_items FROM items;"
    ;;
  tls)
    echo "-- Koneksi dengan TLS (verifikasi sertifikat RDS):"
    run "SHOW SESSION STATUS LIKE 'Ssl_version'; SHOW SESSION STATUS LIKE 'Ssl_cipher'; SELECT @@require_secure_transport AS require_secure_transport;"
    echo
    echo "-- Koneksi TANPA TLS (seharusnya ditolak kalau require_secure_transport = 1):"
    if mysql --skip-ssl -h "$DB_HOST" -P "$DB_PORT" -u "$DB_USER" --connect-timeout=10 -e "SELECT 'koneksi plaintext diterima' AS hasil" 2>&1; then
      echo "[INFO] Koneksi plaintext masih diizinkan server"
    else
      echo "[PASS] Koneksi plaintext ditolak server"
    fi
    ;;
  sql)
    run "${2:?isi query}"
    ;;
  *)
    echo "Pemakaian: db-query.sh items | tls | sql \"QUERY\""; exit 2
    ;;
esac
