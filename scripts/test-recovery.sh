#!/usr/bin/env bash
# Uji kegagalan dan pemulihan (failure/recovery).
#
#   sudo bash scripts/test-recovery.sh crash
#       Di EC2. Proses Node dimatikan paksa (kill -9), lalu diukur berapa detik
#       sampai systemd menyalakannya lagi dan /health kembali 200.
#
#   bash scripts/test-recovery.sh watch [BASE_URL] [DETIK]
#       Di mana saja. Memantau /health tiap 2 detik selama DETIK (default 600).
#       Dipakai saat reboot RDS atau reboot EC2 untuk merekam down -> pulih.
#
#   sudo bash scripts/test-recovery.sh boot
#       Di EC2, setelah reboot. Menunjukkan service hidup otomatis setelah boot.

set -u
SERVICE="${SERVICE:-inventory-api}"
ACTION="${1:-}"
now() { date -u '+%H:%M:%S'; }

health() { curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$1/health" || true; }

case "$ACTION" in
  crash)
    URL="http://localhost:3000"
    OLD_PID="$(systemctl show -p MainPID --value "$SERVICE")"
    echo "[$(now)] Service $SERVICE aktif, PID $OLD_PID, /health $(health "$URL")"
    if [ -z "$OLD_PID" ] || [ "$OLD_PID" = "0" ]; then echo "Service tidak berjalan"; exit 1; fi
    echo "[$(now)] kill -9 $OLD_PID (simulasi aplikasi crash)"
    kill -9 "$OLD_PID"
    START=$(date +%s)
    DOWN_SEEN=0
    for _ in $(seq 1 60); do
      CODE="$(health "$URL")"
      echo "[$(now)] /health -> ${CODE:-000}"
      [ "$CODE" != "200" ] && DOWN_SEEN=1
      if [ "$CODE" = "200" ] && [ "$DOWN_SEEN" = "1" ]; then break; fi
      sleep 1
    done
    NEW_PID="$(systemctl show -p MainPID --value "$SERVICE")"
    ELAPSED=$(( $(date +%s) - START ))
    echo
    systemctl status "$SERVICE" --no-pager | head -n 5
    echo
    echo "Log service 1 menit terakhir:"
    journalctl -u "$SERVICE" --since "-1min" --no-pager | tail -n 8
    echo
    if [ "$(health "$URL")" = "200" ] && [ "$NEW_PID" != "$OLD_PID" ]; then
      echo "[PASS] Pulih otomatis dalam ${ELAPSED} detik (PID $OLD_PID -> $NEW_PID)"
    else
      echo "[FAIL] Service belum pulih setelah ${ELAPSED} detik"; exit 1
    fi
    ;;

  watch)
    URL="${2:-${BASE_URL:-http://localhost:3000}}"; URL="${URL%/}"
    DURATION="${3:-600}"
    END=$(( $(date +%s) + DURATION ))
    echo "Memantau $URL/health tiap 2 detik selama ${DURATION} detik (Ctrl+C untuk berhenti)"
    LAST=""
    while [ "$(date +%s)" -lt "$END" ]; do
      BODY="$(curl -s -w ' [%{http_code}]' --max-time 3 "$URL/health" || true)"
      [ -z "$BODY" ] && BODY="(tidak ada respons) [000]"
      CODE="${BODY##*[}"; CODE="${CODE%]}"
      MARK=""
      if [ -n "$LAST" ] && [ "$CODE" != "$LAST" ]; then MARK="  <-- berubah"; fi
      echo "[$(now)] $BODY$MARK"
      LAST="$CODE"
      sleep 2
    done
    ;;

  boot)
    echo "Boot terakhir : $(uptime -s)"
    echo "Uptime        : $(uptime -p)"
    echo "Enabled       : $(systemctl is-enabled "$SERVICE")"
    echo "Active        : $(systemctl is-active "$SERVICE")"
    echo
    echo "Log service sejak boot:"
    journalctl -u "$SERVICE" -b --no-pager | head -n 10
    echo
    CODE="$(health http://localhost:3000)"
    echo "/health -> $CODE"
    if [ "$CODE" = "200" ]; then echo "[PASS] Service hidup otomatis setelah reboot"; else echo "[FAIL]"; exit 1; fi
    ;;

  *)
    echo "Pemakaian: test-recovery.sh crash | watch [BASE_URL] [DETIK] | boot"; exit 2
    ;;
esac
