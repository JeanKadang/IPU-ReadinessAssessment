# Repository & Codebase Review: IPU-ReadinessAssessment (v4.9.1+)

| | |
|---|---|
| **Reviewed** | 2026-12-12 |
| **Code state** | `main` at `fefe153` (v4.9.1 + 12 commits; local working tree `f8c81c1`), 584 commits |
| **Scope** | Entire repository: all 3 built scripts and 24 source parts (`src/assessment/`, `src/merge/`, `src/eol/`), data snapshots (`cu-table.json`, `eol-snapshot.json`), 16 build/CI scripts (`build/`), 8 GitHub Actions workflows and repo config (`.github/`), 41 Pester test files (`tests/`), and all user, architecture, design, and governance documentation (`docs/` and root `*.md`) |
| **Method** | Independent four-track audit first (assessment runtime/core, decision rules and all 38 checks, reporting/Post/merge/EOL/schemas, and build/CI/tests/docs), followed by live verification on Windows PowerShell 5.1 and PowerShell 7.7.1, a full local `Invoke-Local.ps1 -Task Lint,Test -Coverage` run, and GitHub API inspection. Prior reviews (`audit-review-claude-v3.md`, `script-evaluation-4.5.3.md`) were read afterwards solely to reconcile progress since v4.5.3 |
| **Author** | Gemini (Antigravity) |
| **Relation to prior reviews** | Independent re-evaluation seven weeks and six releases after v4.5.3 (`audit-review-claude-v3.md` and `script-evaluation-4.5.3.md`). Prior review files are left untouched |

Evidence labels: **CONFIRMED** = reproduced by running the code, observed in live CI/GitHub API output, or unambiguous in source. **PLAUSIBLE** = established by code inspection; depends on specific Windows host/environment conditions not simulated here.

> **Security note.** In accordance with [`SECURITY.md`](../../SECURITY.md) and [`AGENTS.md`](../../AGENTS.md), **6 security and redaction-hardening findings** identified during this review are withheld from this public document and reported privately to the maintainers. They are counted in the summary table only and are not described here.

---

## Contents

