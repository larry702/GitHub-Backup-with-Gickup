# GitHub Repository Backup & Recovery — Gickup

**Revision:** R06 | **Revision date:** 18 December 2026  
**Classification:** Public-facing engineering record — release candidate  
**Status:** Stage A closed with accepted limitations; Stage B deliverables prepared and privacy review completed within agreed scope; public release and verification pending  
**Gickup version:** Image pinned; OCI label 0.10.48; binary version output inconclusive

## 01 — Purpose and scope

Provide a recoverable local copy of GitHub repositories using Gickup on the existing Synology DS1522+ Docker host. Protect those copies through the established Docker backup and secondary NAS synchronization processes. Demonstrate recovery without modifying the original GitHub repositories.

Keep the implementation simple. Reuse existing infrastructure; do not introduce another backup application, dedicated exporter, Git hosting platform or dashboard without demonstrated need. Git repository recovery is the primary objective; full GitHub account, settings and service recovery is not implied.

## 02 — Implemented architecture

```mermaid
flowchart TD
  GH[GitHub repositories] -->|Read-only| G[Gickup container]
  subgraph NAS[DS1522+ Docker host]
    D[DSM Task Scheduler] --> W[R07 wrapper]
    W --> G
    G --> R[Local Git mirrors]
    R --> B[R20 Docker backup]
    B --> S[45 retained backup runs]
    W -->|Execution outcome| K[Uptime Kuma]
    K --> E[Email notifications]
  end
  S -->|Shared Folder Sync| N[DS1813+ secondary NAS]
  S --> V[R06 SafeDirectory REVIEW]
  V --> F[Recovered files]
  H[Home Assistant on NUC] -->|Existing HA heartbeat| K
  NAS -->|DSM sync events| L[syslog-ng]
  L -->|Existing webhook| H
```

DS1813+ remains a secondary destination, not a Docker host; available approximately 22:00–04:00. Home Assistant remains on a separate NUC. Prometheus remains unchanged. Stage A provides operational protection; Stage B covers standalone public examples and manuals; release preparation is complete subject to final publication.

## 03 — Engineering baseline and evidence

Apply Home_Assistant_Engineering_Design_Principles_v01.md (16 December 2026), ED-01–ED-12. Reuse before redesign; record justified departures for approval. A documented accepted limitation is a valid outcome. Stop when agreed acceptance criteria are satisfied. DOCUMENTED and APPROVED are design statuses, not runtime PASS results.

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

Observed backup duration: 17 seconds between first and final log entries. Historical file timestamps suggest approximately 16–22 seconds. Latest margin before sync: 9 minutes 41 seconds. Retention deletion and backup completion were logged on 16 December. Historical timestamps alone do not prove successful backups. R20 manual production run on 17 December completed in 16 seconds (06:20:40–06:20:56). First unattended sequence with Gickup at 01:00 passed on 18 December; see 04.08. The existing sequence diagram above records the 16 December baseline, not a new overnight test.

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

### 04.01 — Subsequent decisions and identifier reconciliation

The original DD-01–DD-14 above are retained as the R01 historical register. All decision states in the two tables are historical R02 states; current dispositions follow in 04.02. Subsequent conversation identifiers overlapped; the following canonical identifiers supersede those conversational labels only. Where an earlier proposal conflicts with a later approved decision, the later decision governs.

| Canonical ID | Conversation ID | Decision | State |
|---|---|---|---|
| DD-15 | DD-02 | Select v0.10.48; pin verified image digest; manual upgrades | Approved selection; digest pending |
| DD-16 | DD-03 | Zero additional expenditure; no paid services or new hardware | Approved |
| DD-17 | DD-04 | Fine-grained read-only token, all owned repositories, contents and metadata read access, 365-day expiry; renewal reminder 30 days before expiry | Approved policy; compatibility not tested; reminder not scheduled |
| DD-18 | DD-05 | Discover owned public/private/new/archived/fork repositories; retain local copies after source deletion | Approved requirement; behavior not tested |
| DD-19 | DD-06 | Preserve Git files, history, branches, tags and applicable LFS; useful native metadata only; no custom metadata backup or Actions secrets | Approved scope; coverage not tested |
| DD-20 | DD-07 | Daily 01:00 local time Gickup, existing 02:00 backup and 02:10 sync; one live mirror per repository and 45 retained backup runs | Approved baseline; timing not tested |
| DD-21 | DD-08 | Include config and complete repository directories; exclude separate secrets, regenerable runtime data and images | Proposed final selection; credential leakage verification pending |
| DD-22 | DD-09 | Non-destructive local file recovery from either NAS; manual republication acceptable; no temporary remote repository required | Approved |
| DD-23 | DD-10 | Reuse Prometheus, Kuma and HA; no external monitoring service or dedicated dashboard | Approved policy; semantics not tested |
| DD-24 | DD-11 | Avoid scope creep; defer unrelated issues; approval for justified departures; stop at acceptance | Approved |

