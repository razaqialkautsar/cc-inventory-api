#!/usr/bin/env bash
# Uji keamanan dari LUAR AWS (laptop developer), dijalankan dari root repo.
#
# Pemakaian:
#   bash scripts/test-security.sh <BASE_URL> <RDS_ENDPOINT>
#   contoh: bash scripts/test-security.sh http://54.1.2.3:3000 inventory-db.xxxx.us-east-1.rds.amazonaws.com
#
# Yang dicek:
#   1. API publik bisa diakses di port 3000
#   2. Endpoint RDS hanya resolve ke IP privat VPC
#   3. Port 3306 RDS tidak bisa dibuka dari internet
#   4. Port 22 (SSH) dan 3306 di EC2 tertutup dari internet
#   5. Header keamanan ada, X-Powered-By tidak ada
#   6. Respons error tidak membocorkan detail internal
#   7. Repo dan riwayat Git bebas kredensial
# Butuh: curl, node, git.

set -u
BASE_URL="${1:-}"
RDS_ENDPOINT="${2:-}"
if [ -z "$BASE_URL" ] || [ -z "$RDS_ENDPOINT" ]; then
  echo "Pemakaian: bash scripts/test-security.sh <BASE_URL> <RDS_ENDPOINT>"; exit 2
fi
BASE_URL="${BASE_URL%/}"
EC2_HOST="$(printf '%s' "$BASE_URL" | sed -E 's#^[a-z]+://##; s#[:/].*$##')"
PASS=0
FAIL=0

check() {
  if [ "$2" = "1" ]; then PASS=$((PASS + 1)); echo "  [PASS] $1"; else FAIL=$((FAIL + 1)); echo "  [FAIL] $1"; fi
}

# tcp_probe HOST PORT -> "open" atau "closed (alasan)"; timeout 5 detik
tcp_probe() {
  node -e '
    const s = require("net").connect({ host: process.argv[1], port: Number(process.argv[2]) });
    s.setTimeout(5000);
    s.on("connect", () => { console.log("open"); s.destroy(); });
    s.on("timeout", () => { console.log("closed (timeout)"); s.destroy(); });
    s.on("error", (e) => console.log("closed (" + e.code + ")"));
  ' "$1" "$2"
}

echo "== Uji keamanan Inventory API =="
echo "API   : $BASE_URL"
echo "RDS   : $RDS_ENDPOINT"
echo "Waktu : $(date -u '+%Y-%m-%d %H:%M:%S UTC')"

echo; echo "-- 1. API publik --"
STATUS="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$BASE_URL/health")"
echo "  GET /health -> $STATUS"
check "API bisa diakses dari internet di port 3000" "$([ "$STATUS" = 200 ] && echo 1 || echo 0)"

echo; echo "-- 2. DNS endpoint RDS --"
RDS_IP="$(node -e 'require("dns").lookup(process.argv[1], (e, a) => console.log(e ? "gagal" : a))' "$RDS_ENDPOINT")"
echo "  $RDS_ENDPOINT -> $RDS_IP"
check "Endpoint RDS resolve ke IP privat 10.0.0.0/16" "$(case "$RDS_IP" in 10.0.*) echo 1 ;; *) echo 0 ;; esac)"

echo; echo "-- 3-4. Port dari internet --"
R="$(tcp_probe "$RDS_ENDPOINT" 3306)"; echo "  $RDS_ENDPOINT:3306 -> $R"
check "RDS port 3306 tidak bisa diakses dari internet" "$(case "$R" in closed*) echo 1 ;; *) echo 0 ;; esac)"
R="$(tcp_probe "$EC2_HOST" 3306)"; echo "  $EC2_HOST:3306 -> $R"
check "EC2 port 3306 tertutup" "$(case "$R" in closed*) echo 1 ;; *) echo 0 ;; esac)"
R="$(tcp_probe "$EC2_HOST" 22)"; echo "  $EC2_HOST:22 -> $R"
check "EC2 port 22 (SSH) tertutup, akses admin lewat Session Manager" "$(case "$R" in closed*) echo 1 ;; *) echo 0 ;; esac)"

echo; echo "-- 5. Header HTTP --"
HEADERS="$(curl -s -D - -o /dev/null --max-time 10 "$BASE_URL/items" | tr -d '\r')"
printf '%s\n' "$HEADERS" | sed 's/^/  /'
check "Tidak ada header X-Powered-By" "$(printf '%s' "$HEADERS" | grep -qi '^x-powered-by' && echo 0 || echo 1)"
check "Ada X-Content-Type-Options: nosniff" "$(printf '%s' "$HEADERS" | grep -qi '^x-content-type-options: nosniff' && echo 1 || echo 0)"

echo; echo "-- 6. Kebocoran detail error --"
LEAK_PATTERN='SyntaxError|at [A-Za-z_.]+ \(|node_modules|ER_[A-Z_]+|sqlMessage|ECONNREFUSED|ETIMEDOUT|inventory-db\.|admin@'
for CASE in "POST|/items|{\"name\": \"rusak\"" "GET|/items/abc|" "GET|/items/1%27%20OR%20%271%27=%271|" "POST|/items|{\"name\":123}"; do
  IFS='|' read -r M P D <<< "$CASE"
  if [ -n "$D" ]; then
    B="$(curl -s --max-time 10 -X "$M" -H 'Content-Type: application/json' --data "$D" "$BASE_URL$P")"
  else
    B="$(curl -s --max-time 10 -X "$M" "$BASE_URL$P")"
  fi
  echo "  $M $P ${D:+$D }-> $B"
  check "Respons tidak membocorkan detail internal ($M $P)" "$(printf '%s' "$B" | grep -Eq "$LEAK_PATTERN" && echo 0 || echo 1)"
done

echo; echo "-- 7. Kredensial di repo --"
# DB_PASSWORD= diikuti nilai literal (bukan $VAR); placeholder contoh di .env.example lama dikecualikan
SECRET_PATTERN='AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|aws_secret_access_key|aws_session_token|BEGIN [A-Z ]*PRIVATE KEY|DB_PASSWORD=[A-Za-z0-9]'
ALLOWED='DB_PASSWORD=ganti_dengan_password_rds'
TRACKED="$(git ls-files)"
check ".env tidak ada di Git" "$(printf '%s\n' "$TRACKED" | grep -qx '.env' && echo 0 || echo 1)"
check "Tidak ada file .pem/.ppk di Git" "$(printf '%s\n' "$TRACKED" | grep -Eq '\.(pem|ppk)$' && echo 0 || echo 1)"
HITS="$(git grep -nIE "$SECRET_PATTERN" -- . ':!scripts/test-security.sh' | grep -v "$ALLOWED" || true)"
[ -n "$HITS" ] && printf '%s\n' "$HITS" | sed 's/^/  /'
check "Tidak ada kredensial di file yang di-commit" "$([ -z "$HITS" ] && echo 1 || echo 0)"
HIST="$(git log -p --all -- . ':!scripts/test-security.sh' | grep -E "^\+.*($SECRET_PATTERN)" | grep -v "$ALLOWED" || true)"
[ -n "$HIST" ] && printf '%s\n' "$HIST" | sed 's/^/  /'
check "Tidak ada kredensial di seluruh riwayat commit" "$([ -z "$HIST" ] && echo 1 || echo 0)"

echo
echo "== Hasil: $PASS PASS, $FAIL FAIL =="
[ "$FAIL" -eq 0 ]
