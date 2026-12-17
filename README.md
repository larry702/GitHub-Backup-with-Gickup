# GitHub Backup with Gickup

**Revision:** R01  
**Revision date:** 17 December 2026  
**Project status:** Implementation complete — unattended operational verification pending  
**Repository visibility:** Private — engineering development

## Overview

This project provides a practical, low-maintenance solution for backing up GitHub repositories to a Synology NAS using Gickup and Docker.

The objective is to maintain locally recoverable copies of GitHub repositories, including their available Git history, branches and tags, without introducing unnecessary infrastructure, recurring costs or administrative complexity.

The solution integrates with an existing Docker backup and recovery environment rather than replacing it.

## Design Objectives

- Automatically discover and back up owned GitHub repositories.
- Preserve repository contents and available Git history.
- Use read-only GitHub authentication.
- Keep credentials separate from backup data.
- Prevent simultaneous repository updates and backup copying.
- Maintain historical backup copies.
- Replicate backup data to a secondary NAS.
- Monitor scheduled backup execution using Uptime Kuma.
- Support non-destructive recovery and individual file extraction.
- Introduce no additional subscription or hardware costs.

## System Architecture

```mermaid
flowchart TD
    GH[GitHub Repositories]

    subgraph PRIMARY[Primary Synology NAS]
        DSM[DSM Task Scheduler]
        W[Gickup Backup Wrapper]
        G[Gickup Docker Container]
        R[Local Repository Mirrors]
        B[Central Docker Backup]
        H[Historical Backup Storage]
        K[Uptime Kuma]

        DSM --> W
        W --> G
        G --> R
        R --> B
        B --> H
        W -->|Execution outcome| K
    end

    subgraph SECONDARY[Secondary Synology NAS]
        S[Replicated Backup Storage]
    end

    GH -->|Read-only access| G
    H -->|Shared Folder Sync| S
    K --> N[Email Notifications]
    H --> V[SafeDirectory Recovery]
    V --> F[Recovered Repository Files]
```

## Operational Schedule

| Time | Activity |
|---|---|
| 01:00 | Gickup repository backup |
| 02:00 | Central Docker configuration and data backup |
| 02:10 | Secondary NAS synchronization |
| 03:30 | Synchronization monitoring deadline |

DSM Task Scheduler is the single scheduling authority.

Gickup runs on demand and its container is removed after execution.

## Monitoring

Uptime Kuma monitors the outcome of the scheduled Gickup backup operation using a Push monitor.

- Successful execution sends an UP heartbeat.
- Detected execution failure sends a DOWN heartbeat.
- Missing execution is intended to be detected using a 25-hour heartbeat interval.
- Heartbeat delivery failures are recorded separately.
- Email notifications report failure and recovery events.

Monitoring verifies execution outcomes but does not independently establish repository recoverability.

## Backup and Recovery

The solution maintains local Git repository mirrors and retains up to 45 central Docker backup runs.

The Gickup backup wrapper also retains the latest 45 execution logs.

Recovery is performed into an isolated SafeDirectory without overwriting production repository data.

Individual files can be extracted from recovered Git repositories for inspection or manual restoration.

Automatic destructive recovery and automatic GitHub uploads are outside the project scope.

## Implementation Status

| Component | Revision | Status |
|---|---|---|
| Gickup configuration | R02 | Verified |
| Docker Compose integration | R02 | Verified |
| Scheduled backup wrapper | R07 | Accepted |
| Central Docker backup | R20 | Accepted |
| Central Docker restore | R06 | Accepted |
| Repository integrity verification | - | Passed |
| SafeDirectory recovery | - | Passed |
| Individual file recovery | - | Passed |
| Uptime Kuma integration | - | Accepted |
| Controlled failure testing | - | Passed |
| Unattended overnight execution | - | Pending |
| Secondary NAS backup verification | - | Pending |
| Missing-heartbeat timeout test | - | Not tested |

Operational acceptance remains subject to the outstanding unattended backup and secondary NAS verification.

## Documentation

The private engineering record contains the project design,
implementation decisions, commissioning evidence and
outstanding verification activities.

[Engineering Development Record](documentation/GitHub_Repository_Backup_Recovery_Gickup.md)

## Security and Privacy

GitHub authentication tokens and Uptime Kuma Push URLs
are stored separately from repository backup data.

Credentials, actual internal network addresses and
unsanitised diagnostic information must not be published.

## Accepted Limitations

- A complete primary NAS outage may prevent monitoring
  notifications from being delivered.
- Temporary interruption of GitHub backups during a
  primary NAS outage is an accepted risk.
- Successful backup execution does not independently
  prove recoverability.
- Manual file restoration does not reconstruct all
  GitHub-hosted repository settings or metadata.
- Secondary NAS replication is not a substitute for
  independent versioned backup retention.

These limitations are accepted within the current
project scope.

## Project Philosophy

Reuse existing infrastructure before introducing new components.

Keep the implementation simple, maintainable, verifiable
and recoverable.

Avoid unnecessary engineering complexity.

## Revision History

| Revision | Date | Description |
|---|---|---|
| R01 | 17 December 2026 | Initial private project README following implementation and controlled commissioning |
