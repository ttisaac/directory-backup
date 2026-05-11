#!/usr/bin/env zsh
set -euo pipefail

ALLOWED_BACKUP_MODES=("full" "incremental" "differential" "mirror")
ALLOWED_TIMES=("daily" "weekly" "hourly" "onsave")

usage() {
  echo "Usage: $0 -m <mode> -t <time> -p <source_path> -d <destination>"
  echo "  -m  Backup mode: ${ALLOWED_BACKUP_MODES[*]}"
  echo "  -t  Schedule: ${ALLOWED_TIMES[*]}"
  echo "  -p  Source path"
  echo "  -d  Destination directory"
  exit 1
}

backup_mode=""
time=""
path=""
destination=""

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG"; }

full_backup() {
  local name
  name=$(basename "$path")
  local timestamp
  timestamp=$(date +"%Y%m%d_%H%M%S")
  local archive="$destination/${name}_full_$timestamp.tar.gz"
  tar -czf "$archive" -C "$(dirname "$path")" "$(basename "$path")"
  log "Full backup saved to: $archive"
}

incremental_backup() {
  local timestamp
  timestamp=$(date +"%Y%m%d_%H%M%S")
  local name
  name=$(basename "$path")
  local snapshot="$destination/${name}.snar"
  local archive="$destination/${name}_incremental_$timestamp.tar.gz"

  if [[ ! -f "$snapshot" ]]; then
    log "No snapshot found, running full backup first"
    full_backup
  fi

  tar --listed-incremental="$snapshot" -czf "$archive" -C "$(dirname "$path")" "$(basename "$path")"
  log "Incremental backup saved to: $archive"
  echo "$archive" >>"$destination/${name}_chain.log"
}

differential_backup() {
  local name
  name=$(basename "$path")
  local timestamp
  timestamp=$(date +"%Y%m%d_%H%M%S")
  local snapshot="$destination/${name}.snar"
  local differential_snapshot="$destination/${name}_differential.snar"
  local archive="$destination/${name}_differential_$timestamp.tar.gz"

  if [[ ! -f "$snapshot" ]]; then
    log "No snapshot found, running full backup first"
    full_backup
  fi

  cp "$snapshot" "$differential_snapshot"
  tar --listed-incremental="$differential_snapshot" -czf "$archive" -C "$(dirname "$path")" "$(basename "$path")"
  log "Differential backup saved to: $archive"
}

mirror_backup() {
  local name
  name=$(basename "$path")
  local mirror_dest="$destination/${name}_mirror/"

  mkdir -p "$mirror_dest"
  rsync -ah --delete "$path" "$mirror_dest"
  log "Mirror backup saved to: $mirror_dest"
}

run_backup_now() {
  case "$backup_mode" in
    full) full_backup ;;
    incremental) incremental_backup ;;
    differential) differential_backup ;;
    mirror) mirror_backup ;;
  esac
}

schedule_backup() {
  local cron_expr

  case "$time" in
    hourly) cron_expr="0 * * * *" ;;
    daily) cron_expr="0 2 * * *" ;;
    weekly) cron_expr="0 2 * * 0" ;;
    *)
      echo "Error: cannot schedule '$time' with cron"
      exit 1
      ;;
  esac

  local job
  job="$cron_expr $(realpath "$0") -m $backup_mode -p \"$path\" -d \"$destination\""

  (crontab -l 2>/dev/null | grep -qF "$job") ||
    (
      crontab -l 2>/dev/null
      echo "$job"
    ) | crontab -

  echo "Scheduled: $job"
}

onsave_backup() {
  inotifywait -m -e close_write "$path" | while read -r; do
    log "Change detected, running backup..."
    run_backup_now
  done
}

while getopts "m:t:p:d:" opt; do
  case "$opt" in
    m)
      backup_mode="$OPTARG"
      valid=false
      for allowed in "${ALLOWED_BACKUP_MODES[@]}"; do
        [[ "$backup_mode" == "$allowed" ]] && valid=true && break
      done
      [[ "$valid" == false ]] && echo "Error: invalid mode '$backup_mode'" && exit 1
      ;;
    t)
      time="$OPTARG"
      valid=false
      for allowed in "${ALLOWED_TIMES[@]}"; do
        [[ "$time" == "$allowed" ]] && valid=true && break
      done
      [[ "$valid" == false ]] && echo "Error: invalid time '$time'" && exit 1
      ;;
    p)
      path="$OPTARG"
      if [[ ! -e "$path" ]]; then
        echo "Error: '$path' does not exist"
        exit 1
      fi
      ;;
    d)
      destination="$OPTARG"
      if [[ ! -e "$destination" ]]; then
        mkdir -p "$destination"
      fi
      ;;
    \?)
      echo "Invalid option: -$OPTARG" >&2
      exit 1
      ;;
    :)
      echo "Option -$OPTARG requires an argument." >&2
      usage
      ;;
  esac
done

[[ -z "$backup_mode" || -z "$path" || -z "$destination" ]] && usage

LOG="$destination/backup.log"

if [[ -n "$time" && "$time" == "onsave" ]]; then
  onsave_backup
elif [[ -n "$time" ]]; then
  schedule_backup
else
  run_backup_now
fi
