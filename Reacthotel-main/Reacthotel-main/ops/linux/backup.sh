#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
DB_FILE="$PROJECT_DIR/hotel-backend/data/hotel"
BACKUP_DIR="$PROJECT_DIR/backups"
DAILY_DIR="$BACKUP_DIR/daily"
WEEKLY_DIR="$BACKUP_DIR/weekly"
LOG_DIR="$BACKUP_DIR/logs"
LOG_FILE="$LOG_DIR/backup.log"
KEEP_DAILY=7
KEEP_WEEKLY=4

mkdir -p "$DAILY_DIR" "$WEEKLY_DIR" "$LOG_DIR"

write_log() {
    local line
    line="$(date '+%Y-%m-%d %H:%M:%S') $*"
    printf '%s\n' "$line" | tee -a "$LOG_FILE"
    if (( $(wc -l < "$LOG_FILE") > 5000 )); then
        tail -n 5000 "$LOG_FILE" > "$LOG_FILE.tmp"
        mv -- "$LOG_FILE.tmp" "$LOG_FILE"
    fi
}

fail() {
    local message="$1"
    write_log "archivo=${archive_name:-desconocido} tamano=${archive_size:-0} estado=ERROR detalle=$message"
    printf '%s\n' "$message" >&2
    exit 1
}

on_error() {
    local code=$?
    trap - ERR
    write_log "archivo=${archive_name:-desconocido} tamano=${archive_size:-0} estado=ERROR linea=${BASH_LINENO[0]:-?} comando=$BASH_COMMAND"
    exit "$code"
}
trap on_error ERR

exec 9>"$LOG_DIR/.maintenance.lock"
command -v flock >/dev/null 2>&1 || fail "No se encontro flock."
if ! flock -n 9; then
    write_log "estado=ERROR detalle=Ya hay otro proceso de mantenimiento en ejecucion."
    exit 1
fi

if [[ -n "${H2_JAR:-}" ]]; then
    H2_JAR_PATH="$H2_JAR"
    [[ -f "$H2_JAR_PATH" ]] || fail "No se encontro H2_JAR: $H2_JAR_PATH"
else
    H2_REPOSITORY="${HOME}/.m2/repository/com/h2database/h2"
    [[ -d "$H2_REPOSITORY" ]] || fail "No se encontro el repositorio de H2: $H2_REPOSITORY"
    H2_JAR_PATH="$(find "$H2_REPOSITORY" -type f -name 'h2-*.jar' -print | sort -V | tail -n 1)"
    [[ -n "$H2_JAR_PATH" ]] || fail "No se encontro ningun h2-*.jar en $H2_REPOSITORY"
fi

archive_name="hotel_$(date '+%Y%m%d_%H%M%S').zip"
archive_file="$DAILY_DIR/$archive_name"
partial_file="$archive_file.partial"
archive_size=0

[[ -f "${DB_FILE}.mv.db" ]] || fail "No se encontro la base de datos: ${DB_FILE}.mv.db"
rm -f -- "$partial_file"
java -cp "$H2_JAR_PATH" org.h2.tools.Script \
    -url "jdbc:h2:file:${DB_FILE};AUTO_SERVER=TRUE" \
    -user sa \
    -script "$partial_file" \
    -options compression zip
[[ -s "$partial_file" ]] || fail "H2 no genero un archivo de backup valido."

mv -- "$partial_file" "$archive_file"
archive_hash="$(sha256sum -- "$archive_file" | awk '{print $1}')"
printf '%s  %s\n' "$archive_hash" "$archive_name" > "$archive_file.sha256"
archive_size="$(wc -c < "$archive_file" | tr -d ' ')"

if [[ "$(date '+%w')" == 0 ]]; then
    cp -- "$archive_file" "$WEEKLY_DIR/$archive_name"
    cp -- "$archive_file.sha256" "$WEEKLY_DIR/$archive_name.sha256"
fi

rotate_archives() {
    local directory="$1"
    local keep="$2"
    local old_archive
    while IFS= read -r old_archive; do
        [[ -n "$old_archive" ]] || continue
        rm -f -- "$old_archive" "$old_archive.sha256"
    done < <(
        find "$directory" -maxdepth 1 -type f -name 'hotel_*.zip' -printf '%T@ %p\n' |
            sort -nr |
            awk -v keep="$keep" 'NR > keep { sub(/^[^ ]+ /, ""); print }'
    )
}
rotate_archives "$DAILY_DIR" "$KEEP_DAILY"
rotate_archives "$WEEKLY_DIR" "$KEEP_WEEKLY"

write_log "archivo=$archive_name tamano=$archive_size estado=OK"
