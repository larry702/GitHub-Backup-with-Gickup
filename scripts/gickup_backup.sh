#!/bin/bash
# =============================================================================
# GICKUP — STANDALONE LOCAL BACKUP
# Revision: R03
# Revision date: 18 December 2026
# Derived from Docker backup R20; compatible with scheduled Gickup wrapper R07.
# DSM Task Scheduler: daily 02:00, after successful 01:00 repository retrieval.
# Command: /bin/bash /volume1/docker/scripts/gickup_backup.sh
# This is an alternative to central Docker backup, not an additional requirement.
# Copies config and repositories in full; never copies sibling secrets or logs.
# Activity logs from R07 remain in GICKUP_DIR/logs; this script has its own logs.
# Retains 45 timestamped runs (including failures) and 45 execution logs.
# No container is started/stopped; no GitHub request or heartbeat is sent.
# Requires Bash, rsync, flock, Docker CLI and standard filesystem utilities.
# =============================================================================
#
# HOW TO INSTALL AND OPERATE
# Save as /volume1/docker/scripts/gickup_backup.sh (Unix LF line endings).
# In DSM Control Panel > Task Scheduler, create a scheduled User-defined script.
# Choose an account with source read, destination write and Docker access
# (the reference installation uses root). Restrict who can edit the script.
# Schedule daily at 02:00 NAS local time, after R07 retrieval at 01:00.
# R07 is launched by DSM, with Gickup's internal cron disabled in conf.yml.
# This script does not launch Gickup or check whether retrieval succeeded;
# it snapshots the mirrors currently on disk. Check the R07 log separately.
# Run the command above manually once and inspect the log and status marker.
# A green Kuma retrieval monitor does not prove this local snapshot succeeded.
#
# TROUBLESHOOTING
# Missing command: check DSM utilities and PATH in the scheduled environment.
# Busy lock / active container: wait for retrieval or restore to finish.
# Docker state unknown: check Container Manager and executing account access.
# Copy failure: check free space, source paths and destination permissions.
# Inspect the local log and failed marker; early failures may only be visible
# in Scheduler output. Correct the cause and run again; do not edit markers.
# Keep an independent copy of credentials and deployment files separately.
# Revision history:
# R01 - Initial implementation.
# R02 - Expanded educational comments.
# R03 - Improved spacing and indentation; no operational changes.
# =============================================================================

# -----------------------------------------------------------------------------
# SHELL SAFETY
# -e stops on an unhandled command failure; -u catches unset variables.
# pipefail makes a failed command in a pipeline count as a failure.
# These settings help prevent an incomplete copy being reported as successful.

set -euo pipefail


# Restrict newly created files and directories to the executing account by
# default. rsync -a preserves source permissions, so this is not a substitute
# for checking NAS shared-folder permissions and access control.

umask 077


# Use predictable sorting rules so timestamped names sort oldest first,
# regardless of the language configured on the NAS.

export LC_ALL=C


# -----------------------------------------------------------------------------
# CONFIGURATION — edit these paths only if your installation differs.
# GICKUP_DIR is the existing live application folder, not the backup folder.
# It contains config/conf.yml, repositories/, secrets/ and logs/.
# config contains settings; repositories contains bare Git mirrors.
# secrets contains separately managed credentials; logs contains R07 retrieval
# activity (start/end, repository output, exit status and Kuma delivery).
# R07 retains 45 activity logs, including failed/manual runs. Early failures
# before log creation may appear only in Scheduler output or as a missed pulse.
# Keep credentials out of config and repositories; the copy is unfiltered.

GICKUP_DIR="/volume1/docker/monitoring/gickup"


# Use a dedicated backup root, separate from live Docker and central backups.
# Create the shared folder in DSM and grant the executing account access.
# A second NAS copy is not automatic: configure replication separately.

BACKUP_BASE="/volume1/gickup_backups"


# Keep 45 executions, not necessarily 45 days. Daily runs normally give about
# 45 days of history, but manual and failed runs also consume slots.
# Increasing this value uses more disk space; decreasing it removes history.

KEEP_RUNS=45


# Must match the R07 retrieval wrapper and R20 central backup lock path.
# Changing only one script would defeat coordination.

LOCK_FILE="/tmp/gickup_repository_backup.lock"


# Shared with the standalone restore, to prevent retention during recovery.

ARCHIVE_LOCK="/tmp/gickup_local_archive.lock"


