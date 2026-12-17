#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLUTTER=/opt/flutter/bin/flutter
PKG=com.example.hevywork
APK="$ROOT/build/app/outputs/flutter-apk/app-debug.apk"
SHOTS="$ROOT/docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/screenshots/notificaciones"
LOGS="$ROOT/build/e2e-logs"
DEVICE="${1:-$(adb devices -l | awk '/device product:/{print $1; exit}')}"

mkdir -p "$SHOTS" "$LOGS"

adb_s() { adb -s "$DEVICE" "$@"; }

if [[ -z "$DEVICE" ]]; then
  echo 'No hay device ADB conectado' >&2
  exit 1
fi

echo "Device: $(adb_s shell getprop ro.product.model) / Android $(adb_s shell getprop ro.build.version.release) (API $(adb_s shell getprop ro.build.version.sdk))"

for CASE in 1 2 3 4; do
  echo "=== Caso $CASE ==="
  adb_s uninstall "$PKG" >/dev/null 2>&1 || true
  adb_s install -r "$APK" >/dev/null
  adb_s shell appops set "$PKG" SCHEDULE_EXACT_ALARM allow
  if [[ "$CASE" == 3 ]]; then
    adb_s shell pm revoke "$PKG" android.permission.POST_NOTIFICATIONS
  else
    adb_s shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS
  fi

  LOG="$LOGS/notifications_caso$CASE.log"
  "$FLUTTER" drive \
    --profile \
    --target=integration_test/notifications_e2e_test.dart \
    --driver=test_driver/integration_test.dart \
    -d "$DEVICE" \
    --dart-define=e2eCase="$CASE" \
    --dart-define=e2ePauseMs=16000 \
    >"$LOG" 2>&1 &
  PID=$!

  RUNNING=0
  for _ in $(seq 1 1200); do
    if grep -q "E2E Notifications - physical device Caso $CASE" "$LOG" 2>/dev/null; then
      RUNNING=1
      break
    fi
    if ! kill -0 "$PID" 2>/dev/null; then break; fi
    sleep 0.5
  done

  SHOT="$SHOTS/caso$CASE-panel.png"
  if [[ "$RUNNING" == 1 ]]; then
    sleep 7
    adb_s shell cmd statusbar expand-notifications >/dev/null 2>&1 || true
    sleep 1
    adb_s exec-out screencap -p >"$SHOT" 2>/dev/null || true

    if [[ "$CASE" != 3 ]]; then
      adb_s shell uiautomator dump /sdcard/window.xml >/dev/null 2>&1 || true
      adb_s shell cat /sdcard/window.xml >"$LOGS/window_caso$CASE.xml" 2>/dev/null || true
      TAP_XY="$(python3 - "$LOGS/window_caso$CASE.xml" <<'PY'
import re
import sys

xml = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
keys = ('Descanso terminado', 'Ajustes guardados', 'Reanuda tu sesión')
for match in re.finditer(r'<node\b[^>]*>', xml):
    tag = match.group(0)
    if not any(key in tag for key in keys):
        continue
    bounds = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if bounds:
        x1, y1, x2, y2 = (int(v) for v in bounds.groups())
        print(f'{x1 + min(240, (x2 - x1) // 2)} {(y1 + y2) // 2}')
        break
PY
)"
      if [[ -n "$TAP_XY" ]]; then
        echo "Tap real del SO en caso $CASE: $TAP_XY"
        adb_s shell input tap $TAP_XY >/dev/null 2>&1 || true
      else
        echo "Caso $CASE: no se encontró el nodo de la notificación para el tap" >&2
      fi
    fi
    adb_s shell cmd statusbar collapse >/dev/null 2>&1 || true
  fi

  if ! wait "$PID"; then
    echo "Caso $CASE FALLÓ — ver $LOG" >&2
    tail -40 "$LOG" >&2
    exit 1
  fi

  if [[ ! -s "$SHOT" ]]; then
    echo "Caso $CASE: no se capturó screenshot en $SHOT" >&2
    exit 1
  fi
  echo "Caso $CASE OK — $SHOT ($(stat -c%s "$SHOT") bytes)"
done

echo '4/4 casos E2E pasaron en device físico'
