# GitHub Backup with Gickup

**Revision:** R02  
**Revision date:** 18 December 2026  
**Project status:** Operational commissioning complete — documentation and publication in progress  
**Repository visibility:** Private — engineering development

## Overview

This project provides a practical, low-maintenance solution for backing up GitHub repositories to a Synology NAS using Gickup and Docker.

The objective is to maintain locally recoverable copies of GitHub repositories, including their available Git history, branches and tags, without introducing unnecessary infrastructure, recurring costs or administrative complexity.

The solution integrates with an existing Docker backup and recovery environment rather than replacing it.

## Design Objectives

- Automatically discover owned GitHub repositories.
- Maintain local Git mirrors with history, branches, tags and applicable LFS content.
- Use read-only GitHub authentication and separate credential files.
- Prevent simultaneous repository updates and central backup copying through a shared coordination lock.
- Retain historical backups and replicate them to a secondary NAS.
- Monitor scheduled backup outcomes using Uptime Kuma.
- Support non-destructive local file recovery.
- Avoid additional expenditure and unnecessary infrastructure.

## System Architecture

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

## Operational Schedule

| Time | Activity |
|---|---|
| 01:00 | Gickup repository backup |
| 02:00 | Central Docker configuration backup |
| 02:10 | Shared Folder Sync to secondary NAS |
| 03:30 | Synchronization monitoring deadline |

DSM Task Scheduler is the single scheduling authority for Gickup. The container runs on demand and is removed after execution. Internal Gickup cron scheduling is disabled.

Times represent the installation's local scheduling configuration.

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

## Backup and Recovery

Gickup maintains local repository mirrors. The existing central Docker backup copies the Gickup configuration and repository directories into dated backup runs, retaining up to 45 runs. Separate Gickup secrets and execution logs are excluded from this payload.

The secondary NAS receives the historical backup directory through the existing Shared Folder Sync process.

Recovery uses an isolated SafeDirectory REVIEW workflow. Individual files can be extracted from Git mirrors without changing the original repositories or automatically uploading content to GitHub.

Primary NAS repository integrity and individual file recovery have been demonstrated. Secondary NAS synchronization and payload presence have been verified; independent recovery from the secondary copy has not been tested.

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
| Illustrated User Guide | Planned |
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

[Engineering Documentation](documentation/GitHub_Repository_Backup_Recovery_Gickup.md)

The private engineering record contains design decisions, implementation evidence, commissioning results, limitations and the master task list.

The illustrated installation and User Guide and standalone public backup and recovery examples are planned deliverables. The guide will explain credential creation, including obtaining the Uptime Kuma Push URL, storing it in the restricted secret file referenced by `KUMA_SECRET`, and the rationale for monitoring settings.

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

## Project Philosophy

Reuse existing infrastructure wherever practical. Keep the solution simple, maintainable, verifiable and recoverable. Introduce additional complexity only when it addresses a demonstrated requirement.

## Revision History

| Revision | Date | Change |
|---|---|---|
| R01 | 17 December 2026 | Initial private README following implementation and controlled commissioning. |
| R02 | 18 December 2026 | Record successful unattended operation, secondary NAS payload verification and operational commissioning closure. Document monitoring tolerance and status page improvements. |
