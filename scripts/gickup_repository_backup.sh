#!/bin/bash
# =============================================================================
# GICKUP — SCHEDULED GITHUB REPOSITORY BACKUP
# =============================================================================
# Filename: gickup_repository_backup.sh
# Revision: R07
# Revision date: 17 December 2026
#
# PURPOSE
#   Execute Gickup repository backups using the existing Docker Compose
#   environment and report the scheduled task outcome to Uptime Kuma.
#
# SCHEDULING
#   DSM Task Scheduler is the single scheduling authority.
#   Task: GitHub Repository Backup - Gickup
#   Execution: Daily at 01:00
#   User: root
#
# PROTECTION
#   Shared coordination lock prevents simultaneous Gickup execution
#   and central Docker backup copying of repository data.
#
# LOGGING
#   Retain the latest 45 execution logs, including failed executions.
#   Remove terminal colour escape sequences from Gickup output.
#
# MONITORING
#   UP: Backup and log retention completed successfully.
#   DOWN: Backup or log retention failed.
#   Missing heartbeat: Uptime Kuma detects overdue execution.
#   Heartbeat interval: 90000 seconds (25 hours).
#
# SECURITY
#   Heartbeat URL is read from the restricted secrets directory.
#   Never print the URL or monitoring token in execution logs.
#
# REVISION HISTORY
#   R04 - External scheduled script and 45-log retention.
#   R05 - Shared coordination lock and unique log reservation.
#   R06 - Self-identifying execution logs.
#   R07 - Uptime Kuma heartbeat integration and delivery reporting.
# =============================================================================

set -o pipefail

LOG_DIR="/volume1/docker/monitoring/gickup/logs"
KEEP_LOGS=45

SCRIPT_NAME="${0##*/}"
SCRIPT_REVISION=$(sed -n 's/^# Revision: //p' "$0" | head -n 1)
SCRIPT_REVISION_DATE=$(sed -n 's/^# Revision date: //p' "$0" | head -n 1)

SCRIPT_REVISION="${SCRIPT_REVISION:-UNKNOWN}"
SCRIPT_REVISION_DATE="${SCRIPT_REVISION_DATE:-UNKNOWN}"

LOCK_FILE="/tmp/gickup_repository_backup.lock"

# Uptime Kuma credential location.
KUMA_SECRET="/volume1/docker/monitoring/gickup/secrets/kuma_push_url.txt"

mkdir -p "$LOG_DIR" || exit 1
cd /volume1/docker || exit 1

# -----------------------------------------------------------------------------
# Reserve a unique execution log.
# -----------------------------------------------------------------------------

while true; do
  LOG_FILE="$LOG_DIR/gickup_backup_$(date +%Y_%m_%d_%H_%M_%S).log"

  if (set -o noclobber; : > "$LOG_FILE") 2>/dev/null; then
    break
  fi

  if [[ ! -f "$LOG_FILE" ]]; then
    echo "ERROR: Unable to create execution log." >&2
    exit 1
  fi

  sleep 1
done

{
  echo "=== GICKUP REPOSITORY BACKUP ==="
  echo "Script: $SCRIPT_NAME"
  echo "Revision: $SCRIPT_REVISION"
  echo "Revision date: $SCRIPT_REVISION_DATE"
  echo "Execution started: $(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo
} >> "$LOG_FILE" || exit 1

# -----------------------------------------------------------------------------
# Execute Gickup under the shared coordination lock.
# -----------------------------------------------------------------------------

(
  if ! exec 9>>"$LOCK_FILE"; then
    echo "ERROR: Unable to open shared coordination lock."
    exit 1
  fi

  if ! flock -n 9; then
    echo "ERROR: Unable to acquire shared coordination lock."
    echo "Backup not started."
    exit 1
  fi

  echo "Shared coordination lock acquired."

  docker compose run --rm --no-deps -T gickup 2>&1 \
    | sed -r $'s/\033\\[[0-9;]*m//g'

  BACKUP_RESULT=$?

  echo "Backup command exit code: $BACKUP_RESULT"

  exit "$BACKUP_RESULT"

) >> "$LOG_FILE" 2>&1

BACKUP_STATUS=$?

# -----------------------------------------------------------------------------
# Retain the latest 45 execution logs.
# -----------------------------------------------------------------------------

