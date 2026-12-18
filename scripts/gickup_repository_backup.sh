#!/bin/bash
# =============================================================================
# GICKUP — SCHEDULED GITHUB REPOSITORY BACKUP
# =============================================================================
# Filename: gickup_repository_backup.sh
# Revision: R08
# Revision date: 18 December 2026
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
#   Missing heartbeat tolerance: 90000 seconds (25 hours).
#
# SECURITY
#   Heartbeat URL is read from the restricted secrets directory.
#   Never print the URL or monitoring token in execution logs.
#
# HOW THE THREE SCRIPTS WORK TOGETHER
#   01:00 - This script downloads or updates GitHub repository mirrors.
#   02:00 - gickup_backup.sh (or the central Docker backup) makes a local
#           historical copy of the configuration and repository mirrors.
#   Manual - gickup_restore.sh copies a selected historical backup into a
#            separate review directory, without overwriting live files.
#   Use one local backup method, not both unless deliberately required.
#   Home Assistant is not required to run these scripts.
#
# BEFORE YOU START
#   Install Container Manager and configure the Compose service named gickup
#   in /volume1/docker/docker-compose.yml. Configure Gickup for a single run;
#   leave its internal cron disabled. DSM Task Scheduler starts this script.
#   Required commands: Bash, Docker Compose, flock, sed, head, date, tr, curl,
#   mkdir, rm and sleep. Run with permission to use Docker and the directories.
#   The commissioned DSM task runs as root; protect the script and secrets
#   against modification by untrusted users.
#
# DIRECTORY GUIDE (under /volume1/docker/monitoring/gickup)
#   config/       Gickup settings, including conf.yml.
#   repositories/ Local Git mirrors, updated by the Gickup container.
#   secrets/      Restricted GitHub token and Uptime Kuma Push URL files.
#   logs/         Timestamped execution records written by this wrapper.
#   Only config and repositories are included in the separate local backup.
#   Keep credentials separately protected and recreate them when necessary.
#
# DSM TASK SCHEDULER
#   Control Panel > Task Scheduler > Create > Scheduled Task > User-defined
#   script. Set a daily 01:00 schedule and the authorised execution user.
#   User-defined script command:
#     /bin/bash /volume1/docker/scripts/gickup_repository_backup.sh
#   Do not also enable Gickup cron: two scheduling authorities can conflict.
#   The container must finish and exit after each run, not wait for tomorrow.
#
# UPTIME KUMA SETUP
#   Create a Push monitor and set its heartbeat interval to 90000 seconds.
#   Save the generated Push URL as a single line in kuma_push_url.txt in
#   the secrets directory. Do not paste it into this script or GitHub.
#   Restrict access to the file and use HTTPS where available.
#   25 hours = 24 hours between daily runs plus one hour of tolerance.
#   Kuma measures elapsed time since the last heartbeat, not the DSM schedule.
#   An explicit DOWN report can alert before the missing-heartbeat deadline.
#   This monitor checks retrieval and log retention, not local archive copies,
#   Git integrity, secondary replication or actual recovery. If Kuma shares
#   the same NAS, it cannot independently report that NAS being offline.
#
# TROUBLESHOOTING
#   Open the newest execution log in DSM File Station or a text editor.
#   Read the final summary and then the earlier error messages.
#   Backup nonzero: check GitHub credentials, network, Docker and storage.
#   Lock unavailable: check for an active retrieval or local backup; wait.
#   Retention nonzero: check log directory permissions and storage health.
#   Heartbeat failed: check Kuma availability and the restricted URL file.
#   No new log: check DSM task result, script path and directory permissions.
#   Early startup failures may prevent logging and heartbeat delivery entirely.
#   Never publish raw logs without checking them for sensitive information.
#
# REVISION HISTORY
#   R04 - External scheduled script and 45-log retention.
#   R05 - Shared coordination lock and unique log reservation.
#   R06 - Self-identifying execution logs.
#   R07 - Uptime Kuma heartbeat integration and delivery reporting.
#   R08 - Educational comments and visual spacing; no logic changes.
# =============================================================================