### 04.02 — R05 implemented baseline and decision dispositions

| Decision | Current disposition |
|---|---|
| DD-01–02 | Existing location and central Compose implemented. |
| DD-03–04 | R20 dedicated unfiltered copy, marked changes; R06 restore markers not added at user request. |
| DD-05 | 45 backup runs retained; schedule unchanged; unattended timing verified 18 December. |
| DD-06–07 | R06 REVIEW only for Gickup; OVERLAY excludes Gickup; no destructive recovery or automatic push. |
| DD-08 | Native metrics endpoint retained in configuration but no continuous scrape: ephemeral container. No Prometheus or catalogue changes. |
| DD-09 | Wrapper-based local Kuma heartbeat accepted; Healthchecks.io deferred. |
| DD-10 | Existing sync package and dashboard unchanged. |
| DD-11–14 | Standalone examples and illustrated manual prepared; public-facing record prepared in R06. |
| DD-15 | Image digest pinned; OCI label verified, binary version inconclusive. |
| DD-16 | No additional expenditure or hardware. |
| DD-17 | Fine-grained read-only token operational; expiry 16 December 2027; 30-day reminder planned for 16 November 2027; calendar creation not independently confirmed. |
| DD-18–19 | Four owned repositories discovered and mirrored; deletion preservation, new repository discovery and full LFS/tag coverage not independently tested. |
| DD-20 | DSM sole scheduler, daily 01:00; central backup 02:00; sync 02:10. |
| DD-21 | Config and complete repository directories copied; secrets and logs excluded. |
| DD-22 | Primary SafeDirectory individual file recovery passed; secondary payload presence verified; secondary integrity and recovery not tested by agreed stopping decision. |
| DD-23 | Kuma reused; Prometheus and HA unchanged; no external service. |
| DD-24 | Stop after agreed unattended checks; unrelated issues deferred. |

### 04.03 — Commissioning register (original CT identifiers retained)

| Test | R04 result | Evidence / remaining limitation |
|---|---|---|
| CT-01 | PARTIAL | Exact image digest and OCI label verified; binary version inconclusive; runtime configuration exercised. |
| CT-02 | PARTIAL | Four repositories including private discovered; new repository and deletion preservation not tested. |
| CT-03 | PARTIAL | Initial clone, subsequent update, bare/mirror flags, Git integrity and file extraction passed; complete remote refs and LFS not independently compared. |
| CT-04 | PARTIAL | Separate read-only secret mount; secrets/logs absent from backup; comprehensive Git remote credential scan and effective unauthorized ACL test not established. |
| CT-05 | PARTIAL | Success, invalid credential, unwritable destination, simulated wrapper failure and heartbeat delivery failure tested; unattended execution passed; missed heartbeat not tested. |
| CT-06 | PASS (tested scenarios) | Shared lock, active/unknown state, idle exact copy, failure marker and exit status tested; production normal run 16 seconds; full production failure path not tested. |
| CT-07 | PASS (presence and timing) | Unattended sync successful; configuration and four mirror directories present on DS1813+; byte equality and Git integrity not tested. |
| CT-08 | PARTIAL | Primary SafeDirectory and individual file extraction passed; secondary recovery not tested; accepted limitation. |

### 04.04 — Deployment evidence (17 December 2026)

- Image: `buddyspencer/gickup:sha-df88153@sha256:1126b58aa54f1815f95770e7f92da857377623cfb89593401cb15193014651cc`; linux/amd64; OCI revision `df881539006672d39877cbe4a117513910386f0f`; label 0.10.48. Binary `--version` inconclusive. Manual upgrades only.
- Directories under `/volume1/docker/monitoring/gickup/`: config, repositories, secrets, logs. Token and Kuma URL stored in separate single-line files; no credential values included here. Secret ACL reviewed visually; effective unauthorized access not tested. Token contents and metadata read-only, all owned repositories. No write permissions.
- Configuration R02: structured bare Git mirrors, LFS enabled, ZIP disabled; archived and fork exclusions false; wiki, issues, starred, contributed and gists disabled. Internal cron commented out. Metrics endpoint retained but not scraped.
- Compose R02: no restart policy beyond `restart: "no"`, no published ports; config and secrets read-only, repositories writable, existing bridge network. Compose validation passed. On-demand invocation: `docker compose run --rm --no-deps -T gickup`. Installed Compose rejected `--pull never`; removed. Starting the entire Compose project can inadvertently launch the one-shot service; no profile change approved.
- Dry run 04:33:28–30: four repositories discovered. Initial backup 04:35:21–26: four mirrors, approximately 2.5 MiB. Git 2.45.4 inside existing image; `git fsck --full` passed for all four. Bare and mirror flags true; main branch each; no tags observed; 48 total commits at initial inspection. LFS fetch reported, not independently validated.
- DSM task `GitHub Repository Backup - Gickup`: root, daily 01:00 local time, enabled; command `/bin/bash /volume1/docker/scripts/gickup_repository_backup.sh`. No duplicate scheduler. First unattended run passed 18 December; see 04.08.
- Wrapper R04–R06: pipefail, ANSI stripping, 45 execution logs, shared nonblocking flock, self-identifying revision/date. Controlled retention 50 to 45, unrelated file preserved, simulated exit 42 preserved, busy lock prevented Docker invocation. R06 accepted before heartbeat integration.

