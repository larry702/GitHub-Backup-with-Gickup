#!/bin/bash
# =============================================================================
# GICKUP — STANDALONE REVIEW RESTORE
# Revision: R03
# Revision date: 18 December 2026
# Derived from Docker restore R06, component 12. REVIEW only; no OVERLAY.
# Manual command: /bin/bash /volume1/docker/scripts/gickup_restore.sh
# Select a successful local backup, confirm Y, inspect the new SafeDirectory.
# No live files, containers, GitHub repositories or credentials are modified.
# Restore logs and README are saved in each review directory. No auto-pruning.
# Requires Bash, rsync, flock and standard filesystem utilities; no Docker needed.
# =============================================================================
#
# HOW TO INSTALL AND OPERATE
# Save as /volume1/docker/scripts/gickup_restore.sh (Unix LF line endings).
# Run the manual command above in a NAS terminal with access to the backup
# and review folders. Do not create a scheduled restore task.
# Select the numbered backup, read the source/destination plan, then enter Y.
# On success, open the printed SafeDirectory path in DSM File Station.
# The restored config and bare repository mirrors are under gickup/.
# Use Git tools to inspect history and extract selected files manually.
# No Docker daemon, GitHub connection or token is required for the copy itself.
#
# TROUBLESHOOTING
# No successful backups: check the backup root, markers and backup logs.
# Busy lock: finish the active backup/restore before trying again.
# Invalid selection: restart and choose a number shown in the menu.
# Copy failure: check free space, permissions and _restore.log if created.
# Early errors and cancellation appear in terminal output, not a restore log.
# Never remove a failed marker to make an incomplete copy look successful.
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
# CONFIGURATION — use the same backup root as gickup_backup.sh.
# This script reads standalone snapshots, not the central Docker backup tree.

BACKUP_BASE="/volume1/gickup_backups"


# SafeDirectory is a separate inspection area. Never set this to live Docker
# storage or the backup root. Create the DSM shared folder and restrict access.
# Each restore has two timestamps: original backup time and restore time.

REVIEW_BASE="/volume1/docker_restore_review"


# Live path is used only for safety checks; no data is written there.

GICKUP_DIR="/volume1/docker/monitoring/gickup"


# Must match the standalone backup script so its retention cannot run during
# recovery. The lock remains held even while the operator selects a backup.

ARCHIVE_LOCK="/tmp/gickup_local_archive.lock"


# A function is a reusable group of commands. log adds a timestamp to each
# message; die reports an error and exits with status 1 (failure).

log() { printf '%s - %s\n' "$(date '+%F %T')" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }


# Check required utilities before attempting any copy. If one is missing,
# check the DSM environment and command search path; do not bypass this check.

for cmd in rsync flock realpath; do
  command -v "$cmd" >/dev/null || die "Missing command: $cmd"
done


# Resolve paths and reject destinations that overlap live or archived data.
# Use trusted administrative directories; do not allow others to replace them
# with symbolic links during execution.

base=$(realpath -m "$BACKUP_BASE")
review=$(realpath -m "$REVIEW_BASE")
live=$(realpath -m "$GICKUP_DIR")
for protected in "$base" "$live" /volume1/docker /volume1/docker_backups; do
  [[ "$review" != / && "$review" != "$protected" && "$review/" != "$protected/"* && "$protected/" != "$review/"* ]] || die 'Unsafe review destination'
done


# flock is an operating-system lock, not a test for whether a file exists.
# File descriptor 7 keeps the archive lock open until this script exits.
# The same lock is used by backup and restore, so retention cannot remove a
# backup while the restore is reading it. A leftover lock file is normal.
# Never delete the lock file to force a run; investigate the active process.

exec 7>>"$ARCHIVE_LOCK"
flock -n 7 || die 'Backup or restore already active'
[[ -d "$BACKUP_BASE" ]] || die 'Backup root not found'


# A wildcard normally remains literal when no files match. nullglob instead
# returns an empty list, allowing the script to handle an empty backup folder.

shopt -s nullglob


# Build the selection menu from successful standalone snapshots only.
# Require the ownership marker, success marker, no failure marker, and the
# expected configuration and repository paths. This is a structural check,
# not a guarantee that every Git object is intact.