# Local protection logs are separate from R07 GitHub retrieval activity.
# Look here when a snapshot fails, even if the Kuma retrieval monitor is green.

LOG_DIR="$BACKUP_BASE/gickup_backup_logs"


# A function is a reusable group of commands. log adds a timestamp to each
# message; die reports an error and exits with status 1 (failure).

log() { printf '%s - %s\n' "$(date '+%F %T')" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }


# Check required utilities before attempting any copy. If one is missing,
# check the DSM environment and command search path; do not bypass this check.

for cmd in rsync flock docker realpath; do
  command -v "$cmd" >/dev/null || die "Missing command: $cmd"
done


# Reject zero, negative or nonnumeric retention settings before deletion.

[[ "$KEEP_RUNS" =~ ^[1-9][0-9]*$ ]] || die 'Invalid retention value'


# Reject overlapping trees, including symlink-resolved paths.
# Resolve paths, including existing symbolic links, before checking overlap.
# This protects against accidentally placing snapshots inside their own source.
# Keep all configured directories under trusted administrative control.

src=$(realpath -m "$GICKUP_DIR")
base=$(realpath -m "$BACKUP_BASE")
[[ "$base" != / && "$src" != / && "$base" != "$src" && "$base/" != "$src/"* && "$src/" != "$base/"* ]] || die 'Unsafe backup/source paths'
[[ "$base" != /volume1/docker_backups && "$base/" != /volume1/docker_backups/* && /volume1/docker_backups/ != "$base/"* && "$base/" != /volume1/docker/* && /volume1/docker/ != "$base/"* ]] || die 'Use a separate standalone backup root'


# flock is an operating-system lock, not a test for whether a file exists.
# File descriptor 7 keeps the archive lock open until this script exits.
# The same lock is used by backup and restore, so retention cannot remove a
# backup while the restore is reading it. A leftover lock file is normal.
# Never delete the lock file to force a run; investigate the active process.

exec 7>>"$ARCHIVE_LOCK"
flock -n 7 || die 'Backup or restore already active'


# Create the log directory, then reserve a unique timestamped run directory.
# mkdir without -p is intentional: it refuses to reuse an existing run.

mkdir -p "$LOG_DIR"
while :; do
  TS=$(date '+%Y_%m_%d_%H_%M_%S')
  RUN_DIR="$BACKUP_BASE/$TS"
  if mkdir "$RUN_DIR" 2>/dev/null; then break; fi
  [[ -d "$RUN_DIR" ]] || die 'Cannot create backup directory'
  sleep 1
done


# Match the established all_config_files layout. The ownership marker identifies
# snapshots belonging to this standalone script, not unrelated directories.

DEST="$RUN_DIR/all_config_files"
mkdir "$DEST"
: > "$DEST/_gickup_standalone"
LOG_FILE="$LOG_DIR/gickup_local_backup_$TS.log"


# Log directly to disk so log-write failures are not hidden by process substitution.
# Save the original terminal output as descriptor 3, then redirect normal
# output and errors into the execution log. The final message uses descriptor
# 3 to tell the operator where to find the detailed record.

exec 3>&1
exec >"$LOG_FILE" 2>&1


# Start pessimistically: until all copying and retention succeed, the snapshot
# is incomplete. The restore menu will reject it even if some files exist.

printf 'BACKUP STATUS: FAILED OR INCOMPLETE\n' > "$DEST/_backup_status_failed.txt"


# RETENTION — permanent deletion of old snapshots and matching local logs.
# Timestamp names sort chronologically under LC_ALL=C. Only marked snapshots
# are eligible; unrelated directories are left alone. The current run is kept.
# Failed runs count too. Do not store irreplaceable files in these snapshots.
# Review the configured root before the first scheduled run.

prune_history() {


  # Only prune timestamped runs created by this script (identified by its status files).
  # A wildcard normally remains literal when no files match. nullglob instead
  # returns an empty list, allowing the script to handle an empty backup folder.

  shopt -s nullglob
  runs=()
  for d in "$BACKUP_BASE"/????_??_??_??_??_??; do
    [[ -d "$d" && ! -L "$d" && ${d##*/} =~ ^[0-9]{4}(_[0-9]{2}){5}$ ]] || continue
    [[ -f "$d/all_config_files/_gickup_standalone" || "$d" == "$RUN_DIR" ]] || continue
    runs+=("$d")
  done


  # Ownership marker also allows retention of failed runs after a copy failure.

  for ((i=0; i<${#runs[@]}-KEEP_RUNS; i++)); do
    [[ "${runs[i]}" != "$RUN_DIR" ]] || continue
    rm -rf -- "${runs[i]}" || return 1
    log "Retention removed ${runs[i]}"
  done
  logs=()
  for f in "$LOG_DIR"/gickup_local_backup_????_??_??_??_??_??.log; do
    [[ -f "$f" && ! -L "$f" ]] && logs+=("$f")
  done
  for ((i=0; i<${#logs[@]}-KEEP_RUNS; i++)); do
    [[ "${logs[i]}" != "$LOG_FILE" ]] || continue
    rm -- "${logs[i]}" || return 1
  done
}


# The EXIT handler receives the original exit status ($?). Zero means success;
# nonzero means failure. Preserve that status for the caller or DSM Scheduler.
# Interrupts are handled below; power loss or a forced kill cannot be trapped.

finish() {
  rc=$?
  trap - EXIT
  if (( rc != 0 )); then
    (set -e; prune_history) || :
    log "FAILED (exit $rc); inspect $LOG_FILE" || :
    printf 'Revision: R03\nResult: FAILED\nExit: %s\n' "$rc" > "$DEST/_backup_summary.txt" || :
  fi
  printf 'Gickup local backup exit=%s; log: %s\n' "$rc" "$LOG_FILE" >&3
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
log 'Gickup local backup | R03 | 18 December 2026'


# Acquire the same coordination lock as R07 before reading live mirrors.
# If busy, the script fails instead of copying a repository mid-update.
# Run retrieval through R07, not direct Compose commands that bypass the lock.

exec 8>>"$LOCK_FILE"
flock -n 8 || die 'Gickup coordination lock busy'
log 'Gickup coordination lock acquired'


# A container may survive its Compose client. Ask Docker whether a running
# container has the Gickup service label. If Docker cannot answer, stop safely.
# This assumes the Compose service is named gickup; keep that name consistent.
# Do not stop a running container just to make this check pass.

active=$(docker ps -q --filter label=com.docker.compose.service=gickup) || die 'Cannot verify Docker state'
[[ -z "$active" ]] || die 'Gickup container active'


# Missing configuration or repository storage is an error, not a successful
# empty backup. Check the live paths and whether initial retrieval has run.

[[ -f "$GICKUP_DIR/config/conf.yml" && -d "$GICKUP_DIR/repositories" ]] || die 'Missing config/conf.yml or repositories'
mkdir -p "$DEST/gickup/config" "$DEST/gickup/repositories"


# Deliberately no filename or directory exclusions inside these two trees.
# Archive mode copies recursively and preserves ordinary Unix metadata and
# symbolic links. No filename exclusions are used: Git objects, refs, LFS,
# hidden files, tmp directories and .log files may all be required.
# The trailing slash means copy the contents, not an extra directory level.
# Copying files is not the same as verifying Git history or LFS completeness.

rsync -a "$GICKUP_DIR/config/" "$DEST/gickup/config/"
rsync -a "$GICKUP_DIR/repositories/" "$DEST/gickup/repositories/"
log 'Configuration and repository mirrors copied'


# The live copy is complete; release the retrieval lock. The archive lock
# remains held while writing metadata and pruning old snapshots.

flock -u 8


# Leave recovery instructions beside the data so a future operator can
# understand the snapshot even without access to the original NAS or guide.

cat > "$DEST/_README_RESTORE.txt" <<NOTES
Gickup local backup — R03
Source: $GICKUP_DIR
Payload: $DEST/gickup
Use gickup_restore.sh to review a successful backup in /volume1/docker_restore_review.
Secrets and operational activity logs are not included. Recreate credentials separately.
No GitHub upload or live overwrite is performed. Copy success is not proof of Git integrity.
NOTES


# Finish retention before marking the snapshot successful. A deletion failure
# is reported as a failed run rather than silently ignored.

prune_history
printf 'Revision: R03\nResult: SUCCESS\nPayload: %s\nRetention: %s runs/logs\n' "$DEST" "$KEEP_RUNS" > "$DEST/_backup_summary.txt"
log "Backup complete: $DEST"


# Only now mark success and remove the initial failure marker. Both markers
# present means the restore must still reject the snapshot.

printf 'BACKUP STATUS: SUCCESS\n' > "$DEST/_backup_status_success.txt"
rm -- "$DEST/_backup_status_failed.txt"