### 04.05 — Central backup and recovery evidence

- R20 installed at `/volume1/docker/scripts/docker_config_backup.sh`. Dedicated `rsync -a` copies config and repositories without generic exclusions. Shared lock `/tmp/gickup_repository_backup.lock` coordinates wrapper and backup. Active or unknown container state skips Gickup and marks run incomplete while preserving unrelated work where safe. Direct manual Compose invocation bypasses wrapper lock; use scheduled wrapper.
- Production R20 run 06:20:40–06:20:56: 16 seconds, no warnings, all existing services copied, Kuma stopped/restarted, 56 Grafana exports, one old run/log removed. Source versus backup config/repositories exact; four mirrors, secrets/logs absent. Existing 18 running containers preserved after expected restarts. Isolated actual-code tests: busy lock, active container, unknown state, idle copy including .log files, failure marker/exit 1 passed. Full production failure path not tested.
- R06 installed at `/volume1/docker/scripts/docker_config_restore_review_overlay.sh`. Menu 12 REVIEW only, full OVERLAY excludes Gickup. Production REVIEW 09:10–09:13 from 06:20:40 backup; exact config/repositories, four mirrors, secrets/logs absent. Production repository metadata unchanged.
- Offline file extraction from restored Uptime Kuma mirror using existing image with network disabled and read-only repository mount: `git fsck --full`, `git show main:README.md`, matching Git blob hash, nonempty approximately 12.4 KiB README readable by normal DSM user. No remote writes. OVERLAY menu 12 rejected without changes; full OVERLAY not executed. Primary recovery accepted; secondary recovery not tested by agreed stopping decision.

### 04.06 — Monitoring evidence and R07 acceptance

- Actual Gickup failure tests: read-only temporary destination 09:38:24–09:39:50, all four repositories failed after retries, exit 1; invalid temporary token 09:42:24, HTTP 401, exit 1. Live mirrors untouched. Mixed success/failure not tested; no log parsing required for tested failures.
- Kuma standalone Push monitor, 90,000 seconds (25 hours), retries 0, resend 0, dedicated email notification. UP means backup and retention succeeded; DOWN means detected failure. Missing-heartbeat timeout not tested. Initial group/duplicate monitor cleanup resolved observed amber behavior; root cause not confirmed. No Kuma restart or upgrade.
- R07 wrapper installed; R06 rollback in scripts/old. Reads separate Kuma secret, validates URL shape, uses bounded curl request and exact acknowledgement, records requested state and delivery separately. Preserves backup/retention failure exit status; delivery failure alone exits nonzero. Early failure before logging relies on timeout. No token values logged in observed tests.
- Production DSM manual run 11:14:59–11:15:05: four updates, Gickup duration 4.09 seconds, backup 0, retention 0, UP acknowledged, exit 0. Kuma green with matching timestamp/message.
- Controlled actual R07 wrapper with temporary paths and mocked Docker: exit 42 generated DOWN, real Kuma acknowledgement and preserved exit 42; recovery generated UP and exit 0. Both emails received. Mocked curl failure: backup 0, retention 0, UP requested, delivery failed, exit 1. Production repositories and logs untouched. R07 accepted.

### 04.07 — Engineering lessons retained

