#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
LOG_DIR="$PROJECT_DIR/backups/logs"
LOG_FILE="$LOG_DIR/health.log"
URL="${HEALTHCHECK_URL:-http://localhost:8083/v3/api-docs}"

mkdir -p "$LOG_DIR"

write_log() {
    local line
    line="$(date '+%Y-%m-%d %H:%M:%S') $*"
    printf '%s\n' "$line" | tee -a "$LOG_FILE"
    if (( $(wc -l < "$LOG_FILE") > 2000 )); then
        tail -n 2000 "$LOG_FILE" > "$LOG_FILE.tmp"
        mv -- "$LOG_FILE.tmp" "$LOG_FILE"
    fi
}

exec 9>"$LOG_DIR/.healthcheck.lock"
if ! command -v flock >/dev/null 2>&1; then
    write_log "estado=FALLA motivo=No se encontro flock."
    exit 1
fi
if ! flock -n 9; then
    write_log "estado=FALLA motivo=Ya hay un health check en ejecucion."
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    write_log "estado=FALLA motivo=No se encontro curl."
    exit 1
fi

if http_status="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 "$URL")"; then
    if [[ "$http_status" == 200 ]]; then
        write_log "estado=OK"
    else
        write_log "estado=FALLA motivo=HTTP $http_status"
        exit 1
    fi
else
    curl_status=$?
    write_log "estado=FALLA motivo=Error de solicitud curl=$curl_status"
    exit "$curl_status"
fi