runs=()
for d in "$BACKUP_BASE"/????_??_??_??_??_??; do
  [[ -d "$d" && ! -L "$d" && ${d##*/} =~ ^[0-9]{4}(_[0-9]{2}){5}$ ]] || continue
  p="$d/all_config_files"
  [[ -f "$p/_gickup_standalone" && -f "$p/_backup_status_success.txt" && ! -e "$p/_backup_status_failed.txt" && -f "$p/gickup/config/conf.yml" && -d "$p/gickup/repositories" ]] || continue


  # Prepend each matching run so the newest appears first in the menu.

  runs=("$d" "${runs[@]}")
done
(( ${#runs[@]} > 0 )) || die 'No successful standalone backups found'
log 'Gickup REVIEW restore | R03 | 18 December 2026'
for i in "${!runs[@]}"; do printf '%s) %s\n' "$((i+1))" "${runs[i]##*/}"; done


# Accept only a valid numbered selection. Bash arrays start at zero, while
# the menu starts at one; subtract one to select the correct directory.

read -r -p 'Select backup number: ' choice
[[ "$choice" =~ ^[1-9][0-9]{0,5}$ ]] || die 'Invalid selection'
(( choice <= ${#runs[@]} )) || die 'Selection out of range'
selected="${runs[choice-1]}"
source="$selected/all_config_files/gickup"


# Prepare the review parent and propose a fresh destination. The parent may
# be created even if the operator later cancels; no payload is copied yet.

mkdir -p "$REVIEW_BASE"


# New directory only; never merge into a previous review.

while :; do
  dest="$REVIEW_BASE/${selected##*/}_$(date '+%Y_%m_%d_%H_%M_%S')"
  [[ ! -e "$dest" && ! -L "$dest" ]] && break
  sleep 1
done
printf 'Source: %s\nSafeDirectory: %s\nProduction files will not be modified.\n' "$source" "$dest"


# Require an explicit Y or y. Any other answer cancels before payload copying.
# This script has no OVERLAY mode and never pushes anything to GitHub.

read -r -p 'Proceed with REVIEW restore? [Y/N]: ' answer
[[ "$answer" == Y || "$answer" == y ]] || die 'Review cancelled'
mkdir "$dest" || die 'Cannot reserve new review directory'
logfile="$dest/_restore.log"


# Save the original terminal output as descriptor 3, then redirect normal
# output and errors into the execution log. The final message uses descriptor
# 3 to tell the operator where to find the detailed record.

exec 3>&1
exec >"$logfile" 2>&1


# A failed/incomplete marker remains if the copy stops before completion.
# Inspect the restore log and never treat a partial review as a valid recovery.

printf 'RESTORE STATUS: FAILED OR INCOMPLETE\n' > "$dest/_restore_status_failed.txt"


# The EXIT handler receives the original exit status ($?). Zero means success;
# nonzero means failure. Preserve that status for the caller or DSM Scheduler.
# Interrupts are handled below; power loss or a forced kill cannot be trapped.

finish() {
  rc=$?
  trap - EXIT
  printf 'Review restore exit=%s; log: %s\n' "$rc" "$logfile" >&3
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
log "Review restore R03: $source -> $dest"
mkdir -p "$dest/gickup/config" "$dest/gickup/repositories"


# Archive mode copies recursively and preserves ordinary Unix metadata and
# symbolic links. No filename exclusions are used: Git objects, refs, LFS,
# hidden files, tmp directories and .log files may all be required.
# The trailing slash means copy the contents, not an extra directory level.
# Copying files is not the same as verifying Git history or LFS completeness.

rsync -a "$source/config/" "$dest/gickup/config/"
rsync -a "$source/repositories/" "$dest/gickup/repositories/"


# Document the origin and purpose of the restored files. A bare repository
# stores Git history rather than a normal checked-out folder. With Git available,
# inspect a trusted restored mirror using, for example:
#   git --git-dir=/path/to/example.git fsck --full
#   git --git-dir=/path/to/example.git show HEAD:README.md
# The second command displays a tracked file at HEAD; it does not upload it.
# Use the actual repository path and tracked filename. LFS files may require
# additional recovery steps; fsck alone does not verify LFS payloads.

cat > "$dest/_README_REVIEW_RESTORE.txt" <<NOTES
Gickup REVIEW restore — R03 (18 December 2026)
Source backup: $selected
Review directory: $dest
Production files modified: NO
Inspect config and repository mirrors using File Station or Git tools.
Bare Git repositories contain history, not a normal working file tree.
Use Git to extract individual files; do not upload or overwrite automatically.
Secrets and activity logs are not restored. Copy success is not a Git integrity test.
NOTES
log 'Review copy complete; no live files modified'


# Mark success only after both directory copies and the README are complete.
# Review folders are never automatically pruned. Remove unwanted review copies
# manually after checking their paths and ensuring no recovery is in progress.

printf 'RESTORE STATUS: SUCCESS\n' > "$dest/_restore_status_success.txt"
rm -- "$dest/_restore_status_failed.txt"
printf 'SafeDirectory: %s\n' "$dest" >&3