# -----------------------------------------------------------------------------
# 01. SHELL ERROR HANDLING AND CONFIGURATION
# -----------------------------------------------------------------------------

# A pipeline passes output from one command to another using |.
# pipefail makes a failure in Docker visible even if the output filter succeeds.
# Do not enable global set -e here: the script must capture failure codes and
# continue to report them to Kuma. Retention uses its own strict subshell.

set -o pipefail

# Persistent logs survive removal of the temporary Docker container.
# KEEP_LOGS counts executions, including manual runs and failures, not days.

LOG_DIR="/volume1/docker/monitoring/gickup/logs"
KEEP_LOGS=45


# Read the revision from this file header so old logs identify their source.
# $0 is the script path; ##*/ removes the directory portion.

SCRIPT_NAME="${0##*/}"
SCRIPT_REVISION=$(sed -n 's/^# Revision: //p' "$0" | head -n 1)
SCRIPT_REVISION_DATE=$(sed -n 's/^# Revision date: //p' "$0" | head -n 1)

SCRIPT_REVISION="${SCRIPT_REVISION:-UNKNOWN}"
SCRIPT_REVISION_DATE="${SCRIPT_REVISION_DATE:-UNKNOWN}"


# Keep this exact lock path consistent with the local backup script.
# flock uses an operating-system lock; the file can remain after release.
# Never delete it to bypass an active lock.

LOCK_FILE="/tmp/gickup_repository_backup.lock"


# Uptime Kuma credential location. This is a path, not the credential itself.
# The URL contains a token that allows someone to report monitor status.
# Keep it outside source code and restrict access to the secrets directory.

KUMA_SECRET="/volume1/docker/monitoring/gickup/secrets/kuma_push_url.txt"


# Create the log directory if missing and enter the Compose project directory.
# || exit 1 stops immediately if either operation fails.

mkdir -p "$LOG_DIR" || exit 1
cd /volume1/docker || exit 1


# -----------------------------------------------------------------------------
# Reserve a unique execution log.
# -----------------------------------------------------------------------------

# Reserve a timestamped filename without overwriting an existing log.
# noclobber prevents accidental replacement; a subshell confines that setting.
# If two runs start in the same second, wait for the next timestamp.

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


# Group the header messages and append them to the execution log with >>.
# The date includes the timezone to help match DSM and Kuma events.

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

# A subshell (parentheses) keeps the lock for the duration of retrieval.
# File descriptor 9 is an open handle to the lock file. flock -n returns
# immediately if busy rather than waiting and overlapping scheduled work.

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


  # run starts a one-shot container using the existing Compose service.
  # --rm removes the container after it exits, not its mounted repository data.
  # --no-deps avoids starting unrelated services; -T disables terminal mode.
  # 2>&1 combines errors and normal output; sed removes terminal colours.
  # Do not run Gickup separately while a local backup is copying its mirrors.

  docker compose run --rm --no-deps -T gickup 2>&1 \
    | sed -r $'s/\033\\[[0-9;]*m//g'

  # $? is the previous command status: zero means success, nonzero failure.
  # Capture it immediately, before another command replaces it.

  BACKUP_RESULT=$?

  echo "Backup command exit code: $BACKUP_RESULT"

  exit "$BACKUP_RESULT"

) >> "$LOG_FILE" 2>&1

# Capture the subshell result after its lock has been released.

BACKUP_STATUS=$?


# -----------------------------------------------------------------------------
# Retain the latest 45 execution logs.
# -----------------------------------------------------------------------------

# Retention limits disk use. Only matching log names are selected; unrelated
# files are not intentionally removed. Timestamp names sort chronologically
# under normal clock and locale settings. Manual runs count towards the limit.
# nullglob produces an empty array when no filenames match. set -e stops this
# subshell on deletion failure so the parent can report the failure.
# Retention runs after the retrieval lock is released; avoid overlapping runs.

