# Changelog

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [4.10.0] - 2026-12-13

### Added

- The installed cumulative update is looked up by build and update revision (UBR) in a table, `cu-table.json`, next to the script (#267, #457, #458). The new `CumulativeUpdate` row in the Windows health chapter names the KB, the release month and how many monthly releases the server is behind the newest one in the table; more than `-MaxPatchMonthsBehind` (default 2) is a WARNING, a UBR the table does not have is MANUAL, and no table, or a build it does not cover, is INFO. `-CuTablePath` names the file. The table is a data file so that a monthly refresh needs no script release. It ships with the release as `cu-table.json` (536 rows for Windows Server 2016, 2019, 2022 and 2025, read from Microsoft's Windows Server release information page; facts only) and is refreshed weekly by the new "CU table" workflow through a pull request (#459, `build/Update-CuTable.ps1`). The release stops when the table is older than three months. Windows Server 2012 R2 is not on that page and is not covered yet.

### Security

- `-RedactExisting` now masks passwords and tokens in the task command lines of reports made before 4.9.0, in the JSON and in the HTML, with the same note as a live run (#451, follow-up to GHSA-3xmq-62gm-6hxj). The parent of the output folder stays unchecked and three kinds of name stay best effort; both are recorded in [ADR 0009](docs/adr/0009-redaction-parent-folder-and-known-gaps.md).

### Fixed

- The age of the dated fact tables is no longer checked by a unit test (#510). That test would have failed every pull request from 15 April 2027, also an urgent fix. `build/Test-FactSource.ps1` checks it instead: the monthly *Fact tables* workflow keeps one issue that opens a month before a table is six months old, and the release workflow refuses a release while a table is overdue.
- The weekly refresh of the cumulative update table keeps working after Windows Server 2016 leaves Microsoft's page (#507). The refresh failed whenever the page gave fewer rows in total than the table has, which is what happens when a release is taken off the page after its end of support (2016: 12 January 2027). A build that is no longer on the page now keeps its rows; a build still on the page that lost rows is still an error. Also: `build/Update-CuTable.ps1` accepts an absolute `-Path`, escapes the text it writes as JSON, and refreshes the table's date after 60 days without a new update, so a quiet period does not trip the age check of a release.
- A release dry run started from a branch no longer waits five minutes and fails (#506). CI runs on push only for `main`, so the dry run found no push run for its commit. It now uses the pull request run of the branch head, goes on without one after a minute, and says so in the run summary. A real release still needs `main` and a green push run.
- `pwsh ./build/Invoke-Local.ps1 -Task Lint,Test,Smoke`, the command the documentation gives, works (#505). Started that way the task list arrives as one string, which the parameter check refused. The list is now split in the script, and an unknown task is reported by name with the allowed ones.
- A CI run on `main` is no longer cancelled by the next merge (#508). Two merges in a row left the first commit without a finished run, which the release workflow needs. Only superseded pull request runs are cancelled now, and the release workflow runs one at a time.
- `INFO` badges in the fleet overview are visible (#484). The overview had no colour for them, so the end-of-life rows "ends soon" and "security fixes only" showed white text on white. In the per-server report's dark theme, the Change tag of a command and the links in banners and in the SPECIAL section are now readable (at least 4.5:1), and a link shows keyboard focus in both reports.
- Pull requests are labelled again (#473). The labelling workflow ended in `startup_failure` on every pull request since 9 December 2026; it now runs on `pull_request` for branches of this repository and is skipped for forks.
- The release publishes `cu-table.json` as its own file and attests it (#474). The release workflow listed the file in `SHA256SUMS.txt` but did not upload it, so `sha256sum -c` would have failed on the next release, and `gh attestation verify` had nothing to verify for it. A test now checks that every loose release file is in the zip, the checksum file, the attestation and the release assets.
- A command of several lines keeps its lines (#483). The steps for removing a recovery partition (`reagentc`, `diskpart`, `select disk`, ...) were joined with " | " into one line that PowerShell would read as a pipeline. The result file now holds the command with its line ends, the report shows it line by line, and the Copy button copies it that way.
- Stopping a command that ran out of time no longer writes into the script's own output (#481). `taskkill` was started in a way that let its "SUCCESS: ..." line through, ahead of the result line Server Automation reads. Its output is now captured and written to the log, it gets 15 seconds, and its exit code is read reliably on Windows PowerShell 5.1 as well.
- The Post comparison no longer compares against a file that is not the Pre result of this server (#480). A result from another server, a Post result, a file with another or no `Schema` or `Mode`, or any other JSON file gave a `MANUAL` row and was then compared anyway, which filled the report with false differences. Such a file now stops the comparison after the `MANUAL` row.
- The Post comparison no longer reports per-user services such as `CDPUserSvc` as "Automatic services no longer running" (#479). Before the upgrade an administrator was signed in and the per-user instance ran; the unattended Post run sees only the stopped template under the same base name. That is now an `INFO` entry under "Service changes made by Windows". A running entry also wins over a stopped template whatever the order of the service list.
- The Post comparison no longer reports every hosts entry, static route or scheduled task as lost when the Post run could not read them (#478). The snapshot started with empty lists for all three, so an unreadable hosts file, a missing `Get-NetRoute` or a missing `Get-ScheduledTask` looked like "nothing there". Each list is now added only after a read that worked, and the comparison names a list it could not compare. A server without `Get-ScheduledTask` gets a `MANUAL` finding instead of an `INFO` row.
- The Setup compatibility scan no longer ends in `MANUAL` when the installation media asks for the licence terms (#482). `/eula accept` was passed only for Windows Server 2025. For other targets the scan now runs a second time with the switch when Setup answers that it needs it (`0xC190010E`). It is still a scan only.
- VSS writers on a Spanish Windows Server are no longer all reported as failed (#477). "Ningun error" and "Sin error" contain the English word "error", which the check read as a failure. Both functions that judge the last-error text now accept these wordings as "no error"; a real error text is still an `ACTION`.
- The backup check no longer stops at a VSS writer it cannot judge (#476). A stable writer with an empty last error, or one in a wording the script does not know, became a `MANUAL` evidence row, which `Add-Result` refuses; the remaining writers, the summary and the VSS providers were lost. Such a writer is now listed as `INFO`, and one counted `MANUAL` finding, `VSSWritersUnclassified`, names all of them.
- The Group Policy check no longer stops when the time Group Policy was last applied cannot be read (#475). The row was `MANUAL` with the kind Observation, which `Add-Result` refuses, so the check ended before it listed the GPOs and AD groups and before it filled the snapshot for the Post comparison. The row is now a `MANUAL` finding. The refusal message also names `$script:ManualNotCounted` instead of printing the table's type.
- The JSON result is written when a value ends in a backslash (#467). On Windows PowerShell 4.0 a run with `-TargetMediaPath` set to a drive root ended with `JSON=FAILED` and "The converted JSON string is in bad format": `ConvertTo-Json` there fails while indenting such a value. The script now falls back to compact JSON, which the Post run and the fleet overview read the same way, and logs that it did.
- A feature removed in a release the upgrade skips is now found (#464). An upgrade from Windows Server 2012 R2 to 2019 passes 2016, and the check looked only at what the target release itself removed, so Identity Management for UNIX was not reported and Windows Setup stopped the upgrade. Each row of the feature table now names the release that removed or deprecated the feature, and a row applies when the upgrade reaches or passes that release. New rows: Identity Management for UNIX (`BLOCKER`, with Microsoft's removal command; also found as a DISM optional feature, which is read without changing anything), the Network Access Protection role services and the Windows Server Essentials Experience role (`ACTION`). A feature that is no longer developed is now reported for every later target too, not only the release that announced it. A new `Coverage` row says that the list is not complete and points to the Setup compatibility scan (`-TargetMediaPath`) as the more reliable check.

## [4.9.1] - 2026-11-23

### Fixed

- End-of-life: two releases that the installed version cannot tell apart are no longer resolved by list order (#388). When the snapshot has two releases that differ only in a suffix that is dropped (for example SQL Server `13.0-sp2` and `13.0-sp3`), the row is now `MANUAL`, names both releases and gives no date; before, the first one in the list decided, which could show an expired product as supported or the other way round. `Get-EolCycleCandidate` lists the tied releases; `Get-EolCycleMatch` returns none for a tie. The three scripts are rebuilt (`25-eol-core.ps1` is shared).

## [4.9.0] - 2026-11-22

### Security

Four findings reported privately by Micker71 against 4.8.0 and earlier, now fixed. Each has a GitHub security advisory.

- Passwords and tokens in a scheduled task's command line are masked before the task is written to the report, the JSON and the fleet CSV, whether or not redaction is on (GHSA-3xmq-62gm-6hxj). `Hide-CommandLineSecret` covers `-P`, `-Password`, `/p:`, `pwd=`, `password=`, `ConvertTo-SecureString`, `net use` (the password before or after `/user:`), `schtasks /rp` and `user:password@host` links; the row says when it masked something. Over-masking is accepted. Reports made with earlier versions still hold the text, and `-RedactExisting` does not mask it: run the assessment again, or check old reports by hand before they are shared.
- A report or evidence folder that already exists is used only when it is safe (GHSA-38wc-349v-wg27). A junction or symbolic link is refused, and so is a local folder owned by anyone but SYSTEM, Administrators, TrustedInstaller or the account that runs the assessment. The run stops with a message that names the reason; give `-ReportDirectory` a new folder name. A network path is checked for links, not for its owner.
- Redaction no longer lets names through (GHSA-232q-x6hc-mm39). The HTML report is redacted after its text and attribute values are decoded, so a name with `&`, `'`, `"`, `<`, `>` or a letter such as æ, ø or å is found, gets the same placeholder as in the JSON, and goes into the redaction key as it was written. Also redacted now: an address at the end of a sentence, UNC host names, links to a host with no domain, more top-level domains (`.io`, `.app`, `.dev`, `.fo`, `.gl` and others), the short name of a host that has a full name (when it contains a digit), `C:\Users\<name>` paths, Azure AD SIDs, MAC addresses written `0050.56ab.cdef` or `005056ABCDEF`, accounts with a space in a known domain, and scheduled-task folder names. Redaction is still best effort ([ADR 0005](docs/adr/0005-redaction-is-best-effort.md)): the name of another server in free text, application and service display names that contain a customer name, and a domain the run does not know can still pass.
- The fleet overview takes the status of each server and finding only from the known set (SPECIAL, BLOCKER, ACTION, WARNING, MANUAL, OK, INFO) when it builds the badge class; anything else is shown as MANUAL (GHSA-j498-r6cv-g44g). A result file that was edited could put script in the page.

### Added

- C: extension and low drives in the Summary and the fleet overview (#448). The Summary of the Pre and the Post report has two new facts under *C: drive*: **C: extension** says whether a partition is in the way (`Blocked by P3 (recovery partition, 480 MB) after C:`, or that nothing is, or that Setup will likely add a recovery partition there), and **Other drives low on space** names every other drive or mount point below `DataVolumeMinFreePercent` with its free percent and size. Both are in the result JSON (`Facts.CExtension`, `Facts.LowDataVolumes`) and in `IPU-Fleet-Servers.csv`; the fleet overview's server table gets a *Low drives* column that is empty when no drive is low.
- Data volumes low on free space (#443). The storage check now measures every local volume besides the system drive, drive letters and mount points alike, and writes a row `DataVolume <name>` with size, free space and percent. Below `DataVolumeMinFreePercent` (new, default 20, allowed in a profile file) the row is a WARNING: on a virtual machine a disk cannot be extended while the fallback snapshot of the upgrade exists, during the change and often for days after, so the row says how much to add and asks to extend the volume, or tell the team that owns it, before the snapshot is taken. A volume whose size cannot be read is MANUAL.
- Build provenance for releases (#134), instead of code signing (#14, closed as not planned: no certificate). The release workflow attests the zip, the three scripts and the end-of-life snapshot with `actions/attest` (the maintained form of `attest-build-provenance`, pinned to a commit), so `gh attestation verify <file> --repo JeanKadang/IPU-ReadinessAssessment` shows that GitHub Actions built the file from this repository. No attestation is made in a dry run. The first release built after 4.8.0 is the first to carry them; the README shows how to verify, and the release notes say so.

- The roadmap page no longer goes stale unnoticed (#395). The weekly workflow "Roadmap drift" (`build/Find-RoadmapDrift.ps1`) compares `docs/roadmap.md` with the open issues (listed or not, milestone, priority label, owner) and keeps one issue, "Roadmap page differs from the issues", up to date; it closes itself when the page agrees. The page went stale three times before (#302, #347, #395).

- The hosts file is judged, not only listed (#412). Each active line is read offline by the new pure function `Get-HostsEntryDecision`: `WARNING` for an entry that pins the name of this server, of the domain or of a domain controller, or the same name with two addresses (Windows uses the first line); `INFO` for a name sent to loopback or `0.0.0.0`; `MANUAL` for a line that is not an address followed by a name, and for a hosts file that cannot be read. A missing file is `INFO`, no longer "no active entries". The post-upgrade run reports hosts entries that are new (`INFO`) next to the lost ones. The network configuration copy now includes `hosts.txt` and its SHA-256. Domain controller names are checked only where the run has them; an ordinary member server has none, so there they are listed but not flagged.

### Changed

- The fleet overview page is as accessible as the server report (#393): every table has a hidden caption and every header cell a column scope, the page follows a dark system theme, and it prints readably (colours back to light, tables wrap). Text contrast is at least 4.5:1 in both themes, checked by tests. The look in a light browser is unchanged. `Merge-IPUAssessments.ps1` is built from its parts again.

### Fixed

- Post run: advice for before the upgrade is no longer a finding after it (#445). A real pair of reports (2012 R2 to 2019) showed 13 findings after a good upgrade; seven were pre-upgrade advice ("add CPU for the change window", "back up IIS before the IPU", "get the vendor's IPU procedure") and three were changes that come with the new release. In a Post run such rows are now INFO with a note on what to test, and do not count towards the overall status; rows about a problem the server has now keep their status. The rules are one table (`$script:PostModeRules`) with a pure function. The comparison now knows that the Server-Gui and User-Interfaces features do not exist from Windows Server 2016 on, that BITS is stopped and Manual whenever it has no jobs, and that *Local Group Policy* is not a lost GPO when the two runs read the list in different ways.
- `-NoTypeInformation` no longer warns on PowerShell 7.4 and newer (#430). It is passed only on Windows PowerShell, where it is still needed to keep the `#TYPE` line out of the CSV files (`RDP-Policy-Assessment.csv` and the fleet overview files). This also fixes the permissions test in `Merge-IPUAssessments.Tests.ps1`, which failed on 7.4+ because of the warning.

### Documentation

- The user guide is split by reader (#265). `docs/user-guide.md` stays as the index and the overview; the rest is in `user-guide-run.md` (run the assessment), `user-guide-read-result.md` (read the result), `user-guide-fleet.md` (fleet overview) and `user-guide-develop.md` (test and contribute). The headings keep their names, so the references in the reports still apply, and the index maps each old section number to its new place. The release zip carries all five files. A new check, `build/Find-BrokenDocLink.ps1`, run by a test in CI, fails when a relative link or heading anchor in the documents does not resolve.

- `docs/roadmap.md` brought in line with the issues: #349 is P2, #90 is closed, and the four issues of the 2026-11-10 repository review are listed (#393, #394, #396).
- No more "not code-signed yet" (#398). Signing the scripts (#14) is closed as not planned: the project has no code-signing certificate and no signing authority to get one from. The README, the user guide and the notes of every release now say the scripts are not code-signed and that a download is checked against `SHA256SUMS.txt`; the advice for machines that enforce signed scripts (sign with your own certificate, or a process-scoped `-ExecutionPolicy Bypass`) is unchanged. Build provenance (#134) is the planned addition.
- Five architecture decision records for decisions that were settled but unwritten (#264): the script only reads (0004), redaction is best effort with a key file (0005), the result file version and how the Post run handles older baselines (0006), failures are MANUAL (0007), neutral defaults with site values in data files (0008). `docs/adr/README.md` lists all eight records.
- Fleet overview documentation (#413): the parameter table of the user guide lists `-EolSnapshot`, and both diagrams (user guide and README) show the fourth output file, `IPU-Fleet-Eol.csv`. The README options line names `-IncludeRedacted` and `-EolSnapshot`.

### CI

- `pester (unelevated)` is a required check on `main` (#394): a pull request can no longer merge while the suite fails for a standard user. CONTRIBUTING.md lists the required jobs. (The ruleset itself is a repository setting, changed by the owner.)

- The issue "CI failed on main" now names the result of `pester (unelevated)` too (#394); before, it listed only pester, smoke and lint, so a failure of that job had no name in the message. CONTRIBUTING.md says which jobs are required by the `main` ruleset and which are not.

## [4.8.0] - 2026-11-10

### Added

- VMware Tools: how far behind (#279). The `VMwareTools` row now says when the installed version was released and how many releases and months it is behind the newest one, for example *Released 2024-10-08: 11 release(s) and 24 month(s) behind 13.1.6 (2026-10-30)*. More than 24 months behind is a WARNING, and a version that is not in the release list is MANUAL instead of OK. The dates are a fact table from Broadcom's KB 304809 (11.0.0 to 13.1.6), with a `FactSources` entry so the six-month freshness test covers it. The ESXi host version is not read from the guest; the existing checklist row now also asks whether the host's ESXi version is itself still supported.
- Windows Server 2008 and 2008 R2 are recognised as a source release (#276): builds 6001 to 6003 and 7600 to 7601, with the end of support (2020-01-14) and a note that their Extended Security Updates have ended too. They have no direct in-place path to 2019, 2022 or 2025, so the upgrade-path row is a BLOCKER that names the shortest documented route (for example *Windows Server 2008 R2 > Windows Server 2012 R2 > Windows Server 2025, 2 in-place upgrades*) and says a migration is usually the better plan. A Windows Server 2012 source gets its route too (via 2016). The intermediate paths are a dated fact table (`IntermediateUpgradePaths`). The script needs PowerShell 4.0, so it runs on 2008 R2 with WMF 4.0 and not on 2008.

### Fixed

- Wrong results found in the 4.8.0 review (#386):
  - **File shares:** a server without shares was reported as "shares not compared" on every post-upgrade run. The empty list is now kept in the baseline.
  - **PKI site policy:** a server on 2019 with 2019 and 2022 allowed was told to stay, although 2022 is allowed and can be reached; it is now told to assess against 2022. A server already on an allowed release is no longer "no allowed path" when the target is an older allowed one. An empty `PkiAllowedTargets` is MANUAL in the check and refused in a profile file.
  - **End of life:** a product whose end date is missing or unreadable in the snapshot was "Supported". It is MANUAL now; only an explicit "no end date" still reads as supported.
  - **SQL Server service pack:** the registry writes SQL Server 2016 SP2 as `13.2.5026.0`, which compared as newer than the required `13.0.6300` (SP3). The build number is compared now, and the installed level (`PatchLevel`) is read before the level of the last setup run.
  - **SPECIAL servers:** the short report now keeps the `sql` and `pki` checks, so the fleet overview names the DBA Team and the PKI Team for a clustered SQL Server or a CA on a domain controller.
  - **32-bit start:** the relaunch in 64-bit PowerShell failed when `-PkiAllowedTargets` was given.
  - **Application list:** one uninstall entry that cannot be read no longer cuts the list short; the entries are read one at a time and a failed one gives a MANUAL row `ApplicationInventory`.
  - **Installation media:** an ISO that was already mounted before the run is left mounted after the compatibility scan.
  - **Fleet overview:** a result file without check runs showed ` ()` under "Not assessed"; a Commvault CommServe now counts for Team Backup. The SA line counts no check runs as zero, not as one check that did not complete.
- SQL Server and print backup (#260). A SQL Server major version that the script's support table does not know (newer than SQL Server 2025) is MANUAL with a pointer to Microsoft's page, no longer a BLOCKER "not supported". Print backup: when the printers could not be read, the backup row is MANUAL ("not known whether this is a print server") instead of being skipped as "not a print server", and the Post run no longer compares against printer lists that were never filled. A network `EvidenceRoot` no longer makes the free-space lookup fail: the export runs and the row says the space was not checked. PrintBrm's staging copy now goes to a `staging` folder of this run instead of `%TEMP%`, so the free-space check covers it (2 x `spool\drivers` + 1 GB, was 1.5 x) and it is removed afterwards, also after a timeout.
- Group Policy and AD (#259). A failed WMI filter lookup no longer throws away the AD groups that were already read or calls the domain unreachable: the groups stay, and a `WmiFilters` MANUAL row says the filter queries could not be read. A WMI filter on `Win32_OperatingSystem.Name` is flagged as depending on the Windows version, like `Version`, `BuildNumber` and `Caption`. A Group Policy "last applied" time in the future is a WARNING about the server clock, not OK. The recovery-partition row says when the system partition is not in the partition list, instead of reporting that no recovery partition follows it.
- Storage and platform (#258). The system drive is taken from `%SystemDrive%` instead of a fixed `C:` in the free-space, partition, BitLocker, upgrade-history and Setup-scan reads; the row names (`CFreeSpace`, `PartitionAfterC`, `BitLocker C:`) stay. The firmware mode (UEFI or legacy BIOS) comes from the `PEFirmwareType` registry value; the Secure Boot key is only a labelled fallback, and an unreadable value is "not determined", no longer "legacy BIOS". The slow `Win32_PnPSignedDriver` list is read once and shared by the `platform` and `drivers` checks (it was read four times), and a failed read is a MANUAL row in `platform` too.
- Patch level (#257): the age is now taken from the newest update described as a *Security Update* (the monthly cumulative update or rollup), not from the newest update of any kind, so a recent .NET or servicing-stack update no longer hides an old cumulative update. The row shows `LatestSecurityUpdate=`, the build with its update revision (`Build=14393.7428`) and, when there is one, the newer update of another kind. When no update carries that description, the newest of any kind is used and the row says so.

### Documentation

- Documentation brought in line with the scripts (#387): `SPECIAL` in every status list (user guide, result schema, the SA line); the full list of profile settings and of the parameters a profile cannot set; the pattern-file fields `Link` and `LinkTitle`; the lock file per mode; the JSON key list; why a check run is `Skipped` and what its `Message` holds; four fleet output files, not three; the print backup among the slow checks; the script help names 2019 as a target and the PKI policy default; Pester version (CI uses 6.2.0); contributor and build notes that still described one built script; ADR 0003 after #276. The git setup guide showed a real noreply address and now shows a placeholder, and a redaction test uses a host name under `example.com`.

## [4.7.0] - 2026-11-03

### Added

- VDI hosts are not upgraded in place (#376). A Citrix Virtual Delivery Agent or a VMware / Omnissa Horizon Agent gives a BLOCKER *VDI: <agent>*: the server belongs to the VDI / Endpoint Team and goes out of the IPU plan. Site policy `-BlockVdiIPU` (on by default, also in a profile file); switched off, a WARNING that names the team. The fleet overview lists the **VDI / Endpoint Team** for these servers. A Citrix Workspace app, Receiver or Horizon Client alone is not a VDI host.
- The pinned CI tools no longer age silently (#262). The monthly workflow "CI tool versions" (`build/Find-OutdatedCiTool.ps1`) compares the Pester and PSScriptAnalyzer versions pinned in `ci.yml` with the newest stable release in the PowerShell Gallery and keeps one issue, "CI tool versions behind the PowerShell Gallery", up to date; it closes itself when every pin is current. When the Gallery cannot be read the run opens, changes and closes nothing.

- Check data (#360, step 2 of 3; no behaviour change). Six keys of `$script:Data` were written and never read, and are gone: `IsClustered` (written in three checks; the cluster decision is made where it is needed), `Edition`, `ClusterName`, `IISConfigEvidence`, `PrintBackup` and `RedactionKey` (the key file is still written). A new test fails when any source part reads a key of `$script:Data` or a snapshot list that is not declared, so a misspelled key can no longer read as `$null` without an error. The results, values and snapshot lists of the fake-server run are identical before and after; only the key names in the golden file change.
- Check data has owners (#360, step 1 of 3; no behaviour change). `src/assessment/35-check-data.ps1` declares, for every key of `$script:Data` and every list of its `Snapshot`, the one check (or main, report, rules) that may write it. `tests/core/check-data.Tests.ps1` reads the check bodies and fails when a check writes a key it does not own, when an owner no longer writes its key, or when a key declared unused is read. `$script:SnapshotListSources` and `$script:SnapshotCurrentListSources` are now derived from the same table, so they cannot drift from the checks. `tests/checks/fake-server-results.Tests.ps1` keeps the rows, outcomes, keys and snapshot lists of all 38 checks on the fake server in a golden file, so a moved key cannot change a row unnoticed. Next: step 2 (below), then a MANUAL result when a source check failed (step 3), then #255.

- `build/Invoke-Local.ps1` runs the CI checks on a developer machine with one command (#140): `-Task Lint,Test,Smoke,Sample` (or `All`), `-Coverage` for the coverage floor. It installs Pester and PSScriptAnalyzer at the pinned versions when they are missing, runs each task in its own PowerShell process, warns when the session is not elevated, prints one summary and exits 1 when a task failed. CONTRIBUTING and the README *Development* section point to it.

- Fleet overview: **Teams needed** (#323, #374). Per server, which other teams the upgrade needs besides the Windows Team: PKI Team, AD Projects, Windows Projects (cluster), DBA Team with the database type (SQL Server, Oracle, MySQL, PostgreSQL, Db2), Exchange, Team Backup (backup infrastructure only), Security Team (AV), Network Team (switch-dependent NIC teams) and Application owner (applications past end of life). Read from the result rows by one rule table (`src/merge/15-teams.ps1`); names and triggers reviewed by the IPU team. The overview has a *Teams needed* column and a summary per team at the top (servers, which, why); `IPU-Fleet-Servers.csv` has a `TeamsNeeded` column. Works with results from earlier versions too.

### Changed

- CI runs the tests with Pester 6.2.0 and lints with PSScriptAnalyzer 1.25.0 (the versions pinned in `ci.yml`); the tests still run with Pester 5.
- The report builder and the RDP evidence check are split into steps (#137). `New-IPUReportHtml` (233 lines) calls one function per part of the report (head, header, counter cards, summary, SPECIAL section, decision and planning tables, chapters, footer) and `Invoke-RdpPolicyAssessment` (176 lines) calls one function per step (evidence backup, enablement, NLA, listener, user rights, drive redirection, verdict, evidence zip). No function in either area is over 60 lines. No behaviour change: `docs/samples` is byte-identical before and after.

- Each check is its own function (`Invoke-<Name>Check`), in one part per chapter of `docs/checks.md` (`51-checks-health.ps1` to `56-checks-backup-services.ps1`); `Register-AssessmentCheck` is now a short list in run order (#255). No behaviour change: the simulated-server golden output, the tests and the smoke run are the same before and after. The largest function is no longer a check body (it was 1,580 lines).

### Documentation

- Running through SA (#337): SA escapes `$` in the parameter field, so true/false settings must be `1` or `0` (`-RunDISMScanHealth 0`); `$true`/`$false` only work on a console. The user guide has a section *Passing arguments in SA* with examples, explains SA's harmless `Set-ExecutionPolicy ... overridden by a policy` message, and the troubleshooting table lists both. Examples now use `1`/`0`.

### Fixed

- The post-upgrade comparison no longer reads a Windows feature list that was never read as "no features" (#361, the same class as #306). When the feature inventory failed or `Get-WindowsFeature` was missing, the baseline stored `Features` as an empty list. A Pre run that could not read the features then gave the Post run nothing to compare, and said nothing about it; a Post run that could not read them reported every feature of the baseline as lost. The list is now added to the snapshot only when the inventory was read. Left out, it is named in the MANUAL row `BaselineCoverage` (the Pre run did not read it) or `CurrentCoverage` (this run could not read it), and not compared. A readable inventory with nothing installed is still an empty list. Baselines written by earlier versions keep an empty `Features` list when the inventory failed; that cannot be told from a real empty list, so those compare as before.

- A failed `baseline` no longer lets the checks that read its data report a clean result (#360, step 3 of 3). With the baseline's first query failing, 17 of the other 37 checks used to complete with no MANUAL row, reading empty data: `rdp` and `performance` gave an ACTION, `backup`, `printers` and `pki` gave OK rows for software and settings they never saw. A check that reads what another check collected (29 read `baseline`; `printbackup` needs `printers`, `eolsnapshot` needs `eolcandidates`) is now not run when that check stopped with an error or ran out of time. It is recorded as skipped ("Needs baseline, which stopped with an error") with one MANUAL result, *Check not run*, and appears under *Not fully assessed*. Checks that run their own queries (`licensing`, `patchlevel`, `storage`, `sql`, `dism`, `sfc`) still run. The fleet overview's `NotAssessed` column lists these checks too. Which checks read the baseline is derived from the code by a test, so a new check that does must be added to `$script:CheckNeeds`.

- CI installs Pester and PSScriptAnalyzer through `build/Install-CiModule.ps1`, which tries three times (five seconds apart, one log line per attempt) before it fails, so a truncated PowerShell Gallery download no longer fails a required check with no test run (#141). The pinned versions are unchanged.

- Small runtime items (#261, SE-40). The SA line's `NotCompleted=` counts only checks that left a gap (failed, timed out, or not started because the time budget ran out); checks switched off, without media, not applicable or skipped for a SPECIAL short report are counted as `Skipped=`. A skipped print backup or Setup scan is filed under its own area, not under Windows health. A FAILED line leaves `LogPath` empty when no log was written. `RestrictOutputAcl` from a profile file now says in the *Profile file* row that it reaches the evidence folders only (the report folder exists before the file is read). `#requires -Version 4.0` stays: on PowerShell 2.0 the script would not parse, so a check inside it could never print the SA line.
- Redaction covers the run log (#329). A `-RedactReport` run writes a redacted copy of its log beside the redacted reports (`REDACTED-<time>-IPU-Assessment.log`), and `-RedactExisting` writes one for a log next to an existing report (`REDACTED-<time>-HOST-n-IPU-Assessment.log`). The copy uses the same placeholders as the report; the original log stays unredacted for troubleshooting.
- Licensing (#330): the ESU add-on names seen on a real Windows Server 2012 R2 server (`Server-ESU-YearN add-on for ...`, `Server-FES-ESU-YearN add-on for ...`) are in the tests, and any product named `... add-on ...` (for example `APPXLOB-Server add-on`) is treated as an add-on, never as the OS licence, also when `LicenseIsAddon` is missing.
- `-PkiAllowedTargets 2019,2022` without quotes, as typed in an SA job, failed before the script started ("Cannot convert value to type System.String") (#340). The parameter now takes the list with or without quotes, and a profile file may give it as a string or a JSON array. Other releases are still rejected.
- PKI site policy (#338): the PKI team allows an in-place upgrade of a PKI server to Windows Server 2019 and 2022, not only 2022. `PkiAllowedTargets` now defaults to `2019,2022`, so a CA server assessed against 2019 no longer gets a false BLOCKER, and a 2012 R2 CA server is pointed to 2019 instead of a migration. The 2025 BLOCKER names the newest allowed release it can reach, and says that 2025 needs an exception agreed with the PKI team and that a new PKI build on 2025 is outside the rule.

## [4.6.0] - 2026-10-29

### Added
- Windows Server 2019 as a target (#332): `-TargetServerVersion 2019`. Each fact is from Microsoft or Broadcom, checked 2026-10-29: in-place upgrade from 2012 R2 and 2016; SQL Server 2012 to 2025 supported, with SQL Server 2012 below SP4 and 2014 or 2016 below SP3 an ACTION to install the service pack first; Business Scanning removed and iSNS, the IIS 6 compatibility features and IIS Digest Authentication no longer developed (the 2019 tab only); VMware Tools 10.1.0 or later (#253). An LBFO team under a Hyper-V switch is the general LBFO ACTION for 2019, because the switch on LBFO is only removed from 2022 on. `PkiAllowedTargets` accepts 2019 (the default stays 2022). The result schema allows `2019` as `TargetServerVersion`.
- PKI site policy (#322): the PKI team allows an in-place upgrade of a PKI server (Certification Authority role or `CertSvc`) only to Windows Server 2022 for now. The new setting `PkiAllowedTargets` (default `2022`, comma-separated, also in a profile file) names the allowed targets. A CA server assessed against another target is a BLOCKER (`PKI / PkiSitePolicy`) that says which target to assess against; one already on the highest allowed release is told to stay there; one with no allowed in-place path (2012 R2, which cannot go directly to 2022) gets a BLOCKER that points to a migration, and its upgrade path row no longer suggests 2025. `'2022,2025'` lifts the rule.
- End-of-life verdicts (#275, ADR 0003). The assessment compares every product the `eolcandidates` check found with the snapshot and adds one row each under Installed applications (`EOL: <product> <version>`): WARNING past end of life, INFO when it ends within 180 days or gets security fixes only, OK supported, MANUAL when the snapshot cannot place the product or is older than six months (end of life still shows). `Merge-IPUAssessments.ps1` (1.3.0) reads the snapshot (`-EolSnapshot`, next to the script, or in the input folder) and adds a section *End-of-life products* with the snapshot date and the attribution to the overview, the new `IPU-Fleet-Eol.csv`, the column `EndOfLifeProducts` in the servers CSV, and the findings a server's own report did not have; without a snapshot the products are listed as not checked. The end-of-life rules are one shared source part (`src/assessment/25-eol-core.ps1`) built into the assessment, `Get-IPUEolStatus.ps1` and `Merge-IPUAssessments.ps1`, which are now built from parts too (`src/eol/`, `src/merge/`); CI checks each against its parts.
- The assessment finds the products that have an end-of-life date (#286, ADR 0003) and records them in the result JSON as `EolCandidates` (product, version, how it was found; schema and `docs/result-schema.md` updated, field optional). New check `eolcandidates` (38 checks): uninstall entries, service executables, file probes for PHP, Apache HTTP Server, nginx and OpenSSL that leave no uninstall entry, and the .NET Framework `Release` value. The version comes from the uninstall entry or a file's version resource; no product is ever run to ask. A product seen but without a readable version is a MANUAL finding. Nothing is compared with the snapshot yet (#275).
- The end-of-life script and its data now ship: `data/eol-snapshot.json` (endoflife.date, MIT notice inside) is committed, and the release zip and release assets contain `Get-IPUEolStatus.ps1` and `eol-snapshot.json` next to the scripts, with SHA-256 sums. The release stops when the snapshot is older than six months (`build/Test-EolSnapshot.ps1 -CheckAge`). The "EOL snapshot" workflow refreshes the file monthly and opens a pull request when the data changed (or when its date is over 90 days old); it needs the repository setting that lets Actions create pull requests. The snapshot lives in `src/` next to the scripts, not in `data/`. The assessment finds it next to the script (or with the new `-EolSnapshotPath`, or in the report folder) and shows its date in a new row, *EOL snapshot*, under Installed applications; none found is one INFO row that says where it looked; older than six months, unreadable, or a named path that is missing is MANUAL (#285, part of #266). The product-by-product comparison needs #286 and #275.

### Fixed
- VMware Tools has a minimum per target from Broadcom's guest OS compatibility table (#253): 10.3.5 for Windows Server 2022 (12.0.0 recommended, said in the row) and 10.1.0 for 2019; older is an ACTION. 2025 keeps 12.5.0. Before, any version was OK for 2022.
- The fleet overview's server table said `B/A/W/M`. The column is now headed *Findings (Blocker/Action/Warning/Manual)*, with a tooltip and a line under the table that says what is counted (#324).
- Redaction (#243): the names the run collected are replaced with one cached pattern instead of one regex per name for every text. With 500 names a text took 442 ms on PowerShell 7 and 262 ms on Windows PowerShell 5.1; it takes 28 ms and 11 ms now (the rest is the fixed cost of the other rules). A four-part number is kept as a product version when a version word comes before it (version, ver, build, release, rev, update), when (x64) or x86 follows, or when it starts with 0; a bare number after a product name is still replaced as an address.
- The post-upgrade comparison no longer reports a list as lost when this run could not read it (#306). A list whose check failed or timed out in the Post run, or whose query failed (the list is then missing from the snapshot), was read as empty: every port, route or task from before the upgrade showed as missing, next to the MANUAL row about the failed read. Such a list is now left out of the comparison and named in one MANUAL row, `CurrentCoverage`; `Comparison OK` needs every list compared. Applied GPOs and AD groups are covered too.
- Cluster details that cannot be read (nodes, roles, quorum, shared volumes, disks) are a MANUAL row, `ClusterDetails`, instead of being left out; the SPECIAL facts say `Nodes: not readable` instead of `Nodes (0)` (#306).
- The `history` check fails (MANUAL, check did not complete) when `HKLM\SYSTEM\Setup` cannot be read, instead of reporting a server that was never upgraded (#306).
- Every remaining `-ErrorAction SilentlyContinue` in the source parts says why absence is normal there, and a test keeps it that way (#306, V3-9).
- Licensing (#248): the KMS renewal warning now starts below 165 days left (two missed renewal windows; a KMS activation lasts 180 days and renews every 7), not below 30; it is the new setting `KmsRenewWarnDays`, which a profile can set. The OS licence is chosen as the Windows operating system product, never an add-on: an ESU licence (flagged `LicenseIsAddon`, or named ESU) was sorted first and could show "Licensed" while the OS licence was in notification state. An add-on is its own INFO row (`Add-on licence: ...`).
- Checks no longer depend on English text from the tools (#246):
  - VSS writers: the state code decides; for a stable writer the last-error text is compared with the most common text among the stable writers (the local "no error"). The Italian `Nessun errore` was an ACTION because it contains `error`; German and French writers were all MANUAL.
  - WinRE: the status is read from `ReAgent.xml` (`<InstallState state="1"/>`), the location from the language-neutral path in the `reagentc /info` text. On German output no WinRE row was written; an unreadable status is now MANUAL.
  - Scheduled tasks: built-in accounts are recognised by the task's logon type (ServiceAccount, Group), not by English names; the German `NT-AUTORITÄT\SYSTEM` was reported as a named account.
  - Dates in the SA line, the log, the report and the JSON use the invariant culture (a Danish `.` time separator or a Thai calendar changed them).
  - Output of native tools is decoded with the system's OEM code page (the installed language), not the code page of the account that runs the script.
- The media language check no longer raises a BLOCKER when `Get-WindowsImage` lists the image language as `en-US (Default)`: a trailing `(...)` is dropped before comparing (#245). Not yet checked against a real ISO (the criterion stays open on the issue).
- Slow checks (#244): the Setup compatibility scan now has its own clock and always gets `CompatScanTimeoutMinutes`, however long DISM and SFC took (before, the shared pool of 95 minutes could leave it 35). On a print server the PrintBrm export adds `PrintBackupTimeoutMinutes` to the DISM/SFC pool instead of drawing on it. After a DISM or SFC timeout the remaining DISM/SFC check is skipped with a MANUAL row ("may still be running": the scan works in TiWorker.exe, outside the process tree that is stopped), and a timeout row says when the process could not be stopped. A second run for the same server and report folder stops at once with a FAILED SA line instead of overwriting the first run's log; the lock is an open file handle, so a killed run never blocks the next one. The SA job timeout should now cover the pool plus `PrintBackupTimeoutMinutes` on print servers (user guide, section 10).
- DISM ScanHealth: a pending servicing operation (0x800f082f, or exit code 3010) is now a WARNING to restart and run again, and a plain error code (for example `Error: 87`) is MANUAL; both were ACTION "repair the component store". Only DISM saying the store is repairable or cannot be repaired is an ACTION. The result row shows the basis (#249).
- The post-upgrade adapter comparison now sees a changed subnet mask (ACTION on a static adapter, WARNING on DHCP), a changed "register with DNS suffix" setting (WARNING) and an address that was added (INFO). The mask and the setting were collected before but never compared; a mask change from 255.255.255.0 to 255.0.0.0 gave no row (#247).
- A failed read no longer turns into a clean result (#242). These now report MANUAL (with the error) instead of OK, 0 or the wrong cause: LBFO teams (also when the cmdlet is missing), static routes (the list is then left out of the snapshot), listening ports (or the check reports it did not complete), the non-Microsoft driver list (the summary says `unknown`, not 0), IIS sites and HTTPS bindings when the WebAdministration module is missing or fails, printers (but a disabled or missing Print Spooler on a server without the role still means `Not a print server`), the free space of a system or recovery partition without a readable volume, AppLocker, BitLocker and TPM read errors, and an unreadable CA configuration (it was shown as an enterprise root CA).
- Secure Boot: only a legacy BIOS (PlatformNotSupportedException) is reported as such; any other error is MANUAL (#242).
- The RDP check no longer says `Nothing listening` (NO-GO) when the listener query itself failed; the result is REVIEW with the error (#242). A query that finds nothing (ObjectNotFound) is still an empty answer, not a failure.
- Expect more MANUAL rows, and a MANUAL overall status, on servers where one of these reads fails; before, the same servers looked clean.

## [4.5.4] - 2026-10-23

Fixes from the 4.5.3 script evaluation: failures that read as a clean result, time limits for the fast phase, a trustworthy post-upgrade comparison and clear SA result lines. It also lays the groundwork for end-of-life checks (ADR 0003, a separate script that is not wired into the assessment yet).

### Added
- `Get-IPUEolStatus.ps1 -Update -SnapshotPath <file>` fetches the lifecycle data of all supported products into one dated JSON snapshot, to be copied to where the verdicts are made. The data is MIT-licensed (endoflife.date); the snapshot carries the copyright line and licence notice. A folder as -SnapshotPath gets `eol-snapshot.json` inside it, and a write that fails stops the script instead of reporting a snapshot. A snapshot older than `-MaxAgeMonths` (default 6) cannot confirm that a release is still supported (MANUAL); end-of-life verdicts still show (#283).
- End-of-life status for products and Windows Server 2008 to 2025, evaluated off the server from an endoflife.date snapshot (ADR 0003, `src/Get-IPUEolStatus.ps1`, first part of #266). Not yet wired into the assessment or the merged report. Based on the proof of concept from pull request #271.

### Changed
- The README has a short licence FAQ (GPL-3.0): running the scripts internally or on managed customer servers is fine, handing on a copy keeps the GPL terms, and reports are not covered by the GPL's conditions (#236).
- `docs/roadmap.md` lists the open issues by milestone, with a link to the project board (#280).
- ADR 0003 (still Proposed): the assessment may read a local end-of-life snapshot file at the end of a run, the EOL functions become one shared source part, and the detected products are recorded in the result JSON (#287).
- `CONTRIBUTING.md` has a release checklist with the manual PowerShell 4.0 check on a Windows Server 2012 R2 test VM, because CI has no PowerShell 4.0 (#130).
- The release zip now includes `docs/samples/` (sample report and result), so the sample links in the bundled docs work offline (#135). `docs/adr/` and `docs/git-setup.md` stay out: they are for contributors.
- `CONTRIBUTING.md` says how pull requests from outside are handled (#277).

### Fixed
- The post-upgrade comparison no longer says `Comparison OK` against a baseline that could not be compared. It reports MANUAL when the Pre result has no snapshot, is not a Pre result of this server, was a SPECIAL short report, or was taken after the upgrade, and names each list (ports, routes, adapters, tasks, shares, printers ...) whose check did not complete or that the baseline lacks. `Comparison OK` is written only when every list was compared (#239).
- Running Pre again no longer silently replaces a complete baseline: before a checkpoint or a run on another release replaces `<Computer>-IPU-Assessment.json`, the earlier file is kept as `<Computer>-IPU-Assessment-<date>-<time>.json` (#239).
- The fleet overview no longer counts a server twice when its redacted copy (`REDACTED-...`) is in the same folder: redacted copies are skipped when original results are present, the console says how many, and `-IncludeRedacted` keeps them. A folder with only redacted results is used as before (#138).
- A folder the script creates (report and evidence folders) is created together with its restricted access list, so it never exists with inherited permissions for a moment; where that is not possible it falls back to create-then-restrict as before. A `-NumberCultureName` that is not a culture on the server is now reported in the baseline (INFO) instead of silently using the invariant format (#139).
- Arguments to native tools are escaped the way Windows reads them back: a path with a space and a trailing backslash (`C:\Install Media\`) no longer swallows its closing quote, and an embedded quote is escaped. Before, only white space triggered quoting (#136).
- The fleet CSV files are written as UTF-8 with a byte-order mark on PowerShell 7 too (`Export-Csv -Encoding UTF8` only wrote one on 5.1), so Excel with Danish regional settings no longer garbles æ, ø and å. The result JSON has an optional `UtcOffset` (for example `+02:00`) next to `Started` and `Completed`, and the fleet merge picks the newest result per server by UTC instead of by the text of the local time (#252).
- An output folder that cannot be written is found at the start: the run stops at once with a FAILED SA line and exit code 1, instead of doing up to an hour of checks and failing at the end. The SA line also carries the outcome of the JSON file: when a JSON was asked for and could not be written the line says `FAILED` and `JSON=FAILED`, and a checkpoint-only file is called `PARTIAL` (#250).
- A throw outside a check (loading the site data file, registering the checks, the SPECIAL decision, skipping a slow check, building the 64-bit relaunch command) now ends in a report and an SA result line: the line says FAILED, the report has a MANUAL row "The run stopped early", and the exit code is 1. Before, SA got no result line. A `break` or `continue` inside a check no longer ends the whole fast phase: that check is reported as failed (MANUAL) and the next one runs (#251).
- The fast phase has time limits: CIM queries stop after 120 seconds, the Group Policy WMI-filter lookups after 30 seconds, and the domain controller facts (FSMO roles, global catalog) after 60 seconds, so a hung provider or an unreachable domain controller can no longer stall a run until SA's job timeout. A required query that times out is a failed check (MANUAL). The built-in Administrator is looked up by SID, and not at all on a domain controller (where it listed every domain account); the free space after C: is worked out from the partition layout instead of `Get-PartitionSupportedSize`, which can take minutes on a large volume (#241).
- A failed role and feature inventory (`Get-WindowsFeature` throwing) no longer reads as "not installed". The inventory is kept only when the whole list was read, so every role stays unknown instead of absent, the rest of the baseline (platform, snapshot) still runs, and the cluster, IIS and RDS rows report MANUAL. A server with the Cluster service and `HKLM:\Cluster` is still treated as a cluster node when the feature list cannot be read (#238).
- A row that says a read failed (`MANUAL`) now counts towards the overall status. Eleven such rows were tagged Observation or Evidence, which the overall status ignores, so a server whose role inventory, shares, printers, IIS copy, VSS writers, local policy, WinRE, RDP certificate or evidence copy could not be read could still end as `OK`. They are now Findings, and `Add-Result` refuses a `MANUAL` Observation or Evidence row; the only exception is a missing management agent, which stays an observation (#240).
- SFC: when the console text is not English, the CBS.log fallback no longer reports OK for a run that logged Cannot verify component files ... manifest is damaged. Such a run is now ACTION (#249).
- Post-upgrade comparison: only Windows' own per-user services (CDPUserSvc, OneSyncSvc and the other templates Microsoft lists) are treated as per-user. A service whose name only ends in a hex-like suffix, such as `AppSvc_DB01`, is no longer filed as "exists only while a user is signed in" when it is gone after the upgrade: it is reported as a missing service (#247).
- A two-part VMware Tools version such as `12.5` is compared as `12.5.0`, so it no longer counts as older than the 12.5.0 minimum for a Windows Server 2025 target (#253).
- Removed and deprecated features follow Microsoft's page per target release (#232). A target 2022 no longer gets "no longer developed" notes for Network Load Balancing, WebDAV Redirector and Windows Internal Database: the page lists them for 2025 only. iSNS (removed in 2022) and WINS (no longer developed in 2022) are now reported.

## [4.5.3] - 2026-10-15

A redaction key for the team, and fixes from a review of five real reports (Windows Server 2016, redacted with 4.5.2).

### Added
- Redaction key (#211): with `-RedactExisting` or `-RedactReport`, a `DO-NOT-SHARE-...-REDACTION-KEY.csv` next to the redacted copies says which placeholder stands for which original (`HOST-1;HOST;<name>`), so answers about a shared copy can be mapped back. `;` separated, UTF-8 with BOM, readable by SYSTEM, Administrators and the current user only. Share only the `REDACTED-*` files. `-WriteRedactionKey $false` switches it off.

### Changed
- "Tasks with named accounts" no longer lists Windows' per-user `User_Feed_Synchronization-{GUID}` tasks (61 on one file server); one INFO line counts them (#214).
- When gpresult and the Group Policy registry fallback both give nothing, the MANUAL row says what the fallback found (key missing, empty, unreadable), so it can be followed up (#215).

### Fixed
- The Group Policy registry fallback (#160) now works on servers with more than ten applied GPOs: their registry subkeys are numbered in hexadecimal (`a`, `b`, ...), which stopped the read, so Group Policy stayed MANUAL when gpresult had no data as SYSTEM (#223).
- A version with a build suffix (`11.0.16.1+1`) is no longer redacted as an IPv4 address (#213).

### Security
- Certificate subjects: locality, state, street, postal code, e-mail and serial number are redacted too; a real redacted report showed the city. The country code stays (#212).

## [4.5.2] - 2026-10-14

### Fixed
- A server that is not a print server no longer gets "Not fully assessed: Print server backup (PrintBrm) was not started, the time budget was used up" at the top of the report; the backup simply does not apply there. The time-budget wording is now used only when the budget really ran out (#206).

## [4.5.1] - 2026-10-14

Fixes from a review of real redacted reports (4.3.0 pre-upgrade, 4.4.0 post-upgrade, redacted with 4.5.0), and evidence folders named after their contents.

### Changed
- Evidence copies have a folder of their own, named after their contents (#198): `C:\Temp\IPU-Evidence` (new parameter `-EvidenceRoot`) with `Policy`, `IIS`, `Network` and `Printers` subfolders and a README that says the copies are unredacted. Before, all of them went to `C:\Temp\Tools\PolBackup`; the IIS, network and printer copies move. `-PolicyEvidenceRoot` now defaults to blank (= `EvidenceRoot\Policy`); a site that sets it keeps its policy evidence there. `LGPO.exe` stays in `C:\Temp\Tools`.

### Fixed
- Redacted reports no longer replace version numbers as if they were IPv4 addresses: version fields in the JSON, product versions in detection evidence (now written `<name> version <v>`) and version folders in paths stay readable; addresses, including UNC hosts, are still replaced (#194).
- Post-upgrade comparison: a scheduled task renamed only by its version or GUID (as some updaters do) is no longer reported missing (#196).
- Post-upgrade comparison: `AzureArcSetup` missing after an upgrade to Windows Server 2025 is INFO, not WARNING; Azure Arc Setup became a Feature on Demand in 2025 (#197).

### Security
- Named SQL Server instances and their instance ids are redacted in the Summary, SQL, service and port rows, live and with `-RedactExisting`; a real redacted report had shown one. Default instance names stay readable (#195).

## [4.5.0] - 2026-10-14

Cluster nodes and domain controllers become SPECIAL, network and print servers get the evidence needed to put them back by hand, and the review items are closed. The source is now built from parts; operators still run one file. `Merge-IPUAssessments.ps1` 1.1.0 ships with it.

### Changed
- Cluster nodes and domain controllers are no longer reported as BLOCKER; they are SPECIAL (#152). `-BlockDomainControllerIPU $false` still gives the full report with a WARNING for a domain controller.
- The assessment's source is kept in parts (`src/assessment/`, one per numbered section) and `build/Build-Script.ps1` joins them into `src/Windows-IPU-Readiness-Assessment.ps1`, which stays committed at the same path. CI checks that the built file matches its parts. Nothing changes for operators: still one `.ps1` from the Release page (ADR 0002, #151).

### Added
- **SPECIAL** status and verdict for servers that are not a standard in-place upgrade: cluster nodes and (with `-BlockDomainControllerIPU`, the default) domain controllers (#152). The report is short on purpose and says plainly "expensive and risky" for the project and the customer, lists the facts needed to choose a plan, the risks and the options to evaluate with Microsoft links. SA line, JSON (`Overall`, `Counts.SPECIAL`, `Special`) and the fleet overview (`Merge-IPUAssessments.ps1`: SPECIAL first, `Special` column) support it. Undecided cluster signals are MANUAL. Cluster and node names are redacted.
- Network (#149): each adapter now also shows IPv6 addresses, DNS suffix and search list, DNS registration, WINS, NetBIOS over TCP/IP, metric and VLAN (report, JSON `Snapshot.Adapters`). The post-upgrade comparison matches adapters by MAC address, since Setup can rename them, and lists every difference per adapter (a static adapter switched to DHCP or without its addresses is an ACTION). A network configuration copy (`ipconfig /all`, `route print`, `netsh interface ipv4 show config`, `netsh -c interface dump`, advanced adapter properties) is saved into the restricted evidence folder (`-EnableNetworkEvidence`, on by default); it is not redacted and not part of the report, so copy it off the server before the change.
- Print servers (#148): new `printers` check lists printers, the ports they use, drivers, port monitors and print processors. Third-party drivers (with the Windows Server 2025 Windows Update note), third-party port monitors and print processors, LPR ports and the LPD Service are WARNINGs. New slow check `printbackup` exports the print configuration with `PrintBrm -B` into the restricted evidence folder (`-EnablePrintBackup`, on by default; `-PrintBackupTimeoutMinutes`, 30), skipped as MANUAL when the drive lacks 1.5 x the size of `spool\drivers` + 1 GB. The post-upgrade comparison reports printers and ports that are gone (ACTION) and changed drivers (WARNING). Printer, share and port names and port host names are redacted.
- Windows activation in plain words per channel (#171). A KMS client shows the KMS host that activated it, whether it was found via DNS or set on the server, and the days until the activation must be renewed (WARNING under 30 days); "Not explicitly configured (DNS auto-discovery or not KMS)" is gone. MAK, AVMA, OEM and retail get their own text, e.g. "Licensed (MAK), activated permanently - no renewal needed". The KMS host name is redacted in shared copies.
- RDP Network Level Authentication in the Summary ("RDP access: GO, NLA on"; after the upgrade "NLA off (was on before the upgrade)" when it changed), as `Facts.Nla` in the JSON, and as an "RDP NLA" column in the fleet overview and servers CSV (`Merge-IPUAssessments.ps1` 1.1.0) (#174).
- Every dated fact table (upgrade paths, SQL matrix, end-of-support dates, removed/deprecated features, VMware Tools minimum, expected Windows changes, documentation links) has a source and a verification date in `$script:FactSources`; a test fails when one is older than six months (#132). All were checked on 2026-10-13.
- CI: the PowerShell 7 pester job fails when coverage of `src/*.ps1` drops below 85 % or a function has no executed command; tests added for the read-only helpers that had none (#127).
- `build/Sync-Skills.ps1` keeps the two vendored copies of the GitHub workflow skills (`.claude/skills` for Claude Code, `.agents/skills` for Codex) identical; CI fails when they differ (#129).

### Fixed
- The test suite passes in a normal, unelevated session; before, the tests after the first restricted folder failed in a cascade. A new CI job, `pester (unelevated)`, runs the whole suite as a standard local user (#126).
- Wording: defaults that come from one site are described as such (#131). `BlockDomainControllerIPU` is "site policy", not "company policy"; the merge script's `;` CSV separator is explained without naming a country. The defaults themselves (`da-DK`, the DC policy on, `;`) are unchanged, and the user guide shows how a site sets its own in a profile file. docs/checks.md no longer calls a domain controller a BLOCKER.
- Post-upgrade comparison: per-user services (e.g. CDPUserSvc) that exist only while a user is signed in, and ports whose service no longer starts automatically (e.g. SSDP Discovery, Function Discovery), are INFO instead of WARNING (#173).

### Security
- `-RedactExisting` now also replaces the first label of a KMS host name (`kms01` as well as `kms01.corp.example`), as the live run does. Found by a new test suite that runs a synthetic worst-case report with random names through the live JSON and HTML redaction and through `-RedactExisting`, and fails when any input value survives (#124).
- `Merge-IPUAssessments.ps1` (1.1.0) limits an output folder it creates to SYSTEM, Administrators and the current user, and warns when an existing output folder can be read by Everyone, Authenticated Users or Users: the overview combines findings from every server (#128).
- `-RedactExisting` now replaces file share names and descriptions; a live run had left share names readable in a redacted copy. A test fails when a new collector name source has no matching recovery rule. Servers are numbered `HOST-1..HOST-n` in the file names (#172).

## [4.4.0] - 2026-10-13

Fixes from a live run of four upgrades (Windows Server 2016 and 2019 to 2025). The build step, the new checks (print servers, network, SPECIAL) and the review items moved to 4.5.0.

### Added
- Recovery partition after C: (#161). Setup silently creates one when no recovery partition is big enough for the new WinRE, which blocks extending C: later. The pre-upgrade report warns when this is likely and the checklist shows `setup.exe /ResizeRecoveryPartition Disable`; a recovery partition after C: is reported with its number and the removal steps (`reagentc /disable` first). WinRE status from `reagentc /info` (read-only). New user-guide section "Recovery partition after an upgrade".

### Fixed
- Post-upgrade comparison (#158): a live run of four clean upgrades was ACTION from expected changes alone. Services now disabled (often by hardening) are a WARNING of their own; Microsoft start-type changes and removals (IKEEXT and NlaSvc now Manual, tiledatamodelsvc) are INFO; per-user services are compared without their random suffix; ports closed together with such a service are INFO; features removed or renamed by Microsoft (PowerShell 2.0, PowerShell ISE, Defender) are INFO, while .NET Framework 3.5 removed by the upgrade is a WARNING with the reinstall command. In Post mode, previous-upgrade evidence and MSI rollback leftovers are INFO and the upgrade-path row says "Now Windows Server 2025".
- RDP Network Level Authentication turned off between the pre- and post-upgrade run is now an ACTION (it had gone from on to off on four servers unnoticed). The snapshot records `Nla` and `PortOwners`; for older baselines NLA is read from the pre-upgrade RDP row (#158).
- `-RedactExisting` on a folder uses one placeholder map for all reports: a server keeps the same placeholder in its pre- and post-upgrade copy, different servers get different ones, and the placeholder is in the file name (`REDACTED-<time>-HOST-2-IPU-PostUpgrade.json`). Before, every copy said `HOST-1`, so a shared fleet overview could not tell the servers apart (#157).
- Group Policy as SYSTEM on Windows Server 2012 R2-2019: when gpresult answers "does not have RSoP data", the applied GPOs are read from the Group Policy service's own record in the registry (WMI filters are still checked in AD), with a row saying so. The computer's AD groups are listed even when no GPO list can be read. A live run on 2016 had lost the GPO list and AD groups before the upgrade (#160).
- An empty `-LgpoExe` now switches LGPO off with an INFO row. On Windows PowerShell it made the whole RDP/policy evidence check MANUAL. When gpresult cannot list the local policy, the report points to the LGPO backup only when the run makes one (#150).
- System File Checker output "a system repair is pending which requires reboot" is now a WARNING with reboot advice. It was reported as integrity violations (ACTION) with repair advice, although SFC had checked nothing (#159).

### Security
- Redaction now replaces custom AD group and account names in the RDP user-rights rows (`DOMAIN\Name [SID]`, names with spaces and full DNS domain names), and a domain name together with any DNS suffix. Built-in domain groups such as Domain Admins keep their name. A live run had shown custom group names in a redacted report; the smoke test now checks user-rights names too (#156).

### Decisions
- ADR 0002 supersedes ADR 0001: the source may be kept in parts that a build step joins into the single `.ps1` that SA runs, and CI tests the built file. Nothing changes for operators. Until the build step lands (#151) the script stays one file (#125).

### CI
- Pull requests now run the end-to-end smoke test on both Windows Server 2025 and 2022, not only after the merge. The repository is public, so the runners are free; the 2022-only redaction false alarm (#114) had reached `main` because pull requests skipped that image (#122).
- The release workflow now requires a green CI run for the push of the release commit to `main`: it waits while CI runs and refuses a failed, cancelled or missing run. v4.3.0 had been published from a commit whose CI run failed. A `dry_run` option does every check and builds the files without publishing (#121).
- A failed CI run for a push to `main` now opens or updates an issue "CI failed on main", with the commit. Until now only the weekly run did, so `main` stayed red unnoticed on two merges in a row (#123).
- The smoke test's redaction leak check failed on Windows Server 2022 although nothing leaked. A built-in Microsoft scheduled task there runs as an account named like an ordinary word, which matched product names such as "Windows Installer". The check now looks only for the accounts the script collects (service logon accounts and non-Microsoft task accounts). When a real leak is found, it reports the source and the report rows that hold it, with the name masked (#114).

## [4.3.0] - 2026-10-08

Findings and requests from a live run on Windows Server 2012 R2 (Windows PowerShell 4.0).

### Added
- Prerequisites check before anything is collected: PowerShell 4.0 or later, .NET Framework 4.5 or later and administrator rights. If one is missing, the run stops with a clear `FAILED` SA line and report text naming what is missing and what to do; a missing optional module is a MANUAL row naming the affected checks. CI checks `src/` against Windows Server 2012 R2 / Windows PowerShell 4.0 (#94).
- New check `fileshares`: shared folders with path, description and share permissions (default administrative shares left out); a share missing after the upgrade is an ACTION in the post-upgrade comparison (#95).
- The computer object's OU path in AD, in the summary ("AD location (OU)"), the Group Policy section and the JSON; the post-upgrade comparison reports a moved computer object (#99).
- `-RedactExisting <folder or report>` writes redacted copies of existing reports in seconds, without collecting anything; the originals are not changed (#101).
- The source OS end of extended support: an INFO row while supported, a WARNING observation (with a note on Extended Security Updates) once it has ended, and the patch-level row says why updates are old on an out-of-support source (#102).
- The *Target licensing* checklist item now says what the target release needs for the current activation channel (KMS client, MAK, AVMA, OEM, retail), instead of always showing the KMS host (#102).

### Changed
- "Status meaning" is shown right after the Summary, before the tables that use the statuses (#96).
- Report chapters open when they hold a finding to act on (WARNING and MANUAL too, not only BLOCKER and ACTION); a line explains the rule, *Expand all* / *Collapse all* buttons were added, and printing includes closed chapters (#97).
- A server that is not in a domain is called "Workgroup server (standalone)" with its workgroup name, instead of "Standalone server" (#98).

### Security
- Redaction now also replaces host names in any domain (except documentation and vendor sites), the bare names of service and scheduled-task accounts, GPO and WMI filter names, OU names in Group Policy link paths and `DC=` components. A live run had shown these in a redacted report. The smoke test checks the redacted output for leftover host and account names (#100).

## [4.2.0] - 2026-10-07

Improvements from the first live run of 4.1.0. `Merge-IPUAssessments.ps1` 1.0.4 ships with it.

### Security
- The `agents` check is named "Management agents (OpenText)"; a test keeps company and host names out of the repository now that it is public (#90).

### Added
- New check `grouppolicy`: applied and filtered GPOs with the reason, a WARNING for each GPO whose WMI filter depends on the Windows version, the computer's AD groups (nested included), and when Group Policy last applied (`-GroupPolicyMaxAgeDays`, default 7). Workgroup servers show local policy only; an unreachable domain is MANUAL. The post-upgrade comparison reports GPOs and groups that changed (#80).
- Recommendations can show the exact command (labelled Check or Change, with a copy button) and a link to the official documentation. First set: pending reboot, report folder permissions, RDP NLA (or "change the GPO" when set by policy), LBFO teams, C: free space, IIS backup, upgrade path, compatibility scan and Trend Micro products. The JSON results and the fleet findings CSV carry `Command` and `Link`; pattern files may add `Link` (#79). `Merge-IPUAssessments.ps1` 1.0.4.
- When IIS is installed, its configuration files are copied into a restricted evidence folder and ZIP (`-EnableIISConfigEvidence`, default on); the report shows the location and the SHA-256 of `applicationHost.config`, and flags shared configuration (#76).
- User Account Control status in plain words in the summary, the JSON facts and the snapshot; the post-upgrade comparison reports a change (#75).

### CI
- Pull requests run the smoke test on windows-2025 only; windows-2022 runs on main, weekly and on demand. A newer push cancels the older run (#85).

### Changed
- Security and monitoring tools without a driver (for example Nessus, NXLog) are observations to verify after the upgrade instead of planning warnings; tools with a driver (for example Sysmon) stay warnings and name the driver (#78).
- Report header: the counters link to the rows behind them. A check skipped by choice (for example the Setup compatibility scan without installation media) is a plain-language note that says what to do, instead of the "Not fully assessed" banner, which is now only for checks that failed, ran out of time or were not started (#77).

### Fixed
- Endpoint protection names the installed product: Trend Micro Deep Security Agent, Apex One and Vision One Endpoint Basecamp are separate rows, and the summary shows product and version. The built-in Defender for Endpoint sensor is no longer a WARNING when it is not onboarded and not running (#74).

## [4.1.0] - 2026-10-06

First tagged release. `Merge-IPUAssessments.ps1` 1.0.3 ships with it.

### Added
- Release workflow: a tag `vX.Y.Z` that matches the script version publishes a zip, the two scripts and `SHA256SUMS.txt`; a test keeps the header version, `$script:CollectorVersion` and the changelog in step (#19).
- Pull requests are labelled automatically from the branch name and changed paths, so release notes are grouped (#31).
- CI runs the end-to-end smoke test on Windows Server 2025 and 2022 images, pins images instead of `windows-latest`, and runs weekly on `main`; a failed weekly run opens an issue (#27).
- Optional site data files: `-PatternFile` adds, replaces or disables detection patterns and `-ProfileFile` sets site defaults for the settings (an argument still wins). All or nothing: a file that cannot be used is reported as `MANUAL` and the built-in values are used. Examples in `docs/examples/` (#32).
- Opt-in report redaction (`-RedactReport $true`): names, addresses, accounts, SIDs and certificate details become placeholders in the HTML and JSON; the JSON has `Redacted`; redacted files get a neutral name. Best effort (#30).
- Checks reference (`docs/checks.md`), result format description and JSON Schema (`docs/result-schema.md`, `docs/result-schema.json`), synthetic sample report (`docs/samples/`), and ADR 0001 (#16, #25, #26).
- Standard repository structure, CI, and collaboration files (#1, #3).
- Pester tests for `Merge-IPUAssessments.ps1` (#13).

### Changed
- HTML report accessibility: every table has a caption and column scopes, the checklist box reads as "open" to screen readers, collapsible sections show a keyboard focus outline, and the report follows the system dark mode. Contrast is tested (WCAG AA) in both themes (#28).
- WMI cmdlets replaced by CIM cmdlets (`Get-CimInstance`, `Invoke-CimMethod`); dates are read through one helper that accepts CIM and WMI formats (#18).
- Parameters are validated: thresholds and timeouts must be within sensible ranges, paths must be absolute, the media language must look like a culture name. Invalid values stop the script before it collects anything (#18).
- No silent `catch {}` remains: ignored optional failures are logged, and an incomplete log is flagged in the report (#18).
- `Normalize-Thumbprint` renamed to `ConvertTo-NormalizedThumbprint` (#18).
- Eight internal functions renamed to singular nouns (for example `Find-DetectionMatch`, `Register-AssessmentCheck`); the `ShouldProcess` lint rule is suppressed with a recorded reason (#29).

### Security
- Output folders the script creates are limited to SYSTEM and Administrators; the report warns when an existing output folder is readable by ordinary users. Opt out with `-RestrictOutputAcl $false` (#12).

### Fixed
- External tools (DISM, SFC, netsh, ...) that exit at once no longer lose their exit code on Windows PowerShell 5.1: processes are started through `System.Diagnostics.Process` instead of `Start-Process -PassThru`, and output is read without temp files (#66).
- `Merge-IPUAssessments.ps1` 1.0.2: CSV cells that start with `=`, `+`, `-`, `@`, tab or CR are prefixed with an apostrophe, so data from a server cannot run as an Excel formula (#41).
- `Merge-IPUAssessments.ps1` 1.0.1: the findings CSV no longer includes findings from an older, superseded result for the same server (#13).

## [4.0.1] - 2026-10-06

Fixes from the first live run and the 4.0.0 review (released as a script file only, before this repository).

### Added
- `param()` block: every setting is a parameter with a default, so SA runs the script unchanged.
- JSON result (`IPU-Assessment/1`) next to the HTML, for the fleet overview and as the post-upgrade baseline.
- Post-upgrade mode (`-AssessmentMode Post`) that compares against the pre-upgrade result.
- VMware guest readiness (VMware Tools 12.5.0 or later for 2025, certified vSphere versions).
- Optional Setup compatibility scan with the target media (`-TargetMediaPath`).
- Features removed or deprecated in the target release; non-Microsoft driver inventory; listening ports; non-Microsoft scheduled tasks; system and recovery partition free space.
- `Merge-IPUAssessments.ps1` 1.0.0: fleet overview from many JSON results.

### Changed
- One central detection pattern table for agents, AV/EDR, backup and workloads.
- AV/EDR detection by product name, service and filter driver (Trend Micro/TrendAI, Defender for Endpoint, CrowdStrike, SentinelOne, ...), with the reason when Defender status cannot be read.
- Sysmon and RDP NLA reported as observations; clearer "None detected" wording.
- Ignored errors are logged; `Recommendation` is a named parameter of `Add-Result`.

### Fixed
- `C:\Windows\Panther\setupact.log` is no longer counted as evidence of an earlier upgrade.
- Mount points and volume labels are shown again; OpenText SA and Operations agent names are recognised.
- Pending file rename operations show the file paths.

## [4.0.0]

Restructure of the 3.x script (released as a script file only).

### Changed
- Check registry and runner: each area is a registered check; a check that throws is reported as `MANUAL`, never as a clean result.
- One area map for the whole report; decision rules are pure functions with Pester tests.
- DISM and SFC run time-boxed inside one budget; a checkpoint report is written before the slow checks.
- Standard change checklist separated from findings; result kinds Finding, Observation, Checklist and Evidence.
- Upgrade path, edition, Exchange, SQL Server and NIC teaming rules checked against Microsoft documentation.

## [3.5.0]

Local Group Policy backup and RDP readiness. Superseded by 4.0.0.

[Unreleased]: https://github.com/JeanKadang/IPU-ReadinessAssessment/compare/v4.10.0...HEAD
[4.10.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.10.0
[4.9.1]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.9.1
[4.9.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.9.0
[4.8.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.8.0
[4.7.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.7.0
[4.6.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.6.0
[4.5.4]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.5.4
[4.5.3]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.5.3
[4.5.2]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.5.2
[4.5.1]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.5.1
[4.5.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.5.0
[4.4.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.4.0
[4.3.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.3.0
[4.2.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.2.0
[4.1.0]: https://github.com/JeanKadang/IPU-ReadinessAssessment/releases/tag/v4.1.0