- Reuse existing infrastructure.
- Separate commissioning from publication.
- Least privilege and separate secrets.
- Pin immutable image references.
- Distinguish label from binary version.
- Validate Compose and actual CLI compatibility.
- Use dry runs and isolated temporary configurations.
- Use Git inside the existing image.
- Distinguish integrity from recovery and remote completeness.
- Preserve one scheduling authority.
- Match monitoring to ephemeral lifecycle.
- Preserve historical configuration rationale.
- Verify script revision before testing.
- Self-identifying logs.
- Pipefail and bounded retention.
- Preserve original failure status.
- Use actual protective code with real locks and safe mocks.
- Account for noexec temporary filesystems.
- Distinguish interactive interruption from defects.
- Test actual application failure before designing heartbeat.
- Verify standalone monitor before optional grouping.
- Retain active scripts separately from rollback versions.
- No additional investigation required solely to eliminate accepted limitations.

### 04.08 — Unattended operational acceptance (18 December 2026)

| Event | Observed evidence | Result |
|---|---|---|
| Gickup R07 | 01:00:02–01:00:08 local time; shared lock acquired; four expected repositories processed; LFS fetch reported for each; Gickup duration 4.733 seconds | PASS |
| Wrapper outcome | Backup exit 0; retention exit 0; UP requested and acknowledged; heartbeat delivery SUCCESS; heartbeat exit 0; configured maximum 45 logs | PASS |
| Kuma | UP at 01:00:08, matching wrapper log | PASS |
| Central Docker backup R20 | 02:00:02–02:00:17; 15 seconds; Gickup lock acquired and configuration/repositories copied at 02:00:11; 56 Grafana exports; 45-run/log retention reported; success marker | PASS |
| Shared Folder Sync | docker_backups result good; 02:10:00–02:12:18; 2m18s; before 03:30 cutoff | PASS |
| DS1813+ payload | File Station showed dated backup 2026_12_18_02_00_02, success marker, Gickup config and four mirror directories; conf.yml 2.7 KB; no separate secrets/logs directories visible | PASS (presence) |
| Secondary Git structure | GitHub-Backup-with-Gickup.git showed branches, hooks, info, lfs, objects and refs directories | PASS (directory presence) |
| Secondary byte comparison, Git integrity and file extraction | Not performed; user declined additional recovery work as disproportionate to the agreed objective | NOT TESTED — accepted limitation |

The 16, 17 and 18 December synchronization durations were 2m12s, 2m03s and 2m18s respectively. No significant performance penalty is evident from these limited observations. R20 reports Kuma restart, not independent application readiness. The 03:30 deadline was met by the sync timestamp; execution of the cutoff automation itself was not independently verified. Primary SafeDirectory recovery remains the demonstrated recovery scenario. No additional production changes or operational tests required. Stage A closed by agreed stopping decision; this does not convert untested scenarios into PASS.

### 04.09 — Uptime Kuma status page and heartbeat rationale

On 17 December the existing standalone Gickup Push monitor was added to the BACKUP & RECOVERY status-page display group, below HOME ASSISTANT and DATABASE. This is a presentation group, not a Group monitor. The existing CSS was retained; the green All Systems Operational banner and revised footer were visually verified. Historical amber/red commissioning bars remain; the displayed availability percentage is not a backup success rate.

Footer distinguishes HA/database service checks every 60 seconds, HA heartbeat every 60 seconds with 180-second tolerance, and Gickup daily at 01:00 with 25-hour tolerance. Legend: green operational, amber pending, red down. Hosting statement identifies DS1522+ and separate UPS protection without implying independence from Gickup itself.

The 90,000-second timeout is 24 hours between daily runs plus one hour of allowance for scheduling or execution delays. It is measured from the last heartbeat, not from midnight. A reported DOWN failure does not wait for this timeout. A missed heartbeat is detected after the tolerance if Kuma is available; actual timeout behavior remains untested. The allowance is not a retry mechanism and does not guarantee completion before the 02:00 central backup. Explain the tradeoff between premature alerts and delayed missing-run detection in the User Guide, including local-time daylight-saving effects where applicable.

### 04.10 — Private repository publication progress

Private GitHub development repository: main README R03, engineering record R04, configuration/conf.yml R02, configuration/docker-compose-gickup.yml R02 (neutral timezone example), scripts/gickup_repository_backup.sh R08, scripts/gickup_backup.sh R03 and scripts/gickup_restore.sh R03. User confirmed script uploads and README update on 18 December. R04 commit previously confirmed. R05 prepared for replacement; not yet committed. Status-page screenshot added at images/uptime_kuma_status_page.png and linked in README. Publication remains private; no live repository inspection performed for this revision.

### 04.11 — Standalone script development and educational revisions (18 December)

DD-11 implemented using the existing R20 backup and R06 restore frameworks. Standalone examples are alternatives to central Docker backup integration, not additional production tasks.

