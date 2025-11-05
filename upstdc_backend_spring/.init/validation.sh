#!/usr/bin/env bash
set -euo pipefail
# Validation: build, start app with dev profile, probe /actuator/health, stop cleanly
WS="/home/kavia/workspace/code-generation/uttar-pradesh-tourism-infrastructure-monitoring-system-219157-219166/upstdc_backend_spring"
cd "$WS"
# build (skip tests)
mvn -DskipTests -B -q package || { echo "build failed" >&2; exit 9; }
# find runnable jar
if [ -f "$WS/.runnable_jar" ]; then
  JAR=$(cut -d'=' -f2- < "$WS/.runnable_jar" || true)
else
  JAR=""
  for f in target/*.jar; do
    [ -f "$f" ] || continue
    if command -v jar >/dev/null 2>&1; then
      if jar tf "$f" 2>/dev/null | grep -q 'BOOT-INF/'; then JAR="$f"; break; fi
    else
      if unzip -l "$f" 2>/dev/null | grep -q 'BOOT-INF/'; then JAR="$f"; break; fi
    fi
  done
fi
[ -n "${JAR:-}" ] || { echo "runnable jar not found" >&2; exit 10; }
PORT=8080
# robust port check: look for :PORT at end allowing IPv4/IPv6 formats
if ss -ltn 2>/dev/null | awk '{print $4}' | grep -Eq ":${PORT}$|\:${PORT}\]$"; then echo "port $PORT in use" >&2; exit 11; fi
LOG=/tmp/upstdc_app.log
: > "$LOG" || true
cleanup() {
  if [ -n "${APP_PID:-}" ] && ps -p "$APP_PID" >/dev/null 2>&1; then
    PGID=$(ps -o pgid= -p "$APP_PID" | tr -d ' ' || true)
    if echo "$PGID" | grep -Eq '^[0-9]+$'; then
      kill -TERM -"$PGID" >/dev/null 2>&1 || true
      sleep 2
      kill -KILL -"$PGID" >/dev/null 2>&1 || true
    else
      kill -TERM "$APP_PID" >/dev/null 2>&1 || true
    fi
  fi
}
trap cleanup EXIT
# start app in background with constrained heap and dev profile
nohup java -Xmx512m -Dspring.profiles.active=dev -jar "$JAR" >"$LOG" 2>&1 &
APP_PID=$!
# wait for health
MAX=60; i=0; OK=0
while [ $i -lt $MAX ]; do
  sleep 1; i=$((i+1))
  HTTP_CODE=$(curl -sS -o /tmp/health_body -w "%{http_code}" --max-time 3 "http://localhost:$PORT/actuator/health" || true)
  if [ "$HTTP_CODE" = "200" ]; then
    if python3 - <<'PY' >/dev/null 2>&1
import sys,json
try:
  d=json.load(open('/tmp/health_body'))
  sys.exit(0 if d.get('status')=='UP' else 1)
except Exception:
  sys.exit(2)
PY
    then OK=1; break
    fi
  fi
done
if [ $OK -ne 1 ]; then
  echo "validation failed: health endpoint not UP" >&2
  echo "--- app log (last 200 lines) ---" >&2; tail -n 200 "$LOG" >&2 || true
  exit 12
fi
# success: remove trap and cleanup
trap - EXIT
cleanup
echo "app_log=$LOG"
