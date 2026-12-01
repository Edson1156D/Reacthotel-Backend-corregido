#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
BACKUP_DIR="$PROJECT_DIR/backups"
DAILY_DIR="$BACKUP_DIR/daily"
LOG_DIR="$BACKUP_DIR/logs"
LOG_FILE="$LOG_DIR/verify.log"
archive_file=""
temp_dir=""
table_count=0
user_count=0
status=FALLA
detail=""

write_log() {
    local line
    line="$(date '+%Y-%m-%d %H:%M:%S') $*"
    printf '%s\n' "$line" | tee -a "$LOG_FILE"
    if (( $(wc -l < "$LOG_FILE") > 5000 )); then
        tail -n 5000 "$LOG_FILE" > "$LOG_FILE.tmp"
        mv -- "$LOG_FILE.tmp" "$LOG_FILE"
    fi
}

on_error() {
    local code=$?
    detail="linea=${BASH_LINENO[0]:-?} comando=$BASH_COMMAND"
    exit "$code"
}

on_exit() {
    local code=$?
    trap - ERR EXIT
    if [[ -n "$temp_dir" && -d "$temp_dir" ]]; then
        if ! rm -rf -- "$temp_dir"; then
            code=1
            detail="No se pudo eliminar la carpeta temporal: $temp_dir"
        fi
    fi
    if ((code == 0)); then
        status=OK
    fi
    write_log "archivo=${archive_file:-desconocido} tablas=$table_count usuarios=$user_count estado=$status${detail:+ detalle=$detail}"
    exit "$code"
}
trap on_error ERR
trap on_exit EXIT

mkdir -p "$LOG_DIR"
command -v flock >/dev/null 2>&1 || { detail="No se encontro flock."; printf '%s\n' "$detail" >&2; exit 1; }
exec 9>"$LOG_DIR/.maintenance.lock"
if ! flock -n 9; then
    detail="Ya hay otro proceso de mantenimiento en ejecucion."
    exit 1
fi

if (($# > 1)); then
    printf 'Uso: %s [ARCHIVO_BACKUP]\n' "$0" >&2
    exit 2
fi
if (($# == 1)); then
    archive_file="$1"
    if [[ "$archive_file" != /* ]]; then
        archive_file="$PWD/$archive_file"
    fi
else
    [[ -d "$DAILY_DIR" ]] || { detail="No hay backups en $DAILY_DIR"; printf '%s\n' "$detail" >&2; exit 1; }
    archive_file="$(find "$DAILY_DIR" -maxdepth 1 -type f -name 'hotel_*.zip' -printf '%T@ %p\n' | sort -nr | sed -n '1{s/^[^ ]* //;p;}')"
    [[ -n "$archive_file" ]] || { detail="No hay backups en $DAILY_DIR"; printf '%s\n' "$detail" >&2; exit 1; }
fi

[[ -f "$archive_file" ]] || { detail="No se encontro el backup: $archive_file"; printf '%s\n' "$detail" >&2; exit 1; }
checksum_file="$archive_file.sha256"
[[ -f "$checksum_file" ]] || { detail="No se encontro el checksum: $checksum_file"; printf '%s\n' "$detail" >&2; exit 1; }
read -r expected_hash _ < "$checksum_file" || true
[[ "${expected_hash:-}" =~ ^[[:xdigit:]]{64}$ ]] || { detail="El archivo SHA256 no tiene un formato valido: $checksum_file"; printf '%s\n' "$detail" >&2; exit 1; }
actual_hash="$(sha256sum -- "$archive_file" | awk '{print $1}')"
[[ "${actual_hash,,}" == "${expected_hash,,}" ]] || { detail="El checksum SHA256 no coincide para $archive_file"; printf '%s\n' "$detail" >&2; exit 1; }

if [[ -n "${H2_JAR:-}" ]]; then
    H2_JAR_PATH="$H2_JAR"
    [[ -f "$H2_JAR_PATH" ]] || { detail="No se encontro H2_JAR: $H2_JAR_PATH"; printf '%s\n' "$detail" >&2; exit 1; }
else
    H2_REPOSITORY="${HOME}/.m2/repository/com/h2database/h2"
    [[ -d "$H2_REPOSITORY" ]] || { detail="No se encontro el repositorio de H2: $H2_REPOSITORY"; printf '%s\n' "$detail" >&2; exit 1; }
    H2_JAR_PATH="$(find "$H2_REPOSITORY" -type f -name 'h2-*.jar' -print | sort -V | tail -n 1)"
    [[ -n "$H2_JAR_PATH" ]] || { detail="No se encontro ningun h2-*.jar en $H2_REPOSITORY"; printf '%s\n' "$detail" >&2; exit 1; }
fi

temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/hotel-verify.XXXXXX")"
temp_db="$temp_dir/hotel-verify"
temp_url="jdbc:h2:file:$temp_db"
java -cp "$H2_JAR_PATH" org.h2.tools.RunScript \
    -url "$temp_url" \
    -user sa \
    -script "$archive_file" \
    -options compression zip

table_output="$(java -cp "$H2_JAR_PATH" org.h2.tools.Shell \
    -url "$temp_url" \
    -user sa \
    -sql "SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = 'PUBLIC' AND TABLE_TYPE = 'BASE TABLE';")"
mapfile -t table_lines < <(printf '%s\n' "$table_output" | awk '/^[[:space:]]*[0-9]+[[:space:]]*$/ { gsub(/[[:space:]]/, ""); print }')
[[ "${#table_lines[@]}" -eq 1 ]] || { detail="No se pudo leer el numero de tablas desde la salida de H2 Shell."; printf '%s\n' "$detail" >&2; exit 1; }
table_count="${table_lines[0]}"
[[ "$table_count" -eq 7 ]] || { detail="Se esperaban 7 tablas PUBLIC y se encontraron $table_count."; printf '%s\n' "$detail" >&2; exit 1; }

user_output="$(java -cp "$H2_JAR_PATH" org.h2.tools.Shell \
    -url "$temp_url" \
    -user sa \
    -sql 'SELECT COUNT(*) FROM PUBLIC.USUARIOS;')"
mapfile -t user_lines < <(printf '%s\n' "$user_output" | awk '/^[[:space:]]*[0-9]+[[:space:]]*$/ { gsub(/[[:space:]]/, ""); print }')
[[ "${#user_lines[@]}" -eq 1 ]] || { detail="No se pudo leer el numero de usuarios desde la salida de H2 Shell."; printf '%s\n' "$detail" >&2; exit 1; }
user_count="${user_lines[0]}"
[[ "$user_count" -ge 1 ]] || { detail="La tabla USUARIOS no contiene filas."; printf '%s\n' "$detail" >&2; exit 1; }
