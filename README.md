# GitHub Backup with Gickup

**Revision:** R04  
**Revision date:** 18 December 2026  
**Project status:** Operational commissioning complete — final publication review in progress  
**Repository visibility:** Private — engineering development

## Overview

This project provides a practical, low-maintenance solution for backing up GitHub repositories to a Synology NAS using Gickup and Docker.

The objective is to maintain locally recoverable copies of GitHub repositories, including their available Git history, branches and tags, without introducing unnecessary infrastructure, recurring costs or administrative complexity.

The solution supports an existing Docker backup and recovery environment or a standalone Gickup-only installation. Home Assistant is not required to run Gickup.

## Start Here — Illustrated User Guide

**[Gickup Installation and User Guide P01 (PDF)](documentation/Gickup_Installation_User_Guide_P01.pdf)**

The 24-page illustrated guide explains installation, GitHub authentication, Docker configuration, scheduling, monitoring, backup, recovery and troubleshooting. It is written for readers with limited GitHub and Docker experience. Start with the guide before installing the scripts.

## Design Objectives

- Automatically discover owned GitHub repositories.
- Maintain local Git mirrors with history, branches, tags and applicable LFS content.
- Use read-only GitHub authentication and separate credential files.
- Prevent simultaneous repository updates and central backup copying through a shared coordination lock.
- Retain historical backups and replicate them to a secondary NAS.
- Monitor scheduled backup outcomes using Uptime Kuma.
- Support non-destructive local file recovery.
- Avoid additional expenditure and unnecessary infrastructure.

## Choose Your Installation Approach

| Approach | Repository retrieval | Local backup | Recovery |
|---|---|---|---|
| Integrated (commissioned installation) | Scheduled wrapper R07 | Existing central Docker backup R20 | Existing SafeDirectory restore R06 |
| Standalone (supplied examples) | Scheduled wrapper R08 | Gickup backup R03 | Gickup restore R03 |

Choose one local backup approach. Do not install a second scheduled local backup merely because both approaches are described here. The integrated installation is the operational reference; the standalone scripts were developed and tested in an isolated Linux environment, not commissioned on DSM. R08 is a documentation and readability revision of the commissioned R07 wrapper.

## System Architecture — Integrated Installation

```mermaid
flowchart TD
    GH[GitHub repositories]
    subgraph PRIMARY[Primary Synology NAS]
        DSM[DSM Task Scheduler] --> W[Scheduled backup wrapper]
        W --> G[Gickup Docker container]
        G --> R[Local Git mirrors]
        R --> B[Central Docker backup]
        B --> H[Historical backup storage]
        W -->|Execution outcome| K[Uptime Kuma]
    end
    subgraph SECONDARY[Secondary Synology NAS]
        S[Replicated backup storage]
    end
    GH -->|Read-only access| G
    H -->|Shared Folder Sync| S
    K --> N[Email notifications]
    H --> V[SafeDirectory recovery]
    V --> F[Recovered repository files]
```

### Standalone installation

```mermaid
flowchart TD
    GH[GitHub repositories] -->|Read-only access| G[Gickup container]
    D[DSM Task Scheduler] -->|01:00| W[Repository backup wrapper R08]
    W --> G
    G --> M[Local Git mirrors]
    W --> K[Uptime Kuma Push monitor]
    D -->|02:00 example| B[Local backup R03]
    M --> B
    C[Configuration directory] --> B
    B --> A[Historical Gickup backups]
    A --> R[Manual REVIEW restore R03]
    R --> S[SafeDirectory]
```

The standalone backup directory is not automatically replicated by an existing Docker backup synchronization task. Configure secondary protection separately if required.

## Repository Files

| File | Purpose |
|---|---|
| [configuration/conf.yml](configuration/conf.yml) | Gickup source and destination settings |
| [configuration/docker-compose-gickup.yml](configuration/docker-compose-gickup.yml) | Service excerpt to integrate into Docker Compose; not a complete standalone Compose project |
| [scripts/gickup_repository_backup.sh](scripts/gickup_repository_backup.sh) | R08: scheduled retrieval from GitHub, logging and Kuma reporting |
| [scripts/gickup_backup.sh](scripts/gickup_backup.sh) | R03: local historical backup of configuration and mirrors |
| [scripts/gickup_restore.sh](scripts/gickup_restore.sh) | R03: manual REVIEW-only recovery |