(
  set -e
  shopt -s nullglob

  LOG_FILES=(
    "$LOG_DIR"/gickup_backup_????_??_??_??_??_??.log
  )

  LOG_COUNT=${#LOG_FILES[@]}

  # Remove only the excess oldest entries, leaving the latest KEEP_LOGS.

  if (( LOG_COUNT > KEEP_LOGS )); then
    REMOVE_COUNT=$((LOG_COUNT - KEEP_LOGS))

    for (( i=0; i<REMOVE_COUNT; i++ )); do
      rm -- "${LOG_FILES[$i]}"
    done
  fi
)

# Keep retention status separate from the retrieval result.

RETENTION_STATUS=$?

# -----------------------------------------------------------------------------
# Determine the scheduled backup outcome.
# -----------------------------------------------------------------------------

# Both retrieval and retention must succeed for an UP heartbeat.
# A nonzero result from either operation produces a DOWN message.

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

# This function reads the secret only when needed. It returns a separate
# delivery result so a monitoring failure cannot hide a backup failure.

send_kuma_heartbeat() (
  local push_url
  local base_url
  local response


  # Check that the execution user can read the credential file.

  if [[ ! -r "$KUMA_SECRET" ]]; then
    echo "ERROR: Kuma heartbeat credential unavailable."
    exit 1
  fi

  # Strip line endings, including Windows CRLF, from the saved URL.

  if ! push_url=$(tr -d '\r\n' < "$KUMA_SECRET"); then
    echo "ERROR: Unable to read Kuma heartbeat credential."
    exit 1
  fi

  # Remove existing query parameters; the script supplies fresh status and
  # message parameters. The token remains part of the URL path.

  base_url="${push_url%%\?*}"

  # Reject obviously incorrect URL formats. This is a format check only,
  # not proof that the URL is trusted or the token is valid.

  case "$base_url" in
    http://*/api/push/?*|https://*/api/push/?*)
      ;;
    *)
      echo "ERROR: Invalid Kuma heartbeat URL format."
      exit 1
      ;;
  esac

  # curl sends an HTTP GET request. URL encoding protects spaces and other
  # special characters in the message. --fail rejects HTTP error responses.
  # Allow 5 seconds to connect and 15 seconds for the entire request.
  # Suppress raw errors because they might reveal the credential URL.
  # The URL is still passed to curl as an argument; restrict host access.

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

  # HTTP success alone is insufficient: require the expected Kuma JSON reply.
  # An acknowledgement confirms delivery, not that a notification was received.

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

# Append the delivery result to the same log, then capture its exit code.

send_kuma_heartbeat >> "$LOG_FILE" 2>&1

HEARTBEAT_STATUS=$?


# Delivery status describes the request, not the health of the backup.
# A successfully delivered DOWN heartbeat is still a failed backup.

if (( HEARTBEAT_STATUS == 0 )); then
  HEARTBEAT_DELIVERY="SUCCESS"
else
  HEARTBEAT_DELIVERY="FAILED"
fi

# -----------------------------------------------------------------------------
# Final execution summary.
# -----------------------------------------------------------------------------

# Read this section first when investigating a run. All three exit codes
# should be zero for a completely successful scheduled task.
# A requested UP with failed delivery means retrieval succeeded but monitoring
# did not receive confirmation. Inspect the earlier heartbeat error.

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

# DSM receives the final exit code. Prioritise retrieval failure, then
# retention failure, then heartbeat failure. Zero means all three succeeded.

if (( BACKUP_STATUS != 0 )); then
  exit "$BACKUP_STATUS"
fi

if (( RETENTION_STATUS != 0 )); then
  exit "$RETENTION_STATUS"
fi

exit "$HEARTBEAT_STATUS"
