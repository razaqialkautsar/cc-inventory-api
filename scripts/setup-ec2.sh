#!/usr/bin/env bash
# Setup Inventory API di EC2 Amazon Linux 2023 sebagai service systemd.
# Jalankan lewat Session Manager:
#   sudo dnf install -y git
#   git clone https://github.com/razaqialkautsar/cc-inventory-api.git ~/cc-inventory-api
#   sudo bash ~/cc-inventory-api/scripts/setup-ec2.sh
#
# Bisa dijalankan ulang untuk update kode (git pull + restart).
# Konfigurasi DB hanya ditanya sekali; untuk mengganti: sudo RECONFIGURE=1 bash setup-ec2.sh
# Non-interaktif (misalnya lewat SSM Run Command): isi DB_HOST, DB_USER, DB_PASSWORD di environment.
#
# Yang dilakukan:
#   1. Install nodejs, git, mariadb105 (client mysql)
#   2. Buat user sistem "inventory" tanpa shell untuk menjalankan aplikasi
#   3. Clone/update kode ke /opt/inventory-api, npm ci tanpa devDependencies
#   4. Unduh CA bundle RDS untuk koneksi TLS
#   5. Minta endpoint dan password RDS, tes koneksi, simpan di /etc/inventory-api (chmod 600)
#   6. Pasang dan nyalakan service systemd inventory-api, lalu cek /health

set -euo pipefail
# SSM Run Command berjalan tanpa HOME; git butuh HOME untuk config
export HOME="${HOME:-/root}"

REPO_URL="${REPO_URL:-https://github.com/razaqialkautsar/cc-inventory-api.git}"
BRANCH="${BRANCH:-main}"
APP_DIR=/opt/inventory-api
CONF_DIR=/etc/inventory-api
ENV_FILE="$CONF_DIR/inventory-api.env"
CA_FILE="$CONF_DIR/rds-ca-bundle.pem"
CA_URL="${CA_URL:-https://truststore.pki.rds.amazonaws.com/us-east-1/us-east-1-bundle.pem}"
SERVICE=inventory-api
APP_USER=inventory

step() { echo; echo "==> $*"; }

if [ "$(id -u)" -ne 0 ]; then echo "Jalankan dengan sudo"; exit 1; fi

step "1/6 Install paket"
dnf install -y -q nodejs git mariadb105
echo "node $(node -v), npm $(npm -v), $(mysql --version)"

step "2/6 User sistem $APP_USER"
if id "$APP_USER" >/dev/null 2>&1; then
  echo "User $APP_USER sudah ada"
else
  useradd --system --home-dir "$APP_DIR" --no-create-home --shell /sbin/nologin "$APP_USER"
  echo "User $APP_USER dibuat (tanpa shell login)"
fi

step "3/6 Kode aplikasi di $APP_DIR"
if [ -d "$APP_DIR/.git" ]; then
  git config --global --add safe.directory "$APP_DIR"
  git -C "$APP_DIR" fetch --quiet origin "$BRANCH"
  git -C "$APP_DIR" reset --quiet --hard "origin/$BRANCH"
else
  git clone --quiet --branch "$BRANCH" "$REPO_URL" "$APP_DIR"
fi
echo "Commit: $(git -C "$APP_DIR" log -1 --format='%h %s')"
(cd "$APP_DIR" && npm ci --omit=dev --no-audit --no-fund --loglevel=error)
chown -R root:root "$APP_DIR"
chmod -R go-w "$APP_DIR"

step "4/6 CA bundle RDS"
mkdir -p "$CONF_DIR"
chmod 755 "$CONF_DIR"
curl -fsSL "$CA_URL" -o "$CA_FILE"
chmod 644 "$CA_FILE"
echo "$(grep -c 'BEGIN CERTIFICATE' "$CA_FILE") sertifikat di $CA_FILE"

step "5/6 Konfigurasi database"
if [ -f "$ENV_FILE" ] && [ "${RECONFIGURE:-0}" != "1" ]; then
  echo "Pakai konfigurasi yang sudah ada di $ENV_FILE (RECONFIGURE=1 untuk mengganti)"
else
  # Mode non-interaktif: DB_HOST, DB_USER, DB_PASSWORD boleh diisi lewat environment
  if [ -z "${DB_HOST:-}" ]; then
    read -rp "Endpoint RDS (contoh inventory-db.xxxx.us-east-1.rds.amazonaws.com): " DB_HOST
  fi
  if [ -z "${DB_USER:-}" ]; then
    read -rp "User DB [admin]: " DB_USER
  fi
  DB_USER="${DB_USER:-admin}"
  if [ -z "${DB_PASSWORD:-}" ]; then
    read -rsp "Password DB (tidak ditampilkan): " DB_PASSWORD
    echo
  fi
  DB_NAME="${DB_NAME:-inventorydb}"

  echo "Tes koneksi TLS ke RDS..."
  MYSQL_PWD="$DB_PASSWORD" mysql --ssl --ssl-ca="$CA_FILE" --ssl-verify-server-cert \
    -h "$DB_HOST" -u "$DB_USER" --connect-timeout=10 \
    -e "CREATE DATABASE IF NOT EXISTS \`$DB_NAME\`; SELECT VERSION() AS mysql_version;"

  # Escape \ dan " supaya aman di EnvironmentFile systemd
  ESC_PW="${DB_PASSWORD//\\/\\\\}"
  ESC_PW="${ESC_PW//\"/\\\"}"
  umask 077
  cat > "$ENV_FILE" <<EOF
PORT=3000
DB_HOST=$DB_HOST
DB_PORT=3306
DB_USER=$DB_USER
DB_PASSWORD="$ESC_PW"
DB_NAME=$DB_NAME
DB_SSL_CA=$CA_FILE
EOF
  umask 022
  unset DB_PASSWORD ESC_PW
  chown root:root "$ENV_FILE"
  chmod 600 "$ENV_FILE"
  echo "Tersimpan di $ENV_FILE (root, 600)"
fi

step "6/6 Service systemd $SERVICE"
install -m 644 "$APP_DIR/deploy/inventory-api.service" "/etc/systemd/system/$SERVICE.service"
systemctl daemon-reload
systemctl enable --quiet "$SERVICE"
systemctl restart "$SERVICE"

for _ in $(seq 1 20); do
  if curl -fs --max-time 2 http://localhost:3000/health >/dev/null; then break; fi
  sleep 1
done
systemctl status "$SERVICE" --no-pager | head -n 5
echo
echo "GET /health -> $(curl -s --max-time 3 http://localhost:3000/health || echo 'belum merespons')"
echo
echo "Selesai. Log: sudo journalctl -u $SERVICE -f"
