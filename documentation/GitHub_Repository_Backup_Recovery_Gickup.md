# GitHub Repository Backup & Recovery — Gickup

**Revision:** R01 | **Revision date:** 16 December 2026  
**Classification:** PRIVATE — Engineering working record  
**Status:** Infrastructure review substantially complete; technical design pending approval  
**Gickup version:** Not yet selected

## 01 — Purpose and scope

Provide a recoverable local copy of GitHub repositories using Gickup on the existing Synology DS1522+ Docker host. Protect those copies through the established Docker backup and secondary NAS synchronization processes. Demonstrate recovery without modifying the original GitHub repositories.

Keep the implementation simple. Reuse existing infrastructure; do not introduce another backup application, dedicated exporter, Git hosting platform or dashboard without demonstrated need. Git repository recovery is the primary objective; full GitHub account, settings and service recovery is not implied.

## 02 — Existing architecture

```mermaid
flowchart TD
  GH[GitHub repositories] --> G[Gickup - proposed]
  subgraph NAS[DS1522+ Docker host]
    G --> B[Docker backup R20 - proposed]
    B --> S[45 retained backup runs]
    G -. proposed metrics .-> P[Prometheus]
    G -. proposed heartbeat .-> K[Uptime Kuma]
  end
  S -->|Shared Folder Sync| N[DS1813+ secondary NAS]
  H[Home Assistant on NUC] -->|Existing 60-second HA heartbeat| K
  H -->|Existing NAS monitoring| NAS
  NAS -->|Existing sync event pipeline| H
```

The DS1813+ is a secondary destination, not a Docker host. Its scheduled overnight availability is approximately 22:00–04:00. Home Assistant runs on a separate NUC. Uptime Kuma and Prometheus run on the DS1522+.

## 03 — Engineering baseline and evidence

| Component | Existing state | Review status |
|---|---|---|
| Docker Compose | Central configuration; shared omada-observability network | Reviewed |
| Docker backup | docker_config_backup.sh R19; 45 retained runs | Reviewed |
| Docker restore | docker_config_restore.sh R05; REVIEW and OVERLAY modes | Reviewed |
| Secondary backup | Shared Folder Sync of docker_backups | Reviewed |
| HA sync monitoring | synology_shared_folder_sync.yaml R15 | Reviewed |
| HA sync dashboard | view_synology_shared_folder_sync_detail.yaml R11 | Reviewed |
| Prometheus | 17 jobs, 43 configured targets | Reviewed |
| HA target catalogue | docker_monitoring_catalogue.yaml R07; 43 checks | Reviewed |
| Uptime Kuma | Existing HA heartbeat and independent HA availability checks | Architecture reviewed |

### 03.01 — Overnight sequence

| Time | Event | Evidence |
|---|---|---|
| 22:00 | Secondary NAS powers on | User-reported approximate schedule |
| 02:00:02 | Docker backup first logged entry | 16 Dec execution log |
| 02:00:19 | Docker backup completion | 16 Dec execution log |
| 02:10 | Shared Folder Sync starts | DSM schedule |
| 02:12:12 | Docker synchronization completes | HA sync report |
| 03:30 | HA synchronization completion cutoff | Existing monitoring package |
| 04:00 | Secondary NAS powers down | User-reported approximate schedule |

```mermaid
sequenceDiagram
  participant D as DS1522+ backup script
  participant S as Shared Folder Sync
  participant N as DS1813+
  participant H as Home Assistant
  Note over N: Available from approximately 22:00
  D->>D: 02:00:02 Start backup
  D->>D: 02:00:19 Report completion
  S->>N: 02:10 Synchronize backup directory
  S->>H: 02:12:12 Successful sync event
  H->>H: 03:30 Check expected tasks
  Note over N: Powers down approximately 04:00
```

Observed backup duration: 17 seconds between first and final log entries. Historical file timestamps suggest approximately 16–22 seconds. Latest margin before sync: 9 minutes 41 seconds. Retention deletion and backup completion were logged on 16 December. Historical timestamps alone do not prove successful backups. Re-measure after Gickup integration.

## 04 — Design decision register

| ID | Decision | State |
|---|---|---|
| DD-01 | Store Gickup under /volume1/docker/monitoring/gickup/ | Agreed |
| DD-02 | Extend existing central Compose configuration | Agreed direction |
| DD-03 | Extend R19 backup to R20; dedicated unfiltered Gickup copy; leave global exclusions unchanged | Agreed direction |
| DD-04 | Mark START/STOP of all Gickup-specific changes, including distributed changes | Required |
| DD-05 | Preserve 45-run retention and existing overnight schedule | Proposed; verify performance |
| DD-06 | Extend restore R05 to R06; SafeDirectory REVIEW first | Proposed; OVERLAY decision open |
| DD-07 | No automatic push to GitHub or destructive recovery | Required |
| DD-08 | Native Prometheus metrics and catalogue registration | Proposed; verify release capabilities |
| DD-09 | Investigate local Uptime Kuma heartbeat; defer Healthchecks.io | Proposed |
| DD-10 | Preserve existing Shared Folder Sync package and dashboard | No changes anticipated |
| DD-11 | Publish standalone backup and restore scripts; restore script approved | Backup example proposed; restore approved |
| DD-12 | Document Synology Task Scheduler as primary public scheduling method | Proposed |
| DD-13 | Maintain private engineering record and clean sanitised public edition | Agreed direction |
| DD-14 | Use Uptime Kuma documentation as visual and engineering standard | Required |

