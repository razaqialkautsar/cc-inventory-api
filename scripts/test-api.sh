#!/usr/bin/env bash
# Uji fungsional semua endpoint Inventory API.
# Pemakaian: bash scripts/test-api.sh [BASE_URL]
#   BASE_URL default http://localhost:3000
# Hasil: setiap request dan respons dicetak, ringkasan PASS/FAIL di akhir.
# Exit code 0 kalau semua lulus.

set -u
BASE_URL="${1:-${BASE_URL:-http://localhost:3000}}"
BASE_URL="${BASE_URL%/}"
PASS=0
FAIL=0
BODY_FILE="$(mktemp)"
trap 'rm -f "$BODY_FILE"' EXIT

# req METHOD PATH [JSON_BODY]  -> isi $STATUS dan $BODY
req() {
  local method="$1" path="$2" data="${3:-}"
  local args=(-s -o "$BODY_FILE" -w '%{http_code}' -X "$method" --max-time 15)
  if [ -n "$data" ]; then
    args+=(-H 'Content-Type: application/json' --data "$data")
  fi
  STATUS="$(curl "${args[@]}" "$BASE_URL$path")" || STATUS="000"
  BODY="$(cat "$BODY_FILE")"
  echo
  echo "> $method $path${data:+  $data}"
  echo "< $STATUS $BODY"
}

check() {
  local label="$1" ok="$2"
  if [ "$ok" = "1" ]; then
    PASS=$((PASS + 1)); echo "  [PASS] $label"
  else
    FAIL=$((FAIL + 1)); echo "  [FAIL] $label"
  fi
}

is() { [ "$1" = "$2" ] && echo 1 || echo 0; }
has() { case "$1" in *"$2"*) echo 1 ;; *) echo 0 ;; esac; }

echo "== Uji fungsional Inventory API =="
echo "Target : $BASE_URL"
echo "Waktu  : $(date -u '+%Y-%m-%d %H:%M:%S UTC')"

echo; echo "-- Health check --"
req GET /health
check "GET /health -> 200 dan db connected" "$(( $(is "$STATUS" 200) & $(has "$BODY" '"db":"connected"') ))"

echo; echo "-- CRUD --"
req POST /items '{"name":"Multimeter Digital","category":"elektronik","quantity":5,"location":"Lab 2"}'
check "POST /items -> 201" "$(is "$STATUS" 201)"
ID="$(printf '%s' "$BODY" | grep -o '"id":[0-9]*' | head -n1 | cut -d: -f2)"
if [ -z "$ID" ]; then
  echo "  Tidak dapat id dari respons POST, uji berikutnya dihentikan."
  echo; echo "== Hasil: $PASS PASS, $((FAIL + 1)) FAIL =="
  exit 1
fi
echo "  id baru: $ID"

req GET /items
check "GET /items -> 200 dan memuat item baru" "$(( $(is "$STATUS" 200) & $(has "$BODY" "\"id\":$ID,") ))"

req GET "/items/$ID"
check "GET /items/$ID -> 200" "$(( $(is "$STATUS" 200) & $(has "$BODY" '"name":"Multimeter Digital"') ))"

req PUT "/items/$ID" '{"quantity":7,"location":"Gudang"}'
check "PUT /items/$ID -> 200 dan quantity berubah" "$(( $(is "$STATUS" 200) & $(has "$BODY" '"quantity":7') ))"
check "PUT parsial: name tetap" "$(has "$BODY" '"name":"Multimeter Digital"')"

req DELETE "/items/$ID"
check "DELETE /items/$ID -> 200" "$(is "$STATUS" 200)"

req GET "/items/$ID"
check "GET item yang sudah dihapus -> 404" "$(is "$STATUS" 404)"

echo; echo "-- Validasi input dan error handling --"
req POST /items '{"category":"elektronik"}'
check "POST tanpa name -> 400" "$(is "$STATUS" 400)"

req POST /items '{"name":"Kabel","quantity":-3}'
check "POST quantity negatif -> 400" "$(is "$STATUS" 400)"

req POST /items '{"name":"Kabel","quantity":"banyak"}'
check "POST quantity bukan angka -> 400" "$(is "$STATUS" 400)"

LONG_NAME="$(printf 'x%.0s' $(seq 1 101))"
req POST /items "{\"name\":\"$LONG_NAME\"}"
check "POST name lebih dari 100 karakter -> 400" "$(is "$STATUS" 400)"

req POST /items '{"name": "rusak"'
check "POST JSON rusak -> 400 JSON (tanpa stack trace)" "$(( $(is "$STATUS" 400) & $(has "$BODY" 'body JSON tidak valid') ))"

req GET /items/abc
check "GET /items/abc -> 400" "$(is "$STATUS" 400)"

req GET "/items/1%20OR%201=1"
check "GET /items/1 OR 1=1 (SQL injection) -> 400" "$(is "$STATUS" 400)"

req GET /items/2147483000
check "GET id yang tidak ada -> 404" "$(is "$STATUS" 404)"

req PUT /items/2147483000 '{"quantity":1}'
check "PUT id yang tidak ada -> 404" "$(is "$STATUS" 404)"

req PUT "/items/1" '{}'
check "PUT tanpa field -> 400" "$(is "$STATUS" 400)"

req DELETE /items/2147483000
check "DELETE id yang tidak ada -> 404" "$(is "$STATUS" 404)"

req GET /tidak-ada
check "Endpoint tidak dikenal -> 404 JSON" "$(( $(is "$STATUS" 404) & $(has "$BODY" 'endpoint tidak ditemukan') ))"

echo
echo "== Hasil: $PASS PASS, $FAIL FAIL =="
[ "$FAIL" -eq 0 ]
