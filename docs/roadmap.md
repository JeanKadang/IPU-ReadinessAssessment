# Roadmap

Snapshot of the open issues by milestone, written 2026-12-13. The live view, with status, is the
[Roadmap project board](https://github.com/users/JeanKadang/projects/4). Priorities: P0 critical bug or
security risk, P1 important quality, reliability or user-facing improvement, P2 valuable enhancement, cleanup or testing,
P3 nice-to-have. Refresh this page when milestones change: the weekly "Roadmap drift" workflow (`build/Find-RoadmapDrift.ps1`, #395)
compares it with the open issues and opens an issue when they differ.

Latest release: [4.10.0](https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.10.0) (2026-12-13). What it
contains is in the [changelog](../CHANGELOG.md).

## 5.0.0

Next major: the Post report redesigned around what changed during the upgrade (#446), the cluster node script (#153),
the checks that wait for a run on a real server (end-of-life products #349, Oracle #442, the JSON fallback on
Windows PowerShell 4.0 #467), and the medium findings of the review of 4.9.1 (2026-12-12,
`docs/review/audit-review-gemini-4.9.1.md`). The important findings of that review were fixed in 4.10.0.

| Issue | Priority | Owner | Title |
|---|---|---|---|
| [#467](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/467) | P1 | Micker71 | fix: JSON not written when a value ends in a backslash (PS 4) |
| [#349](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/349) | P2 | Micker71 | Confirm the EOL candidates and verdicts on a real Windows Server |
| [#446](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/446) | P2 | Micker71 | feat: Post report as evidence of the change |
| [#485](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/485) | P2 | Micker71 | ConvertTo-AdLocation corrupts domain-root distinguished names ($ou.Count -eq 1) |
| [#486](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/486) | P2 | Micker71 | Missing Get-NetTCPConnection produces false ACTION / NO-GO in RDP readiness check |
| [#487](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/487) | P2 | Micker71 | Get-SpecialServerState collapses unknown Failover-Clustering ($null) to $false and runs after baseline failure |
| [#488](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/488) | P2 | Micker71 | Silent query failures in core inventory and health/workload/backup checks hide errors as clean results |
| [#489](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/489) | P2 | Micker71 | Silent query failures in printers, fileshares, network, pki, and rdp checks hide errors as clean results |
| [#490](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/490) | P2 | Micker71 | Explicit -CuTablePath and -EolSnapshotPath silently fall back to $ScriptFolder when requested file is missing |
| [#491](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/491) | P2 | Micker71 | Invoke-SfcCheck CBS.log time window overlaps trailing dism output |
| [#492](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/492) | P2 | Micker71 | CheckNeeds omits upgradepath dependency for compatscan, workloads, and special |
| [#493](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/493) | P2 | Micker71 | Slow-check planner misclassifies intentionally disabled dism/sfc as NotCompleted Problems |
| [#494](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/494) | P2 | Micker71 | 32-to-64-bit relaunch fails on common parameters and empty arrays, and logs before lock acquisition |
| [#495](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/495) | P2 | Micker71 | Protect-ReportHtml rewrites inline script/style blocks with site literals, plus redaction and 2 MB JSON gaps |
| [#496](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/496) | P2 | Micker71 | Malformed result JSON crashes Merge-IPUAssessments.ps1 and unknown statuses sort ahead of SPECIAL |
| [#497](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/497) | P2 | Micker71 | Redacted-only fleet merges collapse all HOST-1 servers into ServerCount = 1 in Teams, EOL, and Most-Common tables |
| [#498](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/498) | P2 | Micker71 | Merge-time EOL findings create inconsistent server totals and skip products that became EOL after assessment |
| [#499](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/499) | P2 | Micker71 | Merge-IPUAssessments -Mode All double-counts servers with both Pre and Post results |
| [#500](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/500) | P2 | Micker71 | Get-EolDecision ignores support end date (and support: false) when eol is false |
| [#501](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/501) | P2 | Micker71 | Get-EolCycleCandidate compares numeric segments as raw strings (10.0 vs 10.00), mis-matching SQL Server 2008 |
| [#502](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/502) | P2 | Micker71 | Get-EolSnapshotRelease and Get-IPUEolStatus.ps1 crash on directory paths or malformed/unreadable snapshots |
| [#503](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/503) | P2 | Micker71 | Compare-NetworkAdapter drops duplicate-MAC/MAC-less/IPv6-only adapters and Post emits ACTION when upgradepath failed |
| [#504](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/504) | P2 | Micker71 | HTML Copy button silently fails when clipboard API rejects and Print CSS breaks pagination and badges |
| [#509](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/509) | P2 | Micker71 | Automated data-refresh workflows fail on re-run with an open PR and stall in action_required CI |
| [#511](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/511) | P2 | Micker71 | build/New-SampleReport.ps1 and docs/samples/ contain contradictions and stale formats with no drift test |
| [#512](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/512) | P2 | JeanKadang | CODE_OF_CONDUCT.md has a blank enforcement contact address |
| [#513](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/513) | P2 | Micker71 | Build script environment/portability nits and CONTRIBUTING/PR-template omissions |
| [#153](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/153) | P3 | Micker71 | Dedicated cluster node assessment script |
| [#442](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/442) | P3 | Micker71 | feat: judge Oracle Database like SQL Server |
| [#462](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/462) | P3 | Micker71 | feat: say which IIS version the upgrade brings |

## Future

No date: needs a decision first, or depends on something outside the repo. The polish findings of the review of 4.9.1
are here too.

| Issue | Priority | Owner | Title |
|---|---|---|---|
| [#155](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/155) | P2 | Micker71 | Effort estimate per server and per batch, as ranges |
| [#175](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/175) | P2 | Micker71 | Protocols, ciphers, SMB and NTLM: who breaks after the upgrade |
| [#403](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/403) | P2 | Micker71 | Crypto and protocol defaults per release, as dated facts |
| [#404](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/404) | P2 | Micker71 | Read the explicit protocol, cipher, SMB and NTLM settings (read-only check) |
| [#405](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/405) | P2 | Micker71 | Post-upgrade run: compare protocol, cipher, SMB and NTLM settings with the Pre run |
| [#427](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/427) | P2 | JeanKadang | Confirm the TLS 1.0 and 1.1 default on a clean Windows Server 2025 |
| [#406](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/406) | P3 | Micker71 | Evidence file with the raw protocol, cipher, SMB and NTLM settings |
| [#407](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/407) | P3 | Micker71 | Investigate: which clients would break, and a side-by-side comparison mode |
| [#514](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/514) | P3 | Micker71 | Get-SqlSupportDecision returns OK instead of MANUAL when minimum service pack cannot be confirmed |
| [#515](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/515) | P3 | Micker71 | Windows Server 2025 hardware/role readiness and RDP custom-port firewall gaps |
| [#516](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/516) | P3 | Micker71 | Post-mode wording retains pre-upgrade advice for CumulativeUpdate, PendingReboot, DataVolume, and Printers |
| [#517](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/517) | P3 | Micker71 | Locale-dependent English strings in Post comparison, repadmin, and VSS shadow providers |
| [#518](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/518) | P3 | Micker71 | Runtime, CU-table, and EOL micro-edge cases (timeouts, disposal, quoting, staleness) |
| [#519](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/519) | P3 | Micker71 | Missing -Encoding UTF8 on JSON reads (PS 4/5.1) and ConvertTo-ReportJson logging side-effect during -RedactExisting |
| [#520](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/520) | P3 | Micker71 | Per-server and Fleet HTML layout/accessibility polish and standalone EOL/Merge CLI polish |
| [#521](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/521) | P3 | Micker71 | Split 40-decision-rules.ps1 by domain, move 4 impure helpers to 30-core.ps1, and deduplicate repeated logic |
| [#522](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/522) | P3 | Micker71 | Documentation drift and stale comments across docs/ and 10-parameters.ps1 |
| [#523](https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/523) | P3 | Micker71 | Build, CI, and test-suite hygiene and coverage blind spots |