| Component | Published revision | Production revision / evidence |
|---|---|---|
| Scheduled repository retrieval wrapper | R08 | R07 commissioned; R08 comments, spacing and revision only |
| Local historical backup | R03 | Standalone example; original R01 logic tested in isolated Linux; not installed on DSM |
| SafeDirectory restore | R03 | Standalone example; original R01 logic tested in isolated Linux; not installed on DSM |

Implementation decisions:

- Separate standalone archive root `/volume1/gickup_backups` prevents retention from touching central Docker backup history. Existing secondary sync does not automatically cover this root.
- Shared retrieval lock `/tmp/gickup_repository_backup.lock` coordinates copying with Gickup execution. Docker active-container and unknown-state checks fail closed.
- Separate archive lock `/tmp/gickup_local_archive.lock` coordinates standalone backup retention and restore. Do not delete lock files to force execution.
- Copy configuration and repositories using unfiltered `rsync -a`; preserve hidden, temporary and .log files within selected directories. Exclude separate secrets and activity logs by directory selection. Included repository history can still contain sensitive data.
- Retain 45 backup runs and 45 local backup logs. Standalone ownership marker protects unrelated archive directories from retention. Success/failure markers and summaries distinguish incomplete copies.
- REVIEW only into `/volume1/docker_restore_review/<backup_timestamp>_<restore_timestamp>/gickup/`; no production overwrite or automatic GitHub push. Restore directories are not automatically pruned.
- Local historical backup does not report to the retrieval Push monitor. Each stage has separate evidence and logs.

Reported isolated R01 tests passed: Bash syntax, complete configuration and repository copying, preservation of hidden/temp/log files, separate secrets/log exclusions, busy lock protection, 45-run and log retention, unrelated directory preservation, restore cancellation, SafeDirectory copy, Git fsck and individual README extraction. Docker active/unknown-state responses were simulated. R02 expanded explanatory comments; R03 added whitespace and consistent formatting. Syntax and executable-line comparison reported passed for documentation revisions; full operational tests were not repeated. R08 wrapper likewise received explanatory comments and spacing; syntax and executable-line comparison reported passed. Static privacy checks reported passed. These results are conversation-recorded development evidence, not new runtime tests performed for R05. Native DSM acceptance of R03/R08 remains NOT TESTED.

### 04.12 — Reader education and credential lifecycle

User approved a 10th-grade reading level and self-contained script comments explaining why operations exist, prerequisites, configuration, scheduling, locks, error handling, security, retention and troubleshooting. Use blank lines between logical groups and two-space indentation. Preserve executable logic during documentation-only revisions.

README R03 documents both installation approaches, PAT creation, read-only permissions, DSM scheduler commands, Kuma Push URL creation, directory purposes, monitoring and recovery. The illustrated User Guide must expand these into step-by-step procedures with expected results, failure actions and sanitised screenshots. Home Assistant is not required for standalone Gickup.

PAT renewal: actual expiry recorded as 16 December 2027; recommended one-off all-day calendar reminder on 16 November 2027, titled “GitHub – Renew Gickup Personal Access Token (PAT)”. User requested event wording; event creation not confirmed. Create replacement with equivalent minimum permissions, update restricted credential file, run retrieval and verify log and heartbeat, then revoke old token and schedule next reminder. Never include token value in calendar or documentation. Explain token name versus secret value, 365-day expiry subject to GitHub policy, all owned repositories versus selected repositories, and read-only Contents/Metadata. Explain separate Kuma Push URL credential and 25-hour tolerance. GitHub interface navigation in README has not been independently rechecked.

Logging education must distinguish wrapper logs under `/volume1/docker/monitoring/gickup/logs/`, local backup logs under `/volume1/gickup_backups/gickup_backup_logs/`, and restore logs in each SafeDirectory. Explain that 45 executions are not necessarily 45 days, early failures may precede log creation, and wrapper lock release precedes log retention; avoid overlapping manual and scheduled retrieval runs.


## 05 — Monitoring design boundaries

| Protection stage | Evidence required |
|---|---|
| GitHub to Gickup | Successful repository retrieval, discovery coverage and failure reporting |
| Gickup to Docker backup | Consistent copy and successful backup completion |
| Docker backup to DS1813+ | Existing synchronization success plus verification of Gickup payload |
| Recovery | Restore to SafeDirectory and verify repository contents and history |

Prometheus scrape success is not proof of backup success. A local Kuma heartbeat cannot alert while its host is offline; independent HA NAS monitoring covers host availability but not necessarily missed Gickup jobs. Native continuous scraping was not adopted. Wrapper heartbeat and alert delivery passed controlled tests; missing-heartbeat timeout remains untested. The DS1813+ daytime DOWN condition is expected; its handling is not defined in the supplied target catalogue. Preserve existing behaviour.

## 06 — Affected files and deliverables