(
  set -e
  shopt -s nullglob

  LOG_FILES=(
    "$LOG_DIR"/gickup_backup_????_??_??_??_??_??.log
  )

  LOG_COUNT=${#LOG_FILES[@]}

  if (( LOG_COUNT > KEEP_LOGS )); then
    REMOVE_COUNT=$((LOG_COUNT - KEEP_LOGS))

    for (( i=0; i<REMOVE_COUNT; i++ )); do
      rm -- "${LOG_FILES[$i]}"
    done
  fi
)

RETENTION_STATUS=$?

# -----------------------------------------------------------------------------
# Determine the scheduled backup outcome.
# -----------------------------------------------------------------------------

if (( BACKUP_STATUS == 0 && RETENTION_STATUS == 0 )); then

  HEARTBEAT_STATE="up"
  HEARTBEAT_MESSAGE="Gickup ${SCRIPT_REVISION}: Backup and log retention successful"

else

  HEARTBEAT_STATE="down"
  HEARTBEAT_MESSAGE="Gickup ${SCRIPT_REVISION}: Backup exit=${BACKUP_STATUS}; retention exit=${RETENTION_STATUS}"

fi

# -----------------------------------------------------------------------------
# Deliver Uptime Kuma heartbeat.
#
# Suppress raw curl output and errors to protect the Push URL credential.
# Require both successful HTTP delivery and Kuma API acknowledgement.
# -----------------------------------------------------------------------------

send_kuma_heartbeat() (
  local push_url
  local base_url
  local response

  if [[ ! -r "$KUMA_SECRET" ]]; then
    echo "ERROR: Kuma heartbeat credential unavailable."
    exit 1
  fi

  if ! push_url=$(tr -d '\r\n' < "$KUMA_SECRET"); then
    echo "ERROR: Unable to read Kuma heartbeat credential."
    exit 1
  fi

  base_url="${push_url%%\?*}"

  case "$base_url" in
    http://*/api/push/?*|https://*/api/push/?*)
      ;;
    *)
      echo "ERROR: Invalid Kuma heartbeat URL format."
      exit 1
      ;;
  esac

  if ! response=$(curl --silent --fail \
    --connect-timeout 5 \
    --max-time 15 \
    --get \
    --data-urlencode "status=$HEARTBEAT_STATE" \
    --data-urlencode "msg=$HEARTBEAT_MESSAGE" \
    "$base_url" 2>/dev/null); then

    echo "ERROR: Kuma heartbeat request failed."
    exit 1
  fi

  if [[ "$response" != '{"ok":true}' ]]; then
    echo "ERROR: Kuma heartbeat acknowledgement not received."
    exit 1
  fi

  echo "Kuma heartbeat acknowledged."
  exit 0
)

{
  echo
  echo "=== UPTIME KUMA HEARTBEAT ==="
  echo "Heartbeat requested: ${HEARTBEAT_STATE^^}"
} >> "$LOG_FILE" || exit 1

send_kuma_heartbeat >> "$LOG_FILE" 2>&1

HEARTBEAT_STATUS=$?

if (( HEARTBEAT_STATUS == 0 )); then
  HEARTBEAT_DELIVERY="SUCCESS"
else
  HEARTBEAT_DELIVERY="FAILED"
fi

# -----------------------------------------------------------------------------
# Final execution summary.
# -----------------------------------------------------------------------------

{
  echo
  echo "=== SCHEDULED TASK SUMMARY ==="
  echo "Script revision: $SCRIPT_REVISION"
  echo "Execution finished: $(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo "Backup exit code: $BACKUP_STATUS"
  echo "Log retention exit code: $RETENTION_STATUS"
  echo "Heartbeat requested: ${HEARTBEAT_STATE^^}"
  echo "Heartbeat delivery: $HEARTBEAT_DELIVERY"
  echo "Heartbeat exit code: $HEARTBEAT_STATUS"
  echo "Maximum retained logs: $KEEP_LOGS"
} >> "$LOG_FILE" || exit 1

# -----------------------------------------------------------------------------
# Preserve the original failure outcome.
# Monitoring failure must not conceal a repository backup failure.
# -----------------------------------------------------------------------------

if (( BACKUP_STATUS != 0 )); then
  exit "$BACKUP_STATUS"
fi

if (( RETENTION_STATUS != 0 )); then
  exit "$RETENTION_STATUS"
fi

exit "$HEARTBEAT_STATUS"