## 05 — Monitoring design boundaries

| Protection stage | Evidence required |
|---|---|
| GitHub to Gickup | Successful repository retrieval, discovery coverage and failure reporting |
| Gickup to Docker backup | Consistent copy and successful backup completion |
| Docker backup to DS1813+ | Existing synchronization success plus verification of Gickup payload |
| Recovery | Restore to SafeDirectory and verify repository contents and history |

Prometheus scrape success is not proof of backup success. A local Kuma heartbeat cannot alert while its host is offline; independent HA NAS monitoring covers host availability but not necessarily missed Gickup jobs. Native metrics, heartbeat semantics and alert delivery must be verified. The DS1813+ daytime DOWN condition is expected; its handling is not defined in the supplied target catalogue. Preserve existing behaviour.

## 06 — Affected files and deliverables

| File | Planned action |
|---|---|
| /volume1/docker/docker-compose.yml | Add Gickup service |
| /volume1/docker/monitoring/gickup/ | Create configuration and repository storage; credential layout TBD |
| /volume1/docker/scripts/docker_config_backup.sh | R19 → R20 |
| docker_config_restore.sh | R05 → R06 |
| /volume1/docker/monitoring/prometheus/prometheus.yml | Add native scrape job if validated |
| /config/docker_monitoring_catalogue.yaml | R07 → R08 if scrape job added; 43 → 44 checks |
| Uptime Kuma configuration | Potential push monitor |
| Existing HA sync package and dashboard | No changes anticipated |
| Existing SNMP exporter and MIB files | No changes anticipated |
| gickup_backup.sh | Standalone public example |
| gickup_restore.sh | Standalone SafeDirectory recovery example |
| GitHub_Repository_Backup_Recovery_Gickup.md | Living private engineering record |
| Illustrated Word manual | Installation, operation and recovery guide |

## 07 — Master task list

Original phase identifiers retained below. Earlier conversational review labels used a different ordering within Phase 02; this register reconciles them to the original task subjects. Checked items indicate review or agreement, not runtime commissioning. Proposed additions remain subject to approval.

### Phase 01 — Scope
- [x] 01.01 Establish objective.
- [x] 01.02 Select Gickup in principle.
- [ ] 01.03 Finalize repository backup and recovery requirements.
- [ ] 01.04 Approve consolidated task list.

### Phase 02 — Infrastructure review
- [x] 02.01 Review existing documentation standard.
- [x] 02.02 Review Compose.
- [x] 02.03 Review directories and agree Gickup location.
- [x] 02.04 Review backup script and schedule.
- [x] 02.05 Review restore script and SafeDirectory.
- [ ] 02.06 Finalize credential handling requirements.
- [x] 02.07 Review Prometheus, SNMP and MIB integration boundaries.
- [x] 02.08 Review Uptime Kuma architecture.
- [x] 02.09 Review HA monitoring catalogue.
- [x] 02.10 Review secondary NAS arrangements.
- [x] 02.11 Compile preliminary affected-file register (Section 06).
- [x] 02.12 Review HA Shared Folder Sync package and dashboard.

### Phase 03 — Technical design
- [ ] 03.01 Select and pin verified stable Gickup version.
- [ ] 03.02 Define least-privilege GitHub permissions and credential storage.
- [ ] 03.03 Define repository discovery and coverage.
- [ ] 03.04 Verify history, branches, tags, LFS and metadata coverage; document exclusions.
- [ ] 03.05 Agree backup schedule and retention; avoid overlap with Docker backup.
- [ ] 03.06 Define storage layout, capacity and permissions.
- [ ] 03.07 Verify native metrics, heartbeat and alerting capabilities.
- [ ] 03.08 Define safe recovery procedure and acceptance criteria.
- [ ] 03.09 Approve technical design before deployment.

### Phase 04 — Deployment
- [ ] 04.01 Configure credentials securely.
- [ ] 04.02 Create directories and permissions.
- [ ] 04.03 Create documented Gickup configuration.
- [ ] 04.04 Extend Compose with marked boundaries.
- [ ] 04.05 Validate configuration and rollback plan.
- [ ] 04.06 Deploy Gickup.
- [ ] 04.07 Verify initial repository backup.
- [ ] 04.08 Verify scheduled execution and discovery.