| File | Planned action |
|---|---|
| /volume1/docker/docker-compose.yml | Add Gickup service |
| /volume1/docker/monitoring/gickup/ | Create configuration and repository storage; credential layout proposed in DD-21 |
| /volume1/docker/scripts/docker_config_backup.sh | R19 → R20 installed and accepted |
| /volume1/docker/scripts/docker_config_restore_review_overlay.sh | R05 → R06 installed and accepted |
| /volume1/docker/monitoring/prometheus/prometheus.yml | Unchanged; no scrape job or reload |
| /config/docker_monitoring_catalogue.yaml | R07 unchanged; 43 checks |
| Uptime Kuma configuration | Standalone Push monitor implemented |
| /volume1/docker/scripts/gickup_repository_backup.sh | R07 installed and accepted; R08 published privately, not deployed |
| Existing HA sync package and dashboard | No changes anticipated |
| Existing SNMP exporter and MIB files | No changes anticipated |
| gickup_backup.sh | R03 published privately; isolated Linux tests of original logic; DSM not tested |
| gickup_restore.sh | R03 published privately; REVIEW only; DSM not tested |
| GitHub_Repository_Backup_Recovery_Gickup.md | Public-facing engineering record; private working copies retained |
| Illustrated Word manual | Installation, operation and recovery guide |

## 07 — Master task list

Original phase identifiers retained below. Earlier conversational review labels used a different ordering within Phase 02; this register reconciles them to the original task subjects. Checked items indicate completed work or design disposition, not blanket runtime PASS. Partial and deferred items are annotated; original numbering retained. Live conversation step labels may differ. Stage B release preparation recorded; original checkpoints retained.

### Phase 01 — Scope
- [x] 01.01 Establish objective.
- [x] 01.02 Select Gickup in principle.
- [x] 01.03 Finalize repository backup and recovery requirements.
- [ ] 01.04 Approve consolidated task list.

### Phase 02 — Infrastructure review
- [x] 02.01 Review existing documentation standard.
- [x] 02.02 Review Compose.
- [x] 02.03 Review directories and agree Gickup location.
- [x] 02.04 Review backup script and schedule.
- [x] 02.05 Review restore script and SafeDirectory.
- [x] 02.06 Finalize credential handling requirements.
- [x] 02.07 Review Prometheus, SNMP and MIB integration boundaries.
- [x] 02.08 Review Uptime Kuma architecture.
- [x] 02.09 Review HA monitoring catalogue.
- [x] 02.10 Review secondary NAS arrangements.
- [x] 02.11 Compile preliminary affected-file register (Section 06).
- [x] 02.12 Review HA Shared Folder Sync package and dashboard.

### Phase 03 — Technical design
- [x] 03.01 Select and pin verified stable Gickup version. — Pinned image; binary version inconclusive.
- [x] 03.02 Define least-privilege GitHub permissions and credential storage.
- [x] 03.03 Define repository discovery and coverage. — Design complete; full discovery coverage not tested.
- [ ] 03.04 Verify history, branches, tags, LFS and metadata coverage; document exclusions.
- [x] 03.05 Agree backup schedule and retention; avoid overlap with Docker backup.
- [x] 03.06 Define storage layout, capacity and permissions.
- [x] 03.07 Verify native metrics, heartbeat and alerting capabilities. — Wrapper selected; native scrape not adopted.
- [x] 03.08 Define safe recovery procedure and acceptance criteria (design agreed; runtime not tested).
- [ ] 03.09 Approve technical design before deployment. — Implementation accepted in stages; formal gate approval not independently recorded.

### Phase 04 — Deployment
- [x] 04.01 Configure credentials securely.
- [x] 04.02 Create directories and permissions.
- [x] 04.03 Create documented Gickup configuration.
- [x] 04.04 Extend Compose with marked boundaries.
- [x] 04.05 Validate configuration and rollback plan.
- [x] 04.06 Deploy Gickup.
- [x] 04.07 Verify initial repository backup.
- [x] 04.08 Verify scheduled execution and discovery. — Manual and unattended DSM execution passed.

### Phase 05 — Docker backup and restore integration
- [x] 05.01 Extend backup script R19 to R20.
- [x] 05.02 Extend restore script R05 to R06.
- [x] 05.03 Ensure consistent, complete repository copies without global exclusions.
- [ ] 05.04 Verify secure handling of credentials in backups. — Payload exclusions verified; comprehensive credential scan not established.
- [x] 05.05 Execute backup; verify existing functionality, status and duration.
- [x] 05.06 Restore to SafeDirectory.
- [x] 05.07 Verify restored files and repository data.
- [x] 05.08 Verify secondary NAS copy and overnight timing. — Presence and timing verified; byte equality not tested.