1. [Executive Verdict & Growth Since v4.5.3](#1-executive-verdict--growth-since-v453)
2. [Reconciliation of Prior Reviews (v4.5.3 to v4.9.1+)](#2-reconciliation-of-prior-reviews-v453-to-v491)
3. [Architecture, Orchestration & Pipeline Visuals](#3-architecture-orchestration--pipeline-visuals)
4. [Findings Overview](#4-findings-overview)
5. [P1 Findings — Important](#5-p1-findings--important)
6. [P2 Findings — Valuable](#6-p2-findings--valuable)
7. [P3 Findings — Polish, Coverage & Maintainability](#7-p3-findings--polish-coverage--maintainability)
8. [Area-by-Area Deep Dive](#8-area-by-area-deep-dive)
9. [Strengths to Protect](#9-strengths-to-protect)
10. [Recommended Execution Order](#10-recommended-execution-order)

---

## 1. Executive Verdict & Growth Since v4.5.3

**This repository is operating at a remarkably high engineering standard for an operational PowerShell suite.** Between v4.5.3 (2026-10-22) and the current `main` branch (v4.9.1+12, 2026-12-12), the maintainers systematically resolved nearly every architectural, governance, and test-structure weakness identified in the October 2026 reviews while adding major new capabilities (end-of-life evaluation with a standalone tool, cumulative-update table lookup, fleet team routing, SLSA build attestations, split user guides, and a documented design system).

The repository's core guarantees continue to hold:
- **Non-remediating contract is intact:** Zero `Win32_Product` calls, zero `Invoke-Expression`, DISM `/ScanHealth` only, SFC `/verifyonly` only, `LGPO.exe` `/b` and `/parse` only, Setup `/compat scanonly /dynamicupdate disable` with `try/finally` ISO dismount, and `PrintBrm -B` only.
- **Zero-alert repo posture:** Active ruleset on `main` (8 required status checks), secret scanning with push protection, Dependabot security updates, private vulnerability reporting, SHA-pinned workflows, SLSA build provenance (`actions/attest`), and 0 open Dependabot / CodeQL / secret alerts.
- **Verified green local build & test run (2026-12-12):** All 3 built scripts match their parts byte-for-byte, 21 vendored skill files are in sync, PSScriptAnalyzer reports **0 warnings/errors** across both standard and PS 4.0 compatibility profiles, and Pester 6.2.0 passes **1,915 tests (0 failed, 1 skipped)** across **41 test files** at **92.7% command coverage** with **0 of 344 functions unexecuted**.

What remains is **not a process problem, but edge-case correctness across the newly expanded surface area** (check-level `Add-Result` invariants, Post-upgrade comparison edge cases, two broken/incomplete CI/release paths, dark-mode/fleet HTML contrast defects, and 6 privately reported security/redaction items):

1. **Two live `Add-Result` invariant crashes** exist where a check passes `MANUAL` with `Kind = 'Observation'` or `'Evidence'` (`grouppolicy` and `backup`), aborting the check mid-flight.
2. **Post-upgrade comparison has three false-positive/false-negative traps**: pre-seeded empty `@()` snapshot lists defeat `Get-CurrentListGap`, per-user services (`CDPUserSvc_*`) trigger false `ACTION` rows when only the stopped template exists, and an invalid/foreign baseline still runs full diffing instead of stopping.
3. **CI and next-release blockers**: `.github/workflows/labeler.yml` fails with `startup_failure` on every PR (following GitHub's December 2, 2026 default `pull_request_target` restriction on public repos), and `.github/workflows/release.yml` hashes `cu-table.json` into `SHA256SUMS.txt` while omitting it from `actions/attest` and `gh release create`.
4. **Report usability & WCAG AA regressions**: Fleet Overview HTML omits `--info`/`.s-info` (making `INFO` EOL badges invisible white-on-white), Per-Server HTML fails dark-mode contrast on `.ck-change` and banner/special links, and multi-line `RemoveRecoveryPartition` commands are flattened into broken `|` pipelines by `ConvertTo-CleanText`.

### Growth Since v4.5.3

| Metric | At v4.5.3 (2026-10-22) | Now (`fefe153` / `f8c81c1`, 2026-12-12) | Source |
|---|---:|---:|---|
| Latest release | `v4.5.3` | **`v4.9.1`** (+12 commits toward `5.0.0`) | `git tag`, `gh release list` |
| Commits on `main` | 266 | **584** (+318 commits) | `git rev-list --count HEAD` |
| Built scripts | 1 (`Windows-IPU-Readiness-Assessment.ps1`, 5,673 lines) | **3** (`Assessment` 8,881 lines, `Merge` 849 lines, `Eol` 468 lines) | `src/*.ps1` |
| Source parts | 8 (`src/assessment/`) | **24** (17 assessment + 4 merge + 3 eol; shared `25-eol-core.ps1`) | `src/*/manifest.txt` |
| Shipped data snapshots | 0 | **2** (`src/eol-snapshot.json`, `src/cu-table.json`) | `src/*.json` |
| Registered checks | 36 | **38** (34 Fast, 4 Slow) | `src/assessment/50-checks.ps1` |
| Test files / test cases | 5 files / 799 pass | **41 files / 1,915 pass**, 0 fail, 1 skipped | Local Pester 6.2.0 run |
| Command coverage | 91.3% (0 / 154 unexecuted) | **92.7% (0 / 344 unexecuted)**, floor 85% | `Invoke-Local.ps1 -Coverage` |
| ADRs | 2 | **9** (`0001`–`0009`) | `docs/adr/` |
| GitHub Actions workflows | 3 | **8** (`ci`, `release`, `labeler`, `ci-tool-versions`, `closure-gate`, `cu-table`, `eol-snapshot`, `roadmap-drift`) | `.github/workflows/` |
| Issues / PRs | 102 closed, 17 open / 107 PRs | **220 closed, 15 open / 228 merged, 2 open PRs** | GitHub API |

### Scorecard (v4.5.3 vs v4.9.1+)

Scores reflect reviewer judgement (1 = absent, 5 = exemplary), compared against `audit-review-claude-v3.md` where areas overlap.

| Area | v4.5.3 | Now | Rationale |
|---|:-:|:-:|---|
| Safety (non-remediating) | 5 | **5** | Read-only discipline held across all 38 checks, ISO handling, PrintBrm, and Setup scan |
| Architecture & modularity | 3 | **4** | Major leap: 7 check files, `35-check-data.ps1` single-owner bus, shared `25-eol-core.ps1`. Kept at 4 because `40-decision-rules.ps1` reached 3,132 lines with 4 impure functions |
| Correctness & failure visibility | 4 | **3** | Whole-check handling and `Add-Result` invariants are strong, but two live `Add-Result` crashes, Spanish VSS false positives, and three Post-comparison traps pull this to 3 until fixed |
| Test suite & verification | 5 | **5** | 1,915 tests, 92.7% coverage, 0/344 unexecuted functions, golden file, AST ownership tests, strict-mode finder, unelevated job, dual-OS smoke |
| CI/CD automation | 5 | **4** | Rich scheduled governance (`closure-gate`, `roadmap-drift`, `ci-tool-versions`, data refreshes), lowered to 4 by live `labeler.yml` `startup_failure`, `cancel-in-progress` on `main`, and bot PRs stalling in `action_required` |
| Release & supply chain | 4 | **4** | Huge win adding SLSA build provenance (`actions/attest`) and SHA-pinned actions; held at 4 until `cu-table.json` is added to attestations/release assets and `dry_run` works on branches |
| Repository security posture | 5 | **5** | Ruleset on `main`, secret scanning, push protection, PVR, Dependabot, 0 open alerts (code-level hardening items handled privately per `SECURITY.md`) |
| Documentation & governance | 4 | **4** | Split reader-focused guides, `GLOSSARY.md`, `PRODUCT.md`, `DESIGN.md`, 9 ADRs, disciplined `Refs` vs `Closes` (e.g., #467). Minor drift (`docs/roadmap.md`, `docs/build.md`, blank `CODE_OF_CONDUCT.md` contact) |
| Report & operator experience | 4 | **3** | Strong design system and offline self-containment, pulled down by missing `.s-info` in fleet HTML, dark-mode contrast failures, print CSS gaps, and flattened `RemoveRecoveryPartition` commands |

```mermaid
xychart-beta
    title "Maturity Scorecard (1-5): v4.5.3 vs v4.9.1+"
    x-axis ["Safety", "Arch", "Correct", "Tests", "CI/CD", "Release", "RepoSec", "Docs", "Report"]
    y-axis "Score" 0 --> 5
    bar [5, 3, 4, 5, 5, 4, 5, 4, 4]
    line [5, 4, 3, 5, 4, 4, 5, 4, 3]
```

*(Bars = v4.5.3 baseline; line = current v4.9.1+ assessment.)*

---

## 2. Reconciliation of Prior Reviews (v4.5.3 to v4.9.1+)

Before filing new issues, it is worth recognizing how thoroughly the maintainers executed on the October 2026 findings (`audit-review-claude-v3.md` and `script-evaluation-4.5.3.md`):

| Prior ID | Summary from v4.5.3 | Status Today | Evidence |
|---|---|---|---|
| V3-1 | 1,580-line `Register-AssessmentCheck` monolith | **Fixed** | Split into `50-checks.ps1` + 6 domain files (`51`–`56`), each check in its own `Invoke-*Check` function, plus `35-check-data.ps1` ownership bus |
| V3-2 | Thin/inaccurate `FeatureLifecycle` table | **Fixed** | Expanded table with tab attribution and skipped-release removal fix (PR #466) |
| V3-3 | No `Set-StrictMode` testing | **Fixed** | `pester (strict-mode finder)` job running in `.github/workflows/ci.yml` |
| V3-4 | Two giant test files | **Fixed** | Split cleanly into 41 domain-organized test files under `tests/` |
| V3-5 | No update path for pinned CI tools | **Fixed** | Monthly `.github/workflows/ci-tool-versions.yml` + `build/Find-OutdatedCiTool.ps1` |
| V3-6 | Closure gate relied on memory | **Fixed** | Weekly `.github/workflows/closure-gate.yml` + `build/Find-UncheckedClosedIssue.ps1` |
| V3-7 | Only 2 ADRs | **Fixed** | 9 ADRs (`docs/adr/0001` through `0009`) documenting all core architectural rules |
| V3-8 | Single 839-line user guide | **Fixed** | Split into index + 4 reader guides (`run`, `read-result`, `fleet`, `develop`) |
| V3-9 | Unaudited `SilentlyContinue` usage | **Mostly fixed** | Enforced by `tests/core/repository.Tests.ps1` on `src/assessment/*.ps1` (still skips `src/merge/` and `src/eol/`) |
| V3-11 | Undocumented GPL-3.0 FAQ | **Fixed** | Plain-language Licence FAQ added to `README.md` |
| N-20 | No build provenance (#134) | **Fixed** | `actions/attest` added to `release.yml` (v4.9.0); note gap on `cu-table.json` (`G-02`) |
| N-28 | No one-command local CI runner (#140) | **Fixed** | `build/Invoke-Local.ps1` shipped (note `-Task Lint,Test` CLI binding bug `G-21`) |
| N-29 | Vague repository description | **Fixed** | Updated live on GitHub |
| SE-1, SE-4 | Failed `Features` read as empty; uncounted `MANUAL` rows | **Fixed (with 2 regressions)** | `Features` now assigned after fill; `Add-Result` enforces `MANUAL` must be `Finding` — which now exposes `G-03` and `G-04` |
| SE-2 | Post comparison clean against empty/partial baseline | **Mostly fixed** | `Get-BaselineCoverageRow` & `Get-CurrentListGap` shipped; 3 edge cases remain (`G-06`, `G-07`, `G-08`) |
| SE-8, SE-9 | Slow budget / `TiWorker` overlap | **Fixed** | `Get-SlowCheckPlan` and `compatscan` separate clock implemented (`G-25` notes a minor disabled-check interaction) |
| SE-11 | English-only VSS `No error` | **Partially fixed** | `Get-VssNoErrorText` majority heuristic added, but Spanish `"Ningun error"` still hits `\berrors?\b` (`G-05`) |
| N-15 | PowerShell 4.0 checked only statically (#130) | **Open (accepted constraint)** | Still static PS4 profile + manual release checklist; underscored by real-world PS 4.0 issue #467 |

---

## 3. Architecture, Orchestration & Pipeline Visuals

### 3.1 Multi-Script Build, Execution & Data Pipeline

All three scripts in `src/` are reproducibly built from parts (`ADR 0002`, `ADR 0003`) and share `src/assessment/25-eol-core.ps1`.

```mermaid
flowchart LR
    subgraph SOURCE["Editable Source Parts (24 files)"]
        A_PARTS["src/assessment/<br/>17 parts (00..70)"]
        EOL_CORE["src/assessment/25-eol-core.ps1<br/>(shared EOL engine)"]
        M_PARTS["src/merge/<br/>4 parts"]
        E_PARTS["src/eol/<br/>3 parts"]
    end

    subgraph BUILD["Reproducible Build & Verification"]
        BS["build/Build-Script.ps1<br/>(byte-identical, CRLF, ASCII)"]
        CI["CI Matrix<br/>PS 5.1 + PS 7, Smoke x4,<br/>Lint, Unelevated, Strict"]
    end

    subgraph DATA["Shipped Data Snapshots"]
        CU["src/cu-table.json<br/>(weekly refresh)"]
        EOL_SNAP["src/eol-snapshot.json<br/>(monthly refresh)"]
    end

    subgraph TARGET["Target Windows Server (OpenText SA)"]
        ASSESS["Windows-IPU-Readiness-Assessment.ps1<br/>(8,881 lines, PS 4.0+)"]
        OUT["Per-Server Outputs<br/>HTML + JSON + Log + SA line<br/>+ Evidence folder"]
    end

    subgraph ADMIN["Admin Workstation"]
        MERGE["Merge-IPUAssessments.ps1<br/>(849 lines)"]
        EOL_CLI["Get-IPUEolStatus.ps1<br/>(468 lines)"]
        FLEET["Fleet Overview HTML<br/>+ 3 CSV sheets"]
    end

    A_PARTS --> BS
    EOL_CORE --> BS
    M_PARTS --> BS
    E_PARTS --> BS
    BS --> ASSESS
    BS --> MERGE
    BS --> EOL_CLI
    BS -. "-Check x3" .-> CI

    CU -. "optional local file" .-> ASSESS
    EOL_SNAP -. "optional local file" .-> ASSESS
    ASSESS --> OUT
    OUT -- "JSONs" --> MERGE
    EOL_SNAP --> MERGE
    EOL_SNAP --> EOL_CLI
    MERGE --> FLEET
```

### 3.2 Assessment Runtime Orchestration & Check Dependency Flow

```mermaid
flowchart TD
    START["Entry (70-main.ps1)"] --> LIB{"IPU_ASSESSMENT_LIBRARY_ONLY=1?"}
    LIB -- yes --> RET["Return functions only (Pester)"]
    LIB -- no --> RX{"-RedactExisting set?"}
    RX -- yes --> RE["Invoke-RedactExisting<br/>(offline copy + key)"]
    RX -- no --> WOW{"32-bit process on 64-bit OS?"}
    WOW -- yes --> REL["Relaunch Sysnative 64-bit"]
    WOW -- no --> INIT["Initialize-OutputFolder + Enter-RunLock<br/>Get-PrerequisiteDecision + Site Data"]

    INIT --> PRE_FAIL{"Prerequisites OK?"}
    PRE_FAIL -- no --> FAIL["Write failure report + SA FAILED line (exit 1)"]
    PRE_FAIL -- yes --> REG["Register-AssessmentCheck<br/>34 Fast + 4 Slow checks"]

    REG --> BL["1. baseline (51-checks-health)<br/>populates $script:Data + Snapshot"]
    BL --> SPEC{"Pre mode & SPECIAL<br/>(Cluster / DC)?"}
    SPEC -- yes --> SHORT["Short run: 11 SPECIAL checks only<br/>others marked Skipped"]
    SPEC -- no --> FAST["Fast phase: remaining 33 checks<br/>gated by $script:CheckNeeds"]

    SHORT --> POST_CHK
    FAST --> POST_CHK{"Post mode?"}
    POST_CHK -- yes --> CMP["Invoke-PostUpgradeComparison<br/>Baseline coverage + Compare-IPUSnapshot"]
    POST_CHK -- no --> CP
    CMP --> CP["Checkpoint Write (Partial=true)<br/>atomic .writing -> Move-Item"]

    CP --> SLOW["Slow phase (budget pool)<br/>printbackup -> dism -> sfc<br/>+ compatscan (own clock)"]
    SLOW --> FINAL["Final Write: HTML + JSON<br/>(+ Redacted copies & key if enabled)"]
    FINAL --> SA["Print SA line: SUCCEEDED;Overall;... (exit 0)"]
```

### 3.3 Failure-Visibility & Post-Comparison Breakdown Points Found

This sequence highlights the three concrete paths where the codebase's own **Honest-Manual** and **Coverage** invariants break in v4.9.1+:

```mermaid
sequenceDiagram
    participant Check as Check (grouppolicy / backup / network / tasks)
    participant Core as Add-Result / $script:Data.Snapshot
    participant Post as Invoke-PostUpgradeComparison
    participant Report as Report & Overall Status

    rect rgb(255, 240, 240)
        Note over Check,Core: Defect 1 (G-03, G-04): Add-Result invariant crash
        Check->>Core: Add-Result Area Item "MANUAL" -Kind Observation/Evidence
        Core-->>Check: THROWS (Area not in $script:ManualNotCounted)
        Note over Check: Check aborts mid-run; remaining findings & Snapshot dropped
    end

    rect rgb(255, 248, 230)
        Note over Check,Post: Defect 2 (G-06): Pre-seeded empty Snapshot lists
        Core->>Core: baseline seeds Snapshot.Hosts/Routes/Tasks = @()
        Check->>Check: Get-NetRoute / Get-ScheduledTask unavailable or hosts unreadable
        Check-->>Core: Returns Completed WITHOUT Snapshot.Remove(list)
        Post->>Post: Get-CurrentListGap sees key present (@()) -> no gap
        Post->>Report: Compare-IPUSnapshot flags EVERY baseline entry as LOST
    end

    rect rgb(240, 245, 255)
        Note over Post,Report: Defect 3 (G-08): Invalid baseline still diffed
        Post->>Post: Get-BaselineCoverageRow flags wrong Server / Mode / Schema
        Post->>Post: Does NOT return early -> runs Compare-IPUSnapshot anyway
        Post->>Report: Floods report with false ACTION/WARNING diffs
    end
```

### 3.4 CI/CD, Data Refresh & Release Pipeline Gaps

```mermaid
flowchart LR
    PR["Pull Request"] --> CI_PR["ci.yml<br/>(Lint, Pester x3, Smoke x4, Strict)"]
    PR --> LBL["labeler.yml<br/>(pull_request_target)"]
    LBL -. "G-01: startup_failure<br/>(blocked Dec 2, 2026)" .-> RED["0 jobs run"]

    SCHED_DATA["Weekly / Monthly Schedules<br/>(cu-table.yml, eol-snapshot.yml)"] --> BOT_PR["Bot PR<br/>(github-actions[bot])"]
    BOT_PR -. "G-23: stalls in action_required<br/>+ fails on re-run if PR open" .-> WAIT["Manual approval needed"]

    MAIN["Push to main"] --> CI_MAIN["ci.yml (push)"]
    CI_MAIN -. "G-22: cancel-in-progress<br/>can cancel prior main run" .-> GATE

    REL["release.yml<br/>(workflow_dispatch)"] --> GATE{"Require green<br/>push CI on SHA"}
    GATE -. "G-20: dry_run on branch<br/>hangs 5m then fails" .-> DRY_FAIL["Dry-run blocked"]
    GATE -- pass --> PKG["Package zip + SHA256SUMS.txt<br/>(includes cu-table.json)"]
    PKG --> ATT["actions/attest + gh release create"]
    ATT -. "G-02: cu-table.json OMITTED<br/>breaks sha256sum -c" .-> REL_OUT["GitHub Release"]
```

---

## 4. Findings Overview

Priority model aligned with the repository's issue tracker (`docs/agents/issue-tracker.md`):
- **P0**: Broken safety guarantee or data destruction (none found in public functional scope).
- **P1**: Important defect — live CI/release breakage, runtime check crash, false upgrade verdict, broken copyable command, or WCAG AA invisibility.
- **P2**: Valuable correctness, failure-visibility, merge/EOL, build/CLI, or governance improvement.
- **P3**: Polish, technical coverage expansion, doc drift, and code maintainability.

| Area | P1 | P2 | P3 | Private (`SECURITY.md`) | Total |
|---|:-:|:-:|:-:|:-:|:-:|
| Assessment runtime & core (`00`–`35`, `41`, `70`) | 1 | 6 | 5 | 4 | 16 |
| Checks & decision rules (`40`, `50`–`56`) | 5 | 7 | 7 | 1 | 20 |
| Report, Post comparison, Merge & EOL (`60`, `merge/`, `eol/`) | 4 | 9 | 6 | 1 | 20 |
| Build, CI/CD, tests & documentation (`build/`, `.github/`, `tests/`, `docs/`) | 2 | 9 | 8 | 0 | 19 |
| **Total** | **12** | **31** | **26** | **6** | **75** |

---

## 5. P1 Findings — Important

| ID | Finding | Location | Evidence | Impact | Recommended Fix |
|---|---|---|---|---|---|
| **G-01** | **`Label pull requests` fails with `startup_failure` on every PR.** `.github/workflows/labeler.yml` triggers on `pull_request_target`, which GitHub Actions began blocking by default on public repositories on 2026-12-02 unless an explicit Actions event policy allows it. | `.github/workflows/labeler.yml:8` | **CONFIRMED** (live `gh run list --workflow labeler.yml`: succeeded through 2026-11-23, `startup_failure` with 0 jobs on every PR since 2026-12-09) | Every PR shows a red `startup_failure` check and automatic PR labeling (which feeds `.github/release.yml` release notes) never runs | Switch trigger to `pull_request` with `if: github.event.pull_request.head.repo.full_name == github.repository` on the `label` job (consistent with `CONTRIBUTING.md` where fork PRs are rebuilt on in-repo branches), or add a workflow-scoped Actions event policy allowing `pull_request_target` for `.github/workflows/labeler.yml` |
| **G-02** | **`cu-table.json` is omitted from release attestations and standalone release assets despite being hashed in `SHA256SUMS.txt`.** Lines 117 and 122–123 zip and hash `cu-table.json`, but `actions/attest` (`148–153`) and `gh release create` (`160–163`) omit `dist/cu-table.json`. | `.github/workflows/release.yml:117, 122-123, 148-163` | **CONFIRMED** (file read; `CHANGELOG.md:9` also promises standalone `cu-table.json`) | Next release's `sha256sum -c SHA256SUMS.txt` will fail on standalone downloads, and `gh attestation verify cu-table.json` will fail | Add `dist/cu-table.json` to both `actions/attest` `subject-path` and `gh release create`, and add a Pester test in `tests/CuTable.Tests.ps1` checking all four places in `release.yml` |
| **G-03** | **`GroupPolicyLastApplied` (`MANUAL` / `Observation`) crashes `Add-Result` and aborts `grouppolicy`.** `Get-GroupPolicyDecision` returns `Status = 'MANUAL', Kind = 'Observation'` when `$LastApplied -eq $null`, which `Add-Result` rejects because `GROUP_POLICY` is not in `$script:ManualNotCounted`. | `src/assessment/40-decision-rules.ps1:1815-1817`, `55-checks-access-security.ps1:63-65`, `30-core.ps1:297-299` | **CONFIRMED** (live reproduction threw `Add-Result: a MANUAL row in GROUP_POLICY ('GroupPolicyLastApplied') must be a Finding...` — also confirmed unescaped `$script:ManualNotCounted` prints `System.Collections.Hashtable`) | On any domain server with unreadable GP `EndTimeHi`/`EndTimeLo`, the `grouppolicy` check aborts before emitting GPOs, WMI filter warnings, AD groups, or `Snapshot.Gpos`/`Snapshot.Groups` | Change `Kind = 'Observation'` to `Kind = 'Finding'` at `40-decision-rules.ps1:1816`, escape `` `$script:ManualNotCounted `` in `30-core.ps1:298`, and add a check-level test |
| **G-04** | **Unclassified VSS writer (`MANUAL` / `Evidence`) crashes `Add-Result` and aborts `backup`.** `Get-VssWriterStatus` returns `'MANUAL'` when a stable writer's `LastError` is unrecognized (e.g., single localized writer or blank `LastError`), and `Invoke-BackupCheck` passes it to `Add-Result` with `-Kind 'Evidence'`. | `src/assessment/56-checks-backup-services.ps1:20-27`, `40-decision-rules.ps1:723-737`, `30-core.ps1:297-299` | **CONFIRMED** (live reproduction with 1 writer `'Kein Fehler'` threw `Add-Result: a MANUAL row in BACKUP ('VSS writer: System Writer') must be a Finding...`) | Check crashes mid-loop, dropping remaining writers, the `VSSWriters` summary row, and all `Win32_ShadowProvider` rows; even without the throw, unclassified writers are never counted in `VSSWriters` | Emit individual unclassified writer rows as `-Kind 'Finding'` (or record per-writer rows as `INFO` and emit one `BACKUP / VSSWriters / MANUAL` `Finding` summary row when `$unknown -gt 0`) |
| **G-05** | **Spanish Windows VSS writers (`Ningun error` / `Sin error`) are all flagged as `ACTION`.** `$script:VssEnglishErrorWords` matches `\berrors?\b`, which matches the whole word `error` in Spanish `"Ningun error"` (and does not match `^no error$`), so `Get-VssNoErrorText` returns `''` and `Get-VssWriterStatus` marks every healthy writer failed. | `src/assessment/40-decision-rules.ps1:706-707, 719, 735` | **CONFIRMED** (live reproduction with 5 stable writers having `'Ningun error'` returned `esNoErr=''`, `Status='ACTION'`) | Every healthy Spanish Windows Server gets false `ACTION` findings on all VSS writers, pushing overall status to `ACTION` | Exclude negated error phrases (e.g., `^(no\|ning[uú]n\|sin)\s+error$`) in both `Get-VssNoErrorText` and `Get-VssWriterStatus`, and add Spanish/Italian/German Pester tests |
| **G-06** | **Pre-initialized `@()` Snapshot lists (`Hosts`, `Routes`, `Tasks`) defeat `Get-CurrentListGap`, causing false "missing after upgrade" findings in Post mode.** `baseline` pre-seeds empty `@()` arrays; when `hosts` is unreadable, `Get-NetRoute` is absent, or `Get-ScheduledTask` is absent, checks return `Completed` without calling `Snapshot.Remove(...)` (and `Invoke-TasksCheck` emits `INFO` instead of `MANUAL`). | `src/assessment/51-checks-health.ps1:37`, `54-checks-storage-network.ps1:270-289`, `56-checks-backup-services.ps1:46-49`, `40-decision-rules.ps1:1441-1452, 1679` | **CONFIRMED** (code path unambiguous; contrasts with `Ports`/`Printers`/`Routes` error path which explicitly call `.Remove()`) | `Get-CurrentListGap` sees key present (`@()`), so `Compare-IPUSnapshot` flags every pre-upgrade route (`ACTION`), task (`WARNING`), or hosts entry (`WARNING`) as lost; conversely, a skipped `network` in Pre leaves `Hosts = @()` so Post flags all hosts entries as "new" | Do not pre-seed `Hosts`, `Routes`, `Tasks` in `baseline` (mirroring `#361` for `Features`), call `.Remove()` on unreadable/unavailable branches, and change `Invoke-TasksCheck:47` from `INFO` to `MANUAL` (`Finding`) |
| **G-07** | **Per-user services (`CDPUserSvc_*`, `OneSyncSvc_*`, etc.) trigger false `ACTION: Automatic services no longer running` in Post comparison.** `Win32_Service` lists both the stopped template (`CDPUserSvc`) and per-user instances (`CDPUserSvc_1a2b3c`); both normalize to `CDPUserSvc`. When SA runs Post unattended (no user logged in), the stopped template is in `$nowRunning['CDPUserSvc']`, bypassing the `#173` per-user handler and firing `ACTION`. | `src/assessment/40-decision-rules.ps1:1579-1599` | **CONFIRMED** (live reproduction: Pre `CDPUserSvc_1a2b3c` Auto/Running + Post `CDPUserSvc` Manual/Stopped emitted `ACTION \| Automatic services no longer running \| Count=1`) | Virtually any server where an admin was signed in during Pre and SA runs Post unattended gets false `ACTION` findings | Prefer a `Running` entry over a stopped template when building `$nowRunning`, and when a Pre service had a per-user suffix (`$base -ne $s.Name`) and Post only has the stopped template, classify it as expected `INFO` |
| **G-08** | **Post-upgrade comparison still runs full `Compare-IPUSnapshot` against wrong-server, wrong-Mode, or schema-less baselines.** `Get-BaselineCoverageRow` skips `Schema`/`Mode` checks when those properties are absent, and `Invoke-PostUpgradeComparison` never returns early when `BaselineValid` fails. | `src/assessment/60-report.ps1:826-858`, `40-decision-rules.ps1:1512-1555` | **CONFIRMED** (code path unambiguous) | Comparing against another server's JSON or a Post/non-assessment JSON floods the Post report with dozens of spurious `ACTION`/`WARNING` rows | Require `$Baseline` to be a `PSCustomObject` with `Schema -eq 'IPU-Assessment/1'` and `Mode -eq 'Pre'` (failing when properties are missing), and return early in `Invoke-PostUpgradeComparison` whenever `BaselineValid` or `BaselineSnapshot` is emitted |
| **G-09** | **`Invoke-NativeTreeKill` leaks `taskkill.exe` stdout directly into the OpenText SA output stream (and lacks timeout / PS 5.1 exit-code safety).** Uses `Start-Process -NoNewWindow -Wait -PassThru` without redirecting stdout/stderr. | `src/assessment/30-core.ps1:1224-1234` | **CONFIRMED** (live PS 5.1 timeout test printed `SUCCESS: The process with PID ... has been terminated.` directly to stdout) | Any native command timeout pollutes stdout before the semicolon-delimited SA result line, risks hanging indefinitely if `taskkill` blocks, and triggers the PS 5.1 null `ExitCode` bug (`#66`) | Replace `Start-Process` with `System.Diagnostics.Process` (`CreateNoWindow = $true`, redirected stdout/stderr logged via `Write-AssessmentLog`, bounded `WaitForExit(15000)`) |
| **G-10** | **`Invoke-CompatScanCheck` omits `/eula accept` for Windows Server 2022 installation media.** Line 454 only adds `/eula accept` when `$TargetServerVersion -eq '2025'`. | `src/assessment/51-checks-health.ps1:453-454` | **CONFIRMED** (code read; Windows Server 2022 Setup requires `/eula accept` under `/quiet` or exits `0xC190010E`) | Running `-TargetServerVersion 2022 -TargetMediaPath <iso>` fails unattended Setup scan with `MANUAL` | Change condition to `if (@('2022','2025') -contains $TargetServerVersion)` |
| **G-11** | **Multi-line recommendation commands (`RemoveRecoveryPartition`) are flattened into a broken PowerShell pipeline.** `Get-RecommendationCommand 'RemoveRecoveryPartition'` joins 11 lines with newlines (`reagentc`, `diskpart`, `select disk ...`), which `Add-Result` runs through `ConvertTo-CleanText` (`-replace '[\r\n]+',' \| '`). | `src/assessment/40-decision-rules.ps1:1873-1877`, `30-core.ps1:149, 323`, `60-report.ps1:205` | **CONFIRMED** (live test turned 11 lines into `reagentc /info \| reagentc /disable \| diskpart \|   select disk ...`) | Clicking "Copy" and pasting into a shell attempts to pipe `reagentc` into `diskpart` into `Select-Object` (`select`) instead of multi-line commands | Preserve `\n` in `$Command` inside `Add-Result` (strip other control chars only) and encode `\n` as `&#10;` in `data-cmd` attributes so browsers preserve newlines on Copy |
| **G-12** | **HTML accessibility & visibility regressions: invisible `INFO` badges in Fleet Overview and dark-mode WCAG AA contrast failures in Per-Server report.** `src/merge/30-main.ps1:268,275` omits `--info` and `.s-info` while `20-eol-fleet.ps1:29,32` renders `<span class="badge s-info">INFO</span>` (white text on white background = **1.0:1**). In `src/assessment/60-report.ps1`, `.ck-change` (`#b42318` on `#16202b` = **2.50:1**), `.partial a` (~**1.35:1**), and `.special a.ext` (~**1.3–1.7:1**) fail WCAG 2.1 AA in dark mode and lack `:focus-visible`. | `src/merge/30-main.ps1:268, 275, 316`; `src/assessment/60-report.ps1:195-208, 243, 300` | **CONFIRMED** (direct CSS read & contrast calculation; violates `DESIGN.md` "Contrast-Is-Tested Rule") | `EndingSoon`/`SecurityOnly` EOL rows in Fleet Overview show invisible white pills; dark-mode readers of Per-Server reports cannot read Change tags or banner/special links | Add `--info:#4a6578` and `.s-info{background:var(--info)}` in `src/merge/30-main.ps1`; add dark `--change-ink`, style `a`/`a:focus-visible`/`.partial a` in `src/assessment/60-report.ps1`, and expand Pester contrast tests to cover `.ck-change`, `.s-info`, and links |

---

## 6. P2 Findings — Valuable

### 6.1 Runtime, Core & Checks

| ID | Finding | Location | Evidence | Fix |
|---|---|---|---|---|
| **G-13** | **`ConvertTo-AdLocation` corrupts domain-root DNs (`$ou.Count -eq 1`).** `1..($ou.Count - 1)` evaluates to `1..0` (`@(1, 0)`), returning `corp.example.test/x` instead of `corp.example.test` for domain-root GPO links and computer objects. | `src/assessment/30-core.ps1:653` | **CONFIRMED** (live test returned `corp.example.test/x`) | Guard with `if ($ou.Count -gt 1) { $ou = @($ou[1..($ou.Count - 1)]) } else { $ou = @() }` |
| **G-14** | **Missing `Get-NetTCPConnection` produces false `ACTION / NO-GO` in RDP readiness.** When `NetTCPIP` is absent, both `$listening` and `$listenerUnknown` remain `$false`, adding `'Nothing listening on TCP/3389'` to `$hard`. | `src/assessment/55-checks-access-security.ps1:416-424` | **CONFIRMED** | Add `else { $listenerUnknown = $true; $review.Add('Get-NetTCPConnection unavailable...') }` |
| **G-15** | **`Get-SpecialServerState` collapses unknown `Failover-Clustering` (`$null`) to `$false`.** `-eq $true` turns `$null` from `Resolve-ClusterFeatureState` into `$false`, so disagreeing cluster signals return `''` (standard server) instead of `'Undecided'` (`MANUAL`). Also `70-main.ps1:81` runs SPECIAL detection even if `baseline` failed. | `src/assessment/30-core.ps1:1324-1331`, `40-decision-rules.ps1:3049-3058`, `70-main.ps1:80-82` | **CONFIRMED** | Accept tri-state `$ClusterFeature` in `Get-SpecialServerDecision` and return `'Undecided'` when signals disagree or `baseline` failed |
| **G-16** | **Remaining silent-read / false-clean paths inside checks.** (a) `Invoke-UpgradePathCheck:129-138` hardcodes `-DriveLetter C` for BootFromVHD and swallows errors, and line `89-94` ignores `Resolve-ClusterFeatureState`. (b) `Invoke-ClusterCheck:13-18` swallows `Get-Cluster` RPC/WMI errors as "no cluster membership found". (c) `baseline:25-28` ignores `fltMC` errors and uses `Get-CimSafe 'Win32_SystemDriver'`, degrading `drivers`/`antivirus` to `0`/Observation. (d) `Get-PrinterInventory:878-882` uses `Get-CimSafe` for ports/drivers (`OK: 0 x64` on WMI error), and `Invoke-PrintersCheck:239` treats unknown feature state `$null` as "Not a print server (`OK`)". (e) `Invoke-FileSharesCheck:202` exits silently when `Get-SmbShare` is missing and `FS-FileServer` is `$false`/`$null`. (f) `Invoke-NetworkCheck:190-196,232-255` swallows `Get-NetAdapter`/`Get-VMSwitch` errors (blanking VLANs and hiding LBFO-on-vSwitch). (g) `Invoke-PkiCheck:108-134,159,217-226` skips ADCS sub-roles on `$null` features and ignores `netsh http show sslcert` / `Cert:\LocalMachine\My` failures. (h) `Save-RdpPolicyEvidence:362,375` ignores `LGPO /parse` errors and reports `OK` pointing to `GPResult-Computer.html` even when only text succeeded. (i) `Get-InstalledApplication:1247`, `Get-LocalGroupMembersBySid:1288`, `Get-SpecialServerFact:1389` (`repadmin` timeout), `Invoke-SqlCheck:78`, and `Invoke-BackupCheck:28` (`Win32_ShadowProvider`) swallow errors. (j) Explicit `-CuTablePath` / `-EolSnapshotPath` silently falls back to `$ScriptFolder` when the requested file is missing (`41:22`, `40:2170`). | Listed per sub-item in `30`, `40`, `41`, `51`, `52`, `54`, `55`, `56` | **CONFIRMED** (code paths) | Surface primary query failures as `MANUAL` (`Finding`), use `(Get-SystemDrive)[0]` for BootFromVHD, use `Resolve-ClusterFeatureState` in `upgradepath`, use `Get-CimRequired` in `Get-PrinterInventory`, and do not fall back when an explicit `-CuTablePath` or `-EolSnapshotPath` is missing |
| **G-17** | **`Invoke-SfcCheck` `CBS.log` window overlaps with `dism` and `CheckNeeds` misses `upgradepath` dependencies.** (a) `51:395-398` rewinds `$started` by 1 minute and matches `\[SR\]\|CSI` (`40:669`), pulling trailing lines from `dism` (which just ran immediately before `sfc`) into SFC's verdict. (b) `compatscan` (`51:449`) reads `InstallLanguage` and `workloads` (`52:150`) reads `SourceRelease` without declaring `upgradepath` in `CheckNeeds` (`35-check-data.ps1:107-117`), silently skipping `MediaLanguage` `BLOCKER` or misrunning DISM feature checks if `upgradepath` fails. | `src/assessment/51-checks-health.ps1:395-398, 449`, `40-decision-rules.ps1:669`, `52-checks-workloads.ps1:150`, `35-check-data.ps1:107-117` | **CONFIRMED** | Filter `CBS.log` to `$started` at 1-second granularity (`yyyy-MM-dd HH:mm:ss`) and scope SFC matching to `\[SR\]`; declare `upgradepath` in `CheckNeeds` for `compatscan`, `workloads`, and `special` (or provide safe local fallbacks like `pki`) |
| **G-18** | **Slow-check planner misclassifies intentionally disabled `dism`/`sfc` as `NotCompleted` Problems, and 32->64-bit relaunch fails on common parameters & logs pre-lock.** (a) `70:101-108` runs `Get-SlowCheckPlan` before checking `$RunDISMScanHealth`/`$RunSFCVerifyOnly`, so a disabled check skipped after a prior timeout counts as `MANUAL` Problem rather than `ByChoice`. (b) `ConvertTo-RelaunchArgumentText` (`40:2338`) throws on `[ActionPreference]` common parameters (`-ErrorAction Stop`) and empty `[string[]]` (`-PkiAllowedTargets @()`), and `70:175` logs via `Write-Swallowed` before `Initialize-OutputFolder`/`Enter-RunLock`. | `src/assessment/70-main.ps1:101-108, 162-181`, `40-decision-rules.ps1:2322-2345` | **CONFIRMED** (live test threw on `-ErrorAction Stop`) | Skip disabled slow checks before `Get-SlowCheckPlan`; handle `[Enum]` and empty arrays in `ConvertTo-RelaunchArgumentText`, launch with `-EncodedCommand`, and defer relaunch warning until after lock acquisition |
| **G-19** | **`Protect-ReportHtml` rewrites `<script>`/`<style>` blocks with site literals, plus redaction scalability/completeness gaps.** (a) `40:2981` runs `Protect-ReportText` directly over `<script>` and `<style>`, so a share/GPO named `Data` or `Status` replaces JS identifiers/CSS rules with `NAME-1`, breaking Copy/Expand interactivity. (b) `Register-RedactionHostAlias` learns short hostnames lazily, leaking bare hostnames appearing earlier in JSON; non-listed internal TLDs (`.priv`, `.dmz`, `.mgmt`, `.lab`) in UNC/URLs and quoted X.509 DNs (`O="Contoso, Inc."`) are missed; PS 4.0/5.1 `ConvertTo-Json`/`ConvertFrom-Json` hit the hardcoded 2 MB `MaxJsonLength` limit on large inventories. | `src/assessment/40-decision-rules.ps1:2747-2762, 2795, 2875-2901, 2979-2981`, `60-report.ps1:612, 722, 826` | **CONFIRMED** (live test rewrote `<script>var data = 1;</script>` to `<script>var NAME-1 = 1;</script>`) | Skip `Protect-ReportText` on static inline `<script>`/`<style>` blocks (they contain no collected server data); add `$ic` to DN regex, support quoted DN values and dotted UNC/URL hosts, pre-collect FQDNs before redacting, and consider a higher `MaxJsonLength` helper on PS 4/5.1 |

### 6.2 Reporting, Post Comparison, Fleet Merge & EOL

| ID | Finding | Location | Evidence | Fix |
|---|---|---|---|---|
| **G-20** | **One malformed JSON (valid `Schema`, null `Counts`/`Facts`) crashes `Merge-IPUAssessments.ps1`, and unknown statuses sort ahead of `SPECIAL`.** `try/catch` only wraps `Get-Content \| ConvertFrom-Json`, leaving lines `150–184` unguarded; `$rank[unknown]` returns `$null`, which PowerShell sorts before `0` (`SPECIAL`). | `src/merge/30-main.ps1:132-184, 203, 207, 248, 260` | **CONFIRMED** | Wrap lines `133–184` in the per-file `try/catch` (adding failures to `$unreadable`), guard null `Counts`/`Facts`, and use a `Get-StatusRank` helper defaulting to `99` |
| **G-21** | **Redacted-only fleet merges collapse all `HOST-1` servers into `ServerCount = 1` in Teams, EOL, and Most-Common tables.** The server table keys redacted entries by `'redacted\|' + SourceFile`, but `Get-TeamsSummary`, `Get-EolFleetRow`, and `$common` deduplicate strictly by `ComputerName`. | `src/merge/30-main.ps1:202, 226, 244, 328`, `15-teams.ps1:88`, `20-eol-fleet.ps1:26` | **CONFIRMED** | Use a unique server display/dedup key (incorporating `SourceFile`) for redacted records across all fleet roll-ups |
| **G-22** | **Merge-time EOL findings create inconsistent server totals AND miss products that became EOL after assessment time.** (a) Adding merge-time EOL `WARNING`/`MANUAL` findings updates `$fleetFindings` and `Teams needed`, but never updates `$s.Warning`/`$s.Manual`/`$s.Overall`, so a server shows `Overall: OK` with `0/0/0/0` next to `Teams needed: Application owner`. (b) Line `142` populates `$e.Items` from *all* `EOL: *` results (including `OK`/`Evidence`), so a product that was `OK` when assessed is skipped by `Get-EolServerFinding` even when a newer merge snapshot marks it `EndOfLife`. | `src/merge/30-main.ps1:142, 228-236, 242`, `20-eol-fleet.ps1:59-60` | **CONFIRMED** | Recompute server counts/Overall (or clearly annotate merge-added EOL findings), and filter `$e.Items` to `Kind -eq 'Finding'` (or prefer the newer snapshot's verdict) |
| **G-23** | **`-Mode All` double-counts servers with both Pre and Post results in Fleet Overview header, cards, and Most-Common sort order.** | `src/merge/30-main.ps1:202, 260-261, 282-284, 326-329` | **CONFIRMED** | Sort `$common` by unique server count and label header `"N results (M servers)"` when Pre and Post are mixed |
| **G-24** | **`Get-EolDecision` ignores `support` end date when `eol` is `false` (and boolean `"support": false`).** Real `src/eol-snapshot.json` entries (`redis` `8.4`, `8.6`, `8.8`) have `"eol": false` with past `"support"` dates, yet return `Supported`/`OK` because line `154` exits before checking `$c.support` on line `172`. | `src/assessment/25-eol-core.ps1:154-158, 172-177`; `src/eol-snapshot.json:3724-3749` | **CONFIRMED** (live test: `Get-IPUEolStatus.ps1 -Product redis -Version 8.4.8` returned `Supported / OK` despite `support: 2026-02-11`) | Evaluate `$c.support` (past date or explicit boolean `false`) before returning `Supported` when `eol` is `false` or future |
| **G-25** | **`Get-EolCycleCandidate` compares numeric segments as raw strings (`'00' -ne '0'`), mis-matching SQL Server 2008.** In `src/eol-snapshot.json`, `mssqlserver` mixes `10.0-sp4` with `10.00-sp1`..`10.00-sp3`. Version `10.0.2850` (SP1) fails to match `10.00-sp1` and uniquely matches `10.0-sp4` instead of tying as `MANUAL` (`#388`). | `src/assessment/25-eol-core.ps1:81`; `src/eol-snapshot.json:1400-1581` | **CONFIRMED** (live test: `Get-IPUEolStatus.ps1 -Product mssqlserver -Version 10.0.2850` returned `Cycle: 10.0-sp4`) | Normalize leading zeros on numeric segments in `ConvertTo-EolSegment` (`$seg -replace '^0+(?=\d)', ''`) |
| **G-26** | **`Get-EolSnapshotRelease` crashes on directory paths or malformed JSON without `products`, and `Get-IPUEolStatus.ps1` does not catch snapshot read errors.** | `src/eol/20-snapshot.ps1:26-38`, `src/eol/30-main.ps1:11-18` | **CONFIRMED** | Accept directory paths (append `eol-snapshot.json`) or validate `-PathType Leaf`, guard `$snap.products`, and catch read/parse errors cleanly |
| **G-27** | **`Compare-NetworkAdapter` drops duplicate-MAC (LBFO/VLAN) and MAC-less adapters, misses disappeared IPv6-only adapters, and `Invoke-PostUpgradeComparison` emits `ACTION` instead of `MANUAL` when `upgradepath` failed.** | `src/assessment/40-decision-rules.ps1:1182-1193, 1238, 1241`; `60-report.ps1:818-820` | **CONFIRMED** | Key adapters by `MAC + Vlan` (with name fallback for duplicates), check IPv6 on line `1189`, generalize added-IPv4 message on line `1238`, and emit `MANUAL` on `60:820` when `$script:Data.SourceRelease` is empty |
| **G-28** | **Copy button silently fails when `navigator.clipboard.writeText` rejects (`file://`/intranet zones), and Print CSS has visibility/pagination defects in both HTML reports.** (a) `60:370` uses an empty rejection handler `function(){}` instead of calling the `textarea` fallback. (b) `@media print` does not hide `.tgl`/`.js-only`, applies `break-inside:avoid` to multi-page `<details>`/`<section>` containers, and omits `print-color-adjust:exact` + border fallback when browser "Background graphics" is off. | `src/assessment/60-report.ps1:224, 370`; `src/merge/30-main.ps1:279` | **CONFIRMED** | Wire `writeText(t).then(done, fallback)`; hide `.tgl,.js-only` in print; move `break-inside:avoid` to `tr,.card,.fact`; add `print-color-adjust:exact` and `1px solid` badge borders |

### 6.3 Build, CI/CD, Tests & Governance

| ID | Finding | Location | Evidence | Fix |
|---|---|---|---|---|
| **G-29** | **Documented `pwsh ./build/Invoke-Local.ps1 -Task Lint,Test,Smoke` command fails at the CLI.** `pwsh ./script.ps1` uses `-File` binding, which passes `"Lint,Test,Smoke"` as a single string and fails `[ValidateSet('Lint','Test','Smoke','Sample','All')]`. | `build/Invoke-Local.ps1:5-6, 24`, `AGENTS.md:20` | **CONFIRMED** (live run exited 1 with `The argument "Lint,Test" does not belong to the set...`) | Split comma-separated tokens inside `Resolve-LocalTask` (validating each token there) so both `-File` and PowerShell array syntax work seamlessly |
| **G-30** | **`Release` workflow `dry_run: true` fails on any non-`main` branch after a 5-minute hang.** Line 48 skips the `main` branch guard for `dry_run`, but lines `64–99` still poll `ci.yml --event push`, which only runs on `main`. | `.github/workflows/release.yml:24, 48, 64-99` | **CONFIRMED** (contradicts `CONTRIBUTING.md:82`) | When `DRY_RUN=true` and `GITHUB_REF_NAME != 'main'`, check `--event pull_request` or skip the push-CI gate with a step summary note |
| **G-31** | **`build/Update-CuTable.ps1` crashes on absolute `-Path`, has a Server 2016 EOL cliff (2027-01-12), and hand-concatenates unescaped JSON.** Line `137` does `Join-Path (Get-Location) $Path`; line `111` fails if total row count drops (which will happen if Microsoft archives Server 2016 after EOL on 2027-01-12); lines `79–90` omit JSON escaping; `asOf` never refreshes when rows are unchanged (unlike `eol-snapshot.yml`). | `build/Update-CuTable.ps1:74-116, 137` | **CONFIRMED** | Guard with `[IO.Path]::IsPathRooted($Path)`; escape JSON strings; check row-count shrinkage per active build (preserving archived EOL builds); refresh `asOf` when approaching the 3-month release gate |
| **G-32** | **`ci.yml` cancels in-progress `push` runs on `main`, and `release.yml` has no concurrency guard.** Unconditional `cancel-in-progress: true` cancels the first commit's `main` push run when two PRs merge back-to-back (ignored by `notify` and rejected by `release.yml`). | `.github/workflows/ci.yml:25-27, 153-158`; `.github/workflows/release.yml` | **CONFIRMED** | Set `cancel-in-progress: ${{ github.event_name == 'pull_request' }}` in `ci.yml` and add `concurrency: { group: release, cancel-in-progress: false }` to `release.yml` |
| **G-33** | **Automated data-refresh workflows fail if re-run while a refresh PR is open, and their PRs stall in `action_required` CI.** Both `cu-table.yml` and `eol-snapshot.yml` unconditionally run `gh pr create` after force-pushing a deterministic branch name, label PRs `documentation` (misclassifying data in release notes), and open `github-actions[bot]` PRs whose CI sits in `action_required` (seen live on PR #463 and PR #465). | `.github/workflows/cu-table.yml:45-56`, `eol-snapshot.yml:52-63` | **CONFIRMED** (live `gh run list`: PR #463 and PR #465 CI runs both ended `action_required`) | Check `gh pr list --head "$branch" --state open` before calling `gh pr create`, re-label as `tooling`/`data`, and document or automate CI trigger approval for bot PRs |
| **G-34** | **Calendar date-bomb inside a required PR unit test (`repository.Tests.ps1`).** `no fact table was last checked more than six months ago` evaluates `(Get-Date)` inside `pester`, blocking *all* PRs (including urgent fixes) on **2027-04-15** when `WinReMinPartitionMB`/`DocLinks` (`2026-10-13`) hit 6 months. | `tests/core/repository.Tests.ps1:52-55`, `40-decision-rules.ps1:27-28` | **CONFIRMED** | Keep structural `FactSources` tests in `pester`, and move the wall-clock freshness check to a weekly issue-opening workflow and/or `release.yml` gate (matching `Find-OutdatedCiTool` and `Test-CuTable`) |
| **G-35** | **`build/New-SampleReport.ps1` & `docs/samples/` contain contradictions and stale formats, with no drift test.** `CExtension` says `'Blocked by P4 (recovery partition, 900 MB) after C:'` while `PartitionAfterC` says `OK: No`; `Activation` uses pre-4.5.0 format; `EOL candidate` uses slug instead of display name; decimal commas (`16,00`) appear in an English sample; `CumulativeUpdate`/`EOL:` verdicts are absent. | `build/New-SampleReport.ps1:47, 70, 84-93`, `docs/samples/sample-result.json:27-34` | **CONFIRMED** | Fix contradictions, update facts/rows, regenerate `docs/samples/`, and add a Pester test executing `New-SampleReport.ps1` into `$TestDrive` |
| **G-36** | **`CODE_OF_CONDUCT.md` has a blank enforcement contact address, and `docs/roadmap.md` is stale across two releases.** `CODE_OF_CONDUCT.md:61-63` ends with `at\n.` (no email/channel). `docs/roadmap.md` still shows `4.8.0` as latest and lists shipped `#134`, `#267`, `#388` (tracked by open issue `#454`). | `CODE_OF_CONDUCT.md:61-63`, `docs/roadmap.md:3-37` | **CONFIRMED** (live `gh issue view 454`) | Add an enforcement contact in `CODE_OF_CONDUCT.md` and refresh `docs/roadmap.md` |
| **G-37** | **Build script environment/portability nits.** `Test-CuTable.ps1:16-17` leaks `$env:IPU_ASSESSMENT_LIBRARY_ONLY = '1'` into the caller's shell; `Invoke-CiLint.ps1:15-21` assumes repo-root CWD; `Invoke-Local.ps1:94-95` calls `WindowsIdentity` without `$env:OS -eq 'Windows_NT'` guard; `CONTRIBUTING.md:72-87` omits `cu-table.yml` and `eol-snapshot.yml`; `.github/pull_request_template.md:11` omits `src/merge/` and `src/eol/`. | `build/Test-CuTable.ps1:16-17`, `Invoke-CiLint.ps1:15-21`, `Invoke-Local.ps1:94-95`, `CONTRIBUTING.md:72-87`, `.github/pull_request_template.md:11` | **CONFIRMED** | Restore `$env:IPU_ASSESSMENT_LIBRARY_ONLY` in `finally`; anchor paths to `$PSScriptRoot`; guard `WindowsIdentity`; update `CONTRIBUTING.md` and PR template |

---

## 7. P3 Findings — Polish, Coverage & Maintainability

### 7.1 Technical Coverage & Decision-Rule Edge Cases
1. **Windows Server 2025 readiness gaps**: NTLMv1 (`LmCompatibilityLevel` 0–2, removed in 2025), SCHANNEL TLS 1.0/1.1 & DES defaults (tracked in `#175`/`#403`/`#427`), SMB1 (`FS-SMB1`), CPU `POPCNT`/`SSE4.2` & 32-bit OS (`OSArchitecture` currently `INFO`, never `BLOCKER`), standalone SSRS 2017+/PBIRS & SSIS (`MsDtsServer*`), ADBA activation wording alongside KMS (`40:2231`), and 2012 R2 AVMA `$channel` showing `Channel=Unknown` (`51:179`).
2. **`Get-SqlSupportDecision` returns `OK` when minimum SP cannot be confirmed (`40:596-598`)**: **CONFIRMED live** — `Get-SqlSupportDecision -Major 13 -Target '2019' -Version '13.0'` returns `Status = 'OK'` even though SP3 (`13.0.6300`) cannot be verified; should return `MANUAL`.
3. **Post-mode wording gaps (`40:1016-1039`)**: `WINDOWS_HEALTH / CumulativeUpdate`, `WINDOWS_HEALTH / PendingReboot` (`ACTION` variant), `STORAGE / DataVolume ...`, and `PRINTING / Printers` retain pre-upgrade wording in Post mode.
4. **Locale-dependent strings**: `Compare-IPUSnapshot` hardcodes English `'Local Group Policy'` (`40:1643,1693`); `Get-SpecialServerFact` matches English `'error|fail'` on `repadmin` (`30:1390`); `Invoke-BackupCheck` matches `Win32_ShadowProvider` by English name instead of provider GUIDs (`56:30`).
5. **RDP custom port firewall rule (`55:433`)**: Checks `RemoteDesktop*` rule existence without verifying it matches a custom `$port`.
6. **Runtime & EOL micro-edge cases**: `TimeoutSeconds <= 0` infinite wait (`30:1050,1191`); unsynchronized `MemoryStream.ToArray()` after reader timeout (`30:1211`); PS 7 OEM code page lookup throwing without `CodePagesEncodingProvider` (`30:1100`); pre-quoted trailing backslash in `ConvertTo-NativeArgument` (`30:1136`); `FolderAcl` trailing backslash in `icacls` command (`40:1866`); COM/runspace/lock `finally` disposal (`70-main.ps1`, `30:615-684`, `30:1050`, `60:751`); `Find-DetectionMatch` hardcoded `VirtualBox` exclusion breaking custom `-PatternFile` (`30:236`); `Get-BroadFolderReader` missing `GENERIC_READ` bitmask (`30:962`); `Get-RegistryValueSafe` reading whole key without `-Name` (`30:1028`); `41-cu-table.ps1:47,107,146` (empty `releases:{}`, missing secondary `Ubr -Descending` sort, stale >60d CU table staying `OK`); `25-eol-core.ps1:189` (future `$AsOf` clamped to `Fresh`).

### 7.2 Report, Merge & Standalone EOL Polish
1. **Missing `-Encoding UTF8`** on `Get-Content -Raw` for JSON data files in `src/eol/20-snapshot.ps1:31,83`, `52-checks-workloads.ps1:426`, `51-checks-health.ps1:263` (defaults to ANSI on PS 4.0/5.1).
2. **`ConvertTo-ReportJson` logs to `$script:LogPath` during `-RedactExisting`** (`60:642, 724`) if the `-Compress` fallback triggers.
3. **Per-server & Fleet HTML polish**: `New-StatusBadge` (`60:10-13`) lacks `Get-StatusClass` whitelist; "Checks run" card isn't a link when `0 / N` (`60:255`); `.special a.ext` omits `target="_blank" rel="noopener noreferrer"` (`60:300`); coverage table maps `Not applicable`/`TimedOut` to `WARNING` instead of `INFO`/`MANUAL` (`60:347`); empty `<h2>Records</h2>` rendered when 0 rows (`60:350`, visible in `docs/samples/sample-report.html:179`); fixed 5/6-col `.cards` grid leaves a single orphan card when `SPECIAL > 0` (`repeat(auto-fit,minmax(160px,1fr))` fixes both); missing `<header>`/`<main>` landmarks and `tabular-nums`/`overflow-wrap:anywhere` drift in `src/merge/30-main.ps1` vs `DESIGN.md`.
4. **Standalone CLI polish**: `src/eol/30-main.ps1` does not auto-discover `eol-snapshot.json` next to the script when `-SnapshotPath` is omitted; `src/eol/00-header.ps1:27` example `13.0.6300.2` now ties as `MANUAL`; `src/merge/00-header.ps1:42` `-Delimiter` lacks `[ValidateLength(1,1)]`.

### 7.3 Documentation Drift & Minor Tooling Polish

| File | Drift / Nit |
|---|---|
| `docs/build.md:14-27` | `src/assessment/` parts table omits `41-cu-table.ps1` (listed in `manifest.txt` and mentioned at line 90) |
| `docs/git-setup.md:51` | Still says `"The example above is for the GitHub account Micker71."` after line 39 was anonymized in `#387` |
| `docs/user-guide-fleet.md:89` | `Team Backup` omits **Commvault CommServe** (`src/merge/15-teams.ps1:32`) |
| `docs/user-guide-run.md:357-359` | SA result-line Mermaid flowchart omits `SPECIAL` |
| `docs/user-guide-read-result.md:185-230` | Mindmap under "38 checks" shows 35 leaves (omits `eolcandidates`, `eolsnapshot`, merges `printers`/`printbackup`) |
| `docs/result-schema.md:22-39` & `.json:94-111` | Top-level table omits `Special` (documented below at line 63); JSON Schema `Special` lacks `required`/`additionalProperties: false` |
| `docs/adr/0003` & `docs/adr/0009` | ADR 0003 predates `#388` tie-to-MANUAL and PHP/Apache probes; ADR 0009 still says "open for the repository owner to confirm" despite `Accepted` status |
| `docs/agents/triage-labels.md:17` | Retains template instruction `"Edit the 'Label in our tracker' column..."` |
| `src/assessment/10-parameters.ps1:85, 105` | Stale comments: `1.5 x` (code uses `2 x`) and `"The log is not redacted."` (redacted log copy added in 4.7.0) |
| `build/Build-Script.ps1:58` | `-Check` failure message hardcodes `src/assessment/` even when checking `src/merge/` or `src/eol/` |
| `build/Invoke-SmokeTest.ps1:38, 68` | Unescaped `'` in single-quoted interpolated paths |
| `build/Invoke-CiTests.ps1:122-127` & `Invoke-UnelevatedTests.ps1` | Strict-mode temp file/env vars and `C:\ipu-unelevated` / `secedit` temp artifacts not cleaned up in `finally` |
| `.github/workflows/ci.yml:191` & `.github/labeler.yml` | `notify` issue lacks a `P0`–`P3` priority label; `labeler.yml` `documentation` rules omit `CHANGELOG.md`, `GLOSSARY.md`, `CODE_OF_CONDUCT.md`, `CLAUDE.md` |
| `.gitattributes:8` & `build/Find-BrokenDocLink.ps1:94,110` | `.gitattributes` sets `eol=lf` only on `src/cu-table.json` instead of `*.json`; link checker omits `CHANGELOG.md`/`CLAUDE.md`/`CODE_OF_CONDUCT.md` |
| `tests/checks/registry.Tests.ps1:15` | Test title reads `'registers 36 checks with unique ids'` while asserting `Should -Be 38` |

### 7.4 Code Structure & Maintainability
- **`src/assessment/40-decision-rules.ps1` (3,132 lines, 215 KB)** has become the new concentration point after the checks split, combining ~10 unrelated domains (upgrade paths, SQL/Exchange/IIS/PKI/VMware/storage/network, Post comparison, profile validation, redaction, SPECIAL) and containing **4 impure functions** despite its `"pure functions - no system access"` header: `Test-LgpoAvailable` (`40:2022`), `Get-RdpAccessFact` (`40:2038`), `Add-SkippedSlowCheck` (`40:2422`), and `Add-RedactionLiteral` (`40:2623`). Splitting `40-decision-rules.ps1` by domain (mirroring `51`–`56` and `tests/decision-rules/`) and moving the 4 impure helpers to `30-core.ps1` will restore clean separation and reduce PR merge conflicts.
- **Duplicated logic**: recovery partition predicate (`54:120` & `54:161`), driver path normalization (`53:98` & `53:132`), snapshot/CU search path (`40:2170` & `41:22`), and cluster detection (`30:1326`, `54:5`, and drifted copy at `51:89`).

---

## 8. Area-by-Area Deep Dive

### 8.1 Assessment Script & 38 Checks
All 38 checks in `src/assessment/50-checks.ps1` (34 Fast across `51`–`56`, 4 Slow: `printbackup`, `dism`, `sfc`, `compatscan`) accurately match `README.md`, `docs/checks.md`, and `docs/user-guide-read-result.md` (heading count). All 46 parameters in `10-parameters.ps1` match `docs/user-guide-run.md`.

The architectural split since v4.5.3—separating checks into 6 thematic files and introducing `35-check-data.ps1` with AST-enforced single-owner keys (`tests/core/check-data.Tests.ps1`)—was a standout improvement. The remaining bugs (`G-03`, `G-04`, `G-05`, `G-06`, `G-10`, `G-13`–`G-17`) are localized edge cases that can each be fixed cleanly with targeted unit tests.

### 8.2 Reporting, Post Comparison, Merge & EOL
- **Schema fidelity**: `New-AssessmentJsonObject` (`60-report.ps1:478-522`) conforms closely to `docs/result-schema.json` across all 15 `Facts`, 13 `Results` properties, `CheckRuns`, `EolCandidates`, `Counts`, `Special`, and `Snapshot`.
- **Offline design system**: Both HTML reports maintain zero external requests (no external CSS/JS/fonts/images), cleanly honoring `DESIGN.md` and `PRODUCT.md`. Fixing `G-11`, `G-12`, and `G-28` brings both reports back to 100% conformance with `DESIGN.md`'s WCAG AA, dark-mode, and print-first rules.
- **EOL & CU data freshness**: `src/eol-snapshot.json` (`asOf: 2026-11-01`, 23 products, full MIT attribution) and `src/cu-table.json` (`asOf: 2026-11-23`) are well-structured. Fixing `G-24` (`redis` `support` date with `eol: false`) and `G-25` (`mssqlserver` `10.0` vs `10.00`) closes two subtle real-data bugs confirmed directly against the shipped snapshot.

### 8.3 Test Suite Quality & Blind Spots
The test suite's leap from 799 tests (5 files, 91.3%) to **1,915 tests (41 files, 92.7%, 0/344 unexecuted functions)** is exceptional. Five targeted improvements would close the remaining blind spots:
1. **Release-asset consistency test**: Assert `cu-table.json` and `eol-snapshot.json` appear in all 4 places in `release.yml` (zip, `SHA256SUMS.txt`, `actions/attest`, `gh release create`) — would have caught `G-02`.
2. **Untested build scripts**: Add focused unit/smoke tests for `New-SampleReport.ps1`, `Test-CuTable.ps1`, `Test-EolSnapshot.ps1`, `Invoke-CiLint.ps1`, and `Invoke-CiTests.ps1`.
3. **Helper shadowing in `tests/checks/FakeServer.ps1:105-182`**: Overriding internal helpers (`Get-InstalledApplication`, `Get-GpResultXml`, `Get-PrinterInventory`, `Get-LocalGroupMembersBySid`, etc.) instead of only system boundaries lets real bugs inside those helpers bypass check tests.
4. **`repository.Tests.ps1` scope**: Extend the `SilentlyContinue` justification check (`line 78`) to `src/merge/*.ps1` and `src/eol/*.ps1`, add version checks for `docs/user-guide.md`, `docs/user-guide-fleet.md`, and `src/Merge-IPUAssessments.ps1`, and include `.csv`/`.xml` in the no-host-data scan.
5. **Contrast & round-trip tests**: Expand HTML contrast tests to cover `.ck-change`, `.s-info`, `.partial a`, and `.special a.ext`, and test `-RedactExisting` against real `New-AssessmentJsonObject -> ConvertTo-ReportJson -> ConvertFrom-Json` output.

### 8.4 CI/CD, Governance & Working Tree Note
- **Live governance discipline is exemplary**: Issue `#467` (PS 4.0 trailing-backslash JSON) was kept open after PR `#468` merged with `Refs #467` specifically because the final acceptance criterion requires confirmation on a real PowerShell 4.0 host.
- **Local note**: At review time, local `main` was 1 commit ahead of `origin/main` (`f8c81c1`, adding `.github/hooks/impeccable.json`). Because `main` is protected by an active ruleset requiring PRs, that local commit should be moved to a branch/PR rather than pushed directly.

---

## 9. Strengths to Protect

1. **Read-only guarantee** verified across all 38 checks, external tools, and ISO lifecycle management.
2. **Reproducible single-file build (`ADR 0002`/`0003`)** with byte-identical `-Check` gates across all 3 scripts and shared `25-eol-core.ps1`.
3. **Single-owner `$script:Data` bus (`35-check-data.ps1`)** backed by AST tests preventing undeclared keys and ownership violations.
4. **Honest-Manual invariant in `Add-Result`** — catching `G-03` and `G-04` is proof the guardrail works when exercised.
5. **Zero-alert supply chain & SLSA provenance**: SHA-pinned actions, least-privilege workflow permissions, Dependabot, CodeQL, secret scanning + push protection, and `actions/attest`.
6. **Dual-shell, dual-OS, unelevated, and strict-mode CI coverage** with a real 85% coverage floor and 0 unexecuted functions.
7. **Terminology & design discipline**: `GLOSSARY.md`, `PRODUCT.md`, `DESIGN.md`, 9 ADRs, and reader-split user guides.

---

## 10. Recommended Execution Order

```mermaid
flowchart LR
    P0["Phase 0 (Private)<br/>Fix 6 withheld security<br/>& redaction items"] --> P1A["Phase 1A (Release & CI)<br/>G-01 labeler, G-02 cu-table release,<br/>G-29 Invoke-Local, G-30 dry_run"]
    P1A --> P1B["Phase 1B (Runtime & Checks)<br/>G-03 GP crash, G-04 VSS crash,<br/>G-05 Spanish VSS, G-09 taskkill,<br/>G-10 2022 EULA, G-13 AD root"]
    P1B --> P1C["Phase 1C (Post, Merge & UI)<br/>G-06 Snapshot gaps, G-07 Per-user svcs,<br/>G-08 Baseline gate, G-11 Commands,<br/>G-12 HTML contrast, G-20..G-25 Merge/EOL"]
    P1C --> P2["Phase 2 (Hardening & Hygiene)<br/>G-14..G-19 silent reads & redaction,<br/>G-31..G-37 CI/sample/docs,<br/>40-decision-rules.ps1 split"]
```

1. **Immediate (Private via `SECURITY.md` flow):** Address the 6 withheld security and redaction-hardening findings before cutting the next release.
2. **Next PRs before `v4.9.2` / `v5.0.0` (P1s):**
   - Fix `.github/workflows/labeler.yml` (`G-01`) and `cu-table.json` in `.github/workflows/release.yml` (`G-02`).
   - Fix the live crashes & false verdicts: `GroupPolicyLastApplied` (`G-03`), VSS `MANUAL` (`G-04`), Spanish VSS (`G-05`), `Invoke-NativeTreeKill` stdout leak (`G-09`), Server 2022 `/eula accept` (`G-10`).
   - Fix Post-upgrade comparison accuracy (`G-06`, `G-07`, `G-08`), multi-line `RemoveRecoveryPartition` command (`G-11`), and Fleet/Per-Server HTML contrast (`G-12`).
3. **Follow-up hardening (P2s):**
   - Fix Merge resilience & EOL bugs (`G-20`–`G-25`), `Invoke-Local.ps1` CLI parsing (`G-29`), `release.yml` dry-run (`G-30`), `Update-CuTable.ps1` (`G-31`, before Server 2016 EOL on 2027-01-12), `repository.Tests.ps1` calendar gate (`G-34`, before 2027-04-15), and `New-SampleReport.ps1` / `docs/roadmap.md` / `CODE_OF_CONDUCT.md` (`G-35`, `G-36`).
4. **Structural polish (P3s):**
   - Split `40-decision-rules.ps1` by domain (moving the 4 impure helpers to `30-core.ps1`), close the remaining silent-read paths (`G-16`), and tidy the documentation drift table.
