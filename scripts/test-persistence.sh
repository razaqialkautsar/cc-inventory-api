#!/usr/bin/env bash
# Uji persistensi data: data yang dibuat sebelum gangguan harus tetap ada sesudahnya.
#
# Pemakaian:
#   bash scripts/test-persistence.sh create [BASE_URL]   # buat item penanda, simpan id-nya
#   ... lakukan gangguan (restart service, reboot EC2, reboot RDS) ...
#   bash scripts/test-persistence.sh verify [BASE_URL]   # cek item penanda masih utuh
#   bash scripts/test-persistence.sh cleanup [BASE_URL]  # hapus item penanda
#
# Id dan isi item penanda disimpan di file .persistence-marker (tidak di-commit).

set -u
ACTION="${1:-}"
BASE_URL="${2:-${BASE_URL:-http://localhost:3000}}"
BASE_URL="${BASE_URL%/}"
MARKER_FILE="${MARKER_FILE:-.persistence-marker}"

now() { date -u '+%Y-%m-%d %H:%M:%S UTC'; }

case "$ACTION" in
  create)
    TAG="persist-$(date -u +%Y%m%d%H%M%S)"
    DATA="{\"name\":\"$TAG\",\"category\":\"uji-persistensi\",\"quantity\":42,\"location\":\"RDS\"}"
    echo "[$(now)] POST /items $DATA"
    RESP="$(curl -s -w '\n%{http_code}' --max-time 15 -H 'Content-Type: application/json' --data "$DATA" "$BASE_URL/items")"
    STATUS="$(printf '%s' "$RESP" | tail -n1)"
    BODY="$(printf '%s' "$RESP" | sed '$d')"
    echo "< $STATUS $BODY"
    ID="$(printf '%s' "$BODY" | grep -o '"id":[0-9]*' | head -n1 | cut -d: -f2)"
    if [ "$STATUS" != "201" ] || [ -z "$ID" ]; then
      echo "[FAIL] Item penanda gagal dibuat"; exit 1
    fi
    printf '%s %s\n' "$ID" "$TAG" > "$MARKER_FILE"
    echo "[OK] Item penanda dibuat: id=$ID name=$TAG (disimpan di $MARKER_FILE)"
    echo "Sekarang lakukan gangguan, lalu jalankan: bash scripts/test-persistence.sh verify $BASE_URL"
    ;;

  verify)
    if [ ! -f "$MARKER_FILE" ]; then echo "Jalankan 'create' dulu ($MARKER_FILE tidak ada)"; exit 1; fi
    read -r ID TAG < "$MARKER_FILE"
    echo "[$(now)] GET /items/$ID (diharapkan name=$TAG)"
    RESP="$(curl -s -w '\n%{http_code}' --max-time 15 "$BASE_URL/items/$ID")"
    STATUS="$(printf '%s' "$RESP" | tail -n1)"
    BODY="$(printf '%s' "$RESP" | sed '$d')"
    echo "< $STATUS $BODY"
    case "$BODY" in
      *"\"name\":\"$TAG\""*"\"quantity\":42"*)
        if [ "$STATUS" = "200" ]; then echo "[PASS] Data masih utuh setelah gangguan"; exit 0; fi ;;
    esac
    echo "[FAIL] Data tidak ditemukan atau berubah"; exit 1
    ;;

  cleanup)
    if [ ! -f "$MARKER_FILE" ]; then echo "Tidak ada item penanda"; exit 0; fi
    read -r ID TAG < "$MARKER_FILE"
    curl -s --max-time 15 -X DELETE "$BASE_URL/items/$ID"; echo
    rm -f "$MARKER_FILE"
    ;;

  *)
    echo "Pemakaian: bash scripts/test-persistence.sh create|verify|cleanup [BASE_URL]"; exit 2
    ;;
esac