The scripts include educational comments explaining configuration, commands, safety checks and troubleshooting. Published filenames remain stable; revision identifiers are inside the files.

## Getting Started — GitHub Authentication

A **Personal Access Token (PAT)** is a credential that lets an application authenticate to GitHub without using your account password. Gickup needs it to discover and read repositories, including private repositories that you authorize. A token name is just a label; the generated token value is the secret.

To create a fine-grained PAT, sign in to GitHub and open your profile menu → Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token. Alternatively, open [GitHub's fine-grained token settings](https://github.com/settings/personal-access-tokens). GitHub may change its interface or apply account or organization policies.

| Setting | Recommended value and reason |
|---|---|
| Token name | `Gickup-Repository-Backup` — identify its purpose |
| Expiration | 365 days if permitted — limit credential lifetime; plan renewal 30 days before expiry |
| Resource owner | Your GitHub account — select the owner whose repositories you intend to protect |
| Repository access | All repositories — includes future repositories for the selected owner; choose selected repositories instead if narrower coverage is required |
| Repository permissions: Contents | Read-only — retrieve repository data without granting write access |
| Repository permissions: Metadata | Read-only — repository discovery; normally granted automatically |
| Other permissions | Leave unneeded permissions unset |

Generate the token and copy the secret value when GitHub displays it. Save only that value as a single line in `/volume1/docker/monitoring/gickup/secrets/github_token.txt` (plain UTF-8 text, no BOM). Restrict access to the required administrator and container identities. The Compose service mounts the secrets directory read-only, and `conf.yml` refers to `/secrets/github_token.txt` through `token_file`.

Never paste the token into the published YAML, scripts, screenshots or GitHub commits. If exposed, revoke it and create a replacement. Keep credentials in a separate secure recovery location because the backup payload deliberately excludes them. After renewal, verify that Gickup can still discover and retrieve the intended repositories. An HTTP 401 error can indicate an invalid or expired credential.

See [GitHub's official PAT documentation](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens) for account-specific restrictions and current instructions. The [Gickup Installation and User Guide P01 (PDF)](documentation/Gickup_Installation_User_Guide_P01.pdf) explains this procedure in more detail.

## Operational Schedule

| Time | Activity |
|---|---|
| 01:00 | Gickup repository backup |
| 02:00 | Central Docker configuration backup |
| 02:10 | Shared Folder Sync to secondary NAS |
| 03:30 | Synchronization monitoring deadline |

DSM Task Scheduler is the single scheduling authority for Gickup. The container runs on demand and is removed after execution. Internal Gickup cron scheduling is disabled.

Times represent the installation's local scheduling configuration.

For a standalone installation, configure DSM Task Scheduler to run these commands as an appropriately authorized account (the reference installation uses root):

| Task | Example time | Command |
|---|---|---|
| Repository retrieval | Daily 01:00 | `/bin/bash /volume1/docker/scripts/gickup_repository_backup.sh` |
| Local historical backup | Daily 02:00 | `/bin/bash /volume1/docker/scripts/gickup_backup.sh` |
| REVIEW restore | Manual only | `/bin/bash /volume1/docker/scripts/gickup_restore.sh` |

Install the scripts and configure their paths, Compose service and credentials before enabling tasks. Allow sufficient time between retrieval and copying; the shared lock protects against overlap but does not queue a failed run. Keep Gickup's internal `cron` disabled. The standalone restore is interactive and must not be scheduled.

## Monitoring

Uptime Kuma receives the scheduled backup wrapper's execution outcome through a Push monitor.

- **UP:** Repository backup and log retention completed successfully.
- **DOWN:** A detected backup or retention failure was reported.
- **Missing heartbeat:** The expected report has not arrived within the configured tolerance.

The heartbeat tolerance is **25 hours (90,000 seconds)**: a 24-hour backup cycle plus one hour of allowance for scheduling or execution delays. An explicitly reported failure does not need to wait for this timeout.

Heartbeat delivery failures are recorded separately in the execution log. The missing-heartbeat timeout has not been independently tested.

The existing Uptime Kuma status page includes a BACKUP & RECOVERY display section and a footer explaining the daily backup schedule and heartbeat tolerance.

A successful heartbeat is evidence of the reported execution outcome, not independent proof of repository recoverability or secondary replication.

### Uptime Kuma Status Page

![Uptime Kuma infrastructure monitoring](images/uptime_kuma_status_page.png)

*Figure 1 — Operational status following successful unattended backup execution on 18 December 2026. Gickup monitoring history includes initial commissioning and controlled failure testing. The displayed availability percentage is not the repository backup success rate.*

### Push monitor setup

Create a Push monitor in Uptime Kuma with a heartbeat interval of 90,000 seconds, zero retries and zero resend notifications, and assign the desired notification channel. Save the generated Push URL in `/volume1/docker/monitoring/gickup/secrets/kuma_push_url.txt`, as a single line of plain text. The wrapper reads this credential using `KUMA_SECRET`. Treat the URL as a secret because it contains the monitor token. Verify an acknowledged UP report and notification delivery before relying on monitoring. The 25-hour tolerance is measured from the last heartbeat, not from the scheduled start time.

## Backup and Recovery

Gickup maintains local repository mirrors. The existing central Docker backup copies the Gickup configuration and repository directories into dated backup runs, retaining up to 45 runs. Separate Gickup secrets and execution logs are excluded from this payload.

The secondary NAS receives the historical backup directory through the existing Shared Folder Sync process.

Recovery uses an isolated SafeDirectory REVIEW workflow. Individual files can be extracted from Git mirrors without changing the original repositories or automatically uploading content to GitHub.

Primary NAS repository integrity and individual file recovery have been demonstrated. Secondary NAS synchronization and payload presence have been verified; independent recovery from the secondary copy has not been tested.

### Standalone directories and logging

| Directory | Purpose | Included in local backup payload? |
|---|---|---|
| `/volume1/docker/monitoring/gickup/config/` | Gickup settings | Yes |
| `/volume1/docker/monitoring/gickup/repositories/` | Complete local Git mirrors | Yes |
| `/volume1/docker/monitoring/gickup/secrets/` | GitHub PAT and Kuma Push URL | No |
| `/volume1/docker/monitoring/gickup/logs/` | Scheduled wrapper execution logs | No |

The wrapper retains the latest 45 execution logs, including failures and manual runs, not necessarily 45 days. Logs identify the script revision, execution times, repository activity, backup and retention exit codes, and heartbeat delivery. Early failures before log creation may leave no execution log; investigate DSM task output and missing-heartbeat alerts.

The standalone backup uses `rsync -a` without filename exclusions within configuration and repositories. Hidden files, temporary files and files ending in `.log` inside those directories are preserved. The separate secrets and activity log directories are excluded by directory selection, not by filename filtering. Keep secrets out of the included directories and repository history.

```text
/volume1/gickup_backups/
  gickup_backup_logs/
  <backup_timestamp>/
    all_config_files/
      gickup/
        config/
        repositories/
```

The standalone backup retains 45 backup runs and 45 local backup logs. Inspect its summary and success/failure markers before selecting a recovery source. The local backup does not send a heartbeat to the repository retrieval monitor.

The restore script lists eligible backups and copies the selected payload into `/volume1/docker_restore_review/<backup_timestamp>_<restore_timestamp>/gickup/`. This isolated SafeDirectory is for inspection and file extraction, not automatic production replacement. Restore directories are not automatically deleted. Git mirrors are bare repositories: use Git to inspect or extract a file rather than expecting a normal working folder. Detailed recovery instructions are provided in the [Gickup Installation and User Guide P01 (PDF)](documentation/Gickup_Installation_User_Guide_P01.pdf).

## Implementation Status

| Component | Status |
|---|---|
| Gickup configuration R02 | Operational |
| Docker Compose R02 | Operational |
| Scheduled backup wrapper R07 | Verified |
| Central Docker backup R20 | Verified |
| SafeDirectory restore R06 | Verified |
| Primary repository integrity and file recovery | Passed |
| Uptime Kuma monitoring and notifications | Verified |
| Controlled failure and recovery tests | Passed |
| Unattended overnight execution | Passed |
| Secondary NAS synchronization | Passed |
| Secondary NAS backup payload presence | Verified |
| Secondary NAS independent recovery | Not tested — accepted limitation |
| Missing-heartbeat timeout test | Not tested |
| Published wrapper R08 | Documentation-only revision; syntax and executable-line comparison passed; DSM run not tested |
| Standalone backup R03 | Isolated Linux tests on original logic; syntax and revision comparison passed; DSM not tested |
| Standalone restore R03 | Isolated Linux recovery tests on original logic; syntax and revision comparison passed; DSM not tested |
| Illustrated User Guide P01 | Approved review copy; PDF uploaded; final privacy review pending |
| Public release | Pending |

Operational commissioning was completed on 18 December 2026, with the documented testing limitations accepted.

### First unattended overnight cycle

| Activity | Result |
|---|---|
| Gickup R07 | Four repositories processed; Gickup duration 4.73 seconds; UP acknowledged |
| Central Docker backup R20 | Completed in 15 seconds; Gickup payload included |
| Shared Folder Sync | Completed at 02:12:18; duration 2 minutes 18 seconds |
| Secondary NAS inspection | Configuration and all four repository directories present; secrets and logs directories absent |

## Documentation

| Document | Purpose |
|---|---|
| [Gickup Installation and User Guide P01 (PDF)](documentation/Gickup_Installation_User_Guide_P01.pdf) | Beginner-friendly illustrated installation, operation, maintenance and recovery instructions. |
| [Engineering Development Record R05](documentation/GitHub_Repository_Backup_Recovery_Gickup.md) | Design decisions, implementation evidence, commissioning results, limitations and master task register. Private review record pending publication clearance. |

The User Guide is the recommended starting point. The engineering record provides supporting technical evidence and is not required reading before installation. P01 identifies the initial illustrated review copy; script revision identifiers remain separate.

## Security and Privacy

- GitHub authentication uses a fine-grained read-only token.
- GitHub credentials and Uptime Kuma Push URLs are stored separately from published configuration and scripts.
- No actual credentials, internal IP addresses or unsanitised diagnostics should be published.
- The repository remains private pending formal publication privacy review.
- Published configuration examples may use neutral settings instead of actual installation-specific values.

## Accepted Limitations

- Uptime Kuma and Gickup share the primary NAS; a complete primary NAS outage prevents local Kuma notifications.
- Successful backup reporting does not independently prove recoverability.
- Secondary NAS payload presence has been verified, but independent Git integrity and file recovery from that copy have not been tested.
- Manual file republication does not reconstruct GitHub account settings, issues or other service metadata.
- Secondary synchronization is not independent versioned or off-site protection.
- Retention counts backup runs, not necessarily successful runs.
- Complete remote reference and LFS coverage, source deletion preservation and missing-heartbeat timeout behaviour have not been independently verified.
- Standalone scripts have not been commissioned on native DSM; Docker-state checks in isolated testing used simulated responses.
- R08 preserves R07 operational logic but has not been run on the production NAS.
- The standalone backup root requires separate replication arrangements if secondary protection is desired.
- GitHub token renewal must be managed by the operator; a reminder is recommended, not automatically installed.

## Project Philosophy

Reuse existing infrastructure wherever practical. Keep the solution simple, maintainable, verifiable and recoverable. Introduce additional complexity only when it addresses a demonstrated requirement.

## Revision History

| Revision | Date | Change |
|---|---|---|
| R01 | 17 December 2026 | Initial private README following implementation and controlled commissioning. |
| R02 | 18 December 2026 | Record successful unattended operation, secondary NAS payload verification and operational commissioning closure. Document monitoring tolerance and status page improvements. |
| R03 | 18 December 2026 | Document integrated and standalone installation approaches, published script revisions, GitHub PAT creation, DSM scheduling, directory layout, logging, recovery and status-page screenshot. Distinguish isolated tests from native DSM commissioning. |
| R04 | 18 December 2026 | Add the approved P01 PDF User Guide and update documentation navigation and publication status. Retain commissioning evidence and testing limitations. |