### Phase 06 — Monitoring integration
- [x] 06.01 Verify useful Gickup metrics. — Ephemeral metrics not useful for continuous scraping.
- [x] 06.02 Add Prometheus job if supported. — Not required; no change.
- [x] 06.03 Verify backup success heartbeat and failure semantics in Kuma if supported.
- [x] 06.04 Update HA catalogue if required. — Not required; no change.
- [x] 06.05 Add minimal existing-dashboard presentation only if useful. — Not required; no dashboard change.
- [ ] 06.06 Test failure and missed-run detection and notification delivery. — Failure/recovery emails passed; missed-run timeout not tested.
- [ ] 06.07 Verify existing SNMP/MIB monitoring remains intact. — No SNMP/MIB changes; separate post-change test not recorded.
- [x] 06.08 Verify Gickup coverage through existing synchronization monitoring. — Sync result good and destination payload presence verified; no new HA changes.

### Phase 07 — Recovery acceptance
- [x] 07.01 Define non-destructive local recovery scenario using existing repositories (no temporary remote required).
- [x] 07.02 Recover repository content.
- [ ] 07.03 Verify files, branches, tags and commit history. — Primary integrity/file evidence passed; full refs/LFS comparison not tested.
- [ ] 07.04 Recover from secondary NAS copy. — NOT TESTED; user declined additional effort; accepted limitation, no further operational test planned.
- [x] 07.05 Confirm original GitHub repository unchanged. — No remote write operation performed; remote comparison not independently established.
- [ ] 07.06 Verify reproducible recovery instructions.
- [x] 07.07 Approve recovery acceptance evidence. — Primary recovery accepted; secondary recovery not independently tested; agreed operational stopping point.

### Phase 08 — Documentation and publication
- [x] 08.01 Maintain engineering record (R01 initiated). — R05 committed; R06 prepared for release.
- [x] 08.02 Produce illustrated installation and configuration guide. — P01 PDF uploaded. — P01 PDF uploaded.
- [x] 08.03 Document routine operation. — User Guide P01. — User Guide P01.
- [x] 08.04 Document repository recovery. — User Guide P01. — User Guide P01.
- [ ] 08.05 Update affected Docker documentation.
- [x] 08.06 Record versions and actual test results. — R06 records current evidence.
- [x] 08.07 Complete publication privacy review. — Routine review completed; limitations below. — Routine review completed; limitations below.
- [ ] 08.08 Final acceptance and closure.
- [x] 08.09 Develop standalone gickup_backup.sh. — R03 published privately.
- [x] 08.10 Develop standalone gickup_restore.sh (approved). — R03 published privately.
- [x] 08.11 Independently test both public scripts. — Isolated Linux tests of original logic passed; Docker responses simulated; native DSM not tested.
- [x] 08.12 Document standalone installation and execution. — README and User Guide P01.
- [x] 08.13 Review standalone scripts for publication privacy. — Static script checks passed; routine repository/history review completed.
- [x] 08.14 Provide Synology Task Scheduler execution example. — README R03 includes commands and example schedule.
- [x] 08.15 Provide illustrated scheduler configuration and validation. — User Guide P01. — User Guide P01.
- [x] 08.16 Document existing synchronization architecture. — README and User Guide P01.
- [x] 08.17 Prepare sanitised monitoring example and screenshots. — Status-page screenshot published privately; routine privacy review completed.
- [x] 08.18 Assess separate Synology Shared Folder Sync Monitoring publication; defer implementation. — Deferred by agreed scope.

### Approval gates

| Gate | Requirement | Status |
|---|---|---|
| G01 | Scope and task list approval | Pending |
| G02 | Infrastructure review acceptance | Pending formal approval |
| G03 | Technical design approval | Pending |
| G04 | Docker backup and SafeDirectory recovery | Primary tests passed; R20/R06 accepted |
| G05 | GitHub repository recovery acceptance | Primary accepted; secondary recovery not tested, limitation accepted; operational gate closed |
| G06 | Documentation and closure | Pending |

## 08 — Documentation standard

Use the existing Uptime Kuma engineering record and illustrated manual as reference. Include revision/date, numbered sections, architecture and sequence diagrams, annotated screenshots, actual commissioning evidence, failure and recovery tests, clear limitations and revision history. The Word manual should include cover, contents, figures, consistent headings and tables, page/revision footer, and precise instructions with expected results and failure actions. Explain unfamiliar concepts for a technically interested 10th-grade reader. Distinguish read-only, operational and potentially disruptive steps.