### Phase 05 — Docker backup and restore integration
- [ ] 05.01 Extend backup script R19 to R20.
- [ ] 05.02 Extend restore script R05 to R06.
- [ ] 05.03 Ensure consistent, complete repository copies without global exclusions.
- [ ] 05.04 Verify secure handling of credentials in backups.
- [ ] 05.05 Execute backup; verify existing functionality, status and duration.
- [ ] 05.06 Restore to SafeDirectory.
- [ ] 05.07 Verify restored files and repository data.
- [ ] 05.08 Verify secondary NAS copy and overnight timing.

### Phase 06 — Monitoring integration
- [ ] 06.01 Verify useful Gickup metrics.
- [ ] 06.02 Add Prometheus job if supported.
- [ ] 06.03 Verify backup success heartbeat and failure semantics in Kuma if supported.
- [ ] 06.04 Update HA catalogue if required.
- [ ] 06.05 Add minimal existing-dashboard presentation only if useful.
- [ ] 06.06 Test failure and missed-run detection and notification delivery.
- [ ] 06.07 Verify existing SNMP/MIB monitoring remains intact.
- [ ] 06.08 Verify Gickup coverage through existing synchronization monitoring.

### Phase 07 — Recovery acceptance
- [ ] 07.01 Define non-destructive test repository and recovery scenario.
- [ ] 07.02 Recover repository content.
- [ ] 07.03 Verify files, branches, tags and commit history.
- [ ] 07.04 Recover from secondary NAS copy.
- [ ] 07.05 Confirm original GitHub repository unchanged.
- [ ] 07.06 Verify reproducible recovery instructions.
- [ ] 07.07 Approve recovery acceptance evidence.

### Phase 08 — Documentation and publication
- [ ] 08.01 Maintain engineering record (R01 initiated).
- [ ] 08.02 Produce illustrated installation and configuration guide.
- [ ] 08.03 Document routine operation.
- [ ] 08.04 Document repository recovery.
- [ ] 08.05 Update affected Docker documentation.
- [ ] 08.06 Record versions and actual test results.
- [ ] 08.07 Complete publication privacy review.
- [ ] 08.08 Final acceptance and closure.
- [ ] 08.09 Develop standalone gickup_backup.sh.
- [ ] 08.10 Develop standalone gickup_restore.sh (approved).
- [ ] 08.11 Independently test both public scripts.
- [ ] 08.12 Document standalone installation and execution.
- [ ] 08.13 Review standalone scripts for publication privacy.
- [ ] 08.14 Provide Synology Task Scheduler execution example.
- [ ] 08.15 Provide illustrated scheduler configuration and validation.
- [ ] 08.16 Document existing synchronization architecture.
- [ ] 08.17 Prepare sanitised monitoring example and screenshots.
- [ ] 08.18 Assess separate Synology Shared Folder Sync Monitoring publication; defer implementation.

### Approval gates

| Gate | Requirement | Status |
|---|---|---|
| G01 | Scope and task list approval | Pending |
| G02 | Infrastructure review acceptance | Pending formal approval |
| G03 | Technical design approval | Pending |
| G04 | Docker backup and SafeDirectory recovery | Pending |
| G05 | GitHub repository recovery acceptance | Pending |
| G06 | Documentation and closure | Pending |

## 08 — Documentation standard

Use the existing Uptime Kuma engineering record and illustrated manual as reference. Include revision/date, numbered sections, architecture and sequence diagrams, annotated screenshots, actual commissioning evidence, failure and recovery tests, clear limitations and revision history. The Word manual should include cover, contents, figures, consistent headings and tables, page/revision footer, and precise instructions with expected results and failure actions. Explain unfamiliar concepts for a technically interested 10th-grade reader. Distinguish read-only, operational and potentially disruptive steps.

Public scripts must be independently usable and tested, derived from the production methodology, with no embedded credentials. The public restore example uses SafeDirectory only. No additional permanent production scheduler task is needed for the public example. Document Synology scheduling and optional cron alternative.

## 09 — Privacy and limitations

Keep this record private. Use a pseudonymous public identity and sanitise actual internal addresses, webhook identifiers, credentials, personal contact details and screenshots. Do not make a private development repository public without addressing its history; prefer a clean public repository containing approved deliverables. Retain a local copy independent of GitHub.

Shared Folder Sync is a secondary copy, not independent versioned or off-site protection. Retention counts backup runs, not necessarily successful runs. Gickup version, repository coverage, storage growth, credential policy and native monitoring are not yet verified. No Gickup deployment or runtime tests have been performed. Earlier configuration reviews are not a substitute for runtime validation. Existing scheduler comments about timing and logging require eventual reconciliation. Separate Synology monitoring publication is deferred.

## 10 — Next action

Review and approve this R01 baseline and task register. Resolve remaining scope and credential requirements, then enter Phase 03. Verify Gickup release documentation before producing configuration or code. No production changes are authorized by this record.

## 11 — Revision history

| Revision | Date | Change |
|---|---|---|
| R01 | 2026-12-16 | Initial consolidated private engineering baseline, operational evidence, decision register and expanded task list. |
