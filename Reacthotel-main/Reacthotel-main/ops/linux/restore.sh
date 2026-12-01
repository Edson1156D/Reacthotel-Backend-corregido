#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
DB_FILE="$PROJECT_DIR/hotel-backend/data/hotel"
BACKUP_DIR="$PROJECT_DIR/backups"
LOG_DIR="$BACKUP_DIR/logs"
LOG_FILE="$LOG_DIR/restore.log"
restore_status=ERROR
detail=""

mkdir -p "$LOG_DIR" "$BACKUP_DIR"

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
    trap - ERR
    detail="linea=${BASH_LINENO[0]:-?} comando=$BASH_COMMAND"
    exit "$code"
}
trap on_error ERR

on_exit() {
    local code=$?
    trap - ERR EXIT
    if ((code == 0)); then
        restore_status=OK
    fi
    write_log "archivo=${backup_file:-desconocido} estado=$restore_status${detail:+ detalle=$detail}"
    exit "$code"
}
trap on_exit EXIT

fail() {
    detail="$1"
    printf '%s\n' "$detail" >&2
    exit 1
}

if (($# < 1 || $# > 2)) || [[ "${2:-}" != "" && "${2:-}" != "--yes" ]]; then
    printf 'Uso: %s ARCHIVO_BACKUP [--yes]\n' "$0" >&2
    exit 2
fi
backup_file="$1"
skip_confirmation="${2:-}"
if [[ "$backup_file" != /* ]]; then
    backup_file="$PWD/$backup_file"
fi

exec 9>"$LOG_DIR/.maintenance.lock"
command -v flock >/dev/null 2>&1 || fail "No se encontro flock."
if ! flock -n 9; then
    fail "Ya hay otro proceso de mantenimiento en ejecucion."
fi

command -v ss >/dev/null 2>&1 || fail "Se requiere ss para comprobar el puerto 8083."
listening="$(ss -H -ltn 'sport = :8083')"
[[ -z "$listening" ]] || fail "La aplicacion esta encendida en el puerto 8083. Detenla antes de restaurar."
[[ -f "$backup_file" ]] || fail "No se encontro el backup: $backup_file"

checksum_file="$backup_file.sha256"
if [[ -f "$checksum_file" ]]; then
    read -r expected_hash _ < "$checksum_file" || true
    [[ "${expected_hash:-}" =~ ^[[:xdigit:]]{64}$ ]] || fail "El archivo SHA256 no tiene un formato valido: $checksum_file"
    actual_hash="$(sha256sum -- "$backup_file" | awk '{print $1}')"
    [[ "${actual_hash,,}" == "${expected_hash,,}" ]] || fail "El checksum SHA256 no coincide para $backup_file"
fi

if [[ "$skip_confirmation" != "--yes" ]]; then
    printf 'Escribe RESTAURAR para continuar: '
    IFS= read -r confirmation || confirmation=""
    [[ "$confirmation" == "RESTAURAR" ]] || fail "Restauracion cancelada."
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

database_file="${DB_FILE}.mv.db"
if [[ -f "$database_file" ]]; then
    pre_restore_dir="$BACKUP_DIR/pre_restore"
    mkdir -p "$pre_restore_dir"
    pre_restore_name="hotel_$(date '+%Y%m%d_%H%M%S').mv.db"
    mv -- "$database_file" "$pre_restore_dir/$pre_restore_name"
fi

java -cp "$H2_JAR_PATH" org.h2.tools.RunScript \
    -url "jdbc:h2:file:${DB_FILE}" \
    -user sa \
    -script "$backup_file" \
    -options compression zip

printf 'Restauracion completada. Inicia la aplicacion para comprobar los datos.\n'