Public scripts must be independently usable and tested, derived from the production methodology, with no embedded credentials. The public restore example uses SafeDirectory only. No additional permanent production scheduler task is needed for the public example. Document Synology scheduling and optional cron alternative. Explain why each important configuration value was selected, consequences of higher/lower values, and when to adapt it. Include the 25-hour heartbeat rationale, how to create a Kuma Push monitor and obtain its URL, create and protect kuma_push_url.txt, configure KUMA_SECRET, test UP/DOWN and email notifications, and replace compromised credentials. Include expected results and sanitised screenshots.

## 09 — Privacy and limitations

Use a pseudonymous public identity and sanitise actual internal addresses, webhook identifiers, credentials, personal contact details and screenshots. Retain a local copy independent of GitHub. The agreed publication policy is proportionate review, not absolute anonymity. The existing development repository may be released following routine checks; history rewriting is not justified by the findings.

### 09.01 — Publication verification (18 December 2026)

- User confirmed README R04 PDF link works and documentation README R02 was updated.
- Refreshed the existing Gickup mirror; user confirmed successful heartbeat. A Windows clone attempt failed and was not investigated further.
- Offline, read-only Git scan of 25 reachable commits at `6af5696` completed. Git integrity check passed; 11 expected files were listed. No matches were reported for the tested GitHub credential, private key, internal IP, heartbeat URL or embedded email patterns.
- Commit author and committer email addresses were reviewed: GitHub pseudonymous noreply and GitHub system noreply only. No personal email identified. No history rewrite planned.
- Routine PDF text/standard metadata and screenshot review reported satisfactory; engineering record classification updated in R06. Binary equality with GitHub copies and exhaustive embedded illustration inspection were not established. The text scan excluded binary files and did not establish absence of all sensitive information or personal names.
- User approved MIT licensing for original project scripts and documentation and confirmed licence installation. Attribution: `Copyright (c) 2026 larry702`. Third-party material retains its applicable licence.
- Audit scope excludes forensic examination of unreachable Git objects. Residual privacy risk accepted. Later licence and R06 commits were not part of the 25-commit scan.


Shared Folder Sync is a secondary copy, not independent versioned or off-site protection. Retention counts backup runs, not necessarily successful runs. Gickup is deployed and controlled tests passed as recorded above. Storage growth, complete repository coverage, source deletion preservation, full LFS/ref comparison, effective unauthorized ACL access and missing-heartbeat timeout remain unverified. Complete primary NAS outage prevents local Kuma notification; accepted risk. No second Kuma or external service. Earlier configuration reviews are not a substitute for runtime validation. Existing scheduler comments about timing and logging require eventual reconciliation. Separate Synology monitoring publication is deferred. Secondary NAS byte equality, Git integrity and file recovery were not independently tested; accepted at the operational stopping point. Screenshots containing actual internal addresses must be sanitised before publication.

## 10 — Next action

Commit R06 to the existing repository, confirm the licence and documentation links, then obtain public-release approval. Change visibility and verify the public-facing repository without signing in. Formal G01–G03 approvals are not independently established; no repeated infrastructure reviews are planned. Container Manager update-indicator investigation remains deferred. No further production changes or NAS tests planned.

Checkpoint accounting: 63 of 74 original checkpoints marked complete or dispositioned. This is task-register progress, not a runtime test pass percentage. Remaining partial items and accepted limitations are not automatically converted to PASS.


## 11 — Revision history

| Revision | Date | Change |
|---|---|---|
| R01 | 2026-12-16 | Initial consolidated private engineering baseline, operational evidence, decision register and expanded task list. |
| R02 | 2026-12-16 | Consolidate subsequent decisions, reconcile duplicate identifiers, adopt engineering baseline, clarify recovery and monitoring scope, record commissioning criteria and unresolved verification. Draft for review; no implementation or runtime PASS claims. |
| R03 | 2026-12-17 | Record installed configuration and pinned image, R07/R20/R06 acceptance, actual commissioning evidence, monitoring decisions, limitations and pending unattended/secondary verification; preserve original identifiers. |
| R04 | 2026-12-18 | Record unattended execution, secondary payload presence, accepted recovery limitation, operational closure, status-page changes, heartbeat rationale, private publication progress and bullet-format engineering lessons; retain historical identifiers and untested statuses. |
| R05 | 2026-12-18 | Record standalone R03 scripts, R08 wrapper documentation revision, README R03 publication, educational standard, PAT renewal guidance and updated checkpoints; preserve production evidence and untested limitations. |
| R06 | 2026-12-18 | Record User Guide P01, navigation updates, proportionate privacy audit, MIT licence and release readiness; preserve operational evidence and limitations. Public release pending. |
