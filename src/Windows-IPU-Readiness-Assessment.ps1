<#
===============================================================================
 SCRIPT NAME : Windows-IPU-Readiness-Assessment.ps1
 VERSION     : 4.10.0
 RELEASE DATE: 2026-12-13
 PURPOSE     : Windows Server in-place upgrade (IPU) readiness assessment and
               post-upgrade verification, with a self-contained HTML report
               and a JSON result file written on the assessed server.
 EXECUTION   : OpenText Server Automation (SA) Ad-Hoc Scripting, normally as
               the SA Agent / LocalSystem account. Windows PowerShell 4.0+.
 BUILT FROM  : src/assessment/*.ps1 by build/Build-Script.ps1. Edit the parts,
               not this file (ADR 0002).
===============================================================================

.SYNOPSIS
    Read-only IPU readiness assessment for Windows Server 2012 R2 and later,
    targeting Windows Server 2025 (default), 2022 or 2019.
    Run once before the upgrade (Mode Pre) and, optionally, once after it
    (Mode Post) to compare the server against its own pre-upgrade snapshot.

.DESCRIPTION
    Pre-upgrade run (default) writes to C:\Temp\IPU-Assessment:
        <ComputerName>-IPU-Assessment.html   report for people
        <ComputerName>-IPU-Assessment.json   same results for tools, and the
                                             baseline for the post-upgrade run
        <ComputerName>-IPU-Assessment.log    collector log
    Post-upgrade run (-AssessmentMode Post) writes
        <ComputerName>-IPU-PostUpgrade.html / .json / .log
    and compares against the pre-upgrade .json in the same folder.

    Evidence copies (unredacted) go to timestamped folders and ZIPs under
    C:\Temp\IPU-Evidence, one subfolder per topic: Policy (RDP and Group
    Policy), IIS, Network, Printers. The optional Setup compatibility scan
    keeps Setup's CompatData XML next to the report.

    The report is written TWICE: a PARTIAL checkpoint after the fast checks,
    and the final report after the slow checks (DISM, SFC, the optional
    print server backup and Setup compatibility scan). If SA stops the job, the checkpoint still exists.

    SA receives one semicolon-delimited result line (same header as 3.x/4.0).

.PARAMETERS
    Every setting is a parameter with a default, so the script runs unchanged
    from SA. If your SA job can pass arguments, override any of them, e.g.
        -TargetServerVersion 2022
        -AssessmentMode Post
        -TargetMediaPath 'D:\'   (or an .iso path, or a UNC share)
    Otherwise edit the defaults in the param() block below, or keep site
    defaults in a JSON profile (-ProfileFile) and site detection patterns in
    a JSON pattern file (-PatternFile); see the user guide, Site data files.

.HOW 4.x IS ORGANISED
    1. PARAMETERS / SETTINGS - the only section operators normally change.
    2. DETECTION PATTERNS    - product names, services and drivers used to
                               recognise agents, AV/EDR, backup and workloads.
                               Update here when a vendor renames a product,
                               or override them with -PatternFile.
    3. CORE                  - result model, check runner, helpers, logging.
    4. DECISION RULES        - pure functions (no system access); unit-tested
                               in tests/decision-rules/.
    5. CHECKS                - one Register-Check block per area.
    6. HTML/JSON REPORT
    7. MAIN

.RESULT KINDS
    Finding     - affects the overall status (BLOCKER/ACTION = decision,
                  WARNING/MANUAL = planning).
    Observation - has a status for visibility, does not affect the overall.
    Checklist   - standard change-procedure steps, listed separately.
    Evidence    - documentation/inventory.

.SAFETY
    - Non-remediating. DISM /ScanHealth and SFC /verifyonly only.
    - LGPO.exe only with /b (backup) and /parse - never /g or /m.
    - No Win32_Product query. Nothing is installed, removed or reconfigured.
    - Side effects, by design: report/log/JSON/evidence files are written.
      Only when TargetMediaPath is set: an .iso is mounted and dismounted
      again, and Setup's compatibility scan creates C:\$WINDOWS.~BT (Setup
      manages that folder; the scan never starts an upgrade).
    - Set the SA job timeout above SlowCheckBudgetMinutes (+ PrintBackup-
      TimeoutMinutes on a print server, + CompatScanTimeoutMinutes when
      TargetMediaPath is set) + about 15 minutes.
    - One run at a time per server and report folder: a lock file
      (<Computer>-IPU-Assessment.log.lock) is held open during the run.

.TESTING OFF-SERVER
    Set IPU_ASSESSMENT_LIBRARY_ONLY=1 and dot-source the script: functions
    load, nothing is collected. The Pester tests use this.

.VERSION HISTORY
    4.10.0 - The installed cumulative update, by build and update revision.
            Features removed in a release the upgrade skips (Identity
            Management for UNIX blocks Setup). Fixes from the review of
            4.9.1: checks that stopped on an unreadable value (Group
            Policy, VSS writers), false "lost" rows in the Post
            comparison, a baseline that is not this server's Pre result,
            commands of several lines, the Setup scan and the licence
            terms, JSON on Windows PowerShell 4.0.
    4.9.1 - End-of-life: two releases that the installed version cannot tell
            apart give a MANUAL row that names both, not the first in the
            list.
    4.9.0 - Security fixes: passwords in scheduled-task command lines are
            masked; an existing output folder that is a junction or is
            owned by an ordinary user is refused; redaction finds names
            that are HTML encoded in the page and more hosts, addresses,
            paths and SIDs. Data volumes low on space, C: extension.
            Post run: pre-upgrade advice is not a finding.
    4.8.0 - Windows Server 2008 and 2008 R2 as a source, with the shortest
            supported route. VMware Tools: how far behind the newest
            release. Patch level from the newest security update. The
            system drive instead of a fixed C:. Fixes from the review
            before the release: PKI advice, SQL Server service pack,
            end-of-life dates that cannot be read, file shares after the
            upgrade. SPECIAL short reports keep the SQL and PKI checks.
    4.7.0 - Fleet overview names the other teams a server needs. VDI
            hosts (Citrix VDA, Horizon Agent) are a BLOCKER under the
            site policy BlockVdiIPU. PKI policy allows 2019 and 2022.
            Redaction covers the run log. NotCompleted counts only real
            gaps; skips are Skipped. Each check is its own function and
            check data has one owner each (no behaviour change).
    4.6.0 - Windows Server 2019 as a target. PKI servers follow the
            site policy PkiAllowedTargets (default 2022). End-of-life
            verdicts from a dated snapshot. Failed reads are MANUAL, not
            clean; the post-upgrade run leaves out lists it could not
            read. Language-neutral parsing (VSS, WinRE, task accounts).
            The Setup scan has its own budget; a second run is locked.
            VMware Tools minimum per target.
    4.5.4 - A failed read is never a clean result: roles, MANUAL rows
            and the post-upgrade baseline are checked. Time limits for
            the fast phase, a clear SA line when the folder or JSON
            cannot be written, native arguments escaped, restricted
            folders created in one step, fleet CSV with a BOM.
    4.5.3 - Redaction key (DO-NOT-SHARE-...-REDACTION-KEY.csv) next to
            redacted copies. Certificate locality and other subject
            fields redacted; versions with a build suffix kept. Windows
            per-user feed tasks summarised. The Group Policy registry
            fallback works with more than ten GPOs and says what it found.
    4.5.2 - A server that is not a print server no longer reports the
            print server backup as "not started, time budget used up".
    4.5.1 - Fixes from real redacted reports: evidence copies in
            C:\Temp\IPU-Evidence with a folder per topic and a README;
            named SQL Server instances redacted; version numbers no
            longer redacted as addresses; tasks renamed by version and
            AzureArcSetup (a Feature on Demand in 2025) not reported
            missing after the upgrade.
    4.5.0 - Cluster nodes and domain controllers are SPECIAL: a short
            report with the facts, risks and options ("expensive and
            risky"); undecided signals are MANUAL. Network: IPv6, DNS
            suffix, WINS, NetBIOS, metric and VLAN per adapter, compared
            by MAC after the upgrade, and a local copy of the network
            configuration. Print servers: printers, ports, drivers, port
            monitors and a PrintBrm backup. Activation per channel in
            plain words, NLA in the Summary. Built from parts (ADR 0002).
    4.4.0 - Fixes from a live run of four upgrades 2016/2019 -> 2025.
            Redaction covers custom names in RDP user rights and whole DNS
            domain names; -RedactExisting keeps one placeholder per server.
            Post-upgrade comparison separates expected changes (INFO) and
            disabled services from real problems, and reports RDP NLA
            turned off. Recovery partition: Setup switch before, removal
            steps after. Group Policy read from the registry when gpresult
            has no RSoP data as SYSTEM. SFC "repair pending reboot" and an
            empty -LgpoExe handled correctly.
    4.3.0 - Findings and requests from a Windows Server 2012 R2 live run.
            Prerequisites check (PowerShell 4.0, .NET 4.5, administrator)
            with a clear stop message; PS 4.0 compatibility checked in CI.
            New file shares check; computer OU path; workgroup wording;
            Status meaning after the Summary; chapters open only with
            findings, Expand/Collapse all, full print. Redaction covers more
            names and -RedactExisting redacts reports already written.
            Target licensing per activation channel; source OS end of
            support.
    4.2.0 - Feedback from the first live run of 4.1.0. Endpoint protection
            names each product and version (Trend Deep Security Agent, Apex
            One, Vision One Basecamp separately); the unused built-in
            Defender for Endpoint sensor is no longer a warning; security
            tools without a driver are observations. New: Group Policy check
            (GPOs, OS-version WMI filters, AD groups, last applied), UAC in
            the summary, IIS configuration copy, commands and documentation
            links with recommendations, linked counters and plain-language
            notes for checks skipped by choice.
    4.1.0 - First tagged release. Opt-in report redaction (-RedactReport);
            optional site data files (-PatternFile, -ProfileFile); output
            folders limited to SYSTEM and Administrators; CIM instead of WMI;
            validated parameters; no silent catch blocks; accessible report
            with dark mode; external tools keep their exit code on Windows
            PowerShell 5.1; HTTP.sys header and pending-rename fixes. Tested
            in CI on Windows PowerShell 5.1 and PowerShell 7 (Server 2022 and
            2025 images). See CHANGELOG.md for the full list.
    4.0.1 - Fixes from the first live run and the 4.0.0 review:
            AV/EDR detection by product name, service and filter driver
            (TrendAI/Deep Security, Defender for Endpoint, CrowdStrike,
            SentinelOne, ...) and the reason Defender status cannot be read;
            Panther setupact.log no longer counted as upgrade evidence;
            mount points and volume labels restored; SA/Operations agent
            names; pending file rename paths shown; "None detected" wording;
            Sysmon and RDP NLA observations. New: param() block, central
            detection pattern table, JSON output (fleet aggregation and
            post-upgrade baseline), post-upgrade comparison mode, VMware
            guest readiness (Tools 12.5.0+ for 2025, certified vSphere
            versions), optional Setup compatibility scan with target media,
            removed/deprecated features for the target, non-Microsoft driver
            inventory, listening ports, non-Microsoft scheduled tasks, system
            and recovery partition free space, swallowed errors logged,
            Recommendation as a named parameter.
    4.0.0 - Restructured: check registry, single area map, pure decision
            rules with unit tests, time-boxed slow checks, checkpoint report,
            standard checklist separated from findings, Microsoft-verified
            upgrade/edition/Exchange/SQL/teaming rules.
    3.5.0 - Local Group Policy backup and RDP readiness (earlier edition,
            superseded by the 4.0.0 restructure).
#>

# Kept on purpose (#261): on PowerShell 2.0 this script would not even parse
# ([ordered], -in), so a version check inside it could never print the SA line.
# This line gives the clear "requires Windows PowerShell 4.0" message instead.
#requires -Version 4.0

# =============================================================================
# 1. PARAMETERS / SETTINGS (defaults are what SA uses when no arguments are given)
# =============================================================================
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseCompatibleCommands', 'Get-MpComputerStatus', Justification = 'Called only after Test-CommandAvailable confirms it exists (Defender is not part of Windows Server 2012 R2).')]
[CmdletBinding()]
param(
    # Planned destination release.
    [ValidateSet('2025','2022','2019')][string]$TargetServerVersion = '2025',

    # Pre = readiness assessment before the upgrade.
    # Post = verification after the upgrade, compared with the Pre result.
    [ValidateSet('Pre','Post')][string]$AssessmentMode = 'Pre',

    # Language of the target ISO, e.g. 'en-US'. Blank = report tells you.
    [ValidatePattern('^$|^[a-zA-Z]{2,3}(-[a-zA-Z0-9]{2,8})*$')][string]$TargetMediaLanguage = '',

    # Optional: target installation media for Setup's own compatibility scan.
    # A folder or drive containing setup.exe, a UNC share (the computer
    # account needs read access), or an .iso file on the server. Blank = skip.
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$TargetMediaPath = '',

    # Site policy, on by default: a domain controller is reported as SPECIAL
    # (replace it side-by-side) instead of as a normal in-place upgrade. A
    # profile file can switch it off (see the user guide).
    [bool]$BlockDomainControllerIPU = $true,

    # Site policy (#376), on by default: a VDI host (Citrix VDA, Horizon
    # Agent) belongs to the VDI / Endpoint Team and is not upgraded in place:
    # a BLOCKER. Off: a WARNING that names the team.
    [bool]$BlockVdiIPU = $true,

    # Site policy (#322): the releases a PKI server (Certification Authority
    # role or CertSvc) may be upgraded to in place, comma-separated. The PKI
    # team allows 2019 and 2022 (#338); '2019,2022,2025' lifts the rule.
    [ValidatePattern('^\s*(2019|2022|2025)\s*(,\s*(2019|2022|2025)\s*)*$')][string[]]$PkiAllowedTargets = '2019,2022',

    # Operational thresholds (project values, not Microsoft minimums unless noted).
    [ValidateRange(1, 2048)][int]$MinimumCFreeGB = 40,
    [ValidateRange(1, 1024)][int]$ExtendBlockGB = 10,
    [ValidateRange(1, 4096)][int]$MinimumMemoryGB = 8,
    [ValidateRange(1, 3650)][int]$MaxPatchAgeDays = 60,
    # Months the installed cumulative update may be behind the newest one in cu-table.json (#267).
    [ValidateRange(1, 60)][int]$MaxPatchMonthsBehind = 2,
    [ValidateRange(1, 3650)][int]$UptimeWarningDays = 60,
    [ValidateRange(1, 365)][int]$GroupPolicyMaxAgeDays = 7,
    [ValidateRange(1, 365)][int]$AVMaxAgeDays = 3,
    [ValidateRange(1, 3650)][int]$CertificateWarningDays = 90,
    [ValidateRange(1, 180)][int]$KmsRenewWarnDays = 165,   # a KMS activation lasts 180 days and renews every 7: below 165 days left, two renewals were missed
    # A data volume with less free space than this is a WARNING (#443): it
    # cannot be extended while the fallback snapshot of the upgrade exists.
    [ValidateRange(1, 90)][int]$DataVolumeMinFreePercent = 20,
    [ValidateRange(1, 10240)][int]$SystemPartitionMinFreeMB = 50,
    [ValidateRange(1, 10240)][int]$RecoveryPartitionMinFreeMB = 250,   # Microsoft's WinRE servicing guidance

    # Slow, read-only checks. Each is time-boxed; DISM and SFC share one budget.
    [bool]$RunDISMScanHealth = $true,
    [bool]$RunSFCVerifyOnly = $true,
    [ValidateRange(1, 240)][int]$DISMTimeoutMinutes = 30,
    [ValidateRange(1, 240)][int]$SFCTimeoutMinutes = 30,
    [ValidateRange(1, 600)][int]$SlowCheckBudgetMinutes = 50,
    [ValidateRange(1, 240)][int]$CompatScanTimeoutMinutes = 45,

    # Evidence copies (#198): one restricted folder with a subfolder per
    # topic - Policy, IIS, Network, Printers - and a README. Unredacted:
    # never part of the report; copy it off the server before the change.
    [ValidateScript({ [IO.Path]::IsPathRooted($_) })][string]$EvidenceRoot = 'C:\Temp\IPU-Evidence',
    # RDP access/policy evidence. LGPO.exe is optional (backup only).
    [bool]$EnableRDPPolicyEvidence = $true,
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$LgpoExe = 'C:\Temp\Tools\LGPO.exe',
    # Blank = EvidenceRoot\Policy. Set it to keep the policy evidence in an
    # older location (before 4.5.1: C:\Temp\Tools\PolBackup).
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$PolicyEvidenceRoot = '',
    [bool]$CreatePolicyEvidenceZip = $true,
    # When IIS is installed, copy its configuration files (the same files
    # "appcmd add backup" saves) into a restricted evidence folder and ZIP
    # under EvidenceRoot\IIS. A read-only copy; IIS itself is not touched.
    [bool]$EnableIISConfigEvidence = $true,
    # Save ipconfig /all, route print and the netsh interface configuration
    # (a script that can re-apply it) into a restricted evidence folder and
    # ZIP under EvidenceRoot\Network (#149). Never redacted: copy it off the
    # server before the change, and do not share it.
    [bool]$EnableNetworkEvidence = $true,
    # On a print server, export printers, ports and drivers with PrintBrm -B
    # into a restricted evidence folder under EvidenceRoot\Printers (#148). Skipped
    # (MANUAL, with the command) when the drive lacks 1.5 x the size of
    # spool\drivers + 1 GB. A slow check: counts against the time budget.
    [bool]$EnablePrintBackup = $true,
    [ValidateRange(1, 240)][int]$PrintBackupTimeoutMinutes = 30,

    # End-of-life snapshot (eol-snapshot.json, ADR 0003). Blank = look next to
    # the script, then in the report folder. Reading a file makes no network call.
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$EolSnapshotPath = '',

    # Cumulative update table (cu-table.json, #267): which monthly update is installed
    # and how many months behind it is. Blank = next to the script, then in the report folder.
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$CuTablePath = '',

    # Output.
    [ValidateScript({ [IO.Path]::IsPathRooted($_) })][string]$ReportDirectory = 'C:\Temp\IPU-Assessment',
    [bool]$WriteJson = $true,
    # Replace host names, IP and MAC addresses, accounts, SIDs and certificate
    # details with placeholders (HOST-1, IP-3, ...) in the HTML and JSON, for
    # sharing a report outside the team. Best effort - read before sharing.
    # Output files are then named REDACTED-<time>-..., and a redacted result
    # cannot serve as the post-upgrade baseline. The log is not redacted.
    [bool]$RedactReport = $false,
    # Write REDACTED- copies of reports that already exist (a folder or one
    # report file), without collecting anything (#101). The originals stay.
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$RedactExisting = '',
    # With -RedactReport or -RedactExisting, also write the key that maps each
    # placeholder to its original name (#211): DO-NOT-SHARE-...-REDACTION-
    # KEY.csv next to the redacted copies, readable by SYSTEM, Administrators
    # and the current user only. Keep it in the team; share only REDACTED-*.
    [bool]$WriteRedactionKey = $true,
    # Folders this run creates (report, policy evidence) get SYSTEM and
    # Administrators access only; reports describe the server in detail.
    # Existing folders are never changed. $false keeps inherited permissions.
    [bool]$RestrictOutputAcl = $true,
    # Culture for numbers in the SA result line. The default is kept for the
    # site's existing SA jobs; set your own in a profile file.
    [string]$NumberCultureName = 'da-DK',

    # Optional site data files (JSON), see the user guide, "Site data files".
    # PatternFile adds, replaces or disables detection patterns (section 2).
    # ProfileFile sets site defaults for the settings above; an argument given
    # to the script still wins. A file that cannot be used is reported as
    # MANUAL and nothing from it is applied. Blank = built-in values only.
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$PatternFile = '',
    [ValidateScript({ $_ -eq '' -or [IO.Path]::IsPathRooted($_) })][string]$ProfileFile = ''
)

# Settings given as arguments; they take precedence over a profile file.
$script:BoundParameterNames = @($PSBoundParameters.Keys)


# =============================================================================
# 2. DETECTION PATTERNS
# =============================================================================
# Regular expressions, matched case-insensitively:
#   App     - installed application DisplayName (uninstall registry)
#   Service - service short Name
#   Display - service DisplayName
#   Driver  - file-system filter driver or kernel driver name
# Keep them specific: a broad word matches unrelated software.
$script:DetectionPatterns = @{
    Agents = @(
        @{ Label='OpenText Server Automation Agent';  App='^SA Agent$|Server Automation|Opsware';           Service='^OpswareAgent$';        Display='Opsware Agent|Server Automation' }
        @{ Label='OpenText Universal Discovery Agent'; App='Universal Discovery|^UD Agent';                  Service='^UDAgent$|^DDMA';        Display='Universal Discovery' }
        @{ Label='OpenText Operations Agent';          App='^Operations-agent$|Operations Agent|OMi Agent|HP Operations'; Service='^OvCtrl$|^ovcd$|^opcagt'; Display='OpenView Ctrl|Operations Agent' }
    )
    EndpointProtection = @(
        # Trend Micro / TrendAI: one row per product, so the report names
        # what is installed. Kernel drivers are listed under the Deep
        # Security Agent, which installs them.
        @{ Label='Trend Micro Deep Security Agent (Server & Workload Protection)'; App='Deep Security Agent'; Service='^(ds_agent|ds_monitor|ds_notifier|Amsp)$'; Display='Deep Security'; Driver='^(tmeyes|TmKmSnsr|tmumh)$'; Link='https://docs.trendmicro.com/en-us/documentation/article/trend-vision-one-agent-platform-compatibility'; LinkTitle='Trend Micro: agent platform compatibility' }
        @{ Label='Trend Micro Apex One'; App='Apex One|OfficeScan'; Service='^(ntrtscan|tmlisten|TmCCSF|TMBMServer|TmPfw)$'; Display='Apex One|OfficeScan' }
        @{ Label='Trend Vision One Endpoint Security agent (Endpoint Basecamp)'; App='Endpoint Basecamp|Vision One'; Service='^(Trend Micro Endpoint Basecamp|tm_netsrv)$'; Display='Endpoint Basecamp|Vision One'; Link='https://docs.trendmicro.com/en-us/documentation/article/trend-vision-one-agent-platform-compatibility'; LinkTitle='Trend Micro: agent platform compatibility' }
        @{ Label='Microsoft Defender for Endpoint (EDR sensor)'; Service='^Sense$' }
        @{ Label='CrowdStrike Falcon';       App='CrowdStrike';                       Service='^(CSAgent|CSFalconService)$';  Driver='^CSAgent$' }
        @{ Label='SentinelOne';              App='SentinelOne|Sentinel Agent';         Service='^(SentinelAgent|SentinelStaticEngine)$'; Driver='^SentinelMonitor$' }
        @{ Label='Cisco Secure Endpoint (AMP)'; App='Cisco Secure Endpoint|Cisco AMP|AMP for Endpoints|Immunet'; Service='^(CiscoAMP|immunetprotect)'; Display='Cisco Secure Endpoint|Cisco AMP' }
        @{ Label='Trellix / McAfee';         App='Trellix|McAfee';                     Service='^(mfefire|mfemms|masvc|macmnsvc|xagt)$'; Driver='^(mfehidk|mfencbdc)$' }
        @{ Label='Sophos';                   App='^Sophos';                            Service='^Sophos';                       Driver='^Sophos' }
        @{ Label='Symantec / Broadcom Endpoint Protection'; App='Symantec Endpoint|Broadcom Endpoint'; Service='^SepMasterService$'; Driver='^(SymEFASI|SRTSP)' }
        @{ Label='ESET';                     App='^ESET';                              Service='^ekrn$';                        Driver='^eamonm$' }
        @{ Label='Kaspersky';                App='Kaspersky';                          Service='^AVP' }
        @{ Label='VMware Carbon Black';      App='Carbon Black|Cb Defense|Cb Protection'; Service='^(CbDefense|Parity|CarbonBlack)'; Driver='^(carbonblackk|ctifile|parity)$' }
    )
    SecurityTools = @(
        @{ Label='Tenable Nessus agent'; App='Nessus|Tenable';  Service='^Tenable Nessus Agent$|^NessusAgent'; Display='Nessus' }
        @{ Label='NXLog';                App='^NXLog';          Service='^nxlog$' }
        @{ Label='Sysmon';               Service='^Sysmon(64)?$'; Driver='^SysmonDrv$' }
        @{ Label='Secure Root';          App='Secure Root';     Display='Secure Root' }
    )
    Backup = @(
        @{ Label='Commvault';                  App='Commvault|ContentStore|Hitachi Data Protection'; Service='^GxCVD|^GxClMgrS|^GXCVD' }
        @{ Label='IBM Spectrum Protect (TSM)'; App='Tivoli Storage Manager|Spectrum Protect|IBM Storage Protect'; Service='^(dsmcad|TSM)' }
        @{ Label='Veeam';                      App='Veeam';                             Service='^Veeam' }
    )
    # VDI session hosts (#376): the delivery agent, never the client (Citrix
    # Workspace app, Receiver, Horizon Client), which can sit on any server.
    Vdi = @(
        @{ Label='Citrix Virtual Delivery Agent'; App='^Citrix (Virtual Delivery Agent|Virtual Desktop Agent|XenApp Virtual Delivery Agent)|^Citrix Virtual Apps and Desktops.*(VDA|Delivery Agent)'; Service='^BrokerAgent$'; Display='^Citrix Desktop Service$' }
        @{ Label='VMware / Omnissa Horizon Agent'; App='^(VMware|Omnissa) Horizon Agent'; Service='^WSNM$'; Display='Horizon View Agent|Horizon Agent' }
    )
    Workloads = @(
        @{ Label='SharePoint';      App='^Microsoft SharePoint (Server|Foundation)'; Service='^(SPTimerV4|SPAdminV4)$' }
        @{ Label='Oracle Database'; App='^Oracle (Database|Client)|^Oracle .*Home';  Service='^(OracleService|OracleOraDB)|TNSListener' }
        @{ Label='SAP';             App='(^|[\s_\-])SAP([\s_\-]|$)|SAP HANA|SAP NetWeaver|SAP Host Agent'; Service='^(SAP\w+_\d\d|SAPHostExec|SAPHostControl|sapstartsrv)' }
        @{ Label='Citrix';          App='^Citrix';                                   Service='^(Citrix|Ctx)' }
        @{ Label='Boomi';           App='Boomi';                                     Service='Boomi' }
        @{ Label='Java runtime';    App='^(Java( \d+)?( Update \d+)?|Java\(TM\)|Java SE|Eclipse Temurin|Adoptium|Amazon Corretto|Microsoft Build of OpenJDK|Azul Zulu|OpenJDK|IBM Semeru)' }
        @{ Label='Apache Tomcat';   App='Apache Tomcat';                             Service='^Tomcat\d*$' }
        @{ Label='MySQL';           App='^MySQL Server';                             Service='^MySQL\d*$' }
        @{ Label='PostgreSQL';      App='^PostgreSQL';                               Service='^postgresql' }
        @{ Label='IBM Db2';         App='^IBM Db2|^DB2 ';                            Service='^DB2' }
    )
}

# Products for the end-of-life check (#286, ADR 0003). One entry per endoflife.date
# identifier in the snapshot, except windows-server (the operating system has its
# own check). Routes, in order:
#   App     - uninstall entry DisplayName; its DisplayVersion is the version
#   Service - service short name; the service's executable must match Exe, and
#             its version resource is the version
#   Probe   - file locations for products that leave no uninstall entry (PHP,
#             Apache HTTP Server and nginx are often just an unpacked folder).
#             %Variables% are expanded, '*' stands for part of one folder name
# The version comes from the uninstall entry or from a file's version resource.
# A product is NEVER run to ask for its version (php.exe -v would execute it).
# Not detected, by design: a product in an unusual folder with no service and no
# uninstall entry; MySQL by service (mysqld.exe is also the old MariaDB service,
# so only its uninstall entry counts); SQL Server by file (its file version is
# 2019.150..., not the 15.0 the release table uses); other Java builds (Azul
# Zulu, IBM Semeru) that endoflife.date does not track here. .NET Framework is
# read from the registry (Release value), not from a file.
$script:EolDetection = @(
    @{ Product='mssqlserver';      Name='Microsoft SQL Server'; App='^Microsoft SQL Server \d{4}( \(\d+-bit\))?$' }
    @{ Product='mysql';            Name='MySQL';                App='^MySQL Server \d' }
    @{ Product='mariadb';          Name='MariaDB';              App='^MariaDB';        Service='^MariaDB';           Exe='^(mariadbd|mysqld)\.exe$' }
    @{ Product='postgresql';       Name='PostgreSQL';           App='^PostgreSQL \d';  Service='^postgresql';        Exe='^(pg_ctl|postgres)\.exe$' }
    @{ Product='mongodb';          Name='MongoDB';              App='^MongoDB';        Service='^MongoDB$';          Exe='^mongod\.exe$' }
    @{ Product='oracle-database';  Name='Oracle Database';      App='^Oracle Database \d'; Service='^OracleService';  Exe='^oracle\.exe$' }
    @{ Product='ibm-db2';          Name='IBM Db2';              App='^IBM Db2|^DB2 \d'; Service='^DB2';              Exe='^db2syscs\.exe$' }
    @{ Product='redis';            Name='Redis';                App='^Redis';          Service='^Redis';             Exe='^redis-server\.exe$' }
    @{ Product='apache-http-server'; Name='Apache HTTP Server'; App='^Apache HTTP Server|^Apache Lounge'; Service='^(Apache|httpd)'; Exe='^httpd\.exe$'
       Probe=@('%SystemDrive%\Apache*\bin\httpd.exe', '%ProgramFiles%\Apache*\bin\httpd.exe', '%SystemDrive%\xampp\apache\bin\httpd.exe') }
    @{ Product='tomcat';           Name='Apache Tomcat';        App='^Apache Tomcat';  Service='^Tomcat\d*$';        Exe='^tomcat\d*w?\.exe$' }
    @{ Product='nginx';            Name='nginx';                Service='^nginx';      Exe='^nginx\.exe$'
       Probe=@('%SystemDrive%\nginx*\nginx.exe', '%ProgramFiles%\nginx*\nginx.exe') }
    @{ Product='php';              Name='PHP';                  App='^PHP \d'
       Probe=@('%SystemDrive%\php*\php.exe', '%ProgramFiles%\PHP*\php.exe', '%ProgramFiles(x86)%\PHP*\php.exe', '%SystemDrive%\xampp\php\php.exe') }
    @{ Product='dotnet';           Name='.NET';                 App='^Microsoft (\.NET (Runtime|Windows Desktop Runtime|SDK)|ASP\.NET Core \d)' }
    @{ Product='powershell';       Name='PowerShell';           App='^PowerShell \d' }
    @{ Product='python';           Name='Python';               App='^Python \d+\.\d+\.\d+'; AppExclude='^Python \d+\.\d+\.\d+ (Core|Standard|Documentation|Development|Executables|pip|Tcl|Test|Add)|Launcher' }
    @{ Product='nodejs';           Name='Node.js';              App='^Node\.js' }
    @{ Product='eclipse-temurin';  Name='Eclipse Temurin (Java)'; App='^(Eclipse Temurin|Adoptium)' }
    @{ Product='oracle-jdk';       Name='Oracle JDK (Java)';    App='^(Java( \d+)? Update|Java\(TM\) SE|Java SE Development)' }
    @{ Product='amazon-corretto';  Name='Amazon Corretto (Java)'; App='^Amazon Corretto' }
    @{ Product='microsoft-build-of-openjdk'; Name='Microsoft Build of OpenJDK (Java)'; App='^Microsoft Build of OpenJDK' }
    @{ Product='openssl';          Name='OpenSSL';              App='^OpenSSL'
       Probe=@('%ProgramFiles%\OpenSSL*\bin\openssl.exe', '%SystemDrive%\OpenSSL*\bin\openssl.exe') }
)

# .NET Framework 4.x: the Release value under NDP\v4\Full -> the version it
# means (Microsoft's "How to determine which versions are installed" table;
# the smallest Release value of each version).
$script:DotNetFrameworkReleases = @(
    @{ Min=533320; Version='4.8.1' }, @{ Min=528040; Version='4.8' }, @{ Min=461808; Version='4.7.2' }, @{ Min=461308; Version='4.7.1' }
    @{ Min=460798; Version='4.7' }, @{ Min=394802; Version='4.6.2' }, @{ Min=394254; Version='4.6.1' }, @{ Min=393295; Version='4.6' }
    @{ Min=379893; Version='4.5.2' }, @{ Min=378675; Version='4.5.1' }, @{ Min=378389; Version='4.5' }
)

# Windows features removed or no longer developed, per Microsoft's
# "Features removed or no longer developed" pages. Release is the release
# that removed the feature or stopped developing it (#464): an upgrade that
# skips a release still crosses it, so a row applies when the target is that
# release or a later one, and a removal only when the source is older.
# Removed     -> ACTION (Setup drops the feature; the dependent workload breaks).
# BlocksSetup -> BLOCKER (removed, and Windows Setup refuses to upgrade while
#                it is installed). Dism names the DISM optional features that
#                Get-WindowsFeature does not list. CommandId is the
#                Get-RecommendationCommand entry that removes it.
# Deprecated  -> Observation (still works, plan a replacement).
# A row needs a Microsoft source; anything not verified stays out.
# Verified: see $script:FactSources.FeatureLifecycle (section 4).
$script:FeatureLifecycle = @(
    # Removed in Windows Server 2016 (deprecated in 2012 R2).
    @{ Feature='RSAT-NIS';                 Name='Identity Management for UNIX';    State='BlocksSetup'; Release='2016'; Dism=@('adminui','nis','psync')
       CommandId='RemoveIdmu'
       Note='Server for NIS and Password Synchronization are part of it and usually live on domain controllers. Find out who still uses NIS or password synchronisation before removing it; the uninstall needs a restart.'
       Link='https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2008-r2-and-2008/cc731178(v=ws.11)' }
    @{ Feature='NPAS-Health';              Name='Health Registration Authority (Network Access Protection)'; State='Removed'; Release='2016' }
    @{ Feature='NPAS-Host-Cred';           Name='Host Credential Authorization Protocol (Network Access Protection)'; State='Removed'; Release='2016' }
    # Windows Server 2019 (#332).
    @{ Feature='Print-Scan-Server';        Name='Business Scanning (Distributed Scan Management)'; State='Removed'; Release='2019' }
    @{ Feature='ServerEssentialsRole';     Name='Windows Server Essentials Experience'; State='Removed'; Release='2019' }
    @{ Feature='ISNS';                     Name='iSNS Server service';             State='Deprecated'; Release='2019' }
    @{ Feature='Web-Metabase';             Name='IIS 6 Metabase Compatibility';    State='Deprecated'; Release='2019' }
    @{ Feature='Web-Lgcy-Mgmt-Console';    Name='IIS 6 Management Console';        State='Deprecated'; Release='2019' }
    @{ Feature='Web-Lgcy-Scripting';       Name='IIS 6 Scripting Tools';           State='Deprecated'; Release='2019' }
    @{ Feature='Web-WMI';                  Name='IIS 6 WMI Compatibility';         State='Deprecated'; Release='2019' }
    @{ Feature='Web-Digest-Auth';          Name='IIS Digest Authentication';       State='Deprecated'; Release='2019' }
    # Windows Server 2022.
    @{ Feature='ISNS';                     Name='iSNS Server service';             State='Removed';    Release='2022' }
    @{ Feature='WINS';                     Name='Windows Internet Name Service (WINS)'; State='Deprecated'; Release='2022' }
    # Windows Server 2025.
    @{ Feature='SMTP-Server';              Name='SMTP Server';                     State='Removed';    Release='2025' }
    @{ Feature='Web-Lgcy-Mgmt-Console';    Name='IIS 6 Management Console';        State='Removed';    Release='2025' }
    @{ Feature='PowerShell-V2';            Name='Windows PowerShell 2.0 engine';   State='Removed';    Release='2025' }
    @{ Feature='WebDAV-Redirector';        Name='WebDAV Redirector';               State='Deprecated'; Release='2025' }
    @{ Feature='NLB';                      Name='Network Load Balancing';          State='Deprecated'; Release='2025' }
    @{ Feature='Windows-Internal-Database';Name='Windows Internal Database (WID)'; State='Deprecated'; Release='2025' }
    @{ Feature='UpdateServices';           Name='WSUS';                            State='Deprecated'; Release='2025' }
)


# ==============================================================================
# End-of-life core (ADR 0003). One source part, built into BOTH the assessment
# and Get-IPUEolStatus.ps1 (ADR 0002 allows shared parts), so the two cannot
# drift apart. Pure functions and data only: no file, network or host access.
# ==============================================================================
$script:EolAttribution = 'End-of-life data from endoflife.date (https://endoflife.date), MIT License, Copyright 2020 endoflife.date contributors.'

# endoflife.date identifiers (checked against https://endoflife.date/api/all.json,
# 2026-10-23) and the name shown in a report. Add a product here only after
# checking that its release names are numbers the installed version can match.
$script:EolProducts = [ordered]@{
    'windows-server'             = 'Windows Server'
    'mssqlserver'                = 'Microsoft SQL Server'
    'mysql'                      = 'MySQL'
    'mariadb'                    = 'MariaDB'
    'postgresql'                 = 'PostgreSQL'
    'mongodb'                    = 'MongoDB'
    'oracle-database'            = 'Oracle Database'
    'ibm-db2'                    = 'IBM Db2'
    'redis'                      = 'Redis'
    'apache-http-server'         = 'Apache HTTP Server'
    'tomcat'                     = 'Apache Tomcat'
    'nginx'                      = 'nginx'
    'php'                        = 'PHP'
    'dotnet'                     = '.NET'
    'dotnetfx'                   = '.NET Framework'
    'powershell'                 = 'PowerShell'
    'python'                     = 'Python'
    'nodejs'                     = 'Node.js'
    'eclipse-temurin'            = 'Eclipse Temurin (Java)'
    'oracle-jdk'                 = 'Oracle JDK (Java)'
    'amazon-corretto'            = 'Amazon Corretto (Java)'
    'microsoft-build-of-openjdk' = 'Microsoft Build of OpenJDK (Java)'
    'openssl'                    = 'OpenSSL'
}

# Windows Server build number -> endoflife.date release name. 2008 and
# 2008 R2 are listed there by service pack (the last one Microsoft supported).
$script:EolWindowsBuilds = @{
    '6001' = '2008-sp2'; '6002' = '2008-sp2'; '6003' = '2008-sp2'; '7600' = '2008-r2-sp1'; '7601' = '2008-r2-sp1'
    '9200' = '2012'; '9600' = '2012-r2'; '14393' = '2016'; '17763' = '2019'; '20348' = '2022'; '26100' = '2025'
}
# The names the assessment script uses for a release (Get-WindowsServerRelease).
$script:EolWindowsNames = @{ '2008' = '2008-sp2'; '2008R2' = '2008-r2-sp1'; '2012R2' = '2012-r2' }

function ConvertTo-EolSegment {
    # Pure: "13.0-sp3" -> 13, 0. A release name or version is compared
    # segment by segment, so 1.1 never matches 1.10.
    param([string]$Text)
    if (-not $Text) { return @() }
    $t = $Text.Trim().TrimStart('v', 'V')
    $dash = $t.IndexOf('-')
    if ($dash -ge 0) { $t = $t.Substring(0, $dash) }
    return @($t.Split('.') | Where-Object { $_ -ne '' })
}

function ConvertTo-EolWindowsRelease {
    # Pure: 10.0.20348 (or a bare build number) -> 2022; the script's own
    # names 2008, 2008R2 and 2012R2 -> the endoflife.date names. Anything else
    # is returned unchanged, so a name such as 2022 passes through.
    param([string]$Version)
    if ($script:EolWindowsNames.ContainsKey($Version)) { return $script:EolWindowsNames[$Version] }
    if ($Version -match '^\d+\.\d+\.(\d+)') { $build = $Matches[1] }
    elseif ($Version -match '^\d{4,5}$' -and $script:EolWindowsBuilds.ContainsKey($Version)) { $build = $Version }
    else { return $Version }
    if ($script:EolWindowsBuilds.ContainsKey($build)) { return $script:EolWindowsBuilds[$build] }
    return $Version
}

function Get-EolCycleCandidate {
    # Pure: every release whose number is the longest prefix of the version.
    # Normally one; several when releases differ only in a suffix that is
    # dropped (13.0-sp2 and 13.0-sp3 both read as 13.0) (#388).
    param($Cycles, [string]$Version)
    $v = @(ConvertTo-EolSegment $Version)
    $best = @(); $bestLen = 0
    foreach ($c in @($Cycles)) {
        $s = @(ConvertTo-EolSegment ([string]$c.cycle))
        if ($s.Count -eq 0 -or $v.Count -lt $s.Count) { continue }
        $same = $true
        for ($i = 0; $i -lt $s.Count; $i++) { if ($s[$i] -ne $v[$i]) { $same = $false; break } }
        if (-not $same) { continue }
        if ($s.Count -gt $bestLen) { $best = @($c); $bestLen = $s.Count }
        elseif ($s.Count -eq $bestLen) { $best += $c }
    }
    return $best
}

function Get-EolCycleMatch {
    # Pure: the release whose number is the longest prefix of the version.
    # 8.2.12 matches release 8.2 (not 8); 1.10.3 matches 1.10 (not 1.1).
    # When two releases tie, the installed version cannot tell them apart
    # and no release is returned (#388): the newest, or the oldest, would be
    # a guess, and a wrong one reads as a supported or an expired product.
    # Get-EolDecision turns that into a MANUAL row that names the releases.
    param($Cycles, [string]$Version)
    $candidates = @(Get-EolCycleCandidate $Cycles $Version)
    if ($candidates.Count -eq 1) { return $candidates[0] }
    return $null
}
function ConvertTo-EolDate {
    # Pure: a snapshot date as text, a DateTime (PowerShell 7 parses
    # ISO dates in JSON itself) or a boolean -> a date, or $null.
    param($Value)
    if ($Value -is [datetime]) { return $Value.Date }
    if ($Value -is [string]) {
        $d = [datetime]::MinValue
        if ([datetime]::TryParseExact($Value, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { return $d }
    }
    return $null
}

function Get-EolDecision {
    # Pure: lifecycle releases + installed version + today -> verdict.
    #   State  Supported | SecurityOnly | EndingSoon | EndOfLife | Unknown
    #   Status OK | INFO | WARNING | MANUAL (the report's words)
    # Support runs through the listed day, as in Get-SupportLifecycleDecision.
    # eol=false means no end date is published, which is not "supported
    # forever": the text says so.
    param([string]$Product, [string]$Version, $Cycles, [datetime]$Today, [int]$WarnDays = 180)
    $name = $Product
    if ($script:EolProducts.Contains($Product)) { $name = $script:EolProducts[$Product] }
    $lookup = $Version
    if ($Product -eq 'windows-server') { $lookup = ConvertTo-EolWindowsRelease $Version }
    $result = [ordered]@{ Product = $Product; Name = $name; Version = $Version; Cycle = ''; State = 'Unknown'; Status = 'MANUAL'; EolDate = ''; DaysLeft = $null; Text = '' }
    # Windows Server releases are matched by name: 2012 and 2012-r2 are
    # different releases that a number comparison would not tell apart.
    if ($Product -eq 'windows-server') { $c = @(@($Cycles) | Where-Object { [string]$_.cycle -eq $lookup }) | Select-Object -First 1 }
    else { $c = Get-EolCycleMatch $Cycles $lookup }
    if ($null -eq $c -and $Product -ne 'windows-server') {
        $tied = @(Get-EolCycleCandidate $Cycles $lookup)
        if ($tied.Count -gt 1) {
            $result.Text = $name + ' ' + $Version + ' fits more than one release in the snapshot (' + (($tied | ForEach-Object { [string]$_.cycle }) -join ', ') + '), and the version cannot tell them apart. Check which release is installed on the vendor lifecycle page.'
            return [pscustomobject]$result
        }
    }
    if ($null -eq $c) {
        $result.Text = $name + ' ' + $Version + ' matches no known release. Check the vendor lifecycle page.'
        return [pscustomobject]$result
    }
    $result.Cycle = [string]$c.cycle
    $eol = ConvertTo-EolDate $c.eol
    if ($c.eol -is [bool] -and $c.eol) {
        $result.State = 'EndOfLife'; $result.Status = 'WARNING'
        $result.Text = $name + ' ' + $result.Cycle + ' has reached end of life.'
        return [pscustomobject]$result
    }
    # Only an explicit false means "no end date is published" (#386). A
    # missing or unreadable value is not known, and must not read as supported.
    if ($null -eq $eol -and -not ($c.eol -is [bool])) {
        $result.Text = $name + ' ' + $result.Cycle + ': the end-of-life date in the snapshot is missing or cannot be read. Check the vendor lifecycle page, and refresh the snapshot.'
        return [pscustomobject]$result
    }
    if ($null -eq $eol) {
        $result.State = 'Supported'; $result.Status = 'OK'
        $result.Text = $name + ' ' + $result.Cycle + ': no end-of-life date is published (that is not a promise of support).'
        return [pscustomobject]$result
    }
    $result.EolDate = $eol.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    $days = [int][math]::Floor(($eol - $Today.Date).TotalDays)
    $result.DaysLeft = $days
    if ($Today.Date -gt $eol) {
        $result.State = 'EndOfLife'; $result.Status = 'WARNING'
        $result.Text = $name + ' ' + $result.Cycle + ' reached end of life on ' + $result.EolDate + '. It gets no regular security fixes (paid extended updates may exist); plan an upgrade to a supported release.'
        return [pscustomobject]$result
    }
    if ($days -le $WarnDays) {
        $result.State = 'EndingSoon'; $result.Status = 'INFO'
        $result.Text = $name + ' ' + $result.Cycle + ' reaches end of life on ' + $result.EolDate + ' (' + $days + ' days).'
        return [pscustomobject]$result
    }
    $support = ConvertTo-EolDate $c.support
    if ($null -ne $support -and $Today.Date -gt $support) {
        $result.State = 'SecurityOnly'; $result.Status = 'INFO'
        $result.Text = $name + ' ' + $result.Cycle + ' gets security fixes only since ' + $support.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + '; end of life is ' + $result.EolDate + '.'
        return [pscustomobject]$result
    }
    $result.State = 'Supported'; $result.Status = 'OK'
    $result.Text = $name + ' ' + $result.Cycle + ' is supported until ' + $result.EolDate + ' (' + $days + ' days).'
    return [pscustomobject]$result
}

function Get-EolSnapshotAge {
    # Pure: snapshot date + today -> Fresh, Stale or Unknown (no usable date,
    # which counts as too old).
    param([string]$AsOf, [datetime]$Today, [int]$MaxAgeMonths = 6)
    $d = ConvertTo-EolDate $AsOf
    if ($null -eq $d) { return [pscustomobject]@{ State = 'Unknown'; Months = $null; Text = 'The snapshot has no usable date.' } }
    $months = ($Today.Year - $d.Year) * 12 + ($Today.Month - $d.Month)
    if ($Today.Day -lt $d.Day) { $months-- }
    if ($months -lt 0) { $months = 0 }
    if ($d.AddMonths($MaxAgeMonths) -lt $Today.Date) {
        return [pscustomobject]@{ State = 'Stale'; Months = $months; Text = ('The snapshot is from ' + $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + ' (' + $months + ' months old, limit ' + $MaxAgeMonths + ').') }
    }
    return [pscustomobject]@{ State = 'Fresh'; Months = $months; Text = ('The snapshot is from ' + $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + '.') }
}

function ConvertTo-EolStaleDecision {
    # Pure: a verdict + the snapshot age -> the verdict to show. An old
    # snapshot cannot confirm that a release is still supported, so
    # Supported and SecurityOnly become MANUAL; EndOfLife, EndingSoon and
    # Unknown stand, with the age added.
    param($Decision, $Age)
    if ($Age.State -eq 'Fresh') { return $Decision }
    $out = [ordered]@{}
    foreach ($prop in $Decision.PSObject.Properties) { $out[$prop.Name] = $prop.Value }
    if (@('Supported', 'SecurityOnly') -contains $Decision.State) {
        $out.State = 'Unconfirmed'; $out.Status = 'MANUAL'
        $out.Text = $Decision.Text + ' ' + $Age.Text + ' Check the vendor lifecycle page before relying on this.'
    } else {
        $out.Text = $Decision.Text + ' ' + $Age.Text
    }
    return [pscustomobject]$out
}

function Get-EolCandidateVerdict {
    # Pure (#275): one detected product + the parsed snapshot + today -> the
    # verdict row. The same rules as Get-IPUEolStatus.ps1 (shared core): past
    # end of life is WARNING, ending soon and security-fixes-only are INFO,
    # supported is OK. A product the snapshot has no releases for, a version
    # that matches no release, or a snapshot too old to confirm support is
    # MANUAL: never "supported" by silence.
    param($Candidate, $Snapshot, [datetime]$Today, [int]$WarnDays = 180, [int]$MaxAgeMonths = 6)
    $product = [string]$Candidate.Product
    $name = $product
    if ($script:EolProducts.Contains($product)) { $name = [string]$script:EolProducts[$product] }
    $cycles = $null
    if ($Snapshot -and $Snapshot.products) {
        $p = $Snapshot.products.PSObject.Properties[$product]
        if ($p) { $cycles = @($p.Value) }
    }
    if ($null -eq $cycles -or $cycles.Count -eq 0) {
        return [pscustomobject]@{ Product = $product; Name = $name; Version = [string]$Candidate.Version; Cycle = ''; State = 'Unknown'; Status = 'MANUAL'; EolDate = ''; DaysLeft = $null; Text = ('No lifecycle data for ' + $name + ' in the snapshot. Check the vendor lifecycle page.') }
    }
    $d = Get-EolDecision -Product $product -Version ([string]$Candidate.Version) -Cycles $cycles -Today $Today -WarnDays $WarnDays
    $asOf = $Snapshot.asOf
    if ($asOf -is [datetime]) { $asOf = $asOf.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    return (ConvertTo-EolStaleDecision $d (Get-EolSnapshotAge -AsOf ([string]$asOf) -Today $Today -MaxAgeMonths $MaxAgeMonths))
}

function Get-EolRecommendation {
    # Pure (#275): the advice for a verdict, the same in the assessment's rows
    # and in the fleet overview.
    param($Verdict)
    $what = ([string]$Verdict.Name + ' ' + [string]$Verdict.Cycle).Trim()
    switch ($Verdict.State) {
        'EndOfLife'   { return ('Plan the upgrade or replacement of ' + $what + ' with its owner; it gets no regular security fixes. Do it before or together with the operating system upgrade.') }
        'EndingSoon'  { return ('Plan the upgrade of ' + $what + ' before ' + $Verdict.EolDate + '.') }
        'Unconfirmed' { return ('The snapshot is too old to confirm that ' + $what + ' is still supported. Use the snapshot from the latest release, or check the vendor lifecycle page.') }
        'Unknown'     { return ('Check the lifecycle of ' + $Verdict.Name + ' ' + $Verdict.Version + ' on the vendor page.') }
        default       { return '' }
    }
}

function Get-EolResultKind {
    # Pure (#275): how a verdict counts in the report. Past end of life and
    # anything that could not be confirmed are findings; ending soon and
    # security-fixes-only are observations; supported is evidence.
    param($Verdict)
    switch ($Verdict.State) {
        'EndOfLife'    { return 'Finding' }
        'Unconfirmed'  { return 'Finding' }
        'Unknown'      { return 'Finding' }
        'EndingSoon'   { return 'Observation' }
        'SecurityOnly' { return 'Observation' }
        default        { return 'Evidence' }
    }
}
# =============================================================================
# 3. CORE
# =============================================================================
$ProgressPreference = 'SilentlyContinue'
$script:CollectorVersion  = '4.10.0'
# Settings a profile file (-ProfileFile) may set. Mode, target, media path,
# report folder and redaction describe one run, so they stay arguments only.
$script:ProfileSettingNames = @(
    'TargetMediaLanguage','BlockDomainControllerIPU','BlockVdiIPU','PkiAllowedTargets',
    'MinimumCFreeGB','ExtendBlockGB','MinimumMemoryGB','MaxPatchAgeDays','MaxPatchMonthsBehind','UptimeWarningDays','GroupPolicyMaxAgeDays','AVMaxAgeDays',
    'CertificateWarningDays','KmsRenewWarnDays','DataVolumeMinFreePercent','SystemPartitionMinFreeMB','RecoveryPartitionMinFreeMB',
    'RunDISMScanHealth','RunSFCVerifyOnly','DISMTimeoutMinutes','SFCTimeoutMinutes','SlowCheckBudgetMinutes','CompatScanTimeoutMinutes',
    'EvidenceRoot','EnableRDPPolicyEvidence','LgpoExe','PolicyEvidenceRoot','CreatePolicyEvidenceZip','EnableIISConfigEvidence','EnableNetworkEvidence','EnablePrintBackup','PrintBackupTimeoutMinutes',
    'WriteJson','RestrictOutputAcl','NumberCultureName','WriteRedactionKey'
)
$script:PatternFields = @('Label','App','Service','Display','Driver','Disabled','Link','LinkTitle')
$script:Results           = New-Object System.Collections.Generic.List[object]
$script:CheckRuns         = New-Object System.Collections.Generic.List[object]
$script:Checks            = New-Object System.Collections.Generic.List[object]
$script:Data              = @{}
$script:CurrentCheckId    = 'core'
$script:CurrentCheckOutcome = $null
$script:CurrentCheckMessage = $null
$script:LogWriteFailures  = 0
$script:SlowSecondsLeft   = 0
$script:CollectionStarted = Get-Date
$script:ComputerName      = $env:COMPUTERNAME
if (-not $script:ComputerName) { $script:ComputerName = [Environment]::MachineName }
$script:SafeComputerName  = ($script:ComputerName -replace '[^A-Za-z0-9_.-]','_')
$script:ReportSuffix      = $(if ($AssessmentMode -eq 'Post') { '-IPU-PostUpgrade' } else { '-IPU-Assessment' })
$script:ReportBaseName    = $script:SafeComputerName + $script:ReportSuffix
# A redacted report must not carry the computer name in its file name.
if ($RedactReport) { $script:ReportBaseName = 'REDACTED-' + (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture) + $script:ReportSuffix }
$script:ScriptFolder      = $PSScriptRoot   # where eol-snapshot.json is looked for first (#285)
$script:ReportPath        = [IO.Path]::Combine($ReportDirectory, $script:ReportBaseName + '.html')
$script:LogPath           = [IO.Path]::Combine($ReportDirectory, $script:SafeComputerName + $script:ReportSuffix + '.log')
$script:JsonPath          = [IO.Path]::Combine($ReportDirectory, $script:ReportBaseName + '.json')
$script:BaselinePath      = [IO.Path]::Combine($ReportDirectory, $script:SafeComputerName + '-IPU-Assessment.json')

function Resolve-NumberCulture {
    # An unknown name must not pass silently: .NET Framework builds a culture
    # for any well-formed name, so the exception is not a reliable test. The
    # name has to be one of the cultures this server knows (#139). Not known:
    # the invariant culture, and Known = $false so the report can say so.
    param([string]$Name)
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    if (-not $Name) { return [pscustomobject]@{ Culture = $invariant; Known = $false } }
    $known = @([System.Globalization.CultureInfo]::GetCultures([System.Globalization.CultureTypes]::AllCultures) | Where-Object { $_.Name -ieq $Name })
    if ($known.Count -eq 0) { return [pscustomobject]@{ Culture = $invariant; Known = $false } }
    try { return [pscustomobject]@{ Culture = (New-Object System.Globalization.CultureInfo($known[0].Name)); Known = $true } }
    catch { return [pscustomobject]@{ Culture = $invariant; Known = $false } }
}

$script:NumberCultureResolved = Resolve-NumberCulture $NumberCultureName
$script:NumberCulture = $script:NumberCultureResolved.Culture

# SPECIAL (#152): not a standard IPU (cluster node, domain controller) - a
# separate plan, extra time and coordination, more risk. Ranks above BLOCKER.
$script:StatusOrder  = @('SPECIAL','BLOCKER','ACTION','WARNING','MANUAL','OK','INFO')
$script:FindingStatuses = @('SPECIAL','BLOCKER','ACTION','WARNING','MANUAL')
$script:ValidKinds   = @('Finding','Observation','Evidence','Checklist')
# Get-OverallStatus counts Findings only. A MANUAL row that is an Observation or Evidence would be left out of the overall status, so a failed read could still end in OK (#240). Add-Result refuses that combination unless the area is listed here with the reason.
$script:ManualNotCounted = @{
    AGENTS = 'A management agent that is not found may simply not be expected on this server; the row asks the operator to confirm in the backend and must not turn every such server MANUAL.'
}

# The single definition of report areas. Name = what readers see, Chapter =
# which collapsible chapter the area belongs to.
$script:ChapterOrder = @(
    'Post-Upgrade Comparison',
    'Upgrade Path, Licensing and Windows Health',
    'Workloads and Applications',
    'Hardware and Virtualization',
    'Storage',
    'Clustering',
    'Network',
    'Access and Remote Desktop',
    'IIS and Remote Desktop Services',
    'PKI and Certificates',
    'Security and Antivirus',
    'Management Agents',
    'Backup and Recovery',
    'Services and Scheduled Tasks',
    'Assessment and Collector'
)
$script:AreaMap = @{
    'POST_UPGRADE'       = @{ Name='Before/after comparison';     Chapter='Post-Upgrade Comparison' }
    'COMPAT_SCAN'        = @{ Name='Setup compatibility scan';    Chapter='Upgrade Path, Licensing and Windows Health' }
    'FEATURE_LIFECYCLE'  = @{ Name='Removed/deprecated features'; Chapter='Workloads and Applications' }
    'VMWARE'             = @{ Name='VMware guest readiness';      Chapter='Hardware and Virtualization' }
    'DRIVERS'            = @{ Name='Non-Microsoft drivers';       Chapter='Hardware and Virtualization' }
    'PORTS'              = @{ Name='Listening ports';             Chapter='Network' }
    'TASKS'              = @{ Name='Scheduled tasks';             Chapter='Services and Scheduled Tasks' }
    'UPGRADE_PATH'       = @{ Name='Upgrade path and media';      Chapter='Upgrade Path, Licensing and Windows Health' }
    'LICENSING'          = @{ Name='Windows activation';          Chapter='Upgrade Path, Licensing and Windows Health' }
    'WINDOWS_HEALTH'     = @{ Name='Windows health';              Chapter='Upgrade Path, Licensing and Windows Health' }
    'UPGRADE_HISTORY'    = @{ Name='Upgrade history';             Chapter='Upgrade Path, Licensing and Windows Health' }
    'EXCHANGE'           = @{ Name='Exchange Server';             Chapter='Workloads and Applications' }
    'SQL'                = @{ Name='SQL Server';                  Chapter='Workloads and Applications' }
    'SPECIAL'            = @{ Name='Special server';              Chapter='Upgrade Path, Licensing and Windows Health' }
    'DOMAIN_CONTROLLER'  = @{ Name='Domain controller';           Chapter='Workloads and Applications' }
    'WORKLOAD'           = @{ Name='Roles and workloads';         Chapter='Workloads and Applications' }
    'FILE_SHARES'        = @{ Name='File shares';                 Chapter='Workloads and Applications' }
    'PRINTING'           = @{ Name='Print server';                Chapter='Workloads and Applications' }
    'ROLES'              = @{ Name='Installed roles/features';    Chapter='Workloads and Applications' }
    'APPLICATIONS'       = @{ Name='Installed applications';      Chapter='Workloads and Applications' }
    'PLATFORM'           = @{ Name='Platform';                    Chapter='Hardware and Virtualization' }
    'HARDWARE'           = @{ Name='Physical hardware';           Chapter='Hardware and Virtualization' }
    'PERFORMANCE'        = @{ Name='CPU and memory';              Chapter='Hardware and Virtualization' }
    'STORAGE'            = @{ Name='Storage';                     Chapter='Storage' }
    'CLUSTER'            = @{ Name='Failover clustering';         Chapter='Clustering' }
    'NETWORK'            = @{ Name='Network adapters and teaming';Chapter='Network' }
    'NETWORK_DEPENDENCY' = @{ Name='Hosts file and static routes';Chapter='Network' }
    'ACCESS'             = @{ Name='Access and credentials';      Chapter='Access and Remote Desktop' }
    'RDP'                = @{ Name='RDP access and policy';       Chapter='Access and Remote Desktop' }
    'GROUP_POLICY'       = @{ Name='Group Policy and AD groups';  Chapter='Access and Remote Desktop' }
    'POLICY_EVIDENCE'    = @{ Name='Policy evidence files';       Chapter='Access and Remote Desktop' }
    'IIS'                = @{ Name='IIS';                         Chapter='IIS and Remote Desktop Services' }
    'RDS'                = @{ Name='Remote Desktop Services';     Chapter='IIS and Remote Desktop Services' }
    'PKI'                = @{ Name='Certification Authority';     Chapter='PKI and Certificates' }
    'CERTIFICATES'       = @{ Name='Certificates and bindings';   Chapter='PKI and Certificates' }
    'ANTIVIRUS'          = @{ Name='Antivirus';                   Chapter='Security and Antivirus' }
    'SECURITY'           = @{ Name='Security configuration';      Chapter='Security and Antivirus' }
    'AGENTS'             = @{ Name='Management agents';           Chapter='Management Agents' }
    'BACKUP'             = @{ Name='Backup and VSS';              Chapter='Backup and Recovery' }
    'SERVICES'           = @{ Name='Services';                    Chapter='Services and Scheduled Tasks' }
    'CHECKLIST'          = @{ Name='Change checklist';            Chapter='Assessment and Collector' }
    'COLLECTOR'          = @{ Name='Collector coverage';          Chapter='Assessment and Collector' }
    'ASSESSMENT'         = @{ Name='Assessment metadata';         Chapter='Assessment and Collector' }
}

function Write-AssessmentLog {
    param([string]$Level = 'INFO', [string]$Phase = '', [string]$Message = '')
    try {
        $line = '{0};{1};{2};{3}{4}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),$Level,$Phase,(($Message -replace '[\r\n;]+',' | ')),[Environment]::NewLine
        [IO.File]::AppendAllText($script:LogPath,$line,(New-Object System.Text.UTF8Encoding($false)))
    } catch {
        # The log itself cannot record this; count it so the report can say
        # the log is incomplete. Logging must never stop the assessment.
        $script:LogWriteFailures++
    }
}

function ConvertTo-CleanText {
    param([object]$Value)
    if ($null -eq $Value) { return '' }
    $s = [string]$Value
    $s = $s -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',''
    $s = $s -replace '[\r\n]+',' | '
    return $s.Trim()
}

function ConvertTo-SAField {
    param([object]$Value)
    return ((ConvertTo-CleanText $Value) -replace ';',',')
}

function ConvertTo-CleanCommand {
    # A command keeps its lines (#483). ConvertTo-CleanText joins lines with
    # " | ", which turned the diskpart steps for removing a recovery partition
    # into one PowerShell pipeline. Line ends become LF, other control
    # characters go, and space at the end of a line goes; the indent stays.
    param([object]$Value)
    if ($null -eq $Value) { return '' }
    $s = ([string]$Value) -replace '\r\n?', "`n"
    $s = $s -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', ''
    $lines = @($s -split "`n" | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ -ne '' })
    return ($lines -join "`n")
}

function Write-Swallowed {
    # Records an intentionally ignored failure of an optional query in the log,
    # so "not found" and "could not look" can be told apart afterwards.
    param($ErrorRecord)
    try {
        $where = ''
        if ($ErrorRecord -and $ErrorRecord.InvocationInfo) { $where = ' (line ' + $ErrorRecord.InvocationInfo.ScriptLineNumber + ')' }
        Write-AssessmentLog 'DEBUG' $script:CurrentCheckId ('Optional query failed' + $where + ': ' + $ErrorRecord.Exception.Message)
    } catch {
        $script:LogWriteFailures++
    }
}

function Test-NotFoundError {
    # The storage, network and CIM-based cmdlets raise an ObjectNotFound error
    # when a filter matches nothing (no listener on a port, no persistent
    # route). That is an empty answer, not a failed query (#242). The error
    # category is used, never the message text, which is localised.
    param($ErrorRecord)
    return ($null -ne $ErrorRecord -and $null -ne $ErrorRecord.CategoryInfo -and [string]$ErrorRecord.CategoryInfo.Category -eq 'ObjectNotFound')
}

function Get-FileVersionText {
    # (#286) The version in a file's version resource; reads the file, never
    # runs it. Version is '' with an Error text when it cannot be read.
    param([string]$Path)
    try {
        $info = (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo
        $v = ConvertTo-EolVersionText ([string]$info.ProductVersion)
        if (-not $v) { $v = ConvertTo-EolVersionText ([string]$info.FileVersion) }
        if (-not $v) { return [pscustomobject]@{ Version = ''; Error = 'The file has no version resource.' } }
        return [pscustomobject]@{ Version = $v; Error = '' }
    } catch {
        if (Test-NotFoundError $_) { return [pscustomobject]@{ Version = ''; Error = 'The file does not exist.' } }
        return [pscustomobject]@{ Version = ''; Error = $_.Exception.Message }
    }
}

function Resolve-EolProbePath {
    # (#286) Expands %Variables% and a '*' in folder names of one probe path
    # ('%SystemDrive%\php*\php.exe') to the files that exist. Folders that are
    # not there are an empty answer; other errors (access denied) come back in
    # Error so the check can say it could not look.
    param([string]$Pattern)
    $paths = @(); $errors = @()
    $expanded = [Environment]::ExpandEnvironmentVariables($Pattern)
    $parts = @($expanded -split '\\')
    if ($parts.Count -lt 2) { return [pscustomobject]@{ Paths = @(); Error = '' } }
    $current = @($parts[0] + '\')
    for ($i = 1; $i -lt $parts.Count; $i++) {
        $part = $parts[$i]; $next = @()
        foreach ($dir in $current) {
            if ($i -eq $parts.Count - 1) {
                $candidate = [IO.Path]::Combine($dir, $part)
                if ([IO.File]::Exists($candidate)) { $next += $candidate }
            } elseif ($part.Contains('*')) {
                try { $next += @([IO.Directory]::GetDirectories($dir, $part)) }
                catch [IO.DirectoryNotFoundException] { Write-Swallowed $_ }
                catch { $errors += $_.Exception.Message }
            } else {
                $candidate = [IO.Path]::Combine($dir, $part)
                if ([IO.Directory]::Exists($candidate)) { $next += $candidate }
            }
        }
        $current = $next
        if ($current.Count -eq 0) { break }
    }
    if ($parts.Count -ge 2 -and $current.Count -gt 0) { $paths = @($current) }
    return [pscustomobject]@{ Paths = @($paths); Error = ($errors -join ' ') }
}

function Find-DetectionMatch {
    # Pure: matches one pattern table (section 2) against the inventories and
    # returns one object per detected product with the evidence that matched.
    param([object[]]$Patterns, [object[]]$Apps = @(), [object[]]$Services = @(), [string[]]$Drivers = @())
    $found = @()
    foreach ($pattern in $Patterns) {
        $mApps = @(); $mSvcs = @(); $mDrv = @()
        if ($pattern.App) { $mApps = @($Apps | Where-Object { $_.Name -match $pattern.App -and $_.Name -notmatch 'VirtualBox' }) }
        if ($pattern.Service -or $pattern.Display) {
            $mSvcs = @($Services | Where-Object { ($pattern.Service -and $_.Name -match $pattern.Service) -or ($pattern.Display -and $_.DisplayName -match $pattern.Display) })
        }
        if ($pattern.Driver) { $mDrv = @($Drivers | Where-Object { $_ -match $pattern.Driver }) }
        if (($mApps.Count + $mSvcs.Count + $mDrv.Count) -gt 0) {
            $found += [pscustomobject]@{ Label=$pattern.Label; Apps=$mApps; Services=$mSvcs; Drivers=$mDrv; Link=[string]$pattern.Link; LinkTitle=[string]$pattern.LinkTitle }
        }
    }
    return ,$found
}

function Get-DetectionEvidence {
    param($Match)
    $parts = @()
    # "version" before the number, so redaction does not take it for an
    # IPv4 address (#194).
    foreach ($a in $Match.Apps) { $parts += $(if ($a.Version) { $a.Name + ' version ' + $a.Version } else { [string]$a.Name }) }
    foreach ($s in $Match.Services) { $parts += ('Service ' + $s.Name + ' (' + $s.State + ')') }
    if (@($Match.Drivers).Count -gt 0) { $parts += ('Drivers ' + (@($Match.Drivers) -join ',')) }
    return ,$parts
}

function Format-Duration {
    param([TimeSpan]$Duration)
    if ($Duration.Days -gt 0) {
        return ('{0}.{1:00}:{2:00}:{3:00}' -f $Duration.Days,$Duration.Hours,$Duration.Minutes,$Duration.Seconds)
    }
    return ('{0:00}:{1:00}:{2:00}' -f [math]::Floor($Duration.TotalHours),$Duration.Minutes,$Duration.Seconds)
}

function Format-Number {
    param([double]$Value, [int]$Decimals = 2)
    return $Value.ToString(('N' + $Decimals), $script:NumberCulture)
}

function Add-Result {
    param(
        [Parameter(Mandatory=$true,Position=0)][string]$Area,
        [Parameter(Mandatory=$true,Position=1)][string]$Item,
        [Parameter(Position=2)][ValidateSet('SPECIAL','BLOCKER','ACTION','WARNING','MANUAL','OK','INFO')][string]$Status = 'INFO',
        [Parameter(Position=3)][object]$Value = '',
        [Parameter(Position=4)][object]$Details = '',
        [string]$Recommendation = '',
        [string]$Kind = '',
        [string]$Source = '',
        # Optional "how" and "read more" (#79). The script only shows the
        # command; it never runs it. Check = read-only, Change = run in the
        # change window.
        [string]$Command = '',
        [ValidateSet('','Check','Change')][string]$CommandKind = '',
        [string]$Link = '',
        [string]$LinkTitle = ''
    )
    if ($Command -and -not $CommandKind) { throw 'Add-Result: -Command needs -CommandKind Check or Change.' }
    if ($Link -and $Link -notmatch '^https://[^\s"<>]+$') { throw ('Add-Result: -Link must be an https URL: ' + $Link) }
    if (-not $script:AreaMap.ContainsKey($Area)) { throw ("Unknown report area '{0}'. Add it to `$script:AreaMap." -f $Area) }
    if (-not $Kind) {
        if ($script:FindingStatuses -contains $Status) { $Kind = 'Finding' } else { $Kind = 'Evidence' }
    }
    if ($script:ValidKinds -notcontains $Kind) { throw ("Unknown result kind '{0}'." -f $Kind) }
    if ($Status -eq 'MANUAL' -and (@('Observation','Evidence') -contains $Kind) -and -not $script:ManualNotCounted.ContainsKey($Area)) {
        throw ("Add-Result: a MANUAL row in {0} ('{1}') must be a Finding so it counts towards the overall status. Use -Kind Finding, or add the area to `$script:ManualNotCounted with the reason." -f $Area, $Item)
    }
    # After the upgrade, advice for before it is not a finding (#445).
    if ($AssessmentMode -eq 'Post') {
        $post = Get-PostModeRow $Area $Item $Status $Kind $Recommendation
        if ($post) {
            $Status = $post.Status; $Kind = $post.Kind; $Recommendation = $post.Recommendation
            if ($post.DropCommand) { $Command = ''; $CommandKind = '' }
        }
    }
    $detailParts = @()
    foreach ($part in @($Details)) {
        $clean = ConvertTo-CleanText $part
        if ($clean) { $detailParts += $clean }
    }
    $script:Results.Add([pscustomobject]@{
        CheckId        = $script:CurrentCheckId
        Area           = $Area
        Item           = (ConvertTo-CleanText $Item)
        Status         = $Status
        Kind           = $Kind
        Value          = (ConvertTo-CleanText $Value)
        Details        = ($detailParts -join ' | ')
        Recommendation = (ConvertTo-CleanText $Recommendation)
        Source         = (ConvertTo-CleanText $Source)
        Command        = (ConvertTo-CleanCommand $Command)
        CommandKind    = $(if ($Command) { $CommandKind } else { '' })
        Link           = $Link
        LinkTitle      = $(if ($Link) { $(if ($LinkTitle) { ConvertTo-CleanText $LinkTitle } else { $Link }) } else { '' })
    })
}

function Register-Check {
    param(
        [Parameter(Mandatory=$true)][string]$Id,
        [Parameter(Mandatory=$true)][string]$Name,
        [ValidateSet('Fast','Slow')][string]$Phase = 'Fast',
        [Parameter(Mandatory=$true)][scriptblock]$Script
    )
    $script:Checks.Add([pscustomobject]@{ Id=$Id; Name=$Name; Phase=$Phase; Script=$Script })
}

function Invoke-Check {
    param([Parameter(Mandatory=$true)]$Check)
    # A check whose source check stopped with an error or ran out of time (#360)
    # would read empty data and report "not installed" or "OK" for things it
    # never saw. It is not run: it is recorded as skipped and named in a MANUAL
    # result, so the area reads as not assessed.
    $blocking = @(Get-BlockingCheckRun $Check.Id $script:CheckRuns.ToArray())
    if ($blocking.Count -gt 0) {
        $blockedMessage = Get-BlockedCheckMessage $blocking
        Write-AssessmentLog 'WARNING' $Check.Id ('Not run. ' + $blockedMessage)
        $script:CurrentCheckId = $Check.Id
        try {
            Add-Result 'COLLECTOR' $Check.Name 'MANUAL' 'Check not run' @($blockedMessage) -Recommendation ('This area was NOT assessed: ' + $blockedMessage + '. Fix the cause shown for ' + (($blocking | ForEach-Object { $_.Id }) -join ', ') + ' and run the assessment again. The absence of findings here is NOT evidence of readiness.')
        } catch { Write-Swallowed $_ }
        $script:CheckRuns.Add([pscustomobject]@{
            Id=$Check.Id; Name=$Check.Name; Phase=$Check.Phase; Outcome='Skipped'
            Duration='00:00:00'; Seconds=0; Message=$blockedMessage
        })
        $script:CurrentCheckId = 'core'
        return
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $script:CurrentCheckId = $Check.Id
    $script:CurrentCheckOutcome = $null
    $script:CurrentCheckMessage = $null
    $outcome = 'Completed'
    $message = ''
    Write-AssessmentLog 'INFO' $Check.Id 'Started.'
    try {
        # Inside a check every error is terminating. Optional queries must use
        # -ErrorAction SilentlyContinue or try/catch explicitly, so an
        # unexpected failure is visible instead of looking like a clean result.
        $ErrorActionPreference = 'Stop'
        # try/catch does not catch break or continue: left alone, one inside a
        # check would end the caller's loop and drop the rest of the phase.
        # The do/while is the loop they end instead (#251).
        $ranToEnd = $false
        do {
            $null = & $Check.Script
            $ranToEnd = $true
        } while ($false)
        if (-not $ranToEnd) { throw 'The check left the runner with break or continue before it finished; its remaining rows are missing' }
        if ($script:CurrentCheckOutcome) { $outcome = $script:CurrentCheckOutcome }
        if ($script:CurrentCheckMessage) { $message = $script:CurrentCheckMessage }
    } catch {
        $outcome = 'Failed'
        $message = $_.Exception.GetType().Name + ': ' + $_.Exception.Message
        $position = ''
        if ($_.InvocationInfo) { $position = 'Line ' + $_.InvocationInfo.ScriptLineNumber }
        Write-AssessmentLog 'ERROR' $Check.Id ($message + ' | ' + $position)
        try {
            Add-Result 'COLLECTOR' $Check.Name 'MANUAL' 'Check did not complete' @($message,$position) -Recommendation 'This area was only partially assessed. Absence of findings here is NOT evidence of readiness. Review it manually, or fix the cause and re-run.' -Kind 'Finding' -Source ('Check ' + $Check.Id)
        } catch { Write-Swallowed $_ }
    }
    $sw.Stop()
    $script:CheckRuns.Add([pscustomobject]@{
        Id=$Check.Id; Name=$Check.Name; Phase=$Check.Phase; Outcome=$outcome
        Duration=(Format-Duration $sw.Elapsed); Seconds=[math]::Round($sw.Elapsed.TotalSeconds,1); Message=$message
    })
    Write-AssessmentLog 'INFO' $Check.Id ('Finished. Outcome={0} | Duration={1}' -f $outcome,(Format-Duration $sw.Elapsed))
    $script:CurrentCheckId = 'core'
}

# Extra SIDs for restricted folders. Always empty in a real run; the test
# suite adds the current user when it runs unelevated, so it can still use
# and clean up the folders it creates (#126).
$script:ExtraRestrictedSids = @()

function New-RestrictedDirectorySecurity {
    # SYSTEM and Administrators full control, inheritance from the parent
    # removed. Built from SIDs so it works on every OS language.
    param([string[]]$ExtraSids = $script:ExtraRestrictedSids)
    $security = New-Object System.Security.AccessControl.DirectorySecurity
    $security.SetAccessRuleProtection($true, $false)
    $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    foreach ($sid in (@('S-1-5-18', 'S-1-5-32-544') + @($ExtraSids | Where-Object { $_ }) | Select-Object -Unique)) {
        $identity = New-Object System.Security.Principal.SecurityIdentifier($sid)
        $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($identity, [System.Security.AccessControl.FileSystemRights]::FullControl, $inherit, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow)
        $security.AddAccessRule($rule)
    }
    return $security
}

function Set-RestrictedFolderAcl {
    param([string]$Path)
    Set-Acl -LiteralPath $Path -AclObject (New-RestrictedDirectorySecurity) -ErrorAction Stop
}

function New-RestrictedFolder {
    # Creates the folder together with its restricted access list. Windows
    # PowerShell (.NET Framework) has Directory.CreateDirectory(path, security);
    # PowerShell 7 (.NET) has it as an extension method. Throws when neither
    # works, and Initialize-OutputFolder then falls back to create + Set-Acl.
    param([string]$Path)
    $security = New-RestrictedDirectorySecurity
    try { [void][System.IO.Directory]::CreateDirectory($Path, $security) }
    catch {
        $ext = 'System.IO.FileSystemAclExtensions' -as [type]
        if (-not $ext) { throw }
        [void]$ext::CreateDirectory($security, $Path)
    }
}

function Get-OutputFolderSafetyDecision {
    # Pure (GHSA-38wc-349v-wg27): may the run write into a folder that already
    # exists? Not when it is a junction or symbolic link, and, on a local
    # path, not when its owner is somebody else than SYSTEM, Administrators,
    # TrustedInstaller or the account running the assessment: a standard user
    # who creates the folder first becomes its owner and could read the
    # reports or redirect a SYSTEM run. A network path is not owner-checked,
    # because its owner is a domain account the server cannot judge.
    param([bool]$IsReparsePoint, [string]$OwnerSid, [string[]]$TrustedSids, [bool]$IsRemote = $false)
    if ($IsReparsePoint) { return [pscustomobject]@{ Safe = $false; Reason = 'it is a junction or symbolic link' } }
    if (-not $IsRemote) {
        if (-not $OwnerSid) { return [pscustomobject]@{ Safe = $false; Reason = 'its owner could not be read' } }
        if (@($TrustedSids) -notcontains $OwnerSid) {
            return [pscustomobject]@{ Safe = $false; Reason = ('it is owned by ' + $OwnerSid + ', which is not SYSTEM, Administrators or the account running the assessment') }
        }
    }
    return [pscustomobject]@{ Safe = $true; Reason = '' }
}

function Get-OutputFolderFact {
    # The system side of Get-OutputFolderSafetyDecision: reads the folder.
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    $owner = ''
    try { $owner = [string](Get-Acl -LiteralPath $Path -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value } catch { Write-Swallowed $_ }
    $trusted = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464') + @($script:ExtraRestrictedSids)
    try { $trusted += [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value } catch { Write-Swallowed $_ }
    [pscustomobject]@{
        IsReparsePoint = [bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
        OwnerSid       = $owner
        TrustedSids    = @($trusted | Where-Object { $_ })
        IsRemote       = ($Path -like '\\*' -and $Path -notlike '\\?\*')
    }
}

function Initialize-OutputFolder {
    # Creates a folder for the script's own output. Only a folder created by
    # this run is restricted; an existing folder keeps its permissions (it may
    # be shared, e.g. C:\Temp) and the report says whether it is too open.
    # An existing folder that is a junction or is owned by an ordinary user is
    # refused (GHSA-38wc-349v-wg27): the run stops with a message.
    param([string]$Path, [bool]$Restrict = $RestrictOutputAcl)
    if (Test-Path -LiteralPath $Path -PathType Container) {
        $fact = Get-OutputFolderFact $Path
        $decision = Get-OutputFolderSafetyDecision $fact.IsReparsePoint $fact.OwnerSid $fact.TrustedSids $fact.IsRemote
        if (-not $decision.Safe) {
            throw ('The folder ' + $Path + ' already exists and is not used, because ' + $decision.Reason + '. Give -ReportDirectory a new folder name, or ask an administrator to remove the folder.')
        }
        return 'Existing'
    }
    if ($Restrict) {
        # Created with its access list in one call, so there is no moment
        # when the folder exists with inherited permissions (#139).
        try { New-RestrictedFolder $Path; return 'CreatedRestricted' }
        catch { Write-Swallowed $_ }
    }
    New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop | Out-Null
    if (-not $Restrict) { return 'Created' }
    try {
        Set-RestrictedFolderAcl $Path
        return 'CreatedRestricted'
    } catch {
        Write-AssessmentLog 'WARNING' 'ACL' ('Could not restrict ' + $Path + ': ' + $_.Exception.Message)
        return 'CreatedUnrestricted'
    }
}

function Test-SharingViolation {
    # Pure (#244): is this the HRESULT of a file that another process holds
    # open (ERROR_SHARING_VIOLATION 32, ERROR_LOCK_VIOLATION 33)?
    param([int]$HResult)
    $win32 = $HResult -band 0xFFFF
    return (($HResult -band 0x7FFF0000) -eq 0x00070000 -and ($win32 -eq 32 -or $win32 -eq 33))
}

function Enter-RunLock {
    # One run per server and report folder (#244): two runs at once overwrite
    # the log and collide on the .writing files. The lock is an open handle,
    # never "the file exists": a run that is killed (an SA job timeout) releases
    # it with the process, so a leftover file blocks nobody. Returns the
    # handle, or $null when another run holds it. Any other failure throws.
    param([string]$Path)
    try {
        return [IO.File]::Open($Path, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    } catch [System.IO.IOException] {
        if (Test-SharingViolation $_.Exception.HResult) { return $null }
        throw
    }
}

function Exit-RunLock {
    param($Handle)
    if ($Handle) { try { $Handle.Dispose() } catch { Write-Swallowed $_ } }
}

function Initialize-EvidenceFolder {
    # The topic folder for an evidence copy (#198), created with the same
    # restricted access as the report folder. The evidence root gets a
    # README that says what is there and that it is unredacted (best effort).
    param([Parameter(Mandatory=$true)][ValidateSet('Policy','IIS','Network','Printers')][string]$Topic)
    $folder = Get-EvidenceFolderPath $EvidenceRoot $Topic $PolicyEvidenceRoot
    if ($Topic -ne 'Policy' -or -not $PolicyEvidenceRoot) {
        $null = Initialize-OutputFolder $EvidenceRoot
        $readme = Join-Path $EvidenceRoot 'README.txt'
        if (-not (Test-Path -LiteralPath $readme)) {
            try { [IO.File]::WriteAllText($readme, (Get-EvidenceReadmeText)) } catch { Write-Swallowed $_ }
        }
    }
    $null = Initialize-OutputFolder $folder
    return $folder
}

function Read-ReAgentXml {
    # The WinRE configuration file; empty text when it cannot be read (#246).
    param([string]$Path = (Join-Path $env:windir 'System32\Recovery\ReAgent.xml'))
    $path = $Path
    try { if (Test-Path -LiteralPath $path -PathType Leaf) { return [string](Get-Content -LiteralPath $path -Raw -ErrorAction Stop) } }
    catch { Write-Swallowed $_ }
    return ''
}

function Get-GpResultXml {
    # Runs "gpresult /scope computer /x" into a temp file and returns the
    # XML text. Throws with gpresult's own message when it fails.
    $file = Join-Path ([IO.Path]::GetTempPath()) ('IPU-gpresult-' + [guid]::NewGuid().ToString('N') + '.xml')
    try {
        $r = Invoke-NativeCapture (Join-Path $env:windir 'System32\gpresult.exe') @('/scope','computer','/x',$file,'/f') 180
        if ($r.TimedOut) { throw 'gpresult did not finish within 3 minutes' }
        if (-not (Test-Path -LiteralPath $file)) { throw ('gpresult wrote no result (exit ' + $r.ExitCode + '): ' + (@($r.Lines) -join ' ')) }
        return [IO.File]::ReadAllText($file)
    } finally {
        # SilentlyContinue: Clean-up of our own temp file; a leftover file is harmless.
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
    }
}

function Get-GpoListRegistryEntry {
    # The GPOs that applied at the last machine policy refresh, as recorded
    # by the Group Policy service (#160). Readable as SYSTEM when gpresult
    # says the computer "does not have RSoP data". Read-only.
    $root = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\GPO-List'
    $list = @()
    # The subkeys are numbered in hexadecimal (0..9, a, b, ...); [int]'a'
    # failed and, inside a check, stopped the whole read (#223).
    foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction Stop | Sort-Object { ConvertFrom-GpoListKeyName ([string]$_.PSChildName) })) {
        # SilentlyContinue: A GPO-List subkey without values is skipped; the list itself is read with Stop above.
        $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        if ($p) { $list += [pscustomobject]@{ DisplayName = [string]$p.DisplayName; GPOName = [string]$p.GPOName; Link = [string]$p.Link } }
    }
    return ,$list
}

function ConvertFrom-GpoListEntry {
    # Pure (#160): registry GPO-List entries -> the same shape as
    # ConvertFrom-GpResultXml. Only applied GPOs are recorded there, without
    # filter names; WMI filters are still looked up in AD by GUID.
    param([object[]]$Entries)
    $gpos = @()
    foreach ($e in @($Entries)) {
        if (-not $e.DisplayName) { continue }
        $link = [string]$e.Link
        if ($link -match '^LDAP://(.+)$') { $link = ConvertTo-AdLocation ('CN=x,' + $Matches[1]) }
        $guid = [string]$e.GPOName
        if ($guid -and $guid -notmatch '^\{') { $guid = '' }
        $gpos += [pscustomobject]@{ Name = [string]$e.DisplayName; Guid = $guid; Applied = $true; Reason = ''; Links = @($link | Where-Object { $_ }); FilterName = '' }
    }
    return [pscustomobject]@{ Domain = ''; Site = ''; Gpos = $gpos; Groups = @() }
}

function Get-AdComputerGroup {
    # The computer object's security groups from AD, nested groups included
    # (tokenGroups), read as the computer account itself - no RSAT needed.
    $searcher = New-Object System.DirectoryServices.DirectorySearcher
    $searcher.Filter = '(&(objectCategory=computer)(sAMAccountName=' + $env:COMPUTERNAME + '$))'
    $searcher.ClientTimeout = [TimeSpan]::FromSeconds(30)
    $hit = $searcher.FindOne()
    if (-not $hit) { throw ('Computer object ' + $env:COMPUTERNAME + '$ not found in AD') }
    $entry = $hit.GetDirectoryEntry()
    $entry.RefreshCache([string[]]@('tokenGroups'))
    $names = @()
    foreach ($bytes in @($entry.Properties['tokenGroups'])) {
        $sid = New-Object System.Security.Principal.SecurityIdentifier ([byte[]]$bytes), 0
        try { $names += $sid.Translate([System.Security.Principal.NTAccount]).Value } catch { $names += $sid.Value }
    }
    return ,@($names | Sort-Object -Unique)
}

function Get-AdComputerDn {
    # The computer object's distinguished name, read as the computer account.
    $searcher = New-Object System.DirectoryServices.DirectorySearcher
    $searcher.Filter = '(&(objectCategory=computer)(sAMAccountName=' + $env:COMPUTERNAME + '$))'
    $searcher.ClientTimeout = [TimeSpan]::FromSeconds(30)
    $null = $searcher.PropertiesToLoad.Add('distinguishedName')
    $hit = $searcher.FindOne()
    if (-not $hit) { throw ('Computer object ' + $env:COMPUTERNAME + '$ not found in AD') }
    return [string]$hit.Properties['distinguishedname'][0]
}

function ConvertTo-AdLocation {
    # Pure (#99): "CN=SRV01,OU=Web,OU=Servers,DC=corp,DC=example,DC=test" ->
    # "corp.example.test/Servers/Web" (the way AD tools show the OU path).
    # Commas escaped with a backslash inside a name are kept.
    param([string]$DistinguishedName)
    if (-not $DistinguishedName) { return '' }
    $parts = [regex]::Split($DistinguishedName, '(?<!\\),')
    $dc = @(); $ou = @()
    foreach ($p in $parts) {
        if ($p -match '^\s*DC=(.+)$') { $dc += $Matches[1] }
        elseif ($p -match '^\s*(OU|CN)=(.+)$') { $ou += ($Matches[2] -replace '\\,', ',') }
    }
    if ($ou.Count -gt 0) { $ou = $ou[1..($ou.Count - 1)] }   # drop the computer's own CN
    [array]::Reverse($ou)
    return ((@(($dc -join '.')) + @($ou)) -join '/')
}

function Get-WmiFilterQuery {
    # WMI filter name and queries for the given GPO GUIDs, from AD.
    # Returns GUID -> @{ Name; Queries }; GPOs without a filter are absent.
    param([string[]]$GpoGuids)
    $result = @{}
    $root = New-Object System.DirectoryServices.DirectoryEntry('LDAP://RootDSE')
    $nc = [string]$root.Properties['defaultNamingContext'][0]
    foreach ($guid in @($GpoGuids | Where-Object { $_ } | Sort-Object -Unique)) {
        $s = New-Object System.DirectoryServices.DirectorySearcher([ADSI]('LDAP://CN=Policies,CN=System,' + $nc))
        $s.ClientTimeout = [TimeSpan]::FromSeconds(30); $s.ServerTimeLimit = [TimeSpan]::FromSeconds(30)
        $s.Filter = '(&(objectClass=groupPolicyContainer)(cn=' + $guid + '))'
        $null = $s.PropertiesToLoad.Add('gPCWQLFilter')
        $gpo = $s.FindOne()
        if (-not $gpo -or $gpo.Properties['gpcwqlfilter'].Count -eq 0) { continue }
        $link = [string]$gpo.Properties['gpcwqlfilter'][0]
        $m = [regex]::Match($link, '\{[0-9A-Fa-f-]{36}\}')
        if (-not $m.Success) { continue }
        $f = New-Object System.DirectoryServices.DirectorySearcher([ADSI]('LDAP://CN=SOM,CN=WMIPolicy,CN=System,' + $nc))
        $f.ClientTimeout = [TimeSpan]::FromSeconds(30); $f.ServerTimeLimit = [TimeSpan]::FromSeconds(30)
        $f.Filter = '(&(objectClass=msWMI-Som)(msWMI-ID=' + $m.Value + '))'
        foreach ($p in 'msWMI-Name','msWMI-Parm2') { $null = $f.PropertiesToLoad.Add($p) }
        $hit = $f.FindOne()
        if (-not $hit) { continue }
        $result[$guid] = @{ Name = [string]$hit.Properties['mswmi-name'][0]; Queries = (ConvertFrom-WmiFilterParm ([string]$hit.Properties['mswmi-parm2'][0])) }
    }
    return $result
}

function Get-GroupPolicyLastApplied {
    # Last time the computer's Group Policy core processing ran, from the
    # registry (FILETIME as two DWORDs). $null when not recorded.
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\Extension-List\{00000000-0000-0000-0000-000000000000}'
    $hi = Get-RegistryValueSafe $key 'EndTimeHi'
    $lo = Get-RegistryValueSafe $key 'EndTimeLo'
    if (-not $hi.Exists -or -not $lo.Exists) { return $null }
    return (ConvertFrom-FileTimeValue $hi.Value $lo.Value)
}

function New-ZipFromFolder {
    # Zips a folder with .NET 4.5 (System.IO.Compression.FileSystem), which
    # Windows PowerShell 4.0 does not load by default. The type is resolved
    # after Add-Type, so a missing assembly is a clear error (#94).
    param([Parameter(Mandatory=$true)][string]$Folder, [Parameter(Mandatory=$true)][string]$ZipPath)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zipType = 'System.IO.Compression.ZipFile' -as [type]
    $level = 'System.IO.Compression.CompressionLevel' -as [type]
    if (-not $zipType -or -not $level) { throw '.NET Framework 4.5 or later is needed to create ZIP files.' }
    $zipType::CreateFromDirectory($Folder, $ZipPath, $level::Optimal, $false)
}

function Save-IISConfigEvidence {
    # Copies the IIS configuration files into a new, restricted evidence
    # folder and zips it (#76). Read-only for IIS: nothing under inetsrv is
    # written. applicationHost.config can hold encrypted secrets, so the
    # folder gets the same SYSTEM/Administrators-only access as the other
    # evidence. Throws when nothing could be copied.
    param(
        [Parameter(Mandatory=$true)][string]$Destination,
        [string]$SourceFolder = (Join-Path $env:windir 'System32\inetsrv\config'),
        [bool]$Zip = $true
    )
    $files = @(Get-ChildItem -LiteralPath $SourceFolder -Filter '*.config' -File -ErrorAction Stop)
    if ($files.Count -eq 0) { throw ('No .config files found in ' + $SourceFolder) }
    $null = Initialize-OutputFolder $Destination
    foreach ($f in $files) { Copy-Item -LiteralPath $f.FullName -Destination $Destination -Force -ErrorAction Stop }
    $hash = ''
    $appHost = Join-Path $Destination 'applicationHost.config'
    if (Test-Path -LiteralPath $appHost) {
        try { $hash = (Get-FileHash -LiteralPath $appHost -Algorithm SHA256 -ErrorAction Stop).Hash } catch { Write-Swallowed $_ }
    }
    # Shared configuration: redirection.config points to the real files.
    $shared = ''
    $redirection = Join-Path $Destination 'redirection.config'
    if (Test-Path -LiteralPath $redirection) {
        try {
            [xml]$doc = [IO.File]::ReadAllText($redirection)
            $node = $doc.SelectSingleNode('//configurationRedirection')
            if ($node -and [string]$node.GetAttribute('enabled') -eq 'true') { $shared = [string]$node.GetAttribute('path') }
        } catch { Write-Swallowed $_ }
    }
    $location = $Destination
    if ($Zip) {
        $zipPath = $Destination + '.zip'
        if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
        New-ZipFromFolder $Destination $zipPath
        $location = $zipPath
    }
    return [pscustomobject]@{ Location = $location; Folder = $Destination; Files = @($files | ForEach-Object { $_.Name } | Sort-Object); ApplicationHostSha256 = $hash; SharedConfigPath = $shared }
}

function Save-NetworkEvidence {
    # Saves the output of read-only network commands into a new, restricted
    # evidence folder (#149): what the network team needs to put the IP
    # configuration back by hand if the upgrade resets an adapter. Never
    # redacted and never part of the report, so it gets the same
    # SYSTEM/Administrators-only access as the other evidence. Every command
    # has a timeout; one that fails is listed in Failed. Throws when nothing
    # could be saved.
    param(
        [Parameter(Mandatory=$true)][string]$Destination,
        [bool]$Zip = $true,
        [int]$TimeoutSeconds = 60,
        [string]$HostsPath = (Join-Path $env:windir 'System32\drivers\etc\hosts')
    )
    $sys = Join-Path $env:windir 'System32'
    $commands = @(
        @{ File = 'ipconfig-all.txt';           Exe = (Join-Path $sys 'ipconfig.exe'); Args = @('/all') },
        @{ File = 'route-print.txt';            Exe = (Join-Path $sys 'route.exe');    Args = @('print') },
        @{ File = 'netsh-ipv4-show-config.txt'; Exe = (Join-Path $sys 'netsh.exe');    Args = @('interface', 'ipv4', 'show', 'config') },
        @{ File = 'netsh-interface-dump.txt';   Exe = (Join-Path $sys 'netsh.exe');    Args = @('-c', 'interface', 'dump') }
    )
    # The evidence root first, so a root created by this run is restricted too.
    $null = Initialize-OutputFolder (Split-Path -Parent $Destination)
    $null = Initialize-OutputFolder $Destination
    $utf8 = New-Object System.Text.UTF8Encoding($true)
    $saved = @(); $failed = @()
    foreach ($c in $commands) {
        $label = [IO.Path]::GetFileNameWithoutExtension($c.Exe) + ' ' + ($c.Args -join ' ')
        $r = Invoke-NativeCapture $c.Exe $c.Args $TimeoutSeconds
        if ($r.Error) { $failed += ($label + ': ' + $r.Error); continue }
        if ($r.TimedOut) { $failed += ($label + ': no answer within ' + $TimeoutSeconds + ' seconds'); continue }
        if ($r.ExitCode -ne 0 -or -not [string]$r.Output) { $failed += ($label + ': exit code ' + $r.ExitCode + ', no output'); continue }
        $text = '# ' + $label + "`r`n# " + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + "`r`n`r`n" + ([string]$r.Output -replace '\r?\n', "`r`n") + "`r`n"
        [IO.File]::WriteAllText((Join-Path $Destination $c.File), $text, $utf8)
        $saved += $c.File
    }
    # Advanced adapter properties (offloads, jumbo frames, VLAN) are not in
    # the netsh dump; the NetAdapter module is optional (#94).
    if (Test-CommandAvailable 'Get-NetAdapterAdvancedProperty') {
        try {
            $props = @(Get-NetAdapterAdvancedProperty -ErrorAction Stop | Sort-Object Name, DisplayName)
            $text = ($props | Format-Table Name, DisplayName, DisplayValue, RegistryKeyword -AutoSize | Out-String -Width 300)
            [IO.File]::WriteAllText((Join-Path $Destination 'adapter-advanced-properties.txt'), $text, $utf8)
            $saved += 'adapter-advanced-properties.txt'
        } catch { $failed += ('Get-NetAdapterAdvancedProperty: ' + $_.Exception.Message) }
    }
    # The hosts file (#412): a plain copy with its SHA-256, so the entries can
    # be put back by hand. A server without a hosts file has nothing to copy.
    $hostsSha = ''
    if (Test-Path -LiteralPath $HostsPath -PathType Leaf) {
        $hostsCopy = Join-Path $Destination 'hosts.txt'
        try {
            Copy-Item -LiteralPath $HostsPath -Destination $hostsCopy -Force -ErrorAction Stop
            $saved += 'hosts.txt'
            try { $hostsSha = (Get-FileHash -LiteralPath $hostsCopy -Algorithm SHA256 -ErrorAction Stop).Hash } catch { $failed += ('hosts.txt SHA-256: ' + $_.Exception.Message) }
        } catch { $failed += ('hosts file: ' + $_.Exception.Message) }
    }
    if ($saved.Count -eq 0) { throw ('No network command output could be saved: ' + ($failed -join '; ')) }
    $location = $Destination
    if ($Zip) {
        $zipPath = $Destination + '.zip'
        if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
        New-ZipFromFolder $Destination $zipPath
        $location = $zipPath
    }
    return [pscustomobject]@{ Location = $location; Folder = $Destination; Files = $saved; Failed = $failed; HostsSha256 = $hostsSha }
}

# Print servers (#148): read-only helpers for the printers and printbackup
# checks. Defined here (script scope), not inside Register-AssessmentCheck.
function Get-FileCompanyName {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    try { return [string]([Diagnostics.FileVersionInfo]::GetVersionInfo($Path).CompanyName) } catch { return '' }
}

function Get-PrintMonitorInventory {
    # Port monitors and print processors registered with the spooler, with
    # the company name of their DLL (registry and file version reads only).
    $sys = Join-Path $env:windir 'System32'
    $items = @()
    $monitors = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Monitors'
    foreach ($k in @(Get-ChildItem -LiteralPath $monitors -ErrorAction Stop)) {
        # SilentlyContinue: A monitor without a Driver value is still listed, with an empty driver.
        $drv = [string](Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue).Driver
        $path = $(if ($drv -and [IO.Path]::IsPathRooted($drv)) { $drv } elseif ($drv) { Join-Path $sys $drv } else { '' })
        $items += [pscustomobject]@{ Type = 'PortMonitor'; Name = [string]$k.PSChildName; Driver = $drv; Company = (Get-FileCompanyName $path) }
    }
    $processors = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Print Processors'
    # SilentlyContinue: No x64 print processors key means none are registered (absence is normal).
    foreach ($k in @(Get-ChildItem -LiteralPath $processors -ErrorAction SilentlyContinue)) {
        # SilentlyContinue: A processor without a Driver value is still listed, with an empty driver.
        $drv = [string](Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue).Driver
        $path = $(if ($drv -and [IO.Path]::IsPathRooted($drv)) { $drv } elseif ($drv) { Join-Path $sys ('spool\prtprocs\x64\' + $drv) } else { '' })
        $items += [pscustomobject]@{ Type = 'PrintProcessor'; Name = [string]$k.PSChildName; Driver = $drv; Company = (Get-FileCompanyName $path) }
    }
    return ,$items
}

function Get-PrintDriverStoreSize {
    # Size of spool\drivers, every architecture: the PrintBrm export holds
    # every driver package, so this is the estimate for the backup.
    $root = Join-Path $env:windir 'System32\spool\drivers'
    $sum = [long]0
    # SilentlyContinue: An estimate for the free-space check: an unreadable file only lowers it.
    foreach ($f in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction SilentlyContinue)) { $sum += [long]$f.Length }
    return $sum
}

function Get-PrinterInventory {
    # Printers, ports and drivers from the PrintManagement module, or from
    # CIM where the module is missing (#94). Returns plain records.
    $out = [pscustomobject]@{ Printers = @(); Ports = @(); Drivers = @(); Source = '' }
    if (Test-CommandAvailable 'Get-Printer') {
        $out.Source = 'Get-Printer, Get-PrinterPort, Get-PrinterDriver'
        $out.Printers = @(Get-Printer -ErrorAction Stop | Where-Object { [string]$_.Type -ne 'Connection' } | ForEach-Object {
            [pscustomobject]@{ Name = [string]$_.Name; ShareName = [string]$_.ShareName; Shared = [bool]$_.Shared; Published = [bool]$_.Published; DriverName = [string]$_.DriverName; PortName = [string]$_.PortName }
        })
        $out.Ports = @(Get-PrinterPort -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Name = [string]$_.Name; Description = [string]$_.Description; Monitor = [string]$_.PortMonitor; Address = [string]$_.PrinterHostAddress; PortNumber = [string]$_.PortNumber; Protocol = [string]$_.Protocol; Queue = [string]$_.LprQueueName }
        })
        $out.Drivers = @(Get-PrinterDriver -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Name = [string]$_.Name; Environment = [string]$_.PrinterEnvironment; Major = [string]$_.MajorVersion; Manufacturer = [string]$_.Manufacturer }
        })
        return $out
    }
    $out.Source = 'Win32_Printer, Win32_TCPIPPrinterPort, Win32_PrinterDriver'
    $out.Printers = @(Get-CimRequired 'Win32_Printer' 'Local=True' | ForEach-Object {
        [pscustomobject]@{ Name = [string]$_.Name; ShareName = [string]$_.ShareName; Shared = [bool]$_.Shared; Published = [bool]$_.Published; DriverName = [string]$_.DriverName; PortName = [string]$_.PortName }
    })
    $out.Ports = @(Get-CimSafe 'Win32_TCPIPPrinterPort' | ForEach-Object {
        [pscustomobject]@{ Name = [string]$_.Name; Description = 'Standard TCP/IP Port'; Monitor = 'TCPMON.DLL'; Address = [string]$_.HostAddress; PortNumber = [string]$_.PortNumber; Protocol = [string]$_.Protocol; Queue = [string]$_.Queue }
    })
    # Win32_PrinterDriver.Name is "<driver>,<version>,<environment>".
    $out.Drivers = @(Get-CimSafe 'Win32_PrinterDriver' | ForEach-Object {
        $p = @(([string]$_.Name) -split ',')
        [pscustomobject]@{ Name = $p[0]; Environment = $(if ($p.Count -gt 2) { $p[2] } else { [string]$_.SupportedPlatform }); Major = $(if ($p.Count -gt 1) { $p[1] } else { [string]$_.Version }); Manufacturer = '' }
    })
    return $out
}

# Optional PowerShell modules and the checks that need them (#94). A missing
# module does not stop the run; the affected checks report it.
$script:OptionalModules = [ordered]@{
    ServerManager  = 'roles and features (baseline, workloads, IIS, RDS, clustering)'
    Storage        = 'storage (disks, partitions, volumes)'
    NetAdapter     = 'network adapters and teaming'
    NetTCPIP       = 'listening ports, routes and IP configuration'
    ScheduledTasks = 'scheduled tasks'
    Dism           = 'Setup compatibility scan (image selection)'
    SmbShare       = 'file shares'
}

function Get-PrerequisiteDecision {
    # Pure (#94): what is missing for a reliable run, in words an operator can
    # act on. Required items stop the run before anything is collected;
    # optional items only reduce what some checks can see.
    param(
        [Version]$PowerShellVersion,
        [int]$DotNetRelease,
        [bool]$IsElevated,
        [string[]]$MissingModules = @(),
        [hashtable]$ModuleUse = $script:OptionalModules
    )
    $required = @()
    if ($null -eq $PowerShellVersion -or $PowerShellVersion.Major -lt 4) {
        $required += ('Windows PowerShell 4.0 or later (found ' + $(if ($PowerShellVersion) { $PowerShellVersion.ToString() } else { 'unknown' }) + '). Install Windows Management Framework 4.0 or later (5.1 recommended) and run again.')
    }
    if ($DotNetRelease -lt 378389) {
        $found = 'not found'; if ($DotNetRelease -gt 0) { $found = 'release ' + $DotNetRelease }
        $required += ('.NET Framework 4.5 or later (' + $found + '). Install .NET Framework 4.8 and run again.')
    }
    if (-not $IsElevated) {
        $required += 'Administrator rights. Run the script elevated (Run as administrator), or as SYSTEM through OpenText SA.'
    }
    $optional = @()
    foreach ($m in @($MissingModules | Where-Object { $_ })) {
        $use = $ModuleUse[$m]; if (-not $use) { $use = 'some checks' }
        $optional += ('PowerShell module ' + $m + ' is not available: ' + $use + ' cannot be fully assessed.')
    }
    return [pscustomobject]@{ CanRun = ($required.Count -eq 0); Required = $required; Optional = $optional }
}

function Get-PrerequisiteState {
    # Reads what Get-PrerequisiteDecision needs. Never throws.
    $release = 0
    try {
        $v = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -Name Release -ErrorAction Stop
        $release = [int]$v.Release
    } catch { Write-Swallowed $_ }
    $elevated = $false
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        $elevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or $identity.IsSystem
    } catch { Write-Swallowed $_ }
    $missing = @()
    foreach ($m in @($script:OptionalModules.Keys)) {
        # SilentlyContinue: Not found is the answer we want here: the module is reported as missing.
        if (-not (Get-Module -ListAvailable -Name $m -ErrorAction SilentlyContinue)) { $missing += $m }
    }
    return [pscustomobject]@{ PowerShellVersion = $PSVersionTable.PSVersion; DotNetRelease = $release; IsElevated = $elevated; MissingModules = $missing }
}

function Get-BroadFolderReader {
    # Returns the broad groups (Everyone, Authenticated Users, Users) that are
    # allowed to read the folder. Empty when the ACL cannot be read.
    param([string]$Path)
    $broad = @{ 'S-1-1-0' = 'Everyone'; 'S-1-5-11' = 'Authenticated Users'; 'S-1-5-32-545' = 'Users' }
    $found = @()
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        foreach ($rule in @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))) {
            $sid = [string]$rule.IdentityReference
            if ($broad.ContainsKey($sid) -and [string]$rule.AccessControlType -eq 'Allow' -and ([int]$rule.FileSystemRights -band [int][System.Security.AccessControl.FileSystemRights]::ReadData)) {
                if ($found -notcontains $broad[$sid]) { $found += $broad[$sid] }
            }
        }
    } catch { Write-Swallowed $_ }
    return $found
}

function Test-CommandAvailable {
    # True when a cmdlet or function exists on this server. One place, so
    # tests can simulate servers with and without optional modules.
    param([string]$Name)
    # SilentlyContinue: A presence test: not found means not available.
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function ConvertTo-SystemDrive {
    # Pure (#258): 'C:' form of a system drive value ('d:', 'D:\'); 'C:' when
    # the value is empty or not a drive letter.
    param([string]$Value)
    if ([string]$Value -match '^\s*([A-Za-z]):') { return ($Matches[1].ToUpperInvariant() + ':') }
    return 'C:'
}

function Get-SystemDrive {
    # The drive Windows is installed on (#258). Nearly always C:, but not by rule.
    return (ConvertTo-SystemDrive $env:SystemDrive)
}

function Read-PnpSignedDriver {
    # Win32_PnPSignedDriver is a slow provider (#258, SE-30): the platform and
    # drivers checks read it once and share the list ($script:Data.PnpDrivers).
    # A failed read is kept with its error, so each check can say so.
    $items = @(); $failure = ''
    try { $items = @(Get-CimRequired 'Win32_PnPSignedDriver') } catch { $failure = $_.Exception.Message; Write-Swallowed $_ }
    return [pscustomobject]@{ Items = $items; Error = $failure }
}

function Get-FirmwareModeDecision {
    # Pure (#258, SE-29): UEFI or legacy BIOS. PEFirmwareType under
    # HKLM\SYSTEM\CurrentControlSet\Control is written by Windows at boot
    # (1 = BIOS, 2 = UEFI; Windows 8 / Server 2012 and newer). The SecureBoot
    # State key is only a hint: it is there on most UEFI systems, but its
    # absence proves nothing and it can exist on legacy BIOS.
    # Mode is UEFI, BIOS or Unknown.
    param($PeFirmwareType, [bool]$SecureBootKeyPresent)
    $type = 0
    if ($null -ne $PeFirmwareType -and [string]$PeFirmwareType -match '^\s*\d+\s*$') { $type = [int]$PeFirmwareType }
    if ($type -eq 2) { return [pscustomobject]@{ Mode = 'UEFI'; Text = 'UEFI'; Source = 'PEFirmwareType registry value' } }
    if ($type -eq 1) { return [pscustomobject]@{ Mode = 'BIOS'; Text = 'Legacy BIOS'; Source = 'PEFirmwareType registry value' } }
    if ($SecureBootKeyPresent) { return [pscustomobject]@{ Mode = 'UEFI'; Text = 'UEFI (likely: the Secure Boot state key exists; PEFirmwareType was not readable)'; Source = 'SecureBoot registry presence' } }
    return [pscustomobject]@{ Mode = 'Unknown'; Text = 'Not determined (PEFirmwareType was not readable)'; Source = 'PEFirmwareType registry value' }
}

function Get-FirmwareMode {
    # Reads the two registry facts and decides (#258).
    $pe = Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control' 'PEFirmwareType'
    $value = $null; if ($pe.Exists) { $value = $pe.Value }
    return (Get-FirmwareModeDecision $value ([bool](Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State')))
}

function Get-RegistryValueSafe {
    param([string]$Path, [string]$Name)
    $result = New-Object PSObject -Property @{ Exists=$false; Value=$null }
    try {
        if (Test-Path -LiteralPath $Path) {
            $item = Get-ItemProperty -LiteralPath $Path -ErrorAction Stop
            if ($item.PSObject.Properties[$Name]) {
                $result.Exists = $true
                $result.Value = $item.$Name
            }
        }
    } catch { Write-Swallowed $_ }
    return $result
}

$script:CimOperationTimeoutSec = 120

function Invoke-WithTimeout {
    # Runs a self-contained script block in its own runspace and gives up
    # after TimeoutSec: for .NET calls that have no timeout of their own
    # (for example Domain.GetComputerDomain on an unreachable DC, #241). The
    # block cannot see the script's variables or functions; it returns data,
    # not live objects. A timeout or an error inside is thrown.
    param([scriptblock]$ScriptBlock, [int]$TimeoutSec = 30)
    $ps = [powershell]::Create()
    [void]$ps.AddScript($ScriptBlock.ToString())
    $handle = $ps.BeginInvoke()
    if (-not $handle.AsyncWaitHandle.WaitOne($TimeoutSec * 1000)) {
        [void]$ps.BeginStop($null, $null)
        throw ('Timed out after ' + $TimeoutSec + ' seconds')
    }
    try {
        $out = $ps.EndInvoke($handle)
        if ($ps.Streams.Error.Count -gt 0) { throw $ps.Streams.Error[0].Exception }
        return $out
    } finally { $ps.Dispose() }
}

function Get-CimRequired {
    # Essential CIM query: a failure throws, so the calling check is reported
    # as "did not complete" instead of looking clean. CIM cmdlets exist from
    # PowerShell 3.0; a local query needs no WinRM.
    param([string]$Class, [string]$Filter = '', [string]$Namespace = 'root\cimv2')
    # A hung provider must not stall the run until SA's job timeout (#241).
    $p = @{ ClassName=$Class; Namespace=$Namespace; ErrorAction='Stop'; OperationTimeoutSec=$script:CimOperationTimeoutSec }
    if ($Filter) { $p.Filter = $Filter }
    return @(Get-CimInstance @p)
}

function Get-CimSafe {
    # Optional CIM query: a failure returns nothing and is logged.
    param([string]$Class, [string]$Filter = '', [string]$Namespace = 'root\cimv2')
    try { return @(Get-CimRequired $Class $Filter $Namespace) } catch { Write-Swallowed $_; return @() }
}

function ConvertTo-DateTimeValue {
    # Pure: CIM returns [datetime]; WMI-era data and some providers return
    # DMTF strings (20260929011022.500000+120) or plain date text. Returns
    # $null when the value cannot be read as a date.
    param([object]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return $Value }
    $text = [string]$Value
    if (-not $text) { return $null }
    if ($text -match '^\d{14}\.\d{6}[+-]\d{3}$') {
        try { return [Management.ManagementDateTimeConverter]::ToDateTime($text) } catch { Write-Swallowed $_ }
    }
    if ($text -match '^\d{8}$') {
        $parsed = [datetime]::MinValue
        if ([datetime]::TryParseExact($text, 'yyyyMMdd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$parsed)) { return $parsed }
    }
    $any = [datetime]::MinValue
    if ([datetime]::TryParse($text, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$any)) { return $any }
    return $null
}

function ConvertFrom-NativeByteArray {
    # Native tools write either UTF-16LE (sfc.exe, secedit) or the OEM code
    # page (dism.exe, netsh, vssadmin). Detect which and strip control chars.
    param([byte[]]$Bytes, [int]$CodePage = 0)
    if ($null -eq $Bytes -or $Bytes.Length -eq 0) { return '' }
    $text = ''
    $isUnicode = $false
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) { $isUnicode = $true }
    else {
        $sample = [Math]::Min($Bytes.Length, 512)
        $oddPositions = 0; $oddZeros = 0
        for ($i = 1; $i -lt $sample; $i += 2) { $oddPositions++; if ($Bytes[$i] -eq 0) { $oddZeros++ } }
        if ($oddPositions -gt 0 -and ($oddZeros / $oddPositions) -gt 0.3) { $isUnicode = $true }
    }
    if ($isUnicode) { $text = [Text.Encoding]::Unicode.GetString($Bytes) }
    else {
        $encoding = $null
        # The tools write the OEM code page of the system (the installed language), not of the account that runs the script (#246).
        if ($CodePage -le 0) { $CodePage = [Globalization.CultureInfo]::InstalledUICulture.TextInfo.OEMCodePage }
        try { $encoding = [Text.Encoding]::GetEncoding($CodePage) } catch { Write-Swallowed $_ }
        if ($null -eq $encoding) { $encoding = New-Object System.Text.UTF8Encoding($false) }
        $text = $encoding.GetString($Bytes)
    }
    $text = $text.TrimStart([char]0xFEFF)
    return ($text -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]','')
}

function ConvertTo-NativeArgument {
    # Pure: one argument -> its text on a Windows command line, following the
    # rules CommandLineToArgvW reads back (#136). A plain argument is left
    # alone; one with white space or a quote is wrapped in quotes, with each
    # embedded quote escaped and the backslashes in front of a quote (or of
    # the closing quote) doubled, so C:\Install Media\ does not swallow the
    # closing quote. An argument the caller already wrapped in quotes, with
    # none inside, is kept as it is.
    param([AllowEmptyString()][string]$Argument)
    if ($Argument.Length -eq 0) { return '""' }
    if ($Argument -match '^"[^"]*"$') { return $Argument }
    if ($Argument -notmatch '[\s"]') { return $Argument }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $backslashes = 0
    foreach ($ch in $Argument.ToCharArray()) {
        if ($ch -eq [char]'\') { $backslashes++; continue }
        if ($ch -eq [char]'"') {
            [void]$sb.Append('\', ($backslashes * 2 + 1)).Append('"')
        } else {
            [void]$sb.Append('\', $backslashes).Append($ch)
        }
        $backslashes = 0
    }
    [void]$sb.Append('\', ($backslashes * 2)).Append('"')
    return $sb.ToString()
}

function Invoke-NativeCapture {
    # Runs a native command with a timeout and captured output. Used for every
    # external tool so that stderr output never becomes a terminating
    # PowerShell error and a hung tool cannot stall the whole assessment.
    # The process is started through System.Diagnostics.Process (not
    # Start-Process -PassThru), so the exit code is available even when the
    # tool exits at once (#66). Output is read as raw bytes in the background
    # and decoded by ConvertFrom-NativeByteArray (sfc.exe writes UTF-16).
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [int]$TimeoutSeconds = 120,
        # Environment variables for the child process only (#260): PrintBrm
        # stages its export in %TEMP%, and that must be a folder of this run.
        [hashtable]$Environment = @{}
    )
    $result = [pscustomobject]@{ ExitCode=$null; Output=''; Lines=@(); TimedOut=$false; StillRunning=$false; Error='' }
    $process = $null
    try {
        $quoted = @($ArgumentList | ForEach-Object { ConvertTo-NativeArgument $_ })
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FilePath
        $psi.Arguments = ($quoted -join ' ')
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        foreach ($name in @($Environment.Keys)) { $psi.EnvironmentVariables[[string]$name] = [string]$Environment[$name] }
        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $psi
        $null = $process.Start()
        $outBuffer = New-Object System.IO.MemoryStream
        $errBuffer = New-Object System.IO.MemoryStream
        $readers = [System.Threading.Tasks.Task[]]@(
            $process.StandardOutput.BaseStream.CopyToAsync($outBuffer),
            $process.StandardError.BaseStream.CopyToAsync($errBuffer)
        )
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $result.TimedOut = $true
            $kill = $null
            try { $kill = Invoke-NativeTreeKill $process.Id } catch { Write-Swallowed $_ }
            try { $null = $process.WaitForExit(15000) } catch { Write-Swallowed $_ }
            # The process state decides whether the stop worked (#244).
            $exited = $false
            try { $exited = [bool]$process.HasExited } catch { Write-Swallowed $_ }
            $killCode = $null
            if ($kill) { try { $killCode = $kill.ExitCode } catch { Write-Swallowed $_ } }
            $outcome = Get-NativeKillOutcome $exited $killCode
            $result.StillRunning = $outcome.StillRunning
            $level = 'INFO'; if ($outcome.StillRunning) { $level = 'WARNING' }
            Write-AssessmentLog $level 'KILL' ((Split-Path -Leaf $FilePath) + ' timed out; ' + $outcome.Text)
        } else {
            $process.WaitForExit()
            $result.ExitCode = $process.ExitCode
        }
        # A child process that outlives the tool can keep the pipes open;
        # never wait for it longer than 15 seconds.
        try { $null = [System.Threading.Tasks.Task]::WaitAll($readers, 15000) } catch { Write-Swallowed $_ }
        $chunks = @()
        foreach ($buffer in @($outBuffer,$errBuffer)) { $chunks += (ConvertFrom-NativeByteArray $buffer.ToArray()) }
        $result.Output = (($chunks | Where-Object { $_ }) -join "`n")
        $result.Lines = @($result.Output -split '\r?\n' | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ -ne '' })
    } catch {
        $result.Error = $_.Exception.Message
    } finally {
        if ($process) { try { $process.Dispose() } catch { Write-Swallowed $_ } }
    }
    return $result
}

function Invoke-NativeTreeKill {
    # Stops a process and its children with taskkill (#481). taskkill's own
    # output is captured and logged: started with Start-Process -NoNewWindow
    # it wrote "SUCCESS: ..." into the output of this script, ahead of the
    # result line Server Automation reads. It gets 15 seconds; its exit code
    # is read from the Process object (#66). Returns an object with ExitCode
    # ($null when taskkill did not start or did not end), or nothing.
    param([int]$ProcessId)
    $taskkill = Join-Path $env:windir 'System32\taskkill.exe'
    if (-not (Test-Path -LiteralPath $taskkill)) {
        # SilentlyContinue: The process may already have ended; Get-NativeKillOutcome checks what is left.
        Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
        return
    }
    $result = [pscustomobject]@{ ExitCode = $null }
    $kill = $null
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $taskkill
        $psi.Arguments = '/PID ' + [string]$ProcessId + ' /T /F'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $kill = New-Object System.Diagnostics.Process
        $kill.StartInfo = $psi
        $null = $kill.Start()
        $out = $kill.StandardOutput.ReadToEndAsync()
        $err = $kill.StandardError.ReadToEndAsync()
        if ($kill.WaitForExit(15000)) {
            $kill.WaitForExit()
            $result.ExitCode = $kill.ExitCode
        } else {
            Write-AssessmentLog 'WARNING' 'KILL' ('taskkill did not end within 15 seconds for process ' + $ProcessId)
            try { $kill.Kill() } catch { Write-Swallowed $_ }
        }
        $text = ''
        try { if ([System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($out, $err), 5000)) { $text = (([string]$out.Result) + ' ' + ([string]$err.Result)) } } catch { Write-Swallowed $_ }
        $text = ($text -replace '\s+', ' ').Trim()
        if ($text) { Write-AssessmentLog 'INFO' 'KILL' ('taskkill: ' + $text) }
    } catch {
        # A taskkill that cannot start is seen as a process that is still running (Get-NativeKillOutcome).
        Write-Swallowed $_
    } finally {
        if ($kill) { try { $kill.Dispose() } catch { Write-Swallowed $_ } }
    }
    return $result
}

# How many uninstall entries the last Get-InstalledApplication could not read.
$script:AppReadFailures = 0

function Get-InstalledApplication {
    # One key at a time (#386): a wildcard read stops at the first entry with
    # a value it cannot convert, and the rest of the list is lost without a
    # word. A failed entry is counted, and the baseline reports it.
    $items = @()
    $script:AppReadFailures = 0
    foreach ($path in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
        # SilentlyContinue: Wow6432Node is absent on 32-bit Windows (absence is normal).
        foreach ($key in @(Get-ChildItem -LiteralPath $path -ErrorAction SilentlyContinue)) {
            $entry = $null
            try { $entry = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction Stop } catch { $script:AppReadFailures++; Write-Swallowed $_; continue }
            if ($entry -and $entry.PSObject.Properties['DisplayName'] -and $entry.DisplayName -and -not ($entry.PSObject.Properties['SystemComponent'] -and $entry.SystemComponent)) {
                $items += [pscustomobject]@{
                    Name=[string]$entry.DisplayName; Version=[string]$entry.DisplayVersion
                    Publisher=[string]$entry.Publisher; InstallDate=[string]$entry.InstallDate
                }
            }
        }
    }
    return @($items | Sort-Object Name,Version -Unique)
}

function Get-FeatureState {
    param([string]$Name)
    if ($null -eq $script:Data.Features) { return $null }
    if ($script:Data.Features.ContainsKey($Name)) { return [bool]$script:Data.Features[$Name] }
    return $false
}

function ConvertTo-NormalizedThumbprint {
    param([object]$Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [byte[]]) { return (($Value | ForEach-Object { $_.ToString('X2') }) -join '') }
    return (([string]$Value) -replace '[^0-9A-Fa-f]','').ToUpperInvariant()
}

function Resolve-PolicyAccountName {
    param([string]$Account)
    if (-not $Account) { return '' }
    $clean = ($Account.Trim() -replace '^\*','')
    if ($clean -match '^S-\d-') {
        try {
            $sid = New-Object Security.Principal.SecurityIdentifier($clean)
            return $sid.Translate([Security.Principal.NTAccount]).Value + ' [' + $clean + ']'
        } catch { return $clean }
    }
    return $clean
}

function Get-LocalGroupMembersBySid {
    param([string]$Sid)
    $members = @()
    $group = @(Get-CimSafe 'Win32_Group' ("LocalAccount=True AND SID='" + $Sid + "'")) | Select-Object -First 1
    if ($group) {
        try {
            $adsi = [ADSI]('WinNT://' + $script:ComputerName + '/' + $group.Name + ',group')
            foreach ($member in @($adsi.psbase.Invoke('Members'))) {
                $name = $member.GetType().InvokeMember('Name','GetProperty',$null,$member,$null)
                $path = $member.GetType().InvokeMember('ADsPath','GetProperty',$null,$member,$null)
                $members += ($name + ' [' + $path + ']')
            }
        } catch { Write-Swallowed $_ }
    }
    return ,$members
}

function Read-FileTail {
    # Reads the last part of a log that another process may hold open.
    param([string]$Path, [int]$MaxBytes = 20MB)
    $lines = @()
    if (-not (Test-Path -LiteralPath $Path)) { return ,$lines }
    $stream = $null; $reader = $null
    try {
        $stream = New-Object IO.FileStream($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
        if ($stream.Length -gt $MaxBytes) { $null = $stream.Seek(-1 * $MaxBytes, [IO.SeekOrigin]::End) }
        $reader = New-Object IO.StreamReader($stream)
        $lines = @($reader.ReadToEnd() -split '\r?\n')
    } catch { Write-Swallowed $_ } finally {
        if ($reader) { $reader.Dispose() } elseif ($stream) { $stream.Dispose() }
    }
    return ,$lines
}

# SPECIAL servers (#152): read-only helpers used by the main flow and the
# special check. Defined here (script scope), not inside Register-AssessmentCheck.
function Get-SpecialServerState {
    # What decides SPECIAL (#152), read once after the baseline. Read-only.
    $clusSvc = @($script:Data.Services | Where-Object { $_.Name -eq 'ClusSvc' -and $_.StartMode -ne 'Disabled' }).Count -gt 0
    $clusterKey = [bool](Test-Path 'HKLM:\Cluster')
    $clusterFeature = (Resolve-ClusterFeatureState (Get-FeatureState 'Failover-Clustering') $clusSvc $clusterKey) -eq $true
    $role = 0; if ($script:Data.CS) { $role = [int]$script:Data.CS.DomainRole }
    return (Get-SpecialServerDecision $role $clusterFeature $clusSvc $clusterKey $BlockDomainControllerIPU)
}

function Get-SpecialServerFact {
    # The facts needed to choose a plan for a SPECIAL server (#152). Every
    # source is optional: a fact that cannot be read says so.
    param([string]$Kind)
    $facts = @()
    if ($Kind -eq 'Cluster') {
        if (-not (Test-CommandAvailable 'Get-Cluster')) { return ,@('Cluster cmdlets not available: read the cluster with Failover Cluster Manager.') }
        try {
            $c = Get-Cluster -ErrorAction Stop
            $facts += ('Cluster: ' + $c.Name)
            # Each fact is read on its own; one that cannot be read says so
            # instead of showing a count of 0 (#306).
            $nodes = $null; try { $nodes = @(Get-ClusterNode -ErrorAction Stop) } catch { Write-Swallowed $_ }
            $facts += $(if ($null -eq $nodes) { 'Nodes: not readable' } else { 'Nodes (' + $nodes.Count + '): ' + (@($nodes | ForEach-Object { [string]$_.Name + ' (' + $_.State + ')' }) -join ', ') })
            $groups = $null; try { $groups = @(Get-ClusterGroup -ErrorAction Stop | Where-Object { [string]$_.GroupType -notmatch '^(Cluster|AvailableStorage)$' }) } catch { Write-Swallowed $_ }
            if ($null -eq $groups) { $facts += 'Roles: not readable' }
            else {
                $types = @($groups | Group-Object { [string]$_.GroupType } | ForEach-Object { $_.Name + ' x' + $_.Count })
                $facts += ('Roles: ' + $(if ($types.Count) { $types -join ', ' } else { 'none' }))
            }
            $sql = $null; try { $sql = @(Get-ClusterResource -ErrorAction Stop | Where-Object { [string]$_.ResourceType -eq 'SQL Server' }) } catch { Write-Swallowed $_ }
            if ($null -eq $sql) { $facts += 'SQL Server failover cluster instances: not readable' }
            elseif ($sql.Count -gt 0) { $facts += ('SQL Server failover cluster instances: ' + $sql.Count) }
            $q = $null; $qRead = $true; try { $q = Get-ClusterQuorum -ErrorAction Stop } catch { $qRead = $false; Write-Swallowed $_ }
            if (-not $qRead) { $facts += 'Quorum: not readable' }
            elseif ($q) { $facts += ('Quorum: ' + $q.QuorumType + $(if ($q.QuorumResource) { ' (witness ' + $q.QuorumResource + ')' } else { '' })) }
            $csv = $null; try { $csv = @(Get-ClusterSharedVolume -ErrorAction Stop) } catch { Write-Swallowed $_ }
            $facts += $(if ($null -eq $csv) { 'Cluster Shared Volumes: not readable' } else { 'Cluster Shared Volumes: ' + $csv.Count })
            if (Test-CommandAvailable 'Get-ClusterStorageSpacesDirect') {
                try { $s2d = Get-ClusterStorageSpacesDirect -ErrorAction Stop; if ($s2d) { $facts += ('Storage Spaces Direct: ' + $s2d.State) } } catch { Write-Swallowed $_ }
            }
        } catch { $facts += ('Cluster details not readable: ' + $_.Exception.Message) }
    }
    if ($Kind -eq 'DomainController') {
        try {
            # No timeout of its own: run it bounded, as strings only (#241).
            $dcFacts = Invoke-WithTimeout -TimeoutSec 60 -ScriptBlock {
                $facts = @()
                $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()
                $me = $env:COMPUTERNAME
                $mine = @()
                foreach ($r in @(@('PDC emulator', $domain.PdcRoleOwner), @('RID master', $domain.RidRoleOwner), @('Infrastructure master', $domain.InfrastructureRoleOwner), @('Schema master', $domain.Forest.SchemaRoleOwner), @('Domain naming master', $domain.Forest.NamingRoleOwner))) {
                    if ($r[1] -and ([string]$r[1].Name -split '\.')[0] -ieq $me) { $mine += $r[0] }
                }
                $facts += ('FSMO roles on this server: ' + $(if ($mine.Count) { $mine -join ', ' } else { 'none' }))
                $dc = @($domain.DomainControllers | Where-Object { ([string]$_.Name -split '\.')[0] -ieq $me }) | Select-Object -First 1
                if ($dc) { $facts += ('Global catalog: ' + $(if ($dc.IsGlobalCatalog()) { 'yes' } else { 'no' })) }
                $facts += ('Domain controllers in the domain: ' + @($domain.DomainControllers).Count)
                $facts
            }
            $facts += @($dcFacts | ForEach-Object { [string]$_ })
        } catch { $facts += ('FSMO roles and global catalog not readable: ' + $_.Exception.Message) }
        $same = @(@(@('DNS','DNS Server'), @('DHCP','DHCP Server'), @('ADCS-Cert-Authority','Certification Authority')) | Where-Object { (Get-FeatureState $_[0]) -eq $true } | ForEach-Object { $_[1] })
        $facts += ('Other roles on this server: ' + $(if ($same.Count) { $same -join ', ' } else { 'none of DNS, DHCP, certificate services' }))
        $repadmin = Join-Path $env:windir 'System32\repadmin.exe'
        if (Test-Path -LiteralPath $repadmin) {
            $r = Invoke-NativeCapture $repadmin @('/replsummary') 120
            $errLines = @($r.Lines | Where-Object { $_ -match 'error|fail' -and $_ -notmatch '^\s*Source DSA|^\s*Destination DSA' })
            $facts += ('Replication summary (repadmin /replsummary): exit ' + $r.ExitCode + $(if ($errLines.Count) { ', lines with errors: ' + $errLines.Count } else { ', no error lines' }))
        } else { $facts += 'Replication summary: repadmin not found' }
    }
    return ,$facts
}
# ==============================================================================
# Check data (#360). The checks share $script:Data, and its Snapshot, as one
# bus: baseline fills the inventory, later checks read it, and the Post run
# compares the Snapshot lists. Which check writes which key used to exist only
# in the check text. This part says it once: the OWNER of a key is the one check
# (or, outside the checks, main / report / rules) that may write it. A test
# reads the check bodies and fails when a check writes a key it does not own,
# or when an owner no longer writes its key (tests/core/check-data.Tests.ps1).
# Readers are not listed: about 25 checks read baseline's keys.
# ==============================================================================

# Owners of $script:Data keys. Several owners: comma separated.
$script:CheckDataOwners = [ordered]@{
    # baseline: the inventory every other check reads
    OS = 'baseline'; CS = 'baseline'; BIOS = 'baseline'; CPU = 'baseline'; CV = 'baseline'
    Services = 'baseline'; Apps = 'baseline'; Features = 'baseline'
    FilterDrivers = 'baseline'; KernelDrivers = 'baseline'; DriverNames = 'baseline'
    Platform = 'baseline'; Snapshot = 'baseline'
    # upgradepath
    SourceRelease = 'upgradepath'; SourceSupport = 'upgradepath'; InstallLanguage = 'upgradepath'; RecommendedMedia = 'upgradepath'
    # the facts the report summary shows
    KmsEndpoint = 'licensing'; ActivationKind = 'licensing'; ActivationSummary = 'licensing'
    DomainRoleText = 'domain'; UacSummary = 'domain'
    AdLocation = 'grouppolicy'
    CSummary = 'storage'; CExtension = 'storage'; DataVolumeSummary = 'storage'; NetworkEvidence = 'network'; SqlSummary = 'sql'
    EndpointProducts = 'antivirus'
    # other checks
    PrintServer = 'printers'; PrintInventoryFailed = 'printers'; Special = 'special'; EolCandidates = 'eolcandidates'
    # the driver list, read once by whichever of the two runs first (#258)
    PnpDrivers = 'platform,drivers'
    RdpSummary = 'rdp'; DriveRedirection = 'rdp'; PolicyEvidence = 'rdp'; NlaState = 'rdp'
    # written outside the checks
    SpecialKind = 'main'; NlaBefore = 'report'; RedactLiterals = 'rules'
}

# Keys of $script:CheckDataOwners that nothing reads. A test checks that this
# stays true: the first read of one of them must update this list. Step 2 of
# #360 removed the six that were written and never read (IsClustered, Edition,
# ClusterName, IISConfigEvidence, PrintBackup, RedactionKey), so it is empty now.
$script:CheckDataUnused = @()

# Owners that are not checks.
$script:CheckDataNonCheckOwners = @('main', 'report', 'rules')

# The lists of $script:Data.Snapshot (#239, #306). Owner: the check that fills
# the list (baseline creates every list empty, then the owner fills it; Features
# is created only when the feature inventory was read, #361).
# Compare: 'Both' = the Post run compares the list and needs it from both runs;
# 'Current' = checked on the current side only; '' = stored, not compared as a
# list. A list whose check did not complete cannot be compared, and an empty
# list must not read as "nothing lost".
$script:SnapshotListOwners = [ordered]@{
    Services = @{ Owner = 'baseline'; Compare = 'Both' }
    Apps = @{ Owner = 'baseline'; Compare = 'Both' }
    Features = @{ Owner = 'baseline'; Compare = 'Both' }
    Ports = @{ Owner = 'ports'; Compare = 'Both' }
    IPv4 = @{ Owner = 'network'; Compare = 'Both' }
    Dns = @{ Owner = 'network'; Compare = 'Both' }
    Adapters = @{ Owner = 'network'; Compare = 'Both' }
    Hosts = @{ Owner = 'network'; Compare = 'Both' }
    Routes = @{ Owner = 'network'; Compare = 'Both' }
    Tasks = @{ Owner = 'tasks'; Compare = 'Both' }
    Shares = @{ Owner = 'fileshares'; Compare = 'Both' }
    Printers = @{ Owner = 'printers'; Compare = 'Both' }
    PrinterPorts = @{ Owner = 'printers'; Compare = 'Both' }
    PrinterDrivers = @{ Owner = 'printers'; Compare = 'Both' }
    Gpos = @{ Owner = 'grouppolicy'; Compare = 'Current' }
    Groups = @{ Owner = 'grouppolicy'; Compare = 'Current' }
    Uac = @{ Owner = 'domain'; Compare = '' }
    Ou = @{ Owner = 'grouppolicy'; Compare = '' }
    Nla = @{ Owner = 'rdp'; Compare = '' }
    PortOwners = @{ Owner = 'ports'; Compare = '' }
}

function Get-CheckDataOwner {
    # Pure: the owners (check ids, or main / report / rules) of a $script:Data
    # key, or nothing when the key is not declared.
    param([string]$Key)
    if (-not $script:CheckDataOwners.Contains($Key)) { return @() }
    return @(([string]$script:CheckDataOwners[$Key]) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Get-SnapshotListSourceMap {
    # Pure: list name -> id of the check that collects it, in declaration order,
    # for the lists with the given Compare value. 'Both' is what the Post run
    # compares (was $script:SnapshotListSources), 'Current' what it checks on
    # the current side only (was $script:SnapshotCurrentListSources).
    param([ValidateSet('Both', 'Current')][string]$Compare)
    $map = [ordered]@{}
    foreach ($name in $script:SnapshotListOwners.Keys) {
        $entry = $script:SnapshotListOwners[$name]
        if ($entry.Compare -eq $Compare) { $map[$name] = [string]$entry.Owner }
    }
    return $map
}

# What a check cannot give a trustworthy result without (#360, step 3). When
# one of the checks listed for a check stopped with an error or ran out of time,
# the check is not run: it would read empty data and report "not installed" or
# "OK" for things it never saw. It is recorded as skipped, with a MANUAL result
# that names the check it needs. baseline is the source for every check that
# reads its inventory (the 29 below); a test derives that list from the check
# bodies, so a new check that reads the inventory must be added here. The two
# others are named by hand: printbackup reads what printers found, eolsnapshot
# reads what eolcandidates found. A check that runs its own queries
# (licensing, patchlevel, storage, sql, dism, sfc) needs nothing.
$script:CheckNeeds = [ordered]@{
    upgradepath = 'baseline'; pendingreboot = 'baseline'; history = 'baseline'
    domain = 'baseline'; grouppolicy = 'baseline'; rdp = 'baseline'
    platform = 'baseline'; performance = 'baseline'; cluster = 'baseline'; special = 'baseline'
    network = 'baseline'; exchange = 'baseline'; workloads = 'baseline'; fileshares = 'baseline'
    printers = 'baseline'; iis = 'baseline'; rds = 'baseline'; pki = 'baseline'
    agents = 'baseline'; antivirus = 'baseline'; backup = 'baseline'; services = 'baseline'
    vmware = 'baseline'; drivers = 'baseline'; ports = 'baseline'; tasks = 'baseline'
    eolcandidates = 'baseline'; checklist = 'baseline'; compatscan = 'baseline'
    printbackup = 'printers'; eolsnapshot = 'eolcandidates'
}

function Get-CheckNeed {
    # Pure: the ids of the checks that a check needs; none for a check that
    # runs its own queries.
    param([string]$CheckId)
    if (-not $script:CheckNeeds.Contains($CheckId)) { return @() }
    return @(([string]$script:CheckNeeds[$CheckId]) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Get-BlockingCheckRun {
    # Pure: the runs of the checks that $CheckId needs which stopped with an
    # error, ran out of time, or were themselves not run for that reason (their
    # message starts with "Needs"), so the block follows the chain. A needed
    # check that was skipped by design (a SPECIAL short report, a switch) or
    # has not run yet does not block.
    param([string]$CheckId, [object[]]$CheckRuns)
    $blocking = @()
    foreach ($source in @(Get-CheckNeed $CheckId)) {
        $run = @($CheckRuns | Where-Object { $_.Id -eq $source }) | Select-Object -Last 1
        if (-not $run) { continue }
        if ($run.Outcome -eq 'Failed' -or $run.Outcome -eq 'TimedOut' -or ($run.Outcome -eq 'Skipped' -and [string]$run.Message -like 'Needs *')) { $blocking += $run }
    }
    return @($blocking)
}

function Get-BlockedCheckMessage {
    # Pure: why a check was not run, in a sentence the coverage notice can
    # put after "was skipped (...)".
    param([object[]]$BlockingRuns)
    $parts = @()
    foreach ($run in @($BlockingRuns)) {
        $how = 'stopped with an error'
        if ($run.Outcome -eq 'TimedOut') { $how = 'ran out of time' }
        elseif ($run.Outcome -eq 'Skipped') { $how = 'was not run' }
        $parts += ('Needs ' + $run.Id + ', which ' + $how)
    }
    return ($parts -join '; ')
}
# =============================================================================
# 4. DECISION RULES (pure functions - no system access; unit-tested)
# =============================================================================
# Where each dated fact in this section (and the feature list in section 2)
# comes from, and when it was last checked against that source (#132). A
# test fails when a check is older than six months, so outdated facts show
# up in CI instead of as confident, wrong answers. To re-verify: open the
# source, update the table if it changed, and set Verified to the day you
# checked (CONTRIBUTING, "Dated facts").
$script:FactSources = [ordered]@{
    SupportedUpgradePaths  = @{ Verified = '2026-10-29'; Source = 'https://learn.microsoft.com/en-us/windows-server/get-started/install-upgrade-migrate' }
    SqlSupportedOnTarget   = @{ Verified = '2026-10-29'; Source = 'https://learn.microsoft.com/en-us/troubleshoot/sql/general/use-sql-server-in-windows' }
    ReleaseEndOfSupport    = @{ Verified = '2026-11-10'; Source = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2025' }
    # IntermediateUpgradePaths (#276): the 2012 and 2012 R2 upgrade option tables (2008 SP2 and 2008 R2 SP1 to 2012; 2008 R2 SP1 and 2012 to 2012 R2) and the Azure in-place upgrade page (2016 from 2012 or 2012 R2). 2008 and 2008 R2 end dates: learn.microsoft.com/en-us/lifecycle/products/windows-server-2008-r2.
    IntermediateUpgradePaths = @{ Verified = '2026-11-10'; Source = 'https://learn.microsoft.com/en-us/azure/virtual-machines/windows-in-place-upgrade' }
    # FeatureLifecycle: the page has one tab per release. SMTP Server, the IIS 6 console and PowerShell 2.0 are removed on the 2025 tab only; the 2022 tab removes iSNS and nothing else (#187). A row names the release whose tab lists it (#232, #464).
    # 2016 rows (#464): Identity Management for UNIX (removed in 2016; Setup blocks the upgrade; DISM names adminui, nis, psync) - learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2008-r2-and-2008/cc731178(v=ws.11). NAP, HRA and HCAP not available in 2016 - learn.microsoft.com/en-us/archive/blogs/wsnetdoc/download-the-new-network-policy-server-nps-technical-reference-for-windows-server-2016. Essentials Experience role removed in 2019 - learn.microsoft.com/en-us/windows-server-essentials/get-started/what-s-new-19.
    FeatureLifecycle       = @{ Verified = '2026-12-09'; Source = 'https://learn.microsoft.com/en-us/windows-server/get-started/removed-deprecated-features-windows-server' }
    PerUserServices        = @{ Verified = '2026-10-23'; Source = 'https://learn.microsoft.com/en-us/windows/application-management/per-user-services-in-windows' }
    # VMwareToolsMinimum: Broadcom's guest OS compatibility table for 2019 and 2022 (#253); 2025 keeps 12.5.0, the first release with drivers certified for it (Broadcom blog, 2024-11-07).
    VMwareToolsMinimum     = @{ Verified = '2026-10-29'; Source = 'https://knowledge.broadcom.com/external/article/313371/vmware-tools-compatibility-with-guest-op' }
    # VMwareToolsReleases (#279): versions and release dates from Broadcom KB 304809; newest 13.1.6.0 of 2026-10-30.
    VMwareToolsReleases    = @{ Verified = '2026-11-10'; Source = 'https://knowledge.broadcom.com/external/article/304809/build-numbers-and-versions-of-vmware-too.html' }
    # ExpectedWindowsChanges: live runs (#158); AzureArcSetup per learn.microsoft.com/en-us/azure/azure-arc/servers/onboard-windows-server (#197).
    # 2026-11-22 (#445): BITS start type per learn.microsoft.com/windows/win32/bits/bits-startup-type; the Server-Gui features per the Windows Server blog of 2017-04-05.
    ExpectedWindowsChanges = @{ Verified = '2026-11-22'; Source = 'https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/158' }
    WinReMinPartitionMB    = @{ Verified = '2026-10-13'; Source = 'https://github.com/JeanKadang/IPU-ReadinessAssessment/issues/161' }
    DocLinks               = @{ Verified = '2026-10-13'; Source = 'https://learn.microsoft.com/en-us/windows-server/get-started/perform-in-place-upgrade' }
}

function Get-StaleFactSource {
    # Pure (#132): the fact tables whose last check is older than MaxAgeDays
    # (or has no valid date or source), as text naming what to recheck.
    param([System.Collections.IDictionary]$Sources, [datetime]$Today, [int]$MaxAgeDays = 183)
    $stale = @()
    foreach ($name in @($Sources.Keys)) {
        $e = $Sources[$name]
        $date = [datetime]::MinValue
        $ok = [datetime]::TryParseExact([string]$e.Verified, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$date)
        if (-not $ok -or [string]$e.Source -notmatch '^https://') { $stale += ($name + ': no valid Verified date (yyyy-MM-dd) or https Source'); continue }
        if (($Today.Date - $date.Date).TotalDays -gt $MaxAgeDays) { $stale += ($name + ': last verified ' + $e.Verified + ', recheck against ' + $e.Source) }
    }
    return $stale
}

$script:ReleaseOrder = @('2008','2008R2','2012','2012R2','2016','2019','2022','2025')

# Microsoft "Supported in-place upgrade paths" (installation media).
# Verified: see $script:FactSources.SupportedUpgradePaths.
$script:SupportedUpgradePaths = @{
    '2019' = @('2012R2','2016')
    '2022' = @('2016','2019')
    '2025' = @('2012R2','2016','2019','2022')
}

# Documented in-place upgrades to releases that are not a target of this
# script (#276). They are only used to name a route for a source with no
# direct path: Windows Server 2008 (64-bit, SP2) to 2012; 2008 R2 (SP1) to
# 2012 or 2012 R2; 2012 to 2012 R2 or 2016; 2012 R2 to 2016.
# Verified: see $script:FactSources.IntermediateUpgradePaths.
$script:IntermediateUpgradePaths = @{
    '2012'   = @('2008','2008R2')
    '2012R2' = @('2008R2','2012')
    '2016'   = @('2012','2012R2')
}

# SQL Server major version -> Windows Server support (Microsoft "Using SQL
# Server in Windows" compatibility matrix).
# Verified: see $script:FactSources.SqlSupportedOnTarget.
$script:SqlReleaseNames = @{ 9='2005'; 10='2008 / 2008 R2'; 11='2012'; 12='2014'; 13='2016'; 14='2017'; 15='2019'; 16='2022'; 17='2025' }
# Default instance names: product names, kept readable in redacted reports (#195).
$script:SqlDefaultInstanceNames = @('MSSQLSERVER','SQLEXPRESS','SSRS','PBIRS')
$script:SqlSupportedOnTarget = @{
    '2019' = @(11,12,13,14,15,16,17)
    '2022' = @(14,15,16,17)
    '2025' = @(15,16,17)
}

# Lowest build Microsoft supports per SQL Server major version on a target,
# where the matrix names a service pack (#332). Windows Server 2019: SQL
# Server 2012 SP4, 2014 SP3, 2016 SP3.
# Verified: see $script:FactSources.SqlSupportedOnTarget.
$script:SqlMinimumOnTarget = @{
    '2019' = @{
        11 = @{ Build = '11.0.7001'; ServicePack = 'Service Pack 4' }
        12 = @{ Build = '12.0.6024'; ServicePack = 'Service Pack 3' }
        13 = @{ Build = '13.0.6300'; ServicePack = 'Service Pack 3' }
    }
}

function Get-ReleaseDisplayName {
    param([string]$Release)
    if ($Release -eq '2012R2') { return 'Windows Server 2012 R2' }
    if ($Release -eq '2008R2') { return 'Windows Server 2008 R2' }
    if ($Release) { return ('Windows Server ' + $Release) }
    return 'Unknown'
}

function Get-WindowsServerRelease {
    # Build numbers are language independent; the caption is a fallback.
    param([string]$BuildNumber, [string]$Caption)
    $build = 0
    [void][int]::TryParse((([string]$BuildNumber) -split '\.')[0], [ref]$build)
    switch ($build) {
        # 2008 (#276): 6001 = SP1 (the first server build), 6002 = SP2, 6003 = SP2 with the 2019 servicing update.
        6001  { return '2008' }
        6002  { return '2008' }
        6003  { return '2008' }
        7600  { return '2008R2' }
        7601  { return '2008R2' }
        9200  { return '2012' }
        9600  { return '2012R2' }
        14393 { return '2016' }
        17763 { return '2019' }
        20348 { return '2022' }
        26100 { return '2025' }
    }
    if ($Caption -match '2012 R2') { return '2012R2' }
    if ($Caption -match '2008 R2') { return '2008R2' }
    foreach ($r in @('2025','2022','2019','2016','2012','2008')) { if ($Caption -match $r) { return $r } }
    return ''
}

# End of extended support per source release (Microsoft Lifecycle, fixed
# policy). Support runs through the listed day.
# Verified: see $script:FactSources.ReleaseEndOfSupport.
$script:ReleaseEndOfSupport = @{
    '2008'   = '2020-01-14'
    '2008R2' = '2020-01-14'
    '2012'   = '2023-10-10'
    '2012R2' = '2023-10-10'
    '2016'   = '2027-01-12'
    '2019'   = '2029-01-09'
    '2022'   = '2031-10-14'
    '2025'   = '2034-11-14'
}

function Get-PatchLevelDecision {
    # Pure (#257): how old the patch level is. Get-HotFix lists updates of every
    # kind; a recent .NET or servicing-stack update must not hide an old
    # cumulative update. The monthly security release (cumulative update or
    # rollup) is listed with the description "Security Update"; .NET updates
    # and previews are listed as "Update". So the newest "Security Update" is
    # the best date for the patch level that the update list can give, and the
    # build with its revision (UBR) is shown beside it. When no entry carries
    # that description, the newest update of any kind is used and the row says so.
    # $Fixes: objects with Id, Date ([datetime] or $null) and Description.
    # Kind is NoHistory, Security or AnyKind.
    param([object[]]$Fixes, [datetime]$Now, [int]$MaxAgeDays, [string]$BuildText = '')
    $dated = @(@($Fixes) | Where-Object { $_ -and $_.Date -is [datetime] } | Sort-Object Date -Descending)
    if ($dated.Count -eq 0) {
        return [pscustomobject]@{ Kind = 'NoHistory'; Status = 'MANUAL'; Value = 'No dated update history returned'; Details = @(); AgeDays = $null }
    }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $newestAny = $dated[0]
    $security = @($dated | Where-Object { [string]$_.Description -match '^\s*Security Update\s*$' })
    $kind = 'Security'; $basis = $null
    if ($security.Count -gt 0) { $basis = $security[0] } else { $kind = 'AnyKind'; $basis = $newestAny }
    $age = [int][math]::Floor(($Now - $basis.Date).TotalDays)
    $details = @('AgeDays=' + $age)
    if ($BuildText) { $details += ('Build=' + $BuildText) }
    if ($kind -eq 'Security') {
        $value = 'LatestSecurityUpdate=' + $basis.Date.ToString('yyyy-MM-dd', $inv) + ' (' + $basis.Id + ')'
        if ($newestAny.Id -ne $basis.Id -and $newestAny.Date -gt $basis.Date) {
            $what = [string]$newestAny.Description; if (-not $what) { $what = 'no description' }
            $details += ('NewestOfAnyKind=' + $newestAny.Date.ToString('yyyy-MM-dd', $inv) + ' (' + $newestAny.Id + ', ' + $what + '); a .NET, servicing-stack or preview update does not show the security patch level')
        }
    } else {
        $value = 'LatestInstalled=' + $basis.Date.ToString('yyyy-MM-dd', $inv) + ' (' + $basis.Id + ')'
        $details += 'No listed update is described as a Security Update, so the newest update of any kind is used; a .NET or servicing-stack update can hide an old cumulative update. Compare the build number with the Windows update history.'
    }
    $status = 'OK'; if ($age -gt $MaxAgeDays) { $status = 'WARNING' }
    return [pscustomobject]@{ Kind = $kind; Status = $status; Value = $value; Details = $details; AgeDays = $age }
}

function Get-SupportLifecycleDecision {
    # Pure: release + today -> INFO while supported, WARNING once extended
    # support has ended (the day after the end date). An unknown release is
    # INFO here; the upgrade path row already reports it as MANUAL.
    param([string]$Release, [datetime]$Today)
    $name = Get-ReleaseDisplayName $Release
    if (-not $Release -or -not $script:ReleaseEndOfSupport.ContainsKey($Release)) {
        return [pscustomobject]@{ Status='INFO'; Ended=$false; EndDate=''; Value='End of support not known for this release'; Text='Check the Microsoft Lifecycle page for this release.' }
    }
    $end = [datetime]::ParseExact($script:ReleaseEndOfSupport[$Release], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    $endText = $end.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    if ($Today.Date -gt $end -and @('2008', '2008R2') -contains $Release) {
        # The Extended Security Updates for these two have ended as well (#276).
        return [pscustomobject]@{ Status='WARNING'; Ended=$true; EndDate=$endText; Value=($name + ': out of support since ' + $endText)
            Text='Microsoft no longer ships security updates for this release, and its Extended Security Updates programme has ended as well. This is why the newest update can be years old, and it makes the move to a supported release urgent.' }
    }
    if ($Today.Date -gt $end) {
        return [pscustomobject]@{ Status='WARNING'; Ended=$true; EndDate=$endText; Value=($name + ': out of support since ' + $endText)
            Text='Microsoft no longer ships security updates for this release unless Extended Security Updates (ESU, for example through Azure Arc) are in place. This is why the newest update can be old, and it adds urgency to the upgrade.' }
    }
    $days = [int][math]::Floor(($end - $Today.Date).TotalDays)
    return [pscustomobject]@{ Status='INFO'; Ended=$false; EndDate=$endText; Value=($name + ': supported until ' + $endText + ' (' + $days + ' days)'); Text='' }
}

function Get-SpaceAfterPartition {
    # Pure: bytes of unallocated space directly after a partition, up to the
    # next partition or the end of the disk. Does not subtract the reserved
    # GPT tail (about 1 MB). Offsets are those of every partition on the disk.
    param([double]$PartitionOffset, [double]$PartitionSize, [double[]]$PartitionOffsets, [double]$DiskSize)
    $end = $PartitionOffset + $PartitionSize
    $limit = $DiskSize
    foreach ($o in @($PartitionOffsets)) { if ($o -ge $end -and $o -lt $limit) { $limit = $o } }
    if ($limit -le $end) { return [double]0 }
    return [double]($limit - $end)
}

function Resolve-ClusterFeatureState {
    # Pure: the feature table says installed or not; when the inventory failed
    # ($null) the Cluster service together with HKLM:\Cluster is the evidence,
    # and without it the state stays unknown ($null), never "not installed" (#238).
    param($FeatureState, [bool]$ClusterService, [bool]$ClusterKey)
    if ($null -ne $FeatureState) { return [bool]$FeatureState }
    if ($ClusterService -and $ClusterKey) { return $true }
    return $null
}

function Format-UtcOffset {
    # Pure: +02:00, -05:30, +00:00 (#252).
    param([TimeSpan]$Offset)
    $sign = '+'; if ($Offset -lt [TimeSpan]::Zero) { $sign = '-' }
    $abs = $Offset.Duration()
    return ('{0}{1:00}:{2:00}' -f $sign, [int]$abs.Hours, [int]$abs.Minutes)
}

function Get-JsonOutcomeText {
    # Pure: what the SA result line says about the JSON file (#250). The fleet
    # overview and the post-upgrade comparison depend on it, so a JSON that
    # was not written is never reported as if it were.
    #   Outcome: Written | Partial | Failed | Disabled
    param([bool]$WriteJson, [string]$Outcome, [string]$Path)
    if (-not $WriteJson) { return '' }
    switch ($Outcome) {
        'Written' { return ', JSON=' + $Path }
        'Partial' { return ', JSON=PARTIAL (checkpoint only: ' + $Path + ')' }
        default   { return ', JSON=FAILED (not written; the fleet overview and the post-upgrade comparison need it)' }
    }
}

function Get-ActivationChannelKind {
    # Pure: SoftwareLicensingProduct channel/description -> KMS, MAK, AVMA, OEM, Retail or Unknown.
    param([string]$Channel, [string]$Description)
    $all = $Channel + ' ' + $Description
    if ($all -match 'VIRTUAL_MACHINE_ACTIVATION|AVMA') { return 'AVMA' }
    if ($all -match 'GVLK|KMSCLIENT|KMS client') { return 'KMS' }
    if ($all -match 'MAK') { return 'MAK' }
    if ($all -match 'OEM') { return 'OEM' }
    if ($all -match 'Retail') { return 'Retail' }
    return 'Unknown'
}

function Get-TargetLicensingDecision {
    # Pure: activation channel kind -> checklist value and what the target release needs.
    param([string]$Kind, [string]$KmsEndpoint, [string]$Target)
    $t = Get-ReleaseDisplayName $Target
    switch ($Kind) {
        'KMS'    { return [pscustomobject]@{ Value=('KMS client (GVLK), KMS: ' + $KmsEndpoint); Text=('Confirm the KMS host or Active Directory-based activation holds a host key (CSVLK) that activates ' + $t + '. Setup installs the ' + $t + ' GVLK; activation follows once the host can serve it.') } }
        'MAK'    { return [pscustomobject]@{ Value='MAK (Multiple Activation Key)'; Text=('The current MAK does not activate ' + $t + '. Have a ' + $t + ' MAK with free activations ready (or switch to KMS/ADBA), and activate right after the upgrade.') } }
        'AVMA'   { return [pscustomobject]@{ Value='AVMA (Automatic Virtual Machine Activation)'; Text=('The Hyper-V host must run Datacenter at a release that can activate ' + $t + ' guests (host release at least the guest release). Use the ' + $t + ' AVMA key after the upgrade.') } }
        'OEM'    { return [pscustomobject]@{ Value='OEM licence'; Text=('An OEM licence is tied to the original hardware and release. A ' + $t + ' licence and key (volume or retail) are needed.') } }
        'Retail' { return [pscustomobject]@{ Value='Retail licence'; Text=('A retail ' + $t + ' licence and key for the same edition are needed.') } }
    }
    return [pscustomobject]@{ Value=('Channel not determined, KMS: ' + $KmsEndpoint); Text=('Confirm licence entitlement for ' + $t + ' and that the KMS host/ADBA, MAK or AVMA host can activate it.') }
}

function Get-UpgradeRoute {
    # Pure (#276): the shortest documented chain of in-place upgrades from
    # $Source to $Target, as release names including both ends, or nothing
    # when there is none. Uses the direct paths to this script's targets and
    # the documented upgrades to older releases.
    param([string]$Source, [string]$Target)
    if (-not $Source -or -not $Target -or $Source -eq $Target) { return @() }
    # next[from] = releases reachable in one upgrade
    $next = @{}
    foreach ($table in @($script:SupportedUpgradePaths, $script:IntermediateUpgradePaths)) {
        foreach ($to in @($table.Keys)) {
            foreach ($from in @($table[$to])) {
                if (-not $next.ContainsKey($from)) { $next[$from] = @() }
                if ($next[$from] -notcontains $to) { $next[$from] += $to }
            }
        }
    }
    $paths = @(, @($Source)); $seen = @($Source)
    while ($paths.Count -gt 0) {
        $grown = @()
        foreach ($p in $paths) {
            $last = $p[$p.Count - 1]
            if (-not $next.ContainsKey($last)) { continue }
            # Newest first, so of two routes of the same length the one with the bigger steps wins.
            foreach ($to in @($next[$last] | Sort-Object { $script:ReleaseOrder.IndexOf($_) } -Descending)) {
                if ($to -eq $Target) { return @($p + $to) }
                if ($seen -contains $to) { continue }
                $seen += $to
                $grown += , @($p + $to)
            }
        }
        $paths = $grown
    }
    return @()
}

function Get-UpgradePathDecision {
    # -AllowedTargets (#322): when a site policy limits the targets (a PKI
    # server), a target outside it is never suggested as the alternative.
    param([string]$Source, [string]$Target, [bool]$Clustered = $false, [string[]]$AllowedTargets = @())
    $make = { param($s,$t) [pscustomobject]@{ Status=$s; Text=$t } }
    if ($Clustered) {
        # Reported as SPECIAL with its own plan (#152); not a second finding here.
        return (& $make 'INFO' 'Clustered node: not a standard in-place upgrade - see the SPECIAL section.')
    }
    if (-not $Source) { return (& $make 'MANUAL' 'The source Windows Server release was not recognized.') }
    if (-not $script:SupportedUpgradePaths.ContainsKey($Target)) {
        return (& $make 'MANUAL' ("Target '" + $Target + "' is not a configured target. Use 2025, 2022 or 2019."))
    }
    if ($Source -eq $Target) { return (& $make 'INFO' ('Source is already ' + (Get-ReleaseDisplayName $Target) + '.')) }
    if ($script:ReleaseOrder.IndexOf($Source) -gt $script:ReleaseOrder.IndexOf($Target)) {
        return (& $make 'BLOCKER' ('Source (' + (Get-ReleaseDisplayName $Source) + ') is newer than the target. Downgrade is not possible.'))
    }
    if ($script:SupportedUpgradePaths[$Target] -contains $Source) {
        return (& $make 'OK' ('Supported in-place upgrade path: ' + (Get-ReleaseDisplayName $Source) + ' to ' + (Get-ReleaseDisplayName $Target) + '.'))
    }
    $alternatives = @(); $notAllowed = @()
    foreach ($t in @($script:SupportedUpgradePaths.Keys | Sort-Object)) {
        if ($script:SupportedUpgradePaths[$t] -contains $Source) {
            if (@($AllowedTargets).Count -gt 0 -and @($AllowedTargets) -notcontains $t) { $notAllowed += (Get-ReleaseDisplayName $t) }
            else { $alternatives += (Get-ReleaseDisplayName $t) }
        }
    }
    $hint = ''
    if ($alternatives.Count -gt 0) { $hint = ' Supported direct target(s) from this source: ' + ($alternatives -join ', ') + '.' }
    elseif ($notAllowed.Count -gt 0) { $hint = ' Microsoft supports a direct upgrade to ' + ($notAllowed -join ', ') + ', which the PKI site policy does not allow.' }
    else {
        # No direct path to any target (#276): name the documented route, and what it costs.
        $route = @(Get-UpgradeRoute $Source $Target)
        if ($route.Count -gt 2) {
            $hint = ' Shortest documented route: ' + ((@($route | ForEach-Object { Get-ReleaseDisplayName $_ })) -join ' > ') + ' (' + ($route.Count - 1) + ' in-place upgrades). Every step is its own change, with its own media, licence, assessment and maintenance window; a migration to a new server is usually the better plan.'
        } else {
            $hint = ' No documented chain of in-place upgrades reaches the target; plan a migration to a new server.'
        }
    }
    return (& $make 'BLOCKER' ('Microsoft does not support a direct in-place upgrade from ' + (Get-ReleaseDisplayName $Source) + ' to ' + (Get-ReleaseDisplayName $Target) + '.' + $hint))
}

function ConvertTo-ReleaseList {
    # Pure (#322, #340): '2022, 2025' -> '2022','2025'. Also takes an array
    # (an unquoted 2022,2025 on the command line) or a mix of both.
    param([string[]]$Text)
    return @(@($Text) | ForEach-Object { [string]$_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Test-PkiServer {
    # Pure (#322): a PKI server, for the site policy, has the Certification
    # Authority role or the CertSvc service (as the pki check detects it).
    param($CaFeatureState, [string[]]$ServiceNames)
    return (($CaFeatureState -eq $true) -or (@($ServiceNames) -contains 'CertSvc'))
}

function Get-VdiPolicyDecision {
    # Pure (#376): a VDI host (Citrix VDA, Horizon Agent) belongs to the VDI /
    # Endpoint Team, and the site does not upgrade it in place. With the policy
    # off it is a WARNING that still names the team.
    param([string]$Agent, [bool]$Block = $true)
    if ($Block) {
        return [pscustomobject]@{ Status = 'BLOCKER'; Text = ('Site policy: a VDI host (' + $Agent + ') is not upgraded in place'); Recommendation = 'This server belongs to the VDI / Endpoint Team, which replaces VDI hosts (new image or new server) instead of upgrading them. Take it out of the IPU plan and hand it to that team.' }
    }
    return [pscustomobject]@{ Status = 'WARNING'; Text = ('VDI host (' + $Agent + ')'); Recommendation = 'This server belongs to the VDI / Endpoint Team. Agree with them whether and how it is upgraded, and confirm the agent version supports the target.' }
}

function Get-HostsAddressFamily {
    # Pure (#412): 'IPv4', 'IPv6' or '' for text that is not an address. A
    # bare number such as '1' is not an address here, although
    # [IPAddress]::TryParse reads it as 0.0.0.1.
    param([string]$Address)
    $a = ([string]$Address).Trim()
    $ip = $null
    if ($a -match '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$') {
        foreach ($i in 1..4) { if ([int]$Matches[$i] -gt 255) { return '' } }
        if ([System.Net.IPAddress]::TryParse($a, [ref]$ip)) { return 'IPv4' }
        return ''
    }
    $bare = ($a -split '%', 2)[0]
    if ($bare.Contains(':') -and [System.Net.IPAddress]::TryParse($bare, [ref]$ip)) { return 'IPv6' }
    return ''
}

function Get-HostsEntryDecision {
    # Pure (#412): judges the active lines of the hosts file. Offline: no name
    # resolution and no reachability test. State is Unreadable (the read
    # failed, ReadError says why), Missing (no file), Empty or Entries.
    # Entries has one item per active line: Status is INFO, WARNING, or MANUAL
    # for a line that is not an address followed by a name. Reasons says why;
    # Text is the line as the Post comparison stores it (single blanks), and
    # LineNo counts every line of the file, comments included. The summary
    # (Status, Value, Details, Recommendation) is the HostsFile row.
    # DomainName is empty on a workgroup server. DomainControllers may be
    # empty: the run does not collect them on an ordinary member server.
    param(
        [string[]]$Lines = @(),
        [bool]$FileExists = $true,
        [string]$ReadError = '',
        [string]$ComputerName = '',
        [string]$DomainName = '',
        [string[]]$DomainControllers = @()
    )
    $make = { param($state, $status, $value, $details, $rec, $entries) [pscustomobject]@{ State = $state; Status = $status; Value = $value; Details = $details; Recommendation = $rec; Entries = @($entries) } }
    if ($ReadError) {
        return (& $make 'Unreadable' 'MANUAL' 'The hosts file could not be read' $ReadError 'Open the hosts file (C:\Windows\System32\drivers\etc\hosts) by hand, and confirm owner and purpose of each active entry. An entry silently overrides DNS.' @())
    }
    if (-not $FileExists) {
        return (& $make 'Missing' 'INFO' 'There is no hosts file' '' 'Without the file no name is overridden. Nothing to carry over.' @())
    }
    $own = @(); if ($ComputerName) { $own += $ComputerName; if ($DomainName) { $own += ($ComputerName + '.' + $DomainName) } }
    $dcs = @($DomainControllers | Where-Object { $_ })
    $loopNames = @('localhost', 'localhost.localdomain')
    $entries = @(); $seen = @{}; $lineNo = 0
    foreach ($line in @($Lines)) {
        $lineNo++
        $active = (([string]$line -split '#', 2)[0]).Trim()
        if (-not $active) { continue }
        $tokens = @($active -split '\s+')
        $names = @($tokens | Select-Object -Skip 1)
        $address = [string]$tokens[0]
        $family = Get-HostsAddressFamily $address
        $reasons = @(); $recs = @(); $status = 'INFO'
        if (-not $family) {
            $status = 'MANUAL'; $reasons += 'the first word is not an IP address'
            $recs += 'Fix or remove the line; Windows ignores a line it cannot read.'
        } elseif ($names.Count -eq 0) {
            $status = 'MANUAL'; $reasons += 'no name follows the address'
            $recs += 'Fix or remove the line; Windows ignores a line without a name.'
        } else {
            $ip = [System.Net.IPAddress]::Parse(($address -split '%', 2)[0])
            $canon = $ip.ToString()
            $blocks = ([System.Net.IPAddress]::IsLoopback($ip) -or $canon -eq '0.0.0.0' -or $canon -eq '::')
            $warn = $false; $block = $false; $dup = @()
            foreach ($n in $names) {
                $key = $n.ToLowerInvariant()
                if ($own | Where-Object { $_ -ieq $n }) { $warn = $true; $reasons += 'pins the name of this server'; $recs += 'An entry for the name of this server keeps the old address after a change of address or a rename. Remove it unless an application needs it.' }
                if ($DomainName -and $n -ieq $DomainName) { $warn = $true; $reasons += 'pins the name of the domain'; $recs += 'The domain name should come from DNS, so every domain controller answers. Remove the entry unless the domain team asked for it.' }
                if ($dcs | Where-Object { $_ -ieq $n -or (($n -notmatch '\.') -and (($_ -split '\.', 2)[0] -ieq $n)) }) { $warn = $true; $reasons += 'pins the name of a domain controller'; $recs += 'A domain controller name should come from DNS. A pinned address breaks logon and Group Policy when the controller is replaced or moves. Remove the entry unless the domain team asked for it.' }
                if ($blocks -and $loopNames -notcontains $key -and -not ($own | Where-Object { $_ -ieq $n })) { $block = $true }
                $dkey = $family + '|' + $key
                if ($seen.ContainsKey($dkey) -and $seen[$dkey].Address -ne $canon) { $warn = $true; $dup += $seen[$dkey].LineNo }
                elseif (-not $seen.ContainsKey($dkey)) { $seen[$dkey] = @{ Address = $canon; LineNo = $lineNo } }
            }
            if ($dup.Count -gt 0) { $reasons += ('the name is also on line ' + (($dup | Sort-Object -Unique) -join ', ') + ' with another address; Windows uses the first line'); $recs += 'Remove the line that is not wanted.' }
            if ($block) { $reasons += 'blocks the name (loopback or 0.0.0.0)'; $recs += 'Confirm the block is intended and still needed.' }
            if ($warn) { $status = 'WARNING' }
        }
        $reasons = @($reasons | Select-Object -Unique)
        $value = 'Address=' + $address; if ($reasons.Count -gt 0) { $value += '; ' + ($reasons -join '; ') }
        $entries += [pscustomobject]@{ LineNo = $lineNo; Address = $address; Names = $names; Text = ($active -replace '\s+', ' '); Status = $status; Reasons = $reasons; Value = $value; Details = ('Names=' + ($names -join ',')); Recommendation = (@($recs | Select-Object -Unique) -join ' ') }
    }
    if ($entries.Count -eq 0) { return (& $make 'Empty' 'OK' 'No active entries' '' '' @()) }
    return (& $make 'Entries' 'MANUAL' ('ActiveEntries=' + $entries.Count) '' 'Confirm owner and purpose of each hosts entry and test the affected name resolution after IPU.' $entries)
}

function Get-PkiTargetDecision {
    # Pure (#322, #338): the site policy for PKI servers. The PKI team allows
    # an in-place upgrade only to the releases in $Allowed; another target
    # needs an exception from them, and a new PKI build is not an in-place
    # upgrade. Kind is Allowed, TargetNotAllowed, NoAllowedPath or Unknown.
    param([string]$Source, [string]$Target, [string[]]$Allowed)
    $make = { param($k, $s, $t, $r) [pscustomobject]@{ Kind = $k; Status = $s; Text = $t; Recommendation = $r } }
    $Allowed = @($Allowed | Where-Object { $_ })
    # An empty list (#386) is not "nothing is forbidden".
    if ($Allowed.Count -eq 0) { return (& $make 'Unknown' 'MANUAL' 'The PKI site policy (PkiAllowedTargets) names no release, so it cannot be checked.' 'Set PkiAllowedTargets to the releases the PKI team allows (for example 2019,2022) and run again, or ask the PKI team.') }
    $names = (@($Allowed | ForEach-Object { Get-ReleaseDisplayName $_ }) -join ' or ')
    if (-not $Source) { return (& $make 'Unknown' 'MANUAL' 'The source release is unknown, so the PKI site policy cannot be checked.' ('Check by hand: PKI servers are upgraded in place only to ' + $names + '.')) }
    $canReach = { param($t) $Source -eq $t -or ($script:SupportedUpgradePaths.ContainsKey($t) -and $script:SupportedUpgradePaths[$t] -contains $Source) }
    if (@($Allowed) -contains $Target -and (& $canReach $Target)) { return (& $make 'Allowed' 'OK' ('The PKI site policy allows ' + (Get-ReleaseDisplayName $Target) + '.') '') }
    # Highest first, so the recommendation names the newest allowed release.
    $reachable = @($Allowed | Where-Object { $_ -ne $Source -and $script:SupportedUpgradePaths.ContainsKey($_) -and $script:SupportedUpgradePaths[$_] -contains $Source } | Sort-Object -Descending)
    $exception = ' An in-place upgrade to ' + (Get-ReleaseDisplayName $Target) + ' needs an exception agreed with the PKI team (for example for the last PKI server in the environment); building a new PKI on ' + (Get-ReleaseDisplayName $Target) + ' is a migration, not an in-place upgrade, and is outside this rule.'
    if (@($Allowed) -notcontains $Target) {
        # An allowed release that can still be reached comes first (#386): a
        # server on 2019 with 2019 and 2022 allowed can go to 2022.
        if ($reachable.Count -gt 0) {
            return (& $make 'TargetNotAllowed' 'BLOCKER' ('Site policy: PKI servers are upgraded in place only to ' + $names + ', not to ' + (Get-ReleaseDisplayName $Target) + '.') ('Assess and upgrade against ' + (Get-ReleaseDisplayName $reachable[0]) + ' (-TargetServerVersion ' + $reachable[0] + ').' + $exception))
        }
        if (@($Allowed) -contains $Source) {
            return (& $make 'TargetNotAllowed' 'BLOCKER' ('Site policy: PKI servers are not upgraded in place beyond ' + $names + ', and this server is already on ' + (Get-ReleaseDisplayName $Source) + '.') ('Leave the server on its current release.' + $exception))
        }
    } elseif ($reachable.Count -gt 0 -or @($Allowed) -contains $Source) {
        # The target is allowed but cannot be reached from here; another
        # allowed release can, or the server is already on one. The upgrade
        # path row says what is wrong with the target.
        return (& $make 'Allowed' 'OK' ('The PKI site policy allows ' + $names + '.') '')
    }
    return (& $make 'NoAllowedPath' 'BLOCKER' ('No in-place upgrade the PKI site policy allows: PKI servers go only to ' + $names + ', and Microsoft supports no direct in-place upgrade from ' + (Get-ReleaseDisplayName $Source) + ' to it.') 'Plan a migration to a new server with the PKI team (CA backup and restore, or a side-by-side CA migration) instead of an in-place upgrade.')
}

function Get-EditionDecision {
    # Edition is retained (Standard may move up to Datacenter, never down),
    # and Server Core <-> Desktop Experience cannot change during IPU. The
    # result names the exact image to select in Setup.
    param([string]$EditionId, [string]$InstallationType, [string]$Target)
    $targetName = Get-ReleaseDisplayName $Target
    $variant = ''
    if ($InstallationType -eq 'Server Core') { $variant = 'Server Core' }
    elseif ($InstallationType -eq 'Server') { $variant = 'Desktop Experience' }
    $suffix = ''
    if ($variant -eq 'Desktop Experience') { $suffix = ' (Desktop Experience)' }
    $out = [pscustomobject]@{ Status='MANUAL'; Edition=''; Variant=$variant; MediaImage=''; Text='' }
    if (-not $variant) {
        $out.Text = "Installation type '" + $InstallationType + "' was not recognized; the Server Core / Desktop Experience choice cannot be determined."
        return $out
    }
    $id = [string]$EditionId
    if ($id -match 'Eval') {
        $out.Status = 'BLOCKER'; $out.Edition = 'Evaluation'
        $out.Text = 'Evaluation edition. Convert it to a licensed edition (DISM /Set-Edition) or rebuild before planning a licensed IPU.'
    } elseif ($id -match '^ServerStorage') {
        $out.Status = 'BLOCKER'; $out.Edition = 'Storage Server'
        $out.Text = 'In-place upgrade from Windows Storage Server editions is not supported.'
    } elseif ($id -match '^ServerStandard(Core|Cor)?$') {
        $out.Status = 'OK'; $out.Edition = 'Standard'
        $out.MediaImage = $targetName + ' Standard' + $suffix
        $out.Text = 'Standard is retained by default (Datacenter is also allowed as an upgrade). Select the ' + $variant + ' image; switching between Server Core and Desktop Experience during IPU is not supported.'
    } elseif ($id -match '^ServerDatacenter(Core|Cor)?$') {
        $out.Status = 'OK'; $out.Edition = 'Datacenter'
        $out.MediaImage = $targetName + ' Datacenter' + $suffix
        $out.Text = 'Datacenter must stay Datacenter (downgrade to Standard is not supported). Select the ' + $variant + ' image.'
    } elseif ($id -match '^ServerTurbine') {
        $out.Edition = 'Datacenter: Azure Edition'
        $out.Text = 'Datacenter: Azure Edition has its own upgrade/hotpatch servicing model. Validate the upgrade method separately.'
    } elseif ($id -match 'Solution|Essentials') {
        $out.Edition = 'Essentials'
        $out.Text = 'Essentials edition: validate upgrade support and licensing separately.'
    } else {
        $out.Edition = $id
        $out.Text = "Edition ID '" + $id + "' is not recognized by the assessment. Validate the matching installation image manually."
    }
    return $out
}

function ConvertFrom-LanguageId {
    # InstallLanguage in the registry is hexadecimal (e.g. 0409); WMI
    # OSLanguage is decimal (e.g. 1033).
    param([string]$LanguageId, [int]$Base = 16)
    if (-not $LanguageId) { return '' }
    try {
        $lcid = [Convert]::ToInt32($LanguageId.Trim(), $Base)
        return (New-Object Globalization.CultureInfo($lcid)).Name
    } catch { return '' }
}

function Get-PlatformClassification {
    param([string]$Manufacturer, [string]$Model)
    $m = [string]$Manufacturer; $mo = [string]$Model
    $h = ''
    if (-not $m -and -not $mo) { return [pscustomobject]@{ Type='Unknown'; Hypervisor='' } }
    if ($m -match 'VMware' -or $mo -match 'VMware') { $h = 'VMware' }
    elseif ($m -match 'Amazon EC2') { $h = 'AWS EC2' }
    elseif ($m -match '^Google' -or $mo -match 'Google Compute Engine') { $h = 'Google Cloud' }
    elseif ($m -match 'Nutanix' -or $mo -match '^AHV') { $h = 'Nutanix AHV' }
    elseif ($m -match 'Microsoft Corporation' -and $mo -match 'Virtual Machine') { $h = 'Hyper-V / Azure' }
    elseif ($m -match 'QEMU|Red Hat|oVirt|OpenStack' -or $mo -match 'KVM|OpenStack|RHEV|oVirt') { $h = 'KVM-based' }
    elseif ($m -match 'Xen' -or $mo -match 'HVM domU') { $h = 'Xen' }
    elseif ($mo -match 'VirtualBox') { $h = 'VirtualBox' }
    elseif ($m -match 'Parallels') { $h = 'Parallels' }
    if ($h) { return [pscustomobject]@{ Type='Virtual'; Hypervisor=$h } }
    return [pscustomobject]@{ Type='Physical'; Hypervisor='' }
}

function Get-SqlSupportDecision {
    # -Version (#332): where Microsoft requires a service pack on the target,
    # a known version below it is an ACTION; an unknown one names the minimum.
    param([int]$Major, [string]$Target, [string]$Version = '')
    $name = $script:SqlReleaseNames[$Major]
    # A major version this script does not know (#260): newer than its tables,
    # or not read correctly. That is not "unsupported": it has to be checked.
    if (-not $name) {
        return [pscustomobject]@{ Status='MANUAL'; Release=('SQL Server major version ' + $Major); Text=('SQL Server major version ' + $Major + ' is not in this script''s support table (it knows ' + ((@($script:SqlReleaseNames.Keys | Sort-Object) | ForEach-Object { $script:SqlReleaseNames[$_] }) -join ', ') + '). Check Microsoft''s "Using SQL Server in Windows" page for ' + (Get-ReleaseDisplayName $Target) + ' and engage the DBA; a newer version of this script may know it.') }
    }
    $label = 'SQL Server ' + $name
    if (-not $script:SqlSupportedOnTarget.ContainsKey($Target)) {
        return [pscustomobject]@{ Status='MANUAL'; Release=$label; Text=('No SQL support matrix configured for target ' + $Target + '.') }
    }
    if ($script:SqlSupportedOnTarget[$Target] -contains $Major) {
        $min = $null
        if ($script:SqlMinimumOnTarget.ContainsKey($Target) -and $script:SqlMinimumOnTarget[$Target].ContainsKey($Major)) { $min = $script:SqlMinimumOnTarget[$Target][$Major] }
        if ($min) {
            $parsed = $null
            $clean = ([regex]::Match([string]$Version, '^\d+(\.\d+){1,3}')).Value
            # Compare the build number only (#386): the registry writes the
            # service pack as the minor number (13.2.5026.0 is SP2), the
            # minimum is in the product form (13.0.6300).
            if ($clean -and [version]::TryParse($clean, [ref]$parsed) -and $parsed.Build -ge 0 -and $parsed.Build -lt ([version]$min.Build).Build) {
                return [pscustomobject]@{ Status='ACTION'; Release=$label; Text=($label + ' ' + $clean + ' is below ' + $min.ServicePack + ' (' + $min.Build + '), which Microsoft requires on ' + (Get-ReleaseDisplayName $Target) + '. Install ' + $min.ServicePack + ' and the latest CU before IPU, and engage the DBA.') }
            }
            if (-not $parsed -or $parsed.Build -lt 0) {
                return [pscustomobject]@{ Status='OK'; Release=$label; Text=($label + ' is supported on ' + (Get-ReleaseDisplayName $Target) + ' with ' + $min.ServicePack + ' or later. Confirm the service pack and the latest CU are installed, and engage the DBA.') }
            }
        }
        return [pscustomobject]@{ Status='OK'; Release=$label; Text=($label + ' is supported on ' + (Get-ReleaseDisplayName $Target) + '. Confirm the latest CU is installed and engage the DBA.') }
    }
    $alternatives = @()
    foreach ($t in @($script:SqlSupportedOnTarget.Keys | Sort-Object)) {
        if ($t -ne $Target -and $script:SqlSupportedOnTarget[$t] -contains $Major) { $alternatives += (Get-ReleaseDisplayName $t) }
    }
    $hint = ' Upgrade SQL Server first, or migrate the databases.'
    if ($alternatives.Count -eq 1) { $hint = ' ' + $alternatives[0] + ' supports this SQL version - choose that target, or upgrade SQL Server first.' }
    elseif ($alternatives.Count -gt 1) { $hint = ' ' + (@($alternatives[0..($alternatives.Count - 2)]) -join ', ') + ' and ' + $alternatives[-1] + ' support this SQL version - choose one of those targets, or upgrade SQL Server first.' }
    return [pscustomobject]@{ Status='BLOCKER'; Release=$label; Text=($label + ' is not supported on ' + (Get-ReleaseDisplayName $Target) + '.' + $hint) }
}

function Test-MediaLanguageMatch {
    # Pure (#245): does the installation media carry the installed language?
    # Get-WindowsImage lists languages as "en-US (Default)" as well as "en-US",
    # so a trailing "(...)" is dropped before comparing. Anything that is not
    # known (no list, no installed language) is not a mismatch.
    param([string[]]$ImageLanguages, [string]$InstalledLanguage)
    $wanted = ([string]$InstalledLanguage -replace '\s*\(.*\)\s*$', '').Trim()
    $have = @($ImageLanguages | ForEach-Object { ([string]$_ -replace '\s*\(.*\)\s*$', '').Trim() } | Where-Object { $_ })
    if (-not $wanted -or $have.Count -eq 0) { return $true }
    return ($have -contains $wanted)
}

function Test-BuiltInTaskAccount {
    # Pure (#246): is a scheduled task's principal a built-in account rather
    # than a named one with stored credentials? The logon type is language
    # neutral: ServiceAccount (SYSTEM, LOCAL SERVICE, NETWORK SERVICE) and Group
    # (Users, Administrators) are built in, whatever the account is called on a
    # German or French server. The English names and the well-known SIDs are a
    # second signal.
    param([string]$UserId, [string]$LogonType = '')
    if (@('ServiceAccount', 'Group') -contains $LogonType) { return $true }
    if (-not $UserId) { return $true }
    return ($UserId -match '^(SYSTEM|NT AUTHORITY\\.*|LOCAL SERVICE|NETWORK SERVICE|S-1-5-(18|19|20)|S-1-5-32-\d+|S-1-1-0|INTERACTIVE|Users|Administrators|BUILTIN\\.*|Everyone)$')
}

function Get-DismVerdict {
    # Pure (#249). Only DISM's own words about the component store are
    # evidence of corruption. A servicing operation that waits for a reboot
    # (0x800f082f) or a plain error code (Error: 87, access denied, ...) means
    # DISM did not look: reboot and run again, or run it by hand. Neither is a
    # reason to "repair the component store".
    param([string]$OutputText, $ExitCode)
    $manualRec = 'Result unclear; review the output and %windir%\Logs\DISM\dism.log.'
    if ($OutputText -match 'No component store corruption detected') { return [pscustomobject]@{ Status='OK'; Basis='DISM output'; Recommendation='' } }
    if ($OutputText -match 'component store is repairable|component store cannot be repaired') {
        return [pscustomobject]@{ Status='ACTION'; Basis='DISM output'; Recommendation='Repair the component store (DISM /RestoreHealth with matching source) and re-run before IPU - Setup fails on a corrupt component store.' }
    }
    $code = $null; if ($null -ne $ExitCode) { $code = [int]$ExitCode }
    if ($OutputText -match '0x800f082f|800f082f|requires a reboot|reboot (is )?(required|pending)|restart (is )?(required|pending)' -or $code -eq 3010) {
        return [pscustomobject]@{ Status='WARNING'; Basis='Servicing pending reboot'; Recommendation='A servicing operation is waiting for a reboot, so DISM did not scan the component store. This is not evidence of corruption: restart the server in the change window and run the assessment again.' }
    }
    if ($null -ne $code -and $code -ne 0) {
        return [pscustomobject]@{ Status='MANUAL'; Basis=('DISM error, exit code ' + $code); Recommendation=('DISM stopped with an error (exit code ' + $code + ') before it reported the state of the component store. This is not evidence of corruption. See %windir%\Logs\DISM\dism.log and run "DISM /Online /Cleanup-Image /ScanHealth" by hand.') }
    }
    return [pscustomobject]@{ Status='MANUAL'; Basis='Unclassified'; Recommendation=$manualRec }
}

function Get-SfcVerdict {
    # SFC's console text is localized; CBS.log is always English. Use the
    # console text when it is English, otherwise the CBS.log lines written
    # during this run.
    param([string]$OutputText, [string[]]$CbsLines = @())
    # A repair waiting for a reboot stops SFC before it checks anything
    # (#159). That is not evidence of violations: reboot and run again.
    if ($OutputText -match 'system repair pending|requires reboot to complete') { return [pscustomobject]@{ Status='WARNING'; Basis='Repair pending reboot' } }
    if ($OutputText -match 'did not find any integrity violations') { return [pscustomobject]@{ Status='OK'; Basis='SFC output' } }
    if ($OutputText -match 'found integrity violations|found corrupt files|could not perform the requested operation') { return [pscustomobject]@{ Status='ACTION'; Basis='SFC output' } }
    $sr = @($CbsLines | Where-Object { $_ -match '\[SR\]|CSI' })
    if (@($sr | Where-Object { $_ -match 'corrupt|do not match actual file|Cannot repair|Cannot verify|manifest is damaged' }).Count -gt 0) {
        return [pscustomobject]@{ Status='ACTION'; Basis='CBS.log' }
    }
    if (@($sr | Where-Object { $_ -match '\[SR\] Verify complete' }).Count -gt 0) {
        return [pscustomobject]@{ Status='OK'; Basis='CBS.log' }
    }
    return [pscustomobject]@{ Status='MANUAL'; Basis='Unclassified' }
}

function ConvertFrom-VssWriterOutput {
    # Label-independent parsing: a quoted name starts a writer block, the
    # "[n] Text" line is the state, and the next line is the last error.
    param([string[]]$Lines)
    $writers = @()
    $current = $null
    $expectError = $false
    foreach ($line in $Lines) {
        if ($line -match "^\s*[^'\{\[]+:\s*'(.+)'\s*$") {
            if ($current) { $writers += $current }
            $current = [pscustomobject]@{ Name=$matches[1]; StateCode=$null; StateText=''; LastError='' }
            $expectError = $false
            continue
        }
        if (-not $current) { continue }
        if ($line -match '^\s*[^:]+:\s*\[(\d+)\]\s*(.*)$') {
            $current.StateCode = [int]$matches[1]; $current.StateText = $matches[2].Trim(); $expectError = $true
            continue
        }
        if ($expectError -and $line.Trim()) {
            $current.LastError = (($line -split ':',2)[-1]).Trim(); $expectError = $false
        }
    }
    if ($current) { $writers += $current }
    return ,$writers
}

# Whole words, so the Italian "errore" does not read as an English failure (#246).
$script:VssEnglishErrorWords = '\b(errors?|fail(s|ed|ure)?|timeout|timed out|retryable)\b'
# "No error" in the languages that spell it with the English word "error"
# (#477): English, and Spanish "Ningun error" / "Sin error(es)". The dot in
# "ning.n" stands for the accented u, whatever the console code page made of
# it. Other languages are learned from the majority (Get-VssNoErrorText).
$script:VssNoErrorWithEnglishWord = '^(no|ning.n|sin) error(es)?\.?$'

function Get-VssNoErrorText {
    # Pure (#246): vssadmin writes "No error" in the language of the server.
    # Most writers are healthy, so the most common last-error text among the
    # stable writers (state 1) is the local wording of "no error" - when it is
    # shared by more than half of them and does not read like an English error.
    param([object[]]$Writers)
    $stable = @(@($Writers) | Where-Object { $_ -and $_.StateCode -eq 1 -and ([string]$_.LastError).Trim() })
    if ($stable.Count -lt 2) { return '' }
    $top = @($stable | Group-Object { ([string]$_.LastError).Trim().ToLowerInvariant() } | Sort-Object Count -Descending) | Select-Object -First 1
    if ($top.Count * 2 -le $stable.Count) { return '' }
    if ($top.Name -match $script:VssEnglishErrorWords -and $top.Name -notmatch $script:VssNoErrorWithEnglishWord) { return '' }
    return [string]$top.Name
}

function Get-VssWriterStatus {
    # The state code (1 = stable) is language neutral and decides first. For a
    # stable writer the last-error text is compared with the local "no error"
    # wording (Get-VssNoErrorText); the English words are a second signal (#246).
    param($Writer, [string]$NoErrorText = '')
    if ($null -ne $Writer.StateCode -and $Writer.StateCode -ne 1) { return 'ACTION' }
    $text = ([string]$Writer.LastError).Trim()
    if ($text -match $script:VssNoErrorWithEnglishWord) { return 'OK' }
    if ($NoErrorText) {
        if ($text.ToLowerInvariant() -eq $NoErrorText) { return 'OK' }
        if ($text) { return 'ACTION' }
    }
    if ($text -match $script:VssEnglishErrorWords) { return 'ACTION' }
    return 'MANUAL'
}

# Lowest VMware Tools release per target (#253), and the release Broadcom
# recommends. 2019 and 2022: Broadcom's guest OS compatibility table (KB
# 313371). 2025: 12.5.0, the first release with drivers certified for it;
# Broadcom's IPU KB says to update Tools first.
# Verified: see $script:FactSources.VMwareToolsMinimum.
$script:VMwareToolsMinimum = @{
    '2019' = @{ Minimum = '10.1.0'; Recommended = '' }
    '2022' = @{ Minimum = '10.3.5'; Recommended = '12.0.0' }
    '2025' = @{ Minimum = '12.5.0'; Recommended = '' }
}

# VMware Tools releases with their dates (#279), newest first, from 11.0.0 on:
# Broadcom KB 304809 "Build numbers and versions of VMware Tools". Used to say
# how far behind an installed version is; endoflife.date has no VMware Tools.
# Verified: see $script:FactSources.VMwareToolsReleases.
$script:VMwareToolsReleases = @(
    @{ Version = '13.1.6'; Released = '2026-10-30' }
    @{ Version = '13.1.5'; Released = '2026-09-03' }
    @{ Version = '13.1.0'; Released = '2026-05-12' }
    @{ Version = '13.0.10'; Released = '2026-01-20' }
    @{ Version = '13.0.5'; Released = '2025-09-29' }
    @{ Version = '13.0.1'; Released = '2025-07-15' }
    @{ Version = '13.0.0'; Released = '2025-06-17' }
    @{ Version = '12.5.4'; Released = '2025-09-29' }
    @{ Version = '12.5.3'; Released = '2025-07-15' }
    @{ Version = '12.5.2'; Released = '2025-05-12' }
    @{ Version = '12.5.1'; Released = '2025-03-25' }
    @{ Version = '12.5.0'; Released = '2024-10-08' }
    @{ Version = '12.4.5'; Released = '2024-06-07' }
    @{ Version = '12.4.0'; Released = '2024-03-21' }
    @{ Version = '12.3.5'; Released = '2023-10-26' }
    @{ Version = '12.3.0'; Released = '2023-08-31' }
    @{ Version = '12.2.6'; Released = '2023-08-17' }
    @{ Version = '12.2.5'; Released = '2023-06-13' }
    @{ Version = '12.2.0'; Released = '2023-03-07' }
    @{ Version = '12.1.5'; Released = '2022-11-29' }
    @{ Version = '12.1.0'; Released = '2022-08-23' }
    @{ Version = '12.0.6'; Released = '2022-07-21' }
    @{ Version = '12.0.5'; Released = '2022-05-24' }
    @{ Version = '12.0.0'; Released = '2022-03-01' }
    @{ Version = '11.3.5'; Released = '2021-09-23' }
    @{ Version = '11.3.0'; Released = '2021-06-17' }
    @{ Version = '11.2.6'; Released = '2021-04-29' }
    @{ Version = '11.2.5'; Released = '2021-01-12' }
    @{ Version = '11.2.1'; Released = '2020-12-10' }
    @{ Version = '11.2.0'; Released = '2020-10-15' }
    @{ Version = '11.1.5'; Released = '2020-08-18' }
    @{ Version = '11.1.1'; Released = '2020-06-18' }
    @{ Version = '11.1.0'; Released = '2020-05-07' }
    @{ Version = '11.0.6'; Released = '2020-04-07' }
    @{ Version = '11.0.5'; Released = '2020-01-14' }
    @{ Version = '11.0.1'; Released = '2019-10-17' }
    @{ Version = '11.0.0'; Released = '2019-09-19' }
)
# More than this many months between the installed release and the newest one is a WARNING (#279).
$script:VMwareToolsBehindWarnMonths = 24

function Get-VMwareToolsAgeDecision {
    # Pure (#279): how far behind the newest VMware Tools release an installed
    # version is, from the dated release table. Kind is Current, Behind,
    # OlderThanTable, NewerThanTable, NotListed or Unparsable. A version that
    # is not in the table is never called current. Status is '' when there is
    # nothing to add to the row (unparsable: the caller already says so).
    param([string]$Version, [string]$TableChecked = '')
    $parsed = $null
    $clean = ([regex]::Match([string]$Version, '^\d+(\.\d+){1,3}')).Value
    if (-not $clean -or -not [version]::TryParse($clean, [ref]$parsed)) {
        return [pscustomobject]@{ Kind = 'Unparsable'; Status = ''; Text = ''; ReleasesBehind = $null; MonthsBehind = $null }
    }
    $build = $parsed.Build; if ($build -lt 0) { $build = 0 }
    $three = New-Object System.Version $parsed.Major, $parsed.Minor, $build
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $table = @($script:VMwareToolsReleases | ForEach-Object { [pscustomobject]@{ Version = [version]$_.Version; Text = $_.Version; Released = [datetime]::ParseExact($_.Released, 'yyyy-MM-dd', $inv) } } | Sort-Object Version -Descending)
    $newest = $table[0]; $oldest = $table[$table.Count - 1]
    $checked = ''; if ($TableChecked) { $checked = ', table checked ' + $TableChecked }
    $newestText = $newest.Text + ' (' + $newest.Released.ToString('yyyy-MM-dd', $inv) + ')'
    $months = { param([datetime]$from, [datetime]$to) [int](($to.Year - $from.Year) * 12 + ($to.Month - $from.Month)) }
    if ($three -gt $newest.Version) {
        return [pscustomobject]@{ Kind = 'NewerThanTable'; Status = 'OK'; ReleasesBehind = 0; MonthsBehind = 0
            Text = ('Newer than ' + $newestText + ', the newest release this script knows' + $checked + ': it cannot say whether a newer one exists.') }
    }
    if ($three -lt $oldest.Version) {
        $m = & $months $oldest.Released $newest.Released
        return [pscustomobject]@{ Kind = 'OlderThanTable'; Status = 'WARNING'; ReleasesBehind = $table.Count; MonthsBehind = $m
            Text = ('Older than ' + $oldest.Text + ' (' + $oldest.Released.ToString('yyyy-MM-dd', $inv) + '), the oldest release in the table: more than ' + $m + ' months and ' + ($table.Count - 1) + ' releases behind ' + $newestText + '.') }
    }
    $hit = @($table | Where-Object { $_.Version -eq $three }) | Select-Object -First 1
    if (-not $hit) {
        $earlier = @($table | Where-Object { $_.Version -lt $three }) | Select-Object -First 1
        return [pscustomobject]@{ Kind = 'NotListed'; Status = 'MANUAL'; ReleasesBehind = $null; MonthsBehind = $null
            Text = ('Version ' + $three.ToString() + ' is not in Broadcom''s release list as this script knows it' + $checked + '; the nearest earlier release is ' + $earlier.Text + ' (' + $earlier.Released.ToString('yyyy-MM-dd', $inv) + '). Check by hand how far behind ' + $newestText + ' it is.') }
    }
    if ($hit.Version -eq $newest.Version) {
        return [pscustomobject]@{ Kind = 'Current'; Status = 'OK'; ReleasesBehind = 0; MonthsBehind = 0
            Text = ('Released ' + $hit.Released.ToString('yyyy-MM-dd', $inv) + ': the newest release this script knows' + $checked + '.') }
    }
    # Releases behind: every release published after the installed one.
    $behind = @($table | Where-Object { $_.Released -gt $hit.Released -or ($_.Released -eq $hit.Released -and $_.Version -gt $hit.Version) }).Count
    $m = & $months $hit.Released $newest.Released
    $status = 'OK'; if ($m -gt $script:VMwareToolsBehindWarnMonths) { $status = 'WARNING' }
    return [pscustomobject]@{ Kind = 'Behind'; Status = $status; ReleasesBehind = $behind; MonthsBehind = $m
        Text = ('Released ' + $hit.Released.ToString('yyyy-MM-dd', $inv) + ': ' + $behind + ' release(s) and ' + $m + ' month(s) behind ' + $newestText + $checked + '.') }
}

function Get-VMwareToolsDecision {
    param([string]$Version, [string]$Target)
    if (-not $Version) {
        return [pscustomobject]@{ Status='ACTION'; Text='VMware Tools not found. Install current VMware Tools before IPU (PVSCSI/VMXNET3 and other VMware drivers).' }
    }
    $parsed = $null
    $clean = ([regex]::Match($Version, '^\d+(\.\d+){1,3}')).Value
    if (-not $clean -or -not [version]::TryParse($clean, [ref]$parsed)) {
        return [pscustomobject]@{ Status='MANUAL'; Text=("VMware Tools version '" + $Version + "' could not be parsed. Confirm it is current.") }
    }
    # [version]'12.5' has no build part (-1) and so sorts below '12.5.0'; compare with three parts (#253).
    if ($parsed.Build -lt 0) { $parsed = New-Object System.Version $parsed.Major, $parsed.Minor, 0 }
    $rule = $script:VMwareToolsMinimum[$Target]
    if ($Target -eq '2025' -and $parsed -lt [version]'12.5.0') {
        return [pscustomobject]@{ Status='ACTION'; Text=('VMware Tools ' + $clean + ' predates 12.5.0, the first release with drivers certified for Windows Server 2025. Update VMware Tools before IPU.') }
    }
    if ($rule -and $parsed -lt [version]$rule.Minimum) {
        return [pscustomobject]@{ Status='ACTION'; Text=('VMware Tools ' + $clean + ' is older than ' + $rule.Minimum + ', the lowest release Broadcom lists as compatible with ' + (Get-ReleaseDisplayName $Target) + '. Update VMware Tools before IPU.') }
    }
    if ($rule -and $rule.Recommended -and $parsed -lt [version]$rule.Recommended) {
        return [pscustomobject]@{ Status='OK'; Text=('VMware Tools ' + $clean + ' is compatible with ' + (Get-ReleaseDisplayName $Target) + '; Broadcom recommends ' + $rule.Recommended + ' or later. Update to the latest release before IPU.') }
    }
    return [pscustomobject]@{ Status='OK'; Text=('VMware Tools ' + $clean + '. Update to the latest release before IPU, as Broadcom recommends.') }
}

function Get-FeatureLifecycleDismName {
    # Pure (#464): the DISM optional features worth reading for this upgrade -
    # those of the rows whose removal the upgrade crosses. Empty means the
    # check does not need to ask DISM at all.
    param([string]$Source, [string]$Target)
    $si = $script:ReleaseOrder.IndexOf($Source); $ti = $script:ReleaseOrder.IndexOf($Target)
    $names = @()
    foreach ($f in $script:FeatureLifecycle) {
        if (-not $f.Dism) { continue }
        $ri = $script:ReleaseOrder.IndexOf($f.Release)
        if ($ri -le $ti -and $si -lt $ri) { $names += @($f.Dism) }
    }
    return ,@($names | Sort-Object -Unique)
}

function ConvertFrom-DismFeatureTable {
    # Pure (#464): the enabled feature names in the output of
    # "dism /online /english /get-features /format:table".
    param([string[]]$Lines)
    $out = @()
    foreach ($line in @($Lines)) {
        if ([string]$line -match '^\s*([^|]+?)\s*\|\s*(Enabled|Enable Pending)\s*$') { $out += $Matches[1] }
    }
    return ,$out
}

function Get-FeatureLifecycleFinding {
    # Pure. Source is the release the server runs, Target the release it is
    # upgraded to. A removal applies when the upgrade crosses the release that
    # removed the feature: source older, target the same or newer (#464; an
    # upgrade from 2012 R2 to 2019 crosses the 2016 removals). An unknown
    # source counts as older than every release. A feature that is no longer
    # developed stays so in every later release, until one removes it.
    # OptionalFeatures: enabled DISM optional features, for the rows that name one.
    param([string[]]$InstalledFeatures, [string]$Target, [string]$Source = '', [string[]]$OptionalFeatures = @())
    $out = @()
    $si = $script:ReleaseOrder.IndexOf($Source); $ti = $script:ReleaseOrder.IndexOf($Target)
    $present = @{}
    foreach ($f in $script:FeatureLifecycle) {
        if ($script:ReleaseOrder.IndexOf($f.Release) -gt $ti) { continue }
        $how = ''
        if ($InstalledFeatures -contains $f.Feature) { $how = 'Feature ' + $f.Feature + ' is installed' }
        else {
            $dism = @(@($f.Dism) | Where-Object { $_ -and $OptionalFeatures -contains $_ })
            if ($dism.Count -gt 0) { $how = 'DISM optional feature ' + ($dism -join ', ') + ' is enabled' }
        }
        if ($how) { $present[$f.Feature + '|' + $f.State] = [pscustomobject]@{ Row = $f; How = $how } }
    }
    $removed = @{}
    foreach ($p in $present.Values) {
        $f = $p.Row
        if ($f.State -eq 'Deprecated') { continue }
        if ($si -ge $script:ReleaseOrder.IndexOf($f.Release)) { continue }
        $removed[$f.Feature] = $true
        $where = 'removed in ' + (Get-ReleaseDisplayName $f.Release)
        if ($f.Release -ne $Target) { $where += ', which this upgrade to ' + (Get-ReleaseDisplayName $Target) + ' passes' }
        if ($f.State -eq 'BlocksSetup') {
            $text = $f.Name + ' is ' + $where + ', and Windows Setup refuses to upgrade while it is installed. Remove it before IPU.'
            if ($f.Note) { $text += ' ' + $f.Note }
            $out += [pscustomobject]@{ Status='BLOCKER'; Kind='Finding'; Feature=$f.Feature; Name=$f.Name; Release=$f.Release; Message=$p.How; Text=$text; Command=$(if ($f.CommandId) { (Get-RecommendationCommand $f.CommandId).Command } else { '' }); Link=[string]$f.Link }
        } else {
            $out += [pscustomobject]@{ Status='ACTION'; Kind='Finding'; Feature=$f.Feature; Name=$f.Name; Release=$f.Release; Message=$p.How; Command=''; Link=''
                Text=($f.Name + ' is ' + $where + '. Find out what uses it and plan a replacement before IPU; it will not be available afterwards.') }
        }
    }
    foreach ($p in $present.Values) {
        $f = $p.Row
        if ($f.State -ne 'Deprecated' -or $removed.ContainsKey($f.Feature)) { continue }
        $out += [pscustomobject]@{ Status='WARNING'; Kind='Observation'; Feature=$f.Feature; Name=$f.Name; Release=$f.Release; Message=$p.How; Command=''; Link=''
            Text=($f.Name + ' is no longer developed by Microsoft (since ' + (Get-ReleaseDisplayName $f.Release) + '). It still works after IPU; plan a replacement.') }
    }
    return ,@($out | Sort-Object @{ Expression = { @('BLOCKER','ACTION','WARNING').IndexOf($_.Status) } }, Name)
}

function Get-CompatScanArgument {
    # Pure (#482): the arguments of Setup's compatibility scan. Scan only, no
    # dynamic update. Windows Server 2025 Setup does not run unattended without
    # /eula accept, so it gets the switch from the start. Older media get it
    # only on request: when Setup itself answered that it needs it.
    param([int]$ImageIndex, [string]$TargetServerVersion, [bool]$AcceptEula = $false)
    $arguments = @('/auto','upgrade','/quiet','/compat','scanonly','/imageindex',[string]$ImageIndex,'/dynamicupdate','disable')
    if ($AcceptEula -or $TargetServerVersion -eq '2025') { $arguments += @('/eula','accept') }
    return ,$arguments
}

function Test-CompatScanEulaRetry {
    # Pure (#482): Setup stopped at once because it wants the licence terms
    # accepted, and the switch was not passed. One more run with it is due.
    param($ExitCode, [string[]]$Arguments)
    if ($null -eq $ExitCode) { return $false }
    if (@($Arguments) -contains '/eula') { return $false }
    return ((Get-CompatScanDecision $ExitCode).Code -eq '0xC190010E')
}

function Get-CompatScanDecision {
    # Exit codes documented for setup.exe /Compat ScanOnly.
    param([object]$ExitCode)
    if ($null -eq $ExitCode) { return [pscustomobject]@{ Status='MANUAL'; Code=''; Text='Setup returned no exit code.' } }
    $n = [int64]$ExitCode
    if ($n -lt 0) { $n += 4294967296 }   # signed Int32 exit code -> unsigned
    $hex = '0x' + $n.ToString('X8')
    switch ($hex) {
        '0xC1900210' { return [pscustomobject]@{ Status='OK';      Code=$hex; Text='Setup found no compatibility issues.' } }
        '0xC1900208' { return [pscustomobject]@{ Status='ACTION';  Code=$hex; Text='Setup found compatibility issues (typically an incompatible application or driver). See the CompatData XML.' } }
        '0xC1900204' { return [pscustomobject]@{ Status='BLOCKER'; Code=$hex; Text='Setup reports that an upgrade keeping files and apps is not available with this media (edition, installation type or language mismatch).' } }
        '0xC1900200' { return [pscustomobject]@{ Status='BLOCKER'; Code=$hex; Text='Setup reports that this server is not eligible for the target version.' } }
        '0xC190020E' { return [pscustomobject]@{ Status='ACTION';  Code=$hex; Text='Setup reports insufficient free disk space.' } }
        '0xC1900215' { return [pscustomobject]@{ Status='MANUAL';  Code=$hex; Text='Setup needs an image index; no matching image was selected.' } }
        '0xC190010E' { return [pscustomobject]@{ Status='MANUAL';  Code=$hex; Text='Setup needs EULA acceptance for unattended use.' } }
    }
    return [pscustomobject]@{ Status='MANUAL'; Code=$hex; Text=('Unexpected Setup result ' + $hex + '. Review the Panther logs.') }
}

function Test-PendingRenameHarmless {
    # Pure (#158): true when every pending rename is an installer leftover -
    # MSI rollback files in C:\Config.Msi or the Edge updater folder.
    param([object[]]$Values)
    $paths = @($Values | Where-Object { $_ } | ForEach-Object { ([string]$_ -replace '^!','' -replace '^\\\?\?\\','').Trim() } | Where-Object { $_ })
    if ($paths.Count -eq 0) { return $false }
    return (@($paths | Where-Object { $_ -notmatch '\\Config\.Msi(\\[^\\]+\.rb[fs])?\\?$' -and $_ -notmatch '\\Microsoft\\EdgeUpdate\\' }).Count -eq 0)
}

function ConvertTo-PendingRenamePath {
    # PendingFileRenameOperations holds pairs (source, destination); show the
    # first few sources so the owning product is recognisable.
    param([object[]]$Values, [int]$Max = 5)
    $paths = @()
    foreach ($v in @($Values)) {
        # A destination prefixed with '!' means "replace the existing file";
        # strip it with the \??\ prefix so both forms show the same path.
        $p = ([string]$v -replace '^!','' -replace '^\\\?\?\\','').Trim()
        if ($p -and $paths -notcontains $p) { $paths += $p }
    }
    $shown = @($paths | Select-Object -First $Max)
    if ($paths.Count -gt $Max) { $shown += ('... and ' + ($paths.Count - $Max) + ' more') }
    return ,$shown
}

# Changes Microsoft makes during an upgrade (#158), so the post-upgrade
# comparison can call them expected instead of reporting them as problems.
# Verified: see $script:FactSources.ExpectedWindowsChanges.
# Services that newer Windows starts on demand (trigger start, Manual). BITS
# (#445) is delayed auto-start while it has jobs and demand start when it has
# none (learn.microsoft.com/windows/win32/bits/bits-startup-type), so a
# stopped, Manual BITS after the upgrade is its normal state.
$script:ExpectedManualServices = @('IKEEXT','NlaSvc','BITS')
# Services and features removed or renamed in newer Windows Server releases:
$script:ExpectedRemovedServices = @('tiledatamodelsvc')
# AzureArcSetup is a Feature on Demand (a capability) from Windows Server
# 2025 on, so it is no longer listed as a feature after the upgrade (#197).
# The three Server-Gui / User-Interfaces features (#445) exist only in 2012
# and 2012 R2: from 2016 on the desktop is fixed at installation and is no
# longer a feature (Microsoft Windows Server blog, 2017-04-05, "Switching
# between Windows Server 2016 Server Core and Desktop Experience").
$script:ExpectedRemovedFeatures = @('PowerShell-V2','PowerShell-ISE','Windows-Defender-Features','Windows-Defender-Gui','AzureArcSetup','Server-Gui-Mgmt-Infra','Server-Gui-Shell','User-Interfaces-Infra')

# Post mode (#445): the checks run again after the upgrade, and some of their
# rows are advice for BEFORE it ("add CPU for the change window", "back up
# IIS before the IPU"). After the upgrade that advice is not a finding. Each
# rule names the rows it is for (Area and Item are regular expressions, Status
# the statuses it applies to, Rec an optional regular expression on the
# recommendation, so a row with other advice under the same name is left
# alone) and what becomes of them:
#   To      'INFO' = documentation only (no longer counted); '' = status kept
#   Text    the recommendation after the upgrade; {Item} is the row's item.
#           Not given = the recommendation is kept.
#   Replace @(pattern, text): a wording change inside the recommendation.
# What was lost in the upgrade is reported by the comparison, not by these rows.
$script:PostModeRules = @(
    @{ Area = '^PERFORMANCE$';        Item = '^(LogicalProcessors|MemoryGB)$';              Status = @('WARNING','ACTION'); To = 'INFO'; Text = '' }
    @{ Area = '^STORAGE$';            Item = '^PartitionAfterC$';                           Status = @('WARNING');          To = 'INFO'; Text = 'A partition after C: blocks a simple extension of C:. The RecoveryPartitionAfterC row says which one it is and how to remove it.' }
    @{ Area = '^WORKLOAD$';           Item = '^(?!VDI: )';                                  Status = @('WARNING');          To = 'INFO'; Text = 'Test {Item} after the upgrade and get its owner''s confirmation that it works.' }
    @{ Area = '^IIS$';                Item = '^Web-Server$';                                Status = @('WARNING');          To = 'INFO'; Text = 'Check that every site and application pool has started and that the bindings answer.' }
    @{ Area = '^ANTIVIRUS$';          Item = '.';                                           Status = @('WARNING');          To = 'INFO'; Rec = '^Confirm this version supports'; Text = 'Check in the console of the product that the agent on this server reports again.' }
    @{ Area = '^RDS$';                Item = '^(RDSessionHost|RDLicensingServer)$';         Status = @('ACTION');           To = 'INFO'; Text = 'Check that sessions connect and that the RDS licensing is valid for the new release.' }
    @{ Area = '^NETWORK$';            Item = '^LBFO team: ';                                Status = @('ACTION');           To = 'INFO'; Rec = '^Microsoft requires NIC Teaming to be disabled'; Text = 'Check that the team is up with all its members, and that the switch ports are set as they were.' }
    @{ Area = '^PKI$';                Item = '^(CertificationAuthority|ADCSRoleServices)$'; Status = @('ACTION');           To = 'INFO'; Text = 'Check with the PKI team that the CA service runs, issues a certificate and publishes its CRL.' }
    @{ Area = '^SECURITY$';           Item = '^BitLocker';                                  Status = @('WARNING');          To = 'INFO'; Rec = 'before IPU'; Text = 'Check that BitLocker protection is on (manage-bde -status).' }
    @{ Area = '^RDP$';                Item = '^DriveRedirection$';                          Status = @('WARNING');          To = 'INFO'; Text = '' }
    @{ Area = '^RDP$';                Item = '^RDPAccessReadiness$';                        Status = @('MANUAL');           To = 'INFO'; Rec = '^Test (an end-to-end RDP logon with the account|RDP end-to-end before)'; Text = 'Test an RDP logon to the upgraded server.' }
    @{ Area = '^LICENSING$';          Item = '^OEMLicense$';                                Status = @('WARNING');          To = 'INFO'; Text = 'The activation row shows the state after the upgrade.' }
    @{ Area = '^NETWORK_DEPENDENCY$'; Item = '^HostsFile$';                                 Status = @('MANUAL');           To = 'INFO'; Rec = '^Confirm owner and purpose'; Text = 'Entries lost in the upgrade are listed in the post-upgrade comparison. Test the name resolution that depends on the entries.' }
    @{ Area = '^NETWORK_DEPENDENCY$'; Item = '^StaticRoutes$';                              Status = @('MANUAL');           To = 'INFO'; Rec = '^Confirm each static route'; Text = 'Routes lost in the upgrade are listed in the post-upgrade comparison. Test the destinations that depend on the routes.' }
    @{ Area = '^FILE_SHARES$';        Item = '^FileShares$';                                Status = @('WARNING');          To = 'INFO'; Text = 'Shares lost in the upgrade are listed in the post-upgrade comparison. Test access from a client with the share owners.' }
    @{ Area = '^ACCESS$';             Item = '^DomainMembership$';                          Status = @('WARNING');          To = 'INFO'; Text = '' }
    @{ Area = '^PLATFORM$';           Item = '^(PhysicalOrVirtual|CloudProvider)$';         Status = @('MANUAL');           To = 'INFO'; Rec = '^(Validate model|Microsoft defers)'; Text = '' }
    @{ Area = '^FEATURE_LIFECYCLE$';  Item = '.';                                           Status = @('WARNING','ACTION','BLOCKER'); To = 'INFO' }
    @{ Area = '^DRIVERS$';            Item = '^UnsignedDrivers$';                           Status = @('WARNING');          To = '';     Text = 'Unsigned drivers may not load on the new release. Check in Device Manager that every device works.' }
    @{ Area = '^GROUP_POLICY$';       Item = '^GPO: ';                                      Status = @('WARNING');          To = '';     Rec = 'before the change'; Text = 'The server now reports the new release. Check that this WMI filter matches (or excludes) it as intended. A GPO that stopped applying is listed in the post-upgrade comparison.' }
    @{ Area = '^WINDOWS_HEALTH$';     Item = '^LatestUpdate$';                              Status = @('WARNING','MANUAL'); To = '';     Rec = 'before IPU'; Text = 'Install the latest cumulative update.' }
    @{ Area = '^WINDOWS_HEALTH$';     Item = '^PendingReboot$';                             Status = @('WARNING','ACTION'); To = '';     Replace = @('Reboot in the pre-change window', 'Reboot the server') }
)

function Get-PostModeRow {
    # Pure (#445): what a row becomes in a Post run. $null = unchanged. Only a
    # row that counts (kind Finding) is touched; the first rule that matches
    # decides. A row made INFO loses its command: it was for before the upgrade.
    param([string]$Area, [string]$Item, [string]$Status, [string]$Kind, [string]$Recommendation, [object[]]$Rules = $script:PostModeRules)
    if ($Kind -ne 'Finding') { return $null }
    foreach ($rule in @($Rules)) {
        if ($Area -notmatch $rule.Area -or $Item -notmatch $rule.Item) { continue }
        if (@($rule.Status) -notcontains $Status) { continue }
        if ($rule.ContainsKey('Rec') -and $rule['Rec'] -and $Recommendation -notmatch $rule['Rec']) { continue }
        $out = [ordered]@{ Status = $Status; Kind = $Kind; Recommendation = $Recommendation; DropCommand = $false }
        if ($rule['To'] -eq 'INFO') { $out.Status = 'INFO'; $out.Kind = 'Evidence'; $out.DropCommand = $true }
        if ($rule.ContainsKey('Text')) { $out.Recommendation = ([string]$rule['Text']).Replace('{Item}', $Item) }
        elseif ($rule.ContainsKey('Replace')) { $out.Recommendation = $Recommendation -replace [string]$rule['Replace'][0], [string]$rule['Replace'][1] }
        return [pscustomobject]$out
    }
    return $null
}
# Well-known Windows ports and the service that opens them, for baselines
# without port owners (4.3.0 and older).
$script:KnownPortServices = @{ 'UDP:500' = 'IKEEXT'; 'UDP:4500' = 'IKEEXT'; 'UDP:1900' = 'SSDPSRV'; 'TCP:2869' = 'SSDPSRV'; 'TCP:5357' = 'FDResPub'; 'UDP:3702' = 'FDResPub' }

# Windows' per-user service templates; each signed-in user gets an instance
# named <template>_<LUID>. Verified: see $script:FactSources.PerUserServices.
$script:PerUserServiceTemplates = @(
    'AarSvc','BluetoothUserService','CaptureService','cbdhsvc','CloudBackupRestoreSvc','CDPUserSvc','ConsentUxUserSvc',
    'PimIndexMaintenanceSvc','CredentialEnrollmentManagerUserSvc','DeviceAssociationBrokerSvc','DevicePickerUserSvc',
    'DevicesFlowUserSvc','BcastDVRUserService','MessagingService','NPSMSvc','P9RdrService','PenService','PrintWorkflowUserSvc',
    'OneSyncSvc','UdkUserSvc','UserDataSvc','UnistoreSvc','webthreatdefusersvc','WpnUserService'
)

function ConvertTo-ServiceBaseName {
    # Pure (#158, #247): per-user services carry a random suffix that changes
    # (CDPUserSvc_1a2b3c), so compare them by their base name. Only a name
    # that starts with a known Windows template is a per-user service: a
    # service such as AppSvc_DB01 or Backup_2016 keeps its full name.
    param([string]$Name)
    if ($Name -match '^(.+)_[0-9a-fA-F]{4,}$' -and $script:PerUserServiceTemplates -contains $Matches[1]) { return $Matches[1] }
    return $Name
}

function Test-WindowsPerUserTask {
    # Pure (#214): the RSS feed synchronisation task Windows creates at the
    # root of the task library for each user who signs in.
    param([string]$FullName)
    return ($FullName -match '^\\User_Feed_Synchronization-\{[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\}$')
}

function ConvertTo-TaskBaseName {
    # Pure (#196): some updaters put their version and a GUID in the task
    # name and rename the task when they update
    # (\Vendor\UpdaterTaskSystem1.2.3.4{GUID}). Compare tasks without them.
    param([string]$Name)
    $n = $Name -replace '\{[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\}$', ''
    return ($n -replace '\d+(\.\d+){1,3}$', '')
}

function Get-NetBiosSettingText {
    # Pure (#149): Win32_NetworkAdapterConfiguration.TcpipNetbiosOptions in words.
    param($Option)
    switch ([string]$Option) {
        '0' { return 'Default (set by DHCP)' }
        '1' { return 'Enabled' }
        '2' { return 'Disabled' }
        default { return 'Unknown' }
    }
}

function ConvertTo-NetworkAdapterRecord {
    # Pure (#149): one enabled adapter's IP configuration as a plain record
    # for the report row, the snapshot and the per-adapter comparison. The
    # MAC address is the key, because Setup can rename adapters.
    param($Config, [string]$Name, $VlanId = $null)
    $addresses = @($Config.IPAddress | Where-Object { $_ })
    $ipv4 = @($addresses | Where-Object { [string]$_ -match '^\d+\.\d+\.\d+\.\d+$' } | ForEach-Object { [string]$_ })
    $ipv6 = @($addresses | Where-Object { [string]$_ -match ':' } | ForEach-Object { [string]$_ })
    $masks = @($Config.IPSubnet | Where-Object { [string]$_ -match '^\d+\.\d+\.\d+\.\d+$' } | ForEach-Object { [string]$_ })
    $wins = @(@($Config.WINSPrimaryServer, $Config.WINSSecondaryServer) | Where-Object { $_ } | ForEach-Object { [string]$_ })
    $vlan = ''
    if ($null -ne $VlanId -and [string]$VlanId -ne '' -and [string]$VlanId -ne '0') { $vlan = [string]$VlanId }
    $metric = ''
    if ($null -ne $Config.IPConnectionMetric) { $metric = [string]$Config.IPConnectionMetric }
    return [pscustomobject]@{
        Name          = $Name
        Mac           = (([string]$Config.MACAddress).ToUpperInvariant() -replace '-', ':')
        IPv4          = $ipv4
        Mask          = $masks
        IPv6          = $ipv6
        Gateway       = @($Config.DefaultIPGateway | Where-Object { $_ } | ForEach-Object { [string]$_ })
        Dns           = @($Config.DNSServerSearchOrder | Where-Object { $_ } | ForEach-Object { [string]$_ })
        Suffix        = [string]$Config.DNSDomain
        SuffixSearch  = @($Config.DNSDomainSuffixSearchOrder | Where-Object { $_ } | ForEach-Object { [string]$_ })
        RegisterInDns = [bool]$Config.FullDNSRegistrationEnabled
        RegisterSuffix = [bool]$Config.DomainDNSRegistrationEnabled
        Wins          = $wins
        NetBios       = Get-NetBiosSettingText $Config.TcpipNetbiosOptions
        Metric        = $metric
        Dhcp          = [bool]$Config.DHCPEnabled
        Vlan          = $vlan
    }
}

function ConvertTo-MacKey {
    # Pure (#149): 00-50-56-AA-00-01 and 00:50:56:aa:00:01 are the same adapter.
    param([string]$Mac)
    return (($Mac -replace '[^0-9A-Fa-f]', '').ToUpperInvariant())
}

function Get-NetworkAdapterDetail {
    # Pure (#149): the report details of one adapter record.
    param($Adapter)
    $onOff = { param($b) if ($b) { 'Yes' } else { 'No' } }
    $d = @(
        ('Gateway=' + (@($Adapter.Gateway) -join ',')),
        ('DNS=' + (@($Adapter.Dns) -join ',')),
        ('DHCP=' + [bool]$Adapter.Dhcp),
        ('MAC=' + [string]$Adapter.Mac)
    )
    if (@($Adapter.IPv6).Count -gt 0) { $d += ('IPv6=' + (@($Adapter.IPv6) -join ',')) }
    $d += ('DNS suffix=' + $(if ($Adapter.Suffix) { [string]$Adapter.Suffix } else { '(none)' }))
    if (@($Adapter.SuffixSearch).Count -gt 0) { $d += ('Suffix search list=' + (@($Adapter.SuffixSearch) -join ',')) }
    $d += ('Register in DNS=' + (& $onOff $Adapter.RegisterInDns) + ', with suffix=' + (& $onOff $Adapter.RegisterSuffix))
    $d += ('WINS=' + $(if (@($Adapter.Wins).Count -gt 0) { @($Adapter.Wins) -join ',' } else { '(none)' }))
    $d += ('NetBIOS over TCP/IP=' + [string]$Adapter.NetBios)
    if ($Adapter.Metric) { $d += ('Metric=' + [string]$Adapter.Metric) }
    if ($Adapter.Vlan) { $d += ('VLAN=' + [string]$Adapter.Vlan) }
    return ,$d
}

function Compare-NetworkAdapter {
    # Pure (#149): compares the adapters before and after the upgrade, matched
    # by MAC address (Setup can rename adapters). One row per changed adapter,
    # with every difference in the details and the worst status. Addresses
    # lost on a static adapter are an ACTION; on DHCP a WARNING (a new lease).
    param($Before, $After)
    $rows = @()
    $make = { param($st,$item,$val,$det,$rec) [pscustomobject]@{ Status=$st; Item=$item; Value=$val; Details=$det; Recommendation=$rec } }
    $list = { param($v) $x = @($v | Where-Object { $_ } | ForEach-Object { [string]$_ }); if ($x.Count -eq 0) { '(none)' } else { $x -join ',' } }
    $set = { param($v) (@($v | Where-Object { $_ } | ForEach-Object { ([string]$_).ToLowerInvariant() } | Sort-Object -Unique) -join ',') }
    $rank = { param($s) $script:StatusOrder.IndexOf($s) }
    $restore = 'Compare with the network evidence file saved before the upgrade (ipconfig /all, netsh interface dump) and put back what should not have changed. Test name resolution and access from a client.'
    $now = @{}
    foreach ($a in @($After | Where-Object { $_ -and $_.Mac })) { $now[(ConvertTo-MacKey ([string]$a.Mac))] = $a }
    $seen = @{}
    foreach ($b in @($Before | Where-Object { $_ -and $_.Mac })) {
        $key = ConvertTo-MacKey ([string]$b.Mac)
        $seen[$key] = $true
        if (-not $now.ContainsKey($key)) {
            if (@($b.IPv4 | Where-Object { $_ }).Count -gt 0) {
                $rows += (& $make 'ACTION' ('Network adapter missing after upgrade: ' + $b.Name) ('MAC=' + [string]$b.Mac) ('Before: IPv4=' + (& $list $b.IPv4) + '; Gateway=' + (& $list $b.Gateway) + '; DNS=' + (& $list $b.Dns) + '; DHCP=' + [bool]$b.Dhcp) ('No enabled adapter has this MAC address now. Check Device Manager and the virtual hardware, then restore the IP configuration on the right adapter. ' + $restore))
            }
            continue
        }
        $a = $now[$key]
        # A list and a hashtable, so the helper below (a child scope) can add to them.
        $changes = New-Object System.Collections.Generic.List[string]
        $state = @{ Worst = 'INFO' }
        $staticNow = (-not [bool]$b.Dhcp -or -not [bool]$a.Dhcp)
        $addrStatus = $(if ($staticNow) { 'ACTION' } else { 'WARNING' })
        $add = {
            param($st, $text)
            $changes.Add([string]$text)
            if ((& $rank $st) -lt (& $rank $state.Worst)) { $state.Worst = $st }
        }
        if ([bool]$b.Dhcp -ne [bool]$a.Dhcp) { & $add 'ACTION' ('DHCP: before ' + [bool]$b.Dhcp + ', now ' + [bool]$a.Dhcp) }
        $lost4 = @(@($b.IPv4) | Where-Object { $_ -and @($a.IPv4) -notcontains $_ })
        if ($lost4.Count -gt 0) { & $add $addrStatus ('IPv4: before ' + (& $list $b.IPv4) + ', now ' + (& $list $a.IPv4)) }
        else {
            # Nothing lost: an address that is new is only worth a note (#247).
            $added4 = @(@($a.IPv4) | Where-Object { $_ -and @($b.IPv4) -notcontains $_ })
            if ($added4.Count -gt 0) { & $add 'INFO' ('IPv4 added: ' + (& $list $added4)) }
        }
        # The subnet mask of an address that is still there. Mask and IPv4 lists run in step (#247).
        $maskOf = { param($rec, $ip) $i = [array]::IndexOf(@($rec.IPv4), $ip); if ($i -ge 0 -and $i -lt @($rec.Mask).Count) { [string]@($rec.Mask)[$i] } else { '' } }
        foreach ($ip in @(@($b.IPv4) | Where-Object { $_ -and @($a.IPv4) -contains $_ })) {
            $maskBefore = & $maskOf $b $ip; $maskNow = & $maskOf $a $ip
            if ($maskBefore -and $maskNow -and $maskBefore -ne $maskNow) { & $add $addrStatus ('Subnet mask of ' + $ip + ': before ' + $maskBefore + ', now ' + $maskNow) }
        }
        if ((& $set $b.Gateway) -ne (& $set $a.Gateway)) { & $add $addrStatus ('Gateway: before ' + (& $list $b.Gateway) + ', now ' + (& $list $a.Gateway)) }
        # DNS server order matters for resolution, so the lists are compared in order.
        if ((& $list $b.Dns) -ne (& $list $a.Dns)) { & $add 'WARNING' ('DNS servers: before ' + (& $list $b.Dns) + ', now ' + (& $list $a.Dns)) }
        $global6 = { param($v) @($v | Where-Object { $_ -and [string]$_ -notmatch '^fe80:' }) }
        $lost6 = @(& $global6 $b.IPv6 | Where-Object { @($a.IPv6) -notcontains $_ })
        if ($lost6.Count -gt 0) { & $add 'WARNING' ('IPv6: before ' + (& $list (& $global6 $b.IPv6)) + ', now ' + (& $list (& $global6 $a.IPv6))) }
        if ([string]$b.Suffix -ne [string]$a.Suffix) { & $add 'WARNING' ('DNS suffix: before ' + (& $list $b.Suffix) + ', now ' + (& $list $a.Suffix)) }
        if ((& $list $b.SuffixSearch) -ne (& $list $a.SuffixSearch)) { & $add 'WARNING' ('Suffix search list: before ' + (& $list $b.SuffixSearch) + ', now ' + (& $list $a.SuffixSearch)) }
        # Old baselines (before 4.4.0) have no RegisterSuffix; "missing" is not "off" (#247).
        if ($b.PSObject.Properties['RegisterSuffix'] -and $a.PSObject.Properties['RegisterSuffix'] -and [bool]$b.RegisterSuffix -ne [bool]$a.RegisterSuffix) { & $add 'WARNING' ('Register with DNS suffix: before ' + [bool]$b.RegisterSuffix + ', now ' + [bool]$a.RegisterSuffix) }
        if ([bool]$b.RegisterInDns -ne [bool]$a.RegisterInDns) { & $add 'WARNING' ('Register in DNS: before ' + [bool]$b.RegisterInDns + ', now ' + [bool]$a.RegisterInDns) }
        if ((& $set $b.Wins) -ne (& $set $a.Wins)) { & $add 'WARNING' ('WINS: before ' + (& $list $b.Wins) + ', now ' + (& $list $a.Wins)) }
        if ($b.NetBios -and $a.NetBios -and [string]$b.NetBios -ne [string]$a.NetBios) { & $add 'WARNING' ('NetBIOS over TCP/IP: before ' + $b.NetBios + ', now ' + $a.NetBios) }
        if ([string]$b.Vlan -ne [string]$a.Vlan) { & $add 'ACTION' ('VLAN: before ' + (& $list $b.Vlan) + ', now ' + (& $list $a.Vlan)) }
        if ($b.Metric -and $a.Metric -and [string]$b.Metric -ne [string]$a.Metric) { & $add 'INFO' ('Metric: before ' + $b.Metric + ', now ' + $a.Metric) }
        if ([string]$b.Name -ne [string]$a.Name) { & $add 'INFO' ('Name: before ' + $b.Name + ', now ' + $a.Name) }
        $worst = $state.Worst
        if ($changes.Count -eq 0) { continue }
        $rec = $restore
        if ($worst -eq 'INFO') { $rec = 'Only the name or metric changed. Update scripts or monitoring that use the adapter name.' }
        $rows += (& $make $worst ('Network adapter changed: ' + $a.Name) ('MAC=' + [string]$a.Mac) (@($changes) -join '; ') $rec)
    }
    $new = @(@($After | Where-Object { $_ -and $_.Mac }) | Where-Object { -not $seen.ContainsKey((ConvertTo-MacKey ([string]$_.Mac))) })
    if ($new.Count -gt 0) {
        $rows += (& $make 'INFO' 'Network adapters new after upgrade' ('Count=' + $new.Count) ((@($new | ForEach-Object { [string]$_.Name + ' (MAC=' + [string]$_.Mac + ')' })) -join ', ') 'Adapters with a MAC address not seen before the upgrade. Expected when virtual hardware was changed; otherwise check that the IP configuration is on the right adapter.')
    }
    # Plain output (not ,$rows): callers wrap it in @(), and no rows is no output.
    return $rows
}

# Print servers (#148). Inbox virtual printers that every server has; they
# are not print-server work and are left out of the inventory.
$script:VirtualPrinterDrivers = '^(Microsoft Print To PDF|Microsoft XPS Document Writer( v4)?|Microsoft Shared Fax Driver|Send to Microsoft OneNote.*|Microsoft Software Printer Driver|Remote Desktop Easy Print)$'
$script:PrinterDriverDocUrl = 'https://learn.microsoft.com/en-us/windows-hardware/drivers/print/end-of-servicing-plan-for-third-party-printer-drivers-on-windows'

function ConvertFrom-GpoListKeyName {
    # Pure (#223): the position of a GPO-List subkey. Names are hexadecimal
    # numbers; anything else sorts last instead of failing.
    param([string]$Name)
    $n = 0
    if ([int]::TryParse($Name, [Globalization.NumberStyles]::HexNumber, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { return $n }
    return [int]::MaxValue
}

function Get-GpoFallbackNote {
    # Pure (#215): what the registry fallback for the applied GPOs found,
    # for the details of the MANUAL Group Policy row.
    param([int]$EntryCount, [int]$NamedCount, [string]$ErrorMessage = '', [bool]$KeyMissing = $false)
    $key = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\GPO-List'
    if ($KeyMissing) { return ('Registry fallback: the key ' + $key + ' does not exist') }
    if ($ErrorMessage) { return ('Registry fallback failed: ' + $ErrorMessage) }
    if ($EntryCount -eq 0) { return ('Registry fallback: ' + $key + ' has no entries') }
    if ($NamedCount -eq 0) { return ('Registry fallback: ' + $EntryCount + ' entries in ' + $key + ', none with a GPO name') }
    return ('Registry fallback: ' + $NamedCount + ' GPOs read')
}

function Get-EvidenceFolderPath {
    # Pure (#198): the folder for one evidence topic. PolicyEvidenceRoot,
    # when set, keeps the policy evidence where a site already has it.
    param([string]$Root, [string]$Topic, [string]$PolicyOverride = '')
    if ($Topic -eq 'Policy' -and $PolicyOverride) { return $PolicyOverride }
    return (Join-Path $Root $Topic)
}

function Get-EvidenceReadmeText {
    # Pure (#198): the README written into the evidence root.
    $lines = @(
        'IPU readiness assessment - evidence copies',
        '',
        'Written by Windows-IPU-Readiness-Assessment.ps1. Read-only copies; nothing on this server was changed.',
        '',
        '  Policy\    RDP and Group Policy evidence, LGPO backup of the local policy',
        '  IIS\       IIS configuration files (appcmd backup format)',
        '  Network\   ipconfig /all, route print, netsh interface configuration',
        '  Printers\  PrintBrm export of printers, ports and drivers',
        '',
        'These files are NOT redacted: they hold names, addresses and configuration of this server.',
        'Do not share them outside the team. Copy them off the server before the upgrade:',
        'a copy on C: does not survive a failed upgrade that needs a rebuild.',
        'See the user guide of the assessment for how to restore from each copy.'
    )
    return (($lines -join "`r`n") + "`r`n")
}

function Get-PrinterPortKind {
    # Pure (#148): the kind of a printer port, from its description, its
    # port monitor and (for Standard TCP/IP ports) the protocol.
    param([string]$Description, [string]$Monitor, [string]$Protocol)
    $t = $Description + ' ' + $Monitor
    if ($t -match 'LPR Port|LPRMON') { return 'LPR port monitor' }
    if ($t -match 'Standard TCP/IP|TCPMON') {
        if ($Protocol -match '^(2|LPR)$') { return 'Standard TCP/IP (LPR protocol)' }
        return 'Standard TCP/IP (RAW)'
    }
    if ($t -match 'WSD') { return 'WSD' }
    if ($t -match 'USB') { return 'USB' }
    if ($t -match 'Internet Port|IPP|inetpp') { return 'Internet (IPP)' }
    if ($t -match 'Local Port|Local Monitor|localspl') { return 'Local' }
    if ($Description) { return ('Other: ' + $Description) }
    return 'Other'
}

function Get-PrintComponentDecision {
    # Pure (#148): port monitors and print processors that are not from
    # Microsoft. They load into the spooler and are a common cause of failed
    # upgrades and of a spooler that crashes afterwards.
    param($Items, [string]$TargetName)
    $rows = @()
    $make = { param($st,$item,$val,$det,$rec) [pscustomobject]@{ Status=$st; Item=$item; Value=$val; Details=$det; Recommendation=$rec } }
    $third = @($Items | Where-Object { $_ -and [string]$_.Company -notmatch '^Microsoft' })
    foreach ($i in $third) {
        $label = $(if ($i.Type -eq 'PrintProcessor') { 'Print processor: ' } else { 'Port monitor: ' }) + $i.Name
        $company = $(if ($i.Company) { [string]$i.Company } else { 'unknown (file not found or no version information)' })
        $rows += (& $make 'WARNING' $label ('Driver=' + $i.Driver) ('Company=' + $company) ('Not from Microsoft. Get the vendor''s version for ' + $TargetName + ' and update it before the upgrade, or remove it after confirming no printer uses it. Third-party port monitors and print processors are a common cause of failed upgrades and spooler crashes afterwards.'))
    }
    if ($third.Count -eq 0) { $rows += (& $make 'OK' 'PrintComponents' 'Only Windows port monitors and print processors' ('Checked=' + @($Items | Where-Object { $_ }).Count) '') }
    return $rows
}

function Get-PrinterDriverDecision {
    # Pure (#148): the driver summary row. Third-party drivers need the
    # vendor's confirmation for the target; Windows Server 2025 gets no new
    # third-party printer drivers from Windows Update (installed ones keep
    # working). Drivers only for 32-bit clients are named, not a problem.
    param($Drivers, [string]$TargetName, [string]$TargetRelease)
    $rows = @()
    $make = { param($st,$item,$val,$det,$rec) [pscustomobject]@{ Status=$st; Item=$item; Value=$val; Details=$det; Recommendation=$rec } }
    $all = @($Drivers | Where-Object { $_ -and $_.Name -and [string]$_.Name -notmatch $script:VirtualPrinterDrivers })
    $x64 = @($all | Where-Object { [string]$_.Environment -match 'x64' })
    $third = @($x64 | Where-Object { [string]$_.Manufacturer -notmatch '^Microsoft' -and [string]$_.Name -notmatch '^Microsoft ' })
    $x64Names = @($x64 | ForEach-Object { [string]$_.Name })
    $x86Only = @($all | Where-Object { [string]$_.Environment -match 'x86' -and $x64Names -notcontains [string]$_.Name } | ForEach-Object { [string]$_.Name } | Sort-Object -Unique)
    $note = ''
    if ($TargetRelease -eq '2025') { $note = ' From 15 January 2026 Microsoft no longer publishes new third-party printer drivers to Windows Update for Windows Server 2025; installed drivers keep working, so keep the vendor packages.' }
    if ($third.Count -gt 0) {
        $names = @($third | ForEach-Object { [string]$_.Name + ' (v' + $_.Major + $(if ($_.Manufacturer) { ', ' + $_.Manufacturer } else { '' }) + ')' } | Sort-Object -Unique)
        $rows += (& $make 'WARNING' 'PrinterDrivers' ('Third-party=' + $third.Count + ' of ' + $x64.Count + ' (x64)') ($names -join ', ') ('Confirm with each vendor that the driver supports ' + $TargetName + ', and have the driver packages at hand in case the upgrade drops one.' + $note))
    } else {
        $rows += (& $make 'OK' 'PrinterDrivers' ('Windows drivers only (' + $x64.Count + ' x64)') '' '')
    }
    if ($x86Only.Count -gt 0) {
        $rows += (& $make 'INFO' 'PrinterDriversX86Only' ('Count=' + $x86Only.Count) ($x86Only -join ', ') 'Drivers for 32-bit clients only (Point and Print). Not used by the server itself; check they are still needed.')
    }
    return $rows
}

function Get-PrintBackupSpaceDecision {
    # Pure (#148, #260): PrintBrm exports every driver package, so the export
    # can be a few MB or several GB, and it first copies the packages to a
    # staging folder. Staging is on the same drive as the export (this run's
    # own folder), so the drive needs twice the size of spool\drivers plus
    # 1 GB free: one copy staged, one in the export file.
    param([long]$DriverBytes, [long]$FreeBytes)
    $required = [long]($DriverBytes * 2) + [long]1GB
    $gb = { param($b) [math]::Round(([double]$b / 1GB), 2) }
    return [pscustomobject]@{
        Proceed = ($FreeBytes -ge $required)
        EstimateBytes = $DriverBytes
        RequiredBytes = $required
        FreeBytes = $FreeBytes
        Text = ('Estimate ' + (& $gb $DriverBytes) + ' GB (spool\drivers), needs ' + (& $gb $required) + ' GB free, ' + (& $gb $FreeBytes) + ' GB free')
    }
}

function Get-FreeSpaceRoot {
    # Pure (#260): what to ask for the free space of a path. A drive letter
    # ('D:') can be read from Win32_LogicalDisk; a network path
    # ('\\server\share') cannot, and must not make the caller fail.
    # Kind is Drive, Network or Unknown.
    param([string]$Path)
    $text = [string]$Path
    if ($text -match '^([A-Za-z]):') { return [pscustomobject]@{ Kind = 'Drive'; Root = ($Matches[1].ToUpperInvariant() + ':') } }
    if ($text -match '^(\\\\[^\\]+\\[^\\]+)') { return [pscustomobject]@{ Kind = 'Network'; Root = $Matches[1] } }
    return [pscustomobject]@{ Kind = 'Unknown'; Root = $text }
}

function Get-PrintBackupCommand {
    # Pure (#148): the export command shown when the backup is not taken here.
    param([string]$Folder = 'D:\PrintBackup', [string]$Computer = '%COMPUTERNAME%')
    return ('%windir%\System32\spool\tools\PrintBrm.exe -B -F ' + $Folder.TrimEnd('\') + '\' + $Computer + '-printers.printerExport')
}

function Compare-PrinterDriver {
    # Pure (#148): printers that still exist after the upgrade but use
    # another driver. Lists of {Printer; Driver}.
    param($Before, $After)
    $now = @{}
    foreach ($a in @($After | Where-Object { $_ -and $_.Printer })) { $now[[string]$a.Printer] = [string]$a.Driver }
    $changed = @()
    foreach ($b in @($Before | Where-Object { $_ -and $_.Printer })) {
        $p = [string]$b.Printer
        if ($now.ContainsKey($p) -and $now[$p] -ne [string]$b.Driver) { $changed += ($p + ': ' + $b.Driver + ' -> ' + $now[$p]) }
    }
    return ,$changed
}

# Which check collects which list of the snapshot (#239). A list whose check
# did not complete (or was never run: a SPECIAL short report) cannot be
# compared, and an empty list must not read as "nothing lost". Derived from
# the owners in 35-check-data.ps1 (#360), so the map cannot drift from them.
$script:SnapshotListSources = Get-SnapshotListSourceMap -Compare Both

# Lists the comparison also reads that come from checks a baseline may not
# record per list; checked on the current side only (#306).
$script:SnapshotCurrentListSources = Get-SnapshotListSourceMap -Compare Current

function Get-CurrentListGap {
    # Pure (#306): the snapshot lists THIS run could not read, so the
    # comparison must not read them as empty and call every baseline entry
    # lost. A list is a gap when the baseline has entries for it and either
    # the check that collects it did not complete in this run, or the current
    # snapshot has no such list (a check leaves a list out when its query
    # fails, see #242). Returns objects with List and Reason.
    param($Before, $After, [object[]]$CheckRuns)
    if (-not $Before) { return }
    $afterNames = @()
    if ($After -is [System.Collections.IDictionary]) { $afterNames = @($After.Keys | ForEach-Object { [string]$_ }) }
    elseif ($After) { $afterNames = @($After.PSObject.Properties | ForEach-Object { $_.Name }) }
    $sources = [ordered]@{}
    foreach ($k in $script:SnapshotListSources.Keys) { $sources[$k] = $script:SnapshotListSources[$k] }
    foreach ($k in $script:SnapshotCurrentListSources.Keys) { $sources[$k] = $script:SnapshotCurrentListSources[$k] }
    $gaps = New-Object System.Collections.Generic.List[object]
    foreach ($list in $sources.Keys) {
        if (-not $Before.PSObject.Properties[$list]) { continue }
        if (@($Before.$list | Where-Object { $_ }).Count -eq 0) { continue }
        $source = $sources[$list]
        $run = @($CheckRuns | Where-Object { $_ -and $_.Id -eq $source }) | Select-Object -First 1
        $why = ''
        if ($run -and [string]$run.Outcome -ne 'Completed') {
            $why = 'the ' + $source + ' check ' + ([string]$run.Outcome -creplace '([a-z])([A-Z])', '$1 $2').ToLower() + ' in this run'
        } elseif ($afterNames -notcontains $list) {
            $why = 'this run could not read it'
        }
        if ($why) { $gaps.Add([pscustomobject]@{ List = $list; Reason = $why }) }
    }
    return $gaps.ToArray()
}

function Get-SnapshotWithoutList {
    # Pure (#306): a copy of a snapshot without the named lists, so the
    # comparison leaves them out. The original object is not changed.
    param($Snapshot, [string[]]$Name)
    $copy = New-Object psobject
    foreach ($p in @($Snapshot.PSObject.Properties)) {
        if (@($Name) -notcontains $p.Name) { $copy | Add-Member -NotePropertyName $p.Name -NotePropertyValue $p.Value }
    }
    return $copy
}

function Get-SecureBootDecision {
    # Pure (#242): what a failed Confirm-SecureBootUEFI means. The cmdlet
    # raises PlatformNotSupportedException on a legacy BIOS machine; any other
    # error (access denied, a driver fault) says nothing about the firmware, so
    # it must not be reported as "legacy BIOS".
    param([string]$ExceptionType, [string]$Message)
    if ($ExceptionType -match 'PlatformNotSupported' -or $Message -match 'not supported on this platform|0xC0000002') {
        return [pscustomobject]@{ Kind = 'LegacyBios'; Status = 'INFO'; Value = 'Not available (legacy BIOS or not supported)' }
    }
    return [pscustomobject]@{ Kind = 'Unreadable'; Status = 'MANUAL'; Value = 'Secure Boot state could not be read' }
}

function Get-CaTypeName {
    # Pure (#242): CertSvc CAType number -> name. An unreadable or unknown
    # value gives an empty name; a missing value must not become EnterpriseRoot
    # (an empty value cast to [int] is 0).
    param($CaType)
    if ($null -eq $CaType -or [string]$CaType -notmatch '^\d+$') { return '' }
    $names = @{ 0 = 'EnterpriseRoot'; 1 = 'EnterpriseSubordinate'; 3 = 'StandaloneRoot'; 4 = 'StandaloneSubordinate' }
    $n = [int]$CaType
    if ($names.ContainsKey($n)) { return $names[$n] }
    return ''
}

function Get-PrinterReadFailureDecision {
    # Pure (#242): the printer inventory failed. With the Print Server role it
    # is a failure to look. Without the role, a disabled or missing Print
    # Spooler explains the failure (many hardened servers turn it off): the
    # server is not a print server. Anything else is unexplained.
    param([bool]$Role, [string]$SpoolerStartMode, [bool]$SpoolerFound)
    if ($Role) { return 'Manual' }
    if (-not $SpoolerFound -or $SpoolerStartMode -eq 'Disabled') { return 'NotPrintServer' }
    return 'Manual'
}

function Get-BaselineReleaseText {
    # Pure: the release a pre-upgrade result was taken on, from its CurrentOS
    # row ("Release=Windows Server 2016"). Empty when it cannot be read.
    param($Baseline)
    $row = @($Baseline.Results | Where-Object { $_.Area -eq 'UPGRADE_PATH' -and $_.Item -eq 'CurrentOS' }) | Select-Object -First 1
    if ($row -and (@($row.Details) -join ' ') -match 'Release=([^;|]+?)(?:\s*(?:\||;|$)|\s+Architecture=)') { return $Matches[1].Trim() }
    return ''
}

function Test-BaselineComparable {
    # Pure (#480): can the snapshots be compared at all? Not when the file is
    # not a Pre result of this server (BaselineValid) or has no snapshot
    # (BaselineSnapshot): a comparison would then only produce false rows.
    param([object[]]$CoverageRows)
    return (@($CoverageRows | Where-Object { $_ -and @('BaselineValid', 'BaselineSnapshot') -contains [string]$_.Item }).Count -eq 0)
}

function Get-BaselineCoverageRow {
    # Pure (#239): what the post-upgrade comparison could NOT compare, as rows
    # to report. No rows means every list was compared against a baseline that
    # collected it. Never reads the machine.
    param($Baseline, [string]$ComputerName, [string]$TargetDisplayName)
    $rows = New-Object System.Collections.Generic.List[object]
    $add = { param($item, $value, $details, $rec) $rows.Add([pscustomobject]@{ Status='MANUAL'; Item=$item; Value=$value; Details=$details; Recommendation=$rec }) }
    # A file without Schema or Mode is not a Pre result either (#480): every
    # version of the result format writes both (ADR 0006).
    if ($Baseline -isnot [System.Management.Automation.PSCustomObject]) {
        & $add 'BaselineValid' 'The pre-upgrade file is not an assessment result this script reads' 'The file does not hold one JSON object' 'Use the *-IPU-Assessment.json written by a Pre run on this server.'
        return $rows.ToArray()
    }
    $schema = '(none)'; if ($Baseline.PSObject.Properties['Schema']) { $schema = [string]$Baseline.Schema }
    if ($schema -ne 'IPU-Assessment/1') {
        & $add 'BaselineValid' 'The pre-upgrade file is not an assessment result this script reads' ('Schema=' + $schema) 'Use the *-IPU-Assessment.json written by a Pre run on this server.'
    }
    $mode = '(none)'; if ($Baseline.PSObject.Properties['Mode']) { $mode = [string]$Baseline.Mode }
    if ($mode -ne 'Pre') {
        & $add 'BaselineValid' 'The pre-upgrade file was not written by a Pre run' ('Mode=' + $mode) 'Use the *-IPU-Assessment.json written by a Pre run before the upgrade.'
    }
    if ($ComputerName -and $Baseline.PSObject.Properties['ComputerName'] -and $Baseline.ComputerName -and ([string]$Baseline.ComputerName -ine $ComputerName)) {
        & $add 'BaselineValid' 'The pre-upgrade file is from another server' ('Baseline=' + $Baseline.ComputerName + ', this server=' + $ComputerName) 'Compare against the Pre result of this server.'
    }
    $before = $Baseline.Snapshot
    $snapshotProps = @(); if ($before) { $snapshotProps = @($before.PSObject.Properties | ForEach-Object { $_.Name }) }
    if ($snapshotProps.Count -eq 0) {
        & $add 'BaselineSnapshot' 'The pre-upgrade result has no snapshot to compare with' '' 'The Pre run did not collect its baseline. Compare with the pre-upgrade report by hand.'
        return $rows.ToArray()
    }
    $runs = @(); if ($Baseline.PSObject.Properties['CheckRuns']) { $runs = @($Baseline.CheckRuns) }
    $short = $false; if ($Baseline.PSObject.Properties['Special'] -and $Baseline.Special) { $short = $true }
    $notCompared = New-Object System.Collections.Generic.List[string]
    foreach ($list in $script:SnapshotListSources.Keys) {
        $source = $script:SnapshotListSources[$list]
        $why = ''
        $run = @($runs | Where-Object { $_.Id -eq $source }) | Select-Object -First 1
        if ($snapshotProps -notcontains $list) { $why = 'the baseline has no ' + $list + ' list' }
        elseif ($short -and $source -ne 'baseline') { $why = 'the Pre run was a SPECIAL short report' }
        elseif ($runs.Count -gt 0 -and -not $run) { $why = 'the ' + $source + ' check did not run' }
        elseif ($run -and $run.Outcome -ne 'Completed') { $why = 'the ' + $source + ' check ' + ([string]$run.Outcome).ToLower() }
        if ($why) { $notCompared.Add($list + ' (' + $why + ')') }
    }
    if ($notCompared.Count -gt 0) {
        & $add 'BaselineCoverage' ($notCompared.Count.ToString() + ' list(s) could not be compared') $notCompared.ToArray() 'A list the Pre run did not collect cannot show what was lost. Compare these by hand with the pre-upgrade report, or take a new baseline on a comparable server.'
    }
    $then = Get-BaselineReleaseText $Baseline
    if ($then -and $TargetDisplayName -and $then -ieq $TargetDisplayName) {
        & $add 'BaselineAfterUpgrade' ('The pre-upgrade result was taken on ' + $then + ', the target release') '' 'The baseline looks like it was written after the upgrade (a Pre run was repeated). Comparing post with post shows no change. Use the baseline from before the upgrade.'
    }
    return $rows.ToArray()
}

function Test-BaselineKeepCopy {
    # Pure (#239): should the existing pre-upgrade file be kept as a dated copy
    # before this run replaces it? Yes when it is a complete result and the
    # new write is a checkpoint (the run may be stopped) or describes another
    # release (the server was upgraded since).
    param($Existing, [bool]$NewIsPartial, [string]$NewReleaseText)
    if (-not $Existing) { return $false }
    if ($Existing.PSObject.Properties['Partial'] -and $Existing.Partial) { return $false }
    if (-not ($Existing.PSObject.Properties['Snapshot'] -and $Existing.Snapshot)) { return $false }
    if ($NewIsPartial) { return $true }
    $was = Get-BaselineReleaseText $Existing
    if ($was -and $NewReleaseText -and $was -ine $NewReleaseText) { return $true }
    return $false
}

function Compare-IPUSnapshot {
    # Pure: compares the pre-upgrade snapshot with the current one and returns
    # the differences an engineer must look at after the upgrade.
    param($Before, $After)
    $diff = @()
    $make = { param($st,$item,$val,$det,$rec) [pscustomobject]@{ Status=$st; Item=$item; Value=$val; Details=$det; Recommendation=$rec } }

    $nowRunning = @{}
    # A per-user service is listed twice under one base name: the template
    # (stopped) and one instance per signed-in user. A running entry wins,
    # whatever the order (#479).
    foreach ($s in @($After.Services)) {
        $key = ConvertTo-ServiceBaseName ([string]$s.Name)
        if ($nowRunning.ContainsKey($key) -and [string]$nowRunning[$key].State -eq 'Running') { continue }
        $nowRunning[$key] = $s
    }
    $stopped = @(); $missing = @(); $disabled = @(); $expected = @()
    $explainedSvc = @()   # services whose ports are explained by the change
    foreach ($s in @($Before.Services | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -eq 'Running' })) {
        $base = ConvertTo-ServiceBaseName ([string]$s.Name)
        if (-not $nowRunning.ContainsKey($base)) {
            if ($script:ExpectedRemovedServices -contains $base) { $expected += ($base + ' (removed by Microsoft)'); $explainedSvc += $base }
            # A per-user service instance (name_suffix) exists only while a
            # user is signed in (#173).
            elseif ($base -ne [string]$s.Name) { $expected += ($base + ' (per-user service, exists only while a user is signed in)') }
            else { $missing += $base }
            continue
        }
        $now = $nowRunning[$base]
        if ($now.State -eq 'Running') { continue }
        $text = $base + ' (' + $now.State + ', ' + $now.StartMode + ')'
        if ([string]$now.StartMode -eq 'Disabled') { $disabled += $text; $explainedSvc += $base }
        # The instance ran for the user who was signed in before the upgrade;
        # an unattended run afterwards sees only the stopped template (#479).
        elseif ($base -ne [string]$s.Name) { $expected += ($base + ' (per-user service, runs only while a user is signed in)') }
        elseif ([string]$now.StartMode -eq 'Manual' -and $script:ExpectedManualServices -contains $base) { $expected += ($text + ' - starts on demand in newer Windows'); $explainedSvc += $base }
        else { $stopped += $text }
    }
    if ($disabled.Count -gt 0) { $diff += (& $make 'WARNING' 'Automatic services now disabled' ('Count=' + $disabled.Count) ($disabled -join ', ') 'These ran before the upgrade and are now disabled, often by hardening applied after the upgrade. Confirm each one is disabled on purpose and that no application needs it.') }
    if ($expected.Count -gt 0) { $diff += (& $make 'INFO' 'Service changes made by Windows' ('Count=' + $expected.Count) ($expected -join ', ') 'Expected with the new Windows release; no action unless an application depends on them.') }
    if ($stopped.Count -gt 0) { $diff += (& $make 'ACTION' 'Automatic services no longer running' ('Count=' + $stopped.Count) ($stopped -join ', ') 'These ran before the upgrade. Start them, check their event logs, and confirm with the application owner.') }
    if ($missing.Count -gt 0) { $diff += (& $make 'WARNING' 'Services no longer present' ('Count=' + $missing.Count) ($missing -join ', ') 'These running services no longer exist. Expected for some Windows components; confirm none belongs to an application.') }

    $lists = @(
        @{ Name='Listening ports';   Prop='Ports';        Status='WARNING'; Rec='These ports listened before the upgrade. Confirm the owning service is running and test from a client.' },
        @{ Name='Static routes';     Prop='Routes';       Status='ACTION';  Rec='Re-create the missing routes (route -p add / New-NetRoute) and test the destinations.' },
        @{ Name='IPv4 addresses';    Prop='IPv4';         Status='ACTION';  Rec='Restore the IP configuration; check teaming and adapter names.' },
        @{ Name='DNS servers';       Prop='Dns';          Status='WARNING'; Rec='Restore the DNS server configuration on the adapter.' },
        @{ Name='Hosts file entries';Prop='Hosts';        Status='WARNING'; Rec='Restore the missing hosts entries if still needed.' },
        @{ Name='Applications';      Prop='Apps';         Status='WARNING'; Rec='Applications that disappeared during the upgrade must be reinstalled or confirmed obsolete by the owner.' },
        @{ Name='Windows features';  Prop='Features';     Status='WARNING'; Rec='Features removed by Setup. Confirm nothing depends on them.' },
        @{ Name='Scheduled tasks';   Prop='Tasks';        Status='WARNING'; Rec='Re-create missing tasks and confirm their run-as credentials.' },
        @{ Name='Applied GPOs';      Prop='Gpos';         Status='WARNING'; Rec='These GPOs applied before the upgrade and no longer do. Check their WMI filters (often a Windows version filter) and security filtering.' },
        @{ Name='Printers';          Prop='Printers';     Status='ACTION';  Rec='These printers existed before the upgrade. Restore them from the PrintBrm backup (PrintBrm -R -F <file>) or re-create them, then print a test page and test from a client.' },
        @{ Name='Printer ports';     Prop='PrinterPorts'; Status='ACTION';  Rec='These printer ports existed before the upgrade. Re-create them (address and protocol are in the pre-upgrade report) or restore the PrintBrm backup.' },
        @{ Name='File shares';       Prop='Shares';       Status='ACTION';  Rec='These folders were shared before the upgrade. Re-create the shares with their permissions (see the pre-upgrade report) and test access from a client.' },
        @{ Name='AD groups';         Prop='Groups';       Status='WARNING'; Rec='The computer was in these groups before. Check the AD group memberships (patch rings, GPO filtering, certificate enrolment).' }
    )
    if ($Before.Ou -and $After.Ou -and [string]$Before.Ou -ne [string]$After.Ou) {
        $diff += (& $make 'WARNING' 'Computer object moved in AD' ([string]$After.Ou) ('Before: ' + [string]$Before.Ou) 'The computer object is in another OU than before the upgrade, so other GPOs may apply. Move it back or confirm the new location with the AD team.')
    }
    # A security setting weakened by the upgrade or the after-work (#158).
    if ([string]$Before.Nla -eq 'On' -and [string]$After.Nla -eq 'Off') {
        $diff += (& $make 'ACTION' 'RDP Network Level Authentication turned off' 'Off' 'Before: On' 'NLA was on before the upgrade and is off now: RDP accepts connections before the user is authenticated. Turn it back on (System Properties > Remote, or the RDP-Tcp UserAuthentication value) unless the change was intended, and find out what changed it (the upgrade, a hardening script, a GPO).')
    }
    if ($Before.Uac -and $After.Uac -and [string]$Before.Uac -ne [string]$After.Uac) {
        $diff += (& $make 'WARNING' 'UAC changed' ([string]$After.Uac) ('Before: ' + [string]$Before.Uac) 'User Account Control is set differently after the upgrade. Confirm the change is intended (usually set by Group Policy).')
    }
    # Per adapter, matched by MAC, when both runs have the adapter list
    # (#149, from 4.5.0); otherwise the flat address lists of older baselines.
    if (@($Before.Adapters | Where-Object { $_ }).Count -gt 0 -and $null -ne $After.Adapters) {
        foreach ($r in @(Compare-NetworkAdapter $Before.Adapters $After.Adapters)) { $diff += $r }
        $lists = @($lists | Where-Object { $_.Prop -ne 'IPv4' -and $_.Prop -ne 'Dns' })
    }
    foreach ($l in $lists) {
        $b = @($Before.($l.Prop) | Where-Object { $_ })
        $a = @($After.($l.Prop) | Where-Object { $_ })
        if ($l.Prop -eq 'Apps') { $b = @($b | ForEach-Object { [string]$_.Name }); $a = @($a | ForEach-Object { [string]$_.Name }) }
        # The local policy is not a domain GPO (#445): the registry lists it
        # as applied, gpresult only when it holds settings, so the two ways
        # of reading the list disagree about it without anything being lost.
        if ($l.Prop -eq 'Gpos') { $b = @($b | Where-Object { $_ -ne 'Local Group Policy' }) }
        if ($l.Prop -eq 'Tasks') {
            # A task renamed only by its version or GUID still exists (#196).
            $aBase = @($a | ForEach-Object { ConvertTo-TaskBaseName ([string]$_) })
            $lost = @($b | Where-Object { $a -notcontains $_ -and $aBase -notcontains (ConvertTo-TaskBaseName ([string]$_)) } | Sort-Object -Unique)
        } else {
            $lost = @($b | Where-Object { $a -notcontains $_ } | Sort-Object -Unique)
        }
        if ($l.Prop -eq 'Features') {
            # Removed or renamed by Microsoft: expected (#158). .NET 3.5 is
            # removed by the upgrade and often needed by applications.
            $known = @($lost | Where-Object { $script:ExpectedRemovedFeatures -contains $_ })
            if ($known.Count -gt 0) { $diff += (& $make 'INFO' 'Windows features removed or renamed by Microsoft' ('Count=' + $known.Count) ($known -join ', ') 'Expected with the new Windows release (PowerShell 2.0 is removed in Windows Server 2025; Defender features were renamed; Azure Arc Setup became a Feature on Demand; the Server-Gui and User-Interfaces features do not exist from Windows Server 2016 on, where the desktop is fixed at installation). No action unless something depended on them.') }
            if ($lost -contains 'NET-Framework-Core') { $diff += (& $make 'WARNING' '.NET Framework 3.5 removed by the upgrade' 'NET-Framework-Core' 'Installed before the upgrade, not after.' 'Reinstall .NET Framework 3.5 if an application on this server needs it (from the sources\sxs folder of the installation media): Install-WindowsFeature NET-Framework-Core -Source <media>\sources\sxs') }
            $lost = @($lost | Where-Object { $script:ExpectedRemovedFeatures -notcontains $_ -and $_ -ne 'NET-Framework-Core' })
        }
        if ($l.Prop -eq 'Ports') {
            # A port whose service was disabled or changed on purpose is not a
            # second problem (#158).
            $owners = @{}
            if ($Before.PortOwners -is [System.Collections.IDictionary]) { foreach ($k in @($Before.PortOwners.Keys)) { $owners[[string]$k] = [string]$Before.PortOwners[$k] } }
            elseif ($Before.PortOwners) { foreach ($p in @($Before.PortOwners.PSObject.Properties)) { $owners[$p.Name] = [string]$p.Value } }
            # Also a port whose service no longer starts automatically and is
            # not running, whatever its start mode was before (#173).
            $quiet = @($After.Services | Where-Object { [string]$_.State -ne 'Running' -and [string]$_.StartMode -ne 'Auto' } | ForEach-Object { ConvertTo-ServiceBaseName ([string]$_.Name) })
            $candidates = @($explainedSvc) + $quiet
            $explainedPorts = @($lost | Where-Object {
                $o = $owners[$_]; if (-not $o) { $o = $script:KnownPortServices[$_] }
                $o -and @($candidates | Where-Object { $o -match ('(^|[ /,])' + [regex]::Escape($_) + '($|[ /,])') }).Count -gt 0
            })
            if ($explainedPorts.Count -gt 0) { $diff += (& $make 'INFO' 'Ports closed with their service' ('Count=' + $explainedPorts.Count) ($explainedPorts -join ', ') 'The service that opened these ports is now disabled or starts on demand (see the service rows above).') }
            $lost = @($lost | Where-Object { $explainedPorts -notcontains $_ })
        }
        if ($lost.Count -gt 0) { $diff += (& $make $l.Status ($l.Name + ' missing after upgrade') ('Count=' + $lost.Count) ($lost -join ', ') $l.Rec) }
        # A hosts entry that is new after the upgrade overrides DNS too (#412). Only
        # when the Pre run has the list; a changed entry is one missing and one new.
        if ($l.Prop -eq 'Hosts' -and $null -ne $Before.($l.Prop)) {
            $added = @($a | Where-Object { $b -notcontains $_ } | Sort-Object -Unique)
            if ($added.Count -gt 0) { $diff += (& $make 'INFO' 'Hosts file entries new after upgrade' ('Count=' + $added.Count) ($added -join ', ') 'These entries were not in the hosts file before the upgrade. Confirm each one is intended (a changed entry shows as one missing and one new entry).') }
        }
    }
    # Printers that now use another driver (#148).
    if ($null -ne $Before.PrinterDrivers -and $null -ne $After.PrinterDrivers) {
        $changedDrivers = Compare-PrinterDriver $Before.PrinterDrivers $After.PrinterDrivers
        if (@($changedDrivers).Count -gt 0) { $diff += (& $make 'WARNING' 'Printer drivers changed' ('Count=' + @($changedDrivers).Count) (@($changedDrivers) -join ', ') 'The upgrade gave these printers another driver (often a Microsoft class driver). Print a test page and check trays, finishing and driver settings; reinstall the vendor driver if needed.') }
    }
    # Group Policy can also start applying after the upgrade (#80). Only
    # compared when the baseline has the list (4.2.0 and later).
    if ($null -ne $Before.Gpos -and $null -ne $After.Gpos) {
        # Local Group Policy is left out here too (#445, see above).
        $b = @($Before.Gpos | Where-Object { $_ }); $a = @($After.Gpos | Where-Object { $_ -and $_ -ne 'Local Group Policy' })
        $new = @($a | Where-Object { $b -notcontains $_ } | Sort-Object -Unique)
        if ($new.Count -gt 0) { $diff += (& $make 'WARNING' 'GPOs newly applied after upgrade' ('Count=' + $new.Count) ($new -join ', ') 'These GPOs did not apply before the upgrade. Confirm they are intended for this server (WMI filters on the Windows version often cause this).') }
    }
    return ,$diff
}

function ConvertFrom-GpResultXml {
    # Pure: parses "gpresult /scope computer /x" (RSoP XML) into the GPOs
    # that applied, the GPOs that were filtered out with the reason, and the
    # computer's security groups (#80). Namespace-agnostic, so it reads the
    # output of every supported Windows release.
    param([Parameter(Mandatory=$true)][string]$Xml)
    $doc = New-Object System.Xml.XmlDocument
    $doc.LoadXml($Xml)
    $computer = $doc.SelectSingleNode("//*[local-name()='ComputerResults']")
    if (-not $computer) { throw 'No computer results in the gpresult output.' }
    $text = {
        param($Node, [string]$Name)
        $n = $Node.SelectSingleNode("*[local-name()='" + $Name + "']")
        if ($n) { return ([string]$n.InnerText).Trim() }
        return ''
    }
    $gpos = @()
    foreach ($g in @($computer.SelectNodes("*[local-name()='GPO']"))) {
        $name = & $text $g 'Name'
        $guid = ''
        $id = $g.SelectSingleNode("*[local-name()='Path']/*[local-name()='Identifier']")
        if ($id) { $guid = ([string]$id.InnerText).Trim() }
        $links = @()
        $appliedLink = $false
        foreach ($l in @($g.SelectNodes("*[local-name()='Link']"))) {
            $som = & $text $l 'SOMPath'
            $order = 0; [void][int]::TryParse((& $text $l 'AppliedOrder'), [ref]$order)
            $linkOn = ((& $text $l 'Enabled') -ne 'false')
            if ($som) { $links += $som }
            if ($linkOn -and $order -gt 0) { $appliedLink = $true }
        }
        $reason = ''
        if ((& $text $g 'AccessDenied') -eq 'true') { $reason = 'Denied (security filtering)' }
        elseif ((& $text $g 'FilterAllowed') -eq 'false') { $reason = 'Denied (WMI filter)' }
        elseif ((& $text $g 'Enabled') -eq 'false') { $reason = 'Disabled GPO' }
        elseif ((& $text $g 'IsValid') -eq 'false') { $reason = 'Not valid' }
        elseif (-not $appliedLink) { $reason = 'Not applied (link disabled or empty GPO)' }
        $gpos += [pscustomobject]@{
            Name = $name; Guid = $guid; Applied = (-not $reason); Reason = $reason
            Links = $links; FilterName = (& $text $g 'FilterName')
        }
    }
    $groups = @()
    foreach ($sg in @($computer.SelectNodes("*[local-name()='SecurityGroup']"))) {
        $n = & $text $sg 'Name'
        if (-not $n) { $n = & $text $sg 'SID' }
        if ($n) { $groups += $n }
    }
    return [pscustomobject]@{
        Domain = (& $text $computer 'Domain'); Site = (& $text $computer 'Site')
        Gpos = $gpos; Groups = @($groups | Sort-Object -Unique)
    }
}

function ConvertFrom-WmiFilterParm {
    # Pure: the queries stored in a WMI filter's msWMI-Parm2 attribute, for
    # example "1;3;10;66;WQL;root\CIMv2;SELECT * FROM Win32_OperatingSystem
    # WHERE Version LIKE '10.0.%';". Fields are separated by ";", and each
    # query is preceded by its length.
    param([string]$Parm)
    $queries = @()
    if (-not $Parm) { return ,$queries }
    $parts = $Parm -split ';'
    for ($i = 0; $i -lt $parts.Count; $i++) {
        if ($parts[$i] -eq 'WQL' -and $i + 2 -lt $parts.Count) {
            $queries += [pscustomobject]@{ Namespace = $parts[$i + 1]; Query = $parts[$i + 2] }
            $i += 2
        }
    }
    return ,$queries
}

function Test-WmiFilterOsDependent {
    # Pure: true when a WMI filter selects on the Windows version, build or
    # caption - such a filter can stop or start matching after an in-place
    # upgrade. ProductType (server/DC) alone does not change with the upgrade.
    # Name holds the caption too ("Microsoft Windows Server 2016 Standard|C:\
    # Windows|..."), so a filter on Name depends on the version as well (#259).
    param([string]$Query)
    if (-not $Query) { return $false }
    return ($Query -match 'Win32_OperatingSystem' -and $Query -match '\b(Version|BuildNumber|Caption|Name|OperatingSystemSKU)\b')
}

function Get-GroupPolicyDecision {
    # Pure: what the report says about Group Policy (#80), in three cases:
    # workgroup (only local policy, never MANUAL), domain member with the
    # data read, and domain member where gpresult or AD could not be read
    # (MANUAL, never an empty list that looks clean).
    param(
        [bool]$PartOfDomain,
        [bool]$GpResultRead,
        [bool]$AdRead,
        $LastApplied,
        [datetime]$Now,
        [int]$MaxAgeDays = 7,
        [string]$GpResultError = '',
        [string]$AdError = '',
        # #259: the WMI filter lookup is its own read; when only it fails, the
        # AD groups already read are kept and this is said on its own row.
        [string]$WmiFilterError = ''
    )
    $rows = @()
    if (-not $PartOfDomain) {
        $rows += [pscustomobject]@{ Item = 'GroupPolicyScope'; Status = 'INFO'; Kind = 'Evidence'; Value = 'Workgroup server: only local policy applies'; Details = 'No domain GPOs or AD groups apply to a workgroup server.'; Recommendation = '' }
        return ,$rows
    }
    if (-not $GpResultRead) {
        $rows += [pscustomobject]@{ Item = 'GroupPolicyScope'; Status = 'MANUAL'; Kind = 'Finding'; Value = 'Could not read the applied Group Policy (gpresult)'; Details = $GpResultError; Recommendation = 'The GPO list is missing - this is not evidence that no GPO applies. Run "gpresult /scope computer /h gp.html" as administrator and review it before the change.' }
    }
    if (-not $AdRead) {
        $rows += [pscustomobject]@{ Item = 'DomainLookup'; Status = 'MANUAL'; Kind = 'Finding'; Value = 'Could not reach the domain: WMI filters and AD groups are incomplete'; Details = $AdError; Recommendation = 'Check domain connectivity from this server, then re-run. Until then, review the WMI filters of the GPOs and the computer''s groups in Active Directory manually.' }
    }
    if ($AdRead -and $WmiFilterError) {
        $rows += [pscustomobject]@{ Item = 'WmiFilters'; Status = 'MANUAL'; Kind = 'Finding'; Value = 'The WMI filter queries could not be read from the domain'; Details = $WmiFilterError; Recommendation = 'The GPO rows below show a filter by name only, and cannot say whether it depends on the Windows version. Open the WMI filters of these GPOs in Group Policy Management and check for filters on the Windows version, build or name: they can stop or start matching after the upgrade.' }
    }
    if ($null -eq $LastApplied) {
        $rows += [pscustomobject]@{ Item = 'GroupPolicyLastApplied'; Status = 'MANUAL'; Kind = 'Finding'; Value = 'Not readable'; Details = ''; Recommendation = 'Check "gpresult /r" for the last time Group Policy was applied.' }
    } else {
        $age = [math]::Floor(($Now - [datetime]$LastApplied).TotalDays)
        # A date in the future (#259) is a wrong clock, or a wrong record: the
        # age cannot be judged, so it is not OK. Ten minutes of slack for a
        # refresh that ran between the two reads.
        if (([datetime]$LastApplied - $Now).TotalMinutes -gt 10) {
            $rows += [pscustomobject]@{ Item = 'GroupPolicyLastApplied'; Status = 'WARNING'; Kind = 'Finding'; Value = ('Group Policy is recorded as last applied in the future: ' + ([datetime]$LastApplied).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)); Details = ('Server time now: ' + $Now.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)); Recommendation = 'Check the server clock and its time source (w32tm /query /status). With a wrong clock, Kerberos and Group Policy can fail after the upgrade; when the clock is right, run "gpupdate /target:computer" and assess again.' }
        } elseif ($age -gt $MaxAgeDays) {
            $rows += [pscustomobject]@{ Item = 'GroupPolicyLastApplied'; Status = 'WARNING'; Kind = 'Finding'; Value = ('This server has not received Group Policy since ' + ([datetime]$LastApplied).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture) + ' (' + $age + ' days)'); Details = ('Limit: ' + $MaxAgeDays + ' days (GroupPolicyMaxAgeDays)'); Recommendation = 'Find out why (domain connectivity, secure channel, Group Policy errors in the System log), fix it and run "gpupdate /target:computer" before the change.' }
        } else {
            $rows += [pscustomobject]@{ Item = 'GroupPolicyLastApplied'; Status = 'OK'; Kind = 'Evidence'; Value = ([datetime]$LastApplied).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture); Details = ($age.ToString() + ' days ago'); Recommendation = '' }
        }
    }
    return ,$rows
}

function ConvertFrom-FileTimeValue {
    # Pure: a FILETIME stored as two DWORD registry values (high, low).
    param($High, $Low)
    if ($null -eq $High -or $null -eq $Low) { return $null }
    # Registry DWORDs arrive as Int32 (possibly negative): mask to 32 bits.
    $mask = [int64]4294967295
    $value = (([int64]$High -band $mask) -shl 32) -bor ([int64]$Low -band $mask)
    if ($value -le 0) { return $null }
    try { return [DateTime]::FromFileTime($value) } catch { return $null }
}

# Official pages linked from recommendations (#79). Only stable pages;
# the report text must make sense without them (servers are often offline).
# Verified (the Microsoft links open; the Trend Micro page was not reachable
# from the checking session): see $script:FactSources.DocLinks.
$script:DocLinks = @{
    Lifecycle      = @{ Url = 'https://learn.microsoft.com/en-us/lifecycle/products/?terms=windows%20server'; Title = 'Microsoft Lifecycle: Windows Server' }
    InPlaceUpgrade = @{ Url = 'https://learn.microsoft.com/en-us/windows-server/get-started/perform-in-place-upgrade'; Title = 'Microsoft: Perform an in-place upgrade of Windows Server' }
    SetupOptions   = @{ Url = 'https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/windows-setup-command-line-options'; Title = 'Microsoft: Windows Setup command-line options (/Compat ScanOnly)' }
    AppCmd         = @{ Url = 'https://learn.microsoft.com/en-us/iis/get-started/getting-started-with-iis/getting-started-with-appcmdexe'; Title = 'Microsoft: Getting started with AppCmd.exe (backups)' }
    WinReResize    = @{ Url = 'https://support.microsoft.com/en-us/topic/kb5028997-instructions-to-manually-resize-your-partition-to-install-the-winre-update-400faa27-9343-461c-ada9-24c8229763bf'; Title = 'Microsoft KB5028997: WinRE partition, reagentc and diskpart steps' }
    TrendAgents    = @{ Url = 'https://docs.trendmicro.com/en-us/documentation/article/trend-vision-one-agent-platform-compatibility'; Title = 'Trend Micro: agent platform compatibility' }
}

function Get-RecommendationCommand {
    # Pure: the exact command shown with a recommendation (#79). Every
    # command is built here, so each one has a test of its exact text.
    # The script never runs these commands.
    param([Parameter(Mandatory=$true)][string]$Id, [hashtable]$Values = @{})
    switch ($Id) {
        'PendingRename' { return [pscustomobject]@{ Kind = 'Check'; Command = "Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PendingFileRenameOperations" } }
        'Restart'       { return [pscustomobject]@{ Kind = 'Change'; Command = 'Restart-Computer' } }
        'IisBackup'     { return [pscustomobject]@{ Kind = 'Change'; Command = '& "$env:windir\system32\inetsrv\appcmd.exe" add backup "PreIPU"' } }
        'FolderAcl'     { return [pscustomobject]@{ Kind = 'Change'; Command = ('icacls "' + $Values.Path + '" /inheritance:r /grant:r *S-1-5-18:(OI)(CI)F *S-1-5-32-544:(OI)(CI)F') } }
        'EnableNla'     { return [pscustomobject]@{ Kind = 'Change'; Command = 'Get-CimInstance -Namespace root\cimv2\TerminalServices -ClassName Win32_TSGeneralSetting -Filter "TerminalName=''RDP-tcp''" | Invoke-CimMethod -MethodName SetUserAuthenticationRequired -Arguments @{ UserAuthenticationRequired = 1 }' } }
        'LbfoTeams'     { return [pscustomobject]@{ Kind = 'Check'; Command = 'Get-NetLbfoTeam | Format-List Name, Status, TeamingMode, LoadBalancingAlgorithm, Members' } }
        # Identity Management for UNIX (#464): Microsoft's own removal command; adminui takes Server for NIS and Password Synchronization with it.
        'RemoveIdmu'    { return [pscustomobject]@{ Kind = 'Change'; Command = 'Dism.exe /online /disable-feature /featurename:adminui' } }
        'DismFeatures'  { return [pscustomobject]@{ Kind = 'Check'; Command = 'dism.exe /online /english /get-features /format:table' } }
        'SetupNoRecoveryPartition' { return [pscustomobject]@{ Kind = 'Change'; Command = 'setup.exe /ResizeRecoveryPartition Disable' } }
        'RemoveRecoveryPartition' {
            # Run line by line; the diskpart lines go inside diskpart (#161).
            $lines = @('reagentc /info', 'reagentc /disable', 'diskpart', ('  select disk ' + $Values.Disk), ('  select partition ' + $Values.Partition), '  delete partition override', '  select volume c', '  extend', '  exit', 'reagentc /enable', 'reagentc /info')
            return [pscustomobject]@{ Kind = 'Change'; Command = ($lines -join [Environment]::NewLine) }
        }
        'CFreeSpace'    { return [pscustomobject]@{ Kind = 'Check'; Command = 'Get-Volume -DriveLetter C | Format-List DriveLetter, FileSystemLabel, @{ n = ''SizeGB''; e = { [math]::Round($_.Size / 1GB, 1) } }, @{ n = ''FreeGB''; e = { [math]::Round($_.SizeRemaining / 1GB, 1) } }' } }
    }
    throw ('Unknown recommendation command: ' + $Id)
}

# Smallest recovery partition that held the Windows Server 2025 WinRE in a
# live run (#161): Setup created 901 MB partitions with 147 MB free.
# Verified: see $script:FactSources.WinReMinPartitionMB.
$script:WinReMinPartitionMB = 900

function ConvertFrom-ReagentcInfo {
    # Pure (#161, #246): status and location of WinRE. The location
    # (\\?\GLOBALROOT\device\harddiskN\partitionM\...) in the "reagentc /info"
    # text is language neutral. The status is read from ReAgent.xml
    # (<InstallState state="1"/> = enabled), which is language neutral too;
    # the English words "Windows RE status: Enabled" are the second signal.
    param([string]$Text, [string]$Xml = '')
    $r = [pscustomobject]@{ Enabled = $null; Disk = $null; Partition = $null }
    if ($Text) {
        if ($Text -match 'harddisk(\d+)\\partition(\d+)') { $r.Disk = [int]$Matches[1]; $r.Partition = [int]$Matches[2] }
        if ($Text -match 'Windows RE status:\s*Enabled') { $r.Enabled = $true } elseif ($Text -match 'Windows RE status:\s*Disabled') { $r.Enabled = $false }
    }
    if ($Xml) {
        if ($Xml -match '<InstallState\s+state\s*=\s*"(\d+)"') { $r.Enabled = ([int]$Matches[1] -eq 1) }
        if ($null -eq $r.Partition -and $Xml -match '<WinreLocation\s+path\s*=\s*"[^"]*harddisk(\d+)\\partition(\d+)') { $r.Disk = [int]$Matches[1]; $r.Partition = [int]$Matches[2] }
    }
    return $r
}

function Get-DataVolumeDecision {
    # Pure (#443): the local fixed volumes (Win32_Volume: Name, Label,
    # FileSystem, Capacity, FreeSpace) -> one row per data volume. The system
    # drive is left out (CFreeSpace measures it), and so is a volume with no
    # drive letter and no mount point (system reserved, recovery). Below
    # MinFreePercent is Low: on a virtual machine the disk cannot be extended
    # while the fallback snapshot of the upgrade exists, so the owner must
    # know before the change. A size that cannot be read is Unknown, never fine.
    # ExtendGB: how much to add to reach MinFreePercent again.
    param([object[]]$Volumes, [string]$SystemDrive = 'C:', [int]$MinFreePercent = 20)
    $rows = @()
    $system = ([string]$SystemDrive).TrimEnd('\')
    foreach ($v in @($Volumes)) {
        if (-not $v) { continue }
        $name = ([string]$v.Name).TrimEnd('\')
        if (-not $name) { continue }
        if ($name.StartsWith('\\?\')) { continue }
        if ($system -and $name -eq $system) { continue }
        $row = [ordered]@{ Name = $name; Label = [string]$v.Label; FileSystem = [string]$v.FileSystem; SizeGB = $null; FreeGB = $null; FreePercent = $null; ExtendGB = 0; Kind = 'Unknown'; Status = 'MANUAL' }
        $size = 0.0; $free = 0.0
        $readable = ($null -ne $v.Capacity -and $null -ne $v.FreeSpace -and [double]::TryParse([string]$v.Capacity, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$size) -and [double]::TryParse([string]$v.FreeSpace, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$free) -and $size -gt 0 -and $free -ge 0 -and $free -le $size)
        if ($readable) {
            $percent = $free / $size * 100
            $row.SizeGB = [math]::Round($size / 1GB, 2); $row.FreeGB = [math]::Round($free / 1GB, 2)
            # Rounded down, so 19.96 is shown as 19.9 and not as the 20 it is below.
            $row.FreePercent = [math]::Floor($percent * 10) / 10
            if ($percent -lt $MinFreePercent) {
                $row.Kind = 'Low'; $row.Status = 'WARNING'
                $share = $MinFreePercent / 100.0
                $row.ExtendGB = [int][math]::Max(1, [math]::Ceiling((($share * $size) - $free) / (1 - $share) / 1GB))
            } else { $row.Kind = 'Ok'; $row.Status = 'OK' }
        }
        $rows += [pscustomobject]$row
    }
    return @($rows | Sort-Object Name)
}

function Get-DataVolumeSummary {
    # Pure (#448): the rows of Get-DataVolumeDecision -> one line for the
    # Summary and the fleet overview. Names every volume below the threshold
    # with its free percent and size; a volume that could not be read is named
    # too, so "none is low" is never said about a volume nobody measured.
    param([object[]]$Rows, [int]$MinFreePercent = 20, [Globalization.CultureInfo]$Culture = [Globalization.CultureInfo]::InvariantCulture)
    $rows = @($Rows | Where-Object { $_ })
    if ($rows.Count -eq 0) { return [pscustomobject]@{ Text = 'No other local volume'; Low = @(); Unknown = @() } }
    $low = @($rows | Where-Object { $_.Kind -eq 'Low' })
    $unknown = @($rows | Where-Object { $_.Kind -eq 'Unknown' } | ForEach-Object { [string]$_.Name })
    $measured = $rows.Count - $unknown.Count
    if ($low.Count -gt 0) {
        $text = (@($low | ForEach-Object { [string]$_.Name + ' ' + ([double]$_.FreePercent).ToString('N1', $Culture) + ' % free of ' + ([double]$_.SizeGB).ToString('N0', $Culture) + ' GB' }) -join '; ')
        $text += ' (threshold ' + $MinFreePercent + ' %, ' + $measured + ' volume' + $(if ($measured -eq 1) { '' } else { 's' }) + ' checked)'
    } else {
        $text = 'None below ' + $MinFreePercent + ' % free (' + $measured + ' volume' + $(if ($measured -eq 1) { '' } else { 's' }) + ' checked)'
    }
    if ($unknown.Count -gt 0) { $text += '; not readable: ' + ($unknown -join ', ') }
    return [pscustomobject]@{ Text = $text; Low = @($low | ForEach-Object { [string]$_.Name }); Unknown = $unknown }
}

function Get-CExtensionSummary {
    # Pure (#448): can the system drive be extended, in one line for the
    # Summary. After = the partitions that follow it on the disk
    # (PartitionNumber, SizeMB, IsRecovery), nearest first. RecoveryKind is
    # the Kind of Get-RecoveryPartitionDecision: Unknown = the layout could
    # not be judged, LikelyNew = Setup will probably add a recovery partition.
    param([string]$SystemDrive = 'C:', [object[]]$After, [string]$RecoveryKind = '', [bool]$Checked = $true)
    if (-not $Checked) { return 'Not checked (the partition layout could not be read)' }
    if ($RecoveryKind -eq 'Unknown') { return 'Not checked (the system partition is not in the partition list)' }
    $parts = @($After | Where-Object { $_ })
    if ($parts.Count -eq 0) {
        if ($RecoveryKind -eq 'LikelyNew') { return ('Nothing in the way now: no partition after ' + $SystemDrive + '. Setup will likely add a recovery partition there (see Storage)') }
        return ('Nothing in the way: no partition after ' + $SystemDrive)
    }
    $names = @($parts | ForEach-Object {
        $size = [math]::Round([double]$_.SizeMB)
        'P' + $_.PartitionNumber + ' (' + $(if ($_.IsRecovery) { 'recovery partition, ' } else { '' }) + $size + ' MB)'
    })
    return ('Blocked by ' + ($names -join ', ') + ' after ' + $SystemDrive)
}

function Get-RecoveryPartitionDecision {
    # Pure (#161). Partitions of the C: disk: PartitionNumber, Offset,
    # SizeMB, IsRecovery. A recovery partition after C: blocks extending C:
    # (Setup creates one when no recovery partition is big enough for the new
    # WinRE). Before the upgrade, predict that and point to the Setup switch.
    param([object[]]$Partitions, [int]$CPartitionNumber, $WinRePartition = $null, [string]$Mode = 'Pre')
    $c = @($Partitions | Where-Object { [int]$_.PartitionNumber -eq $CPartitionNumber }) | Select-Object -First 1
    # Without the system partition in the list nothing can be "after" it (#259):
    # say so instead of reporting that no recovery partition follows it.
    if (-not $c) {
        return [pscustomobject]@{ Status = 'MANUAL'; Kind = 'Unknown'; PartitionNumber = $null
            Value = 'The system partition is not in the partition list: whether a recovery partition follows it was not checked'
            Text = 'Open Disk Management (or run Get-Partition) and check whether a recovery partition sits directly after the system partition; one there blocks extending it.' }
    }
    $recovery = @($Partitions | Where-Object { $_.IsRecovery })
    $after = @($recovery | Where-Object { $c -and [double]$_.Offset -gt [double]$c.Offset } | Sort-Object Offset)
    if ($after.Count -gt 0) {
        $p = $after[0]
        if ($null -ne $WinRePartition) { $hit = @($after | Where-Object { [int]$_.PartitionNumber -eq [int]$WinRePartition }) | Select-Object -First 1; if ($hit) { $p = $hit } }
        $holds = ''; if ($null -ne $WinRePartition -and [int]$WinRePartition -eq [int]$p.PartitionNumber) { $holds = ' WinRE is on it.' }
        return [pscustomobject]@{ Status = 'WARNING'; Kind = 'AfterC'; PartitionNumber = [int]$p.PartitionNumber
            Value = ('Recovery partition P' + $p.PartitionNumber + ' (' + [math]::Round([double]$p.SizeMB) + ' MB) directly after C:')
            Text = ('This partition blocks extending C: later.' + $holds + ' If C: must be extendable, remove it in a change with a snapshot: move WinRE to C: first (reagentc /disable), delete only this partition, extend C:, then reagentc /enable. Never skip reagentc /disable: deleting the partition first deletes the only copy of WinRE. Leave a recovery partition at the start of the disk alone. See the user guide, "Recovery partition after an upgrade".') }
    }
    if ($Mode -eq 'Pre') {
        $big = @($recovery | Where-Object { [double]$_.SizeMB -ge $script:WinReMinPartitionMB })
        if ($big.Count -eq 0) {
            $what = 'No recovery partition'; if ($recovery.Count -gt 0) { $what = 'Recovery partition smaller than ' + $script:WinReMinPartitionMB + ' MB' }
            return [pscustomobject]@{ Status = 'WARNING'; Kind = 'LikelyNew'; PartitionNumber = $null
                Value = ($what + ': Setup will likely add one after C:')
                Text = 'Without a recovery partition big enough for the new WinRE, Setup shrinks C: and creates a new recovery partition directly after it, which blocks extending C: later. Start Setup with /ResizeRecoveryPartition Disable to prevent this.' }
        }
    }
    return [pscustomobject]@{ Status = 'INFO'; Kind = 'Fine'; PartitionNumber = $null; Value = 'No recovery partition after C:'; Text = '' }
}

function Test-LgpoAvailable {
    # True when -LgpoExe names an existing file (#150). An empty value means
    # LGPO is switched off; Test-Path cannot take an empty path on PS 4/5.1.
    if (-not $LgpoExe) { return $false }
    return [bool](Test-Path -LiteralPath $LgpoExe -PathType Leaf)
}

function Get-LocalPolicyAdvice {
    # Pure (#150): where to read the local policy when gpresult cannot list
    # it. Points to the LGPO backup only when this run will make one.
    param([bool]$LgpoAvailable, [bool]$EvidenceEnabled)
    $manual = 'Run "gpresult /scope computer /h gp.html" as administrator and review it before the change.'
    if ($LgpoAvailable -and $EvidenceEnabled) { return ('The local policy backup (LGPO) in the RDP policy evidence folder shows the settings. Or: ' + $manual) }
    return $manual
}

function Get-RdpAccessFact {
    # The Summary's "RDP access" line with NLA folded in (#174).
    $rdp = [string]$script:Data.RdpSummary
    if (-not $rdp) { $rdp = 'Not reported' }
    return ($rdp + ', ' + (Get-NlaFactText ([string]$script:Data.NlaState) ([string]$script:Data.NlaBefore)))
}

function Get-NlaFactText {
    # Pure (#174): RDP Network Level Authentication for the Summary. Unknown
    # is never shown as on; a change since the pre-upgrade run is named.
    param([string]$Now, [string]$Before = '')
    if ($Now -ne 'On' -and $Now -ne 'Off') { return 'NLA unknown' }
    $t = 'NLA ' + $Now.ToLowerInvariant()
    if (($Before -eq 'On' -or $Before -eq 'Off') -and $Before -ne $Now) { $t += ' (was ' + $Before.ToLowerInvariant() + ' before the upgrade)' }
    return $t
}

function Get-OptionalProperty {
    # A property that older Windows releases may not have; $null when absent.
    param($Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return $p.Value }
    return $null
}

function Select-OsLicenseProduct {
    # Pure (#248): the Windows operating system licence among the installed
    # SoftwareLicensingProduct records. An add-on (an ESU licence, flagged
    # LicenseIsAddon, or named ESU / Extended Security Updates) is never the
    # OS licence: on a 2012 R2 server with ESU it can read "Licensed" while the
    # OS licence is in notification state. Licensed OS products come first.
    # Real names on 2012 R2 (#330): "Windows(R), Server-ESU-Year1 add-on for
    # ServerDatacenter,...", "Windows(R), Server-FES-ESU-Year2 add-on for ...",
    # "Windows(R), APPXLOB-Server add-on for ..."; the description is the plain
    # channel text. "add-on" in the name is a signal too, for an add-on that is
    # not ESU. Returns Primary (or $null) and AddOns.
    param([object[]]$Products)
    $isAddOn = {
        param($p)
        $flag = $false; if ($p.PSObject.Properties['LicenseIsAddon']) { $flag = [bool]$p.LicenseIsAddon }
        return ($flag -or ([string]$p.Name + ' ' + [string]$p.Description) -match '\bESU\b|Extended Security|\badd-on\b')
    }
    $all = @(@($Products) | Where-Object { $_ })
    $addOns = @($all | Where-Object { & $isAddOn $_ })
    $os = @($all | Where-Object { -not (& $isAddOn $_) } | Sort-Object @{Expression={ if ([int]$_.LicenseStatus -eq 1) { 0 } else { 1 } }}, Name)
    return [pscustomobject]@{ Primary = ($os | Select-Object -First 1); AddOns = $addOns }
}

function ConvertTo-EolVersionText {
    # Pure (#286): the first dotted number in a version text ("16.2-1" ->
    # "16.2", "3.12.1150.0" stays), or '' when there is none.
    param([string]$Text)
    if ($Text -match '(\d+(?:\.\d+){0,3})') { return $Matches[1] }
    return ''
}

function Get-ExecutablePathFromCommand {
    # Pure (#286): the executable in a service's command line, quoted or not
    # ("C:\Program Files\X\x.exe" -k run, C:\X\x.exe SID). '' when there is none.
    param([string]$Command)
    if (-not $Command) { return '' }
    $c = $Command.Trim()
    if ($c.StartsWith('"')) {
        $end = $c.IndexOf('"', 1)
        if ($end -gt 1) { return $c.Substring(1, $end - 1) }
        return ''
    }
    if ($c -match '^(.+?\.exe)(\s|$)') { return $Matches[1] }
    return ''
}

function ConvertFrom-DotNetFrameworkRelease {
    # Pure (#286): the Release value of .NET Framework 4.x -> its version, or ''.
    param($Release)
    $n = 0
    if (-not [int]::TryParse([string]$Release, [ref]$n)) { return '' }
    foreach ($row in $script:DotNetFrameworkReleases) { if ($n -ge $row.Min) { return [string]$row.Version } }
    return ''
}

function Find-EolAppCandidate {
    # Pure (#286): products found in the uninstall list. Version = DisplayVersion.
    # An entry without a readable version is returned with Version '' so the
    # check can say so (MANUAL) instead of staying silent.
    param([object[]]$Detection, [object[]]$Apps)
    $out = @()
    foreach ($d in @($Detection)) {
        if (-not $d.App) { continue }
        foreach ($app in @($Apps)) {
            if (-not $app -or [string]$app.Name -notmatch $d.App) { continue }
            if ($d.AppExclude -and [string]$app.Name -match $d.AppExclude) { continue }
            $out += [pscustomobject]@{ Product = [string]$d.Product; Name = [string]$d.Name; Version = (ConvertTo-EolVersionText ([string]$app.Version)); Source = 'Uninstall entry'; Evidence = [string]$app.Name }
        }
    }
    return @($out)
}

function Get-EolServiceTarget {
    # Pure (#286): services of a detected product and the executable whose
    # version resource gives the version. A service whose executable is not the
    # product's own (a wrapper such as nssm) is left out, never guessed.
    param([object[]]$Detection, [object[]]$Services)
    $out = @()
    foreach ($d in @($Detection)) {
        if (-not $d.Service -or -not $d.Exe) { continue }
        foreach ($svc in @($Services)) {
            if (-not $svc -or [string]$svc.Name -notmatch $d.Service) { continue }
            $path = Get-ExecutablePathFromCommand ([string]$svc.PathName)
            if (-not $path) { continue }
            if ((Split-Path -Leaf $path) -notmatch $d.Exe) { continue }
            $out += [pscustomobject]@{ Product = [string]$d.Product; Name = [string]$d.Name; Path = $path; Source = 'Service file'; Evidence = [string]$svc.Name }
        }
    }
    return @($out)
}

function Merge-EolCandidate {
    # Pure (#286): one entry per product and version (the first source wins),
    # without the ones whose version is unknown, sorted by product.
    param([object[]]$Candidates)
    $seen = @{}; $out = @()
    foreach ($c in @($Candidates)) {
        if (-not $c -or -not $c.Version) { continue }
        $key = $c.Product + '|' + $c.Version
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $out += [pscustomobject]@{ Product = [string]$c.Product; Version = [string]$c.Version; Source = [string]$c.Source; Evidence = [string]$c.Evidence }
    }
    return @($out | Sort-Object Product, Version)
}

function Get-EolSnapshotSearchPath {
    # Pure (#285): where the assessment looks for eol-snapshot.json. An
    # explicit -EolSnapshotPath comes first (a folder gets the file name added),
    # then the script's folder, then the report folder.
    param([string]$Explicit, [string]$ScriptFolder, [string]$ReportFolder)
    $paths = @()
    if ($Explicit) {
        if ($Explicit -match '\.json$') { $paths += $Explicit } else { $paths += [IO.Path]::Combine($Explicit, 'eol-snapshot.json') }
    }
    foreach ($folder in @($ScriptFolder, $ReportFolder)) {
        if ($folder) { $paths += [IO.Path]::Combine($folder, 'eol-snapshot.json') }
    }
    return @($paths | Select-Object -Unique)
}

function Get-EolSnapshotDecision {
    # Pure (#285): the lookup result -> the row to show. Same rule as
    # Get-IPUEolStatus.ps1 (ADR 0003): a snapshot older than the limit cannot
    # confirm support, so it is MANUAL; no snapshot is one INFO row that says
    # where it looked, never a clean result. A named -EolSnapshotPath that is
    # missing is MANUAL: the operator asked for it. The age rule is the shared
    # one (Get-EolSnapshotAge, src/assessment/25-eol-core.ps1, #275).
    param([string[]]$Searched, [string]$FoundPath, [string]$AsOf, [string]$ReadError, [bool]$ExplicitGiven, [datetime]$Today, [int]$MaxAgeMonths = 6)
    $where = (@($Searched) -join '; ')
    if (-not $FoundPath) {
        if ($ExplicitGiven) {
            return [pscustomobject]@{ Status = 'MANUAL'; Kind = 'Finding'; Value = 'The EOL snapshot named with -EolSnapshotPath was not found'; Details = @('Looked in: ' + $where); Recommendation = 'Check the path, or copy eol-snapshot.json from the release next to the script.' }
        }
        return [pscustomobject]@{ Status = 'INFO'; Kind = 'Observation'; Value = 'No EOL snapshot found; end-of-life dates are not checked'; Details = @('Looked in: ' + $where); Recommendation = 'Copy eol-snapshot.json from the release next to the script (or give -EolSnapshotPath) to have product end-of-life dates checked.' }
    }
    if ($ReadError) {
        return [pscustomobject]@{ Status = 'MANUAL'; Kind = 'Finding'; Value = 'The EOL snapshot could not be read'; Details = @($FoundPath, $ReadError); Recommendation = 'Replace eol-snapshot.json with the copy from the release.' }
    }
    $age = Get-EolSnapshotAge -AsOf $AsOf -Today $Today -MaxAgeMonths $MaxAgeMonths
    if ($age.State -eq 'Unknown') {
        return [pscustomobject]@{ Status = 'MANUAL'; Kind = 'Finding'; Value = 'The EOL snapshot has no usable date'; Details = @($FoundPath); Recommendation = 'Replace eol-snapshot.json with the copy from the release.' }
    }
    if ($age.State -eq 'Stale') {
        return [pscustomobject]@{ Status = 'MANUAL'; Kind = 'Finding'; Value = ('The EOL snapshot is from ' + $AsOf + ', older than ' + $MaxAgeMonths + ' months'); Details = @($FoundPath); Recommendation = 'An old snapshot cannot confirm that a product is still supported. Use the snapshot from the latest release, or check the vendor lifecycle pages.' }
    }
    return [pscustomobject]@{ Status = 'INFO'; Kind = 'Observation'; Value = ('EOL snapshot from ' + $AsOf); Details = @($FoundPath, $script:EolAttribution); Recommendation = '' }
}

function Get-ActivationDecision {
    # Pure (#171): the activation row per channel. KMS clients name the host
    # that activated them, how it was found and the days to renewal; MAK,
    # AVMA, OEM and retail get their own plain text, never KMS wording.
    param([string]$Kind, [int]$LicenseStatus, [string]$StateName, [string]$Channel, $GraceMinutes, [string]$DiscoveredHost, [string]$DiscoveredPort, [string]$ConfiguredHost, [string]$ConfiguredPort, [int]$RenewWarnDays = 165)
    $licensed = ($LicenseStatus -eq 1)
    $days = $null; if ($null -ne $GraceMinutes -and [int64]$GraceMinutes -gt 0) { $days = [int][math]::Floor([int64]$GraceMinutes / 1440) }
    $r = [pscustomobject]@{ Status = 'OK'; Value = ''; Details = @(); Text = ''; KmsHost = ''; KmsEndpoint = '' }
    switch ($Kind) {
        'KMS' {
            $hostName = $DiscoveredHost; $port = $DiscoveredPort; $how = 'found via DNS'
            if ($ConfiguredHost) { $hostName = $ConfiguredHost; $port = $ConfiguredPort; $how = 'set manually on this server' }
            if ($hostName) {
                $r.KmsHost = $hostName
                $r.KmsEndpoint = $hostName + $(if ($port) { ':' + $port } else { '' })
            }
            if ($licensed) {
                $r.Value = 'Licensed (KMS client)'
                if ($r.KmsEndpoint) { $r.Value += ', activated by ' + $r.KmsEndpoint + ', ' + $how } else { $r.Value += ', KMS host not reported' }
                if ($null -ne $days) {
                    $r.Value += '. Renewal due in ' + $days + ' days'
                    if ($days -lt $RenewWarnDays) { $r.Status = 'WARNING'; $r.Text = 'The activation has not been renewed recently: the server has not reached a KMS host for a while. Check that the KMS host is reachable (DNS SRV record _vlmcs._tcp, TCP 1688) before the upgrade.' }
                }
                $r.Details = @(('KMS host: ' + $(if ($r.KmsEndpoint) { $r.KmsEndpoint + ' (' + $how + ')' } else { 'not reported' })))
            } else {
                $r.Status = 'ACTION'
                $r.Value = 'Not activated (' + $StateName + ', KMS client)'
                $r.Text = 'The server could not activate with a KMS host. Check the DNS SRV record _vlmcs._tcp (or the host set with slmgr /skms) and that TCP 1688 to the KMS host is open, then run slmgr /ato. Resolve before the upgrade.'
            }
        }
        'MAK' {
            if ($licensed) { $r.Value = 'Licensed (MAK), activated permanently - no renewal needed' }
            else { $r.Status = 'ACTION'; $r.Value = 'Not activated (' + $StateName + ', MAK)'; $r.Text = 'Activate with the MAK (slmgr /ato, online or by phone) before the upgrade.' }
        }
        'AVMA' {
            if ($licensed) { $r.Value = 'Licensed (AVMA), activated through the Hyper-V host' }
            else { $r.Status = 'ACTION'; $r.Value = 'Not activated (' + $StateName + ', AVMA)'; $r.Text = 'AVMA needs a Hyper-V host running Datacenter that is itself activated. Check the host, then the guest.' }
        }
        default {
            $label = $Kind; if (-not $label -or $label -eq 'Unknown') { $label = $Channel }
            if ($licensed) { $r.Value = 'Licensed (' + $label + ')' }
            else { $r.Status = 'ACTION'; $r.Value = 'Not activated (' + $StateName + ', ' + $label + ')'; $r.Text = 'Resolve the activation before the upgrade (slmgr /dlv shows the details).' }
        }
    }
    return $r
}

function Get-DomainRoleText {
    # Pure (#98): the domain role in the words operators use. Win32 calls a
    # non-domain server "Standalone server"; most people say workgroup server.
    param([int]$DomainRole, [string]$DomainOrWorkgroup)
    switch ($DomainRole) {
        0 { $t = 'Workgroup computer (standalone)' }
        1 { $t = 'Member workstation' }
        2 { $t = 'Workgroup server (standalone)' }
        3 { $t = 'Member server' }
        4 { $t = 'Backup domain controller' }
        5 { $t = 'Primary domain controller' }
        default { $t = 'Unknown role (' + $DomainRole + ')' }
    }
    if ($DomainRole -in @(0, 2) -and $DomainOrWorkgroup) { $t += ', workgroup ' + $DomainOrWorkgroup }
    return $t
}

function Get-UacDecision {
    # Pure: User Account Control in plain words from the registry values
    # under HKLM\...\Policies\System (#75). Missing values mean the
    # Windows defaults (EnableLUA 1, ConsentPromptBehaviorAdmin 5,
    # PromptOnSecureDesktop 1, FilterAdministratorToken 0).
    param($EnableLua, $ConsentPromptBehaviorAdmin, $PromptOnSecureDesktop, $FilterAdministratorToken)
    $num = { param($v, [int]$Default) if ($null -eq $v -or [string]$v -eq '') { return $Default }; return [int]$v }
    $lua = & $num $EnableLua 1
    if ($lua -eq 0) {
        return [pscustomobject]@{ State = 'Off'; Text = 'Off - administrators run everything elevated without a prompt (EnableLUA=0)' }
    }
    $consent = & $num $ConsentPromptBehaviorAdmin 5
    $secure = & $num $PromptOnSecureDesktop 1
    $texts = @{ 0 = 'elevate without prompting'; 1 = 'prompt for credentials on the secure desktop'; 2 = 'prompt for consent on the secure desktop'; 3 = 'prompt for credentials'; 4 = 'prompt for consent'; 5 = 'prompt for consent for non-Windows programs (Windows default)' }
    $text = $texts[$consent]
    if (-not $text) { $text = 'unknown prompt behaviour (ConsentPromptBehaviorAdmin=' + $consent + ')' }
    if ($consent -ge 3 -and $consent -le 5 -and $secure -eq 0) { $text += ', not on the secure desktop' }
    $result = 'On - ' + $text
    if ((& $num $FilterAdministratorToken 0) -eq 1) { $result += '; built-in Administrator also gets prompts (Admin Approval Mode)' }
    return [pscustomobject]@{ State = 'On'; Text = $result }
}

function Get-OutputFolderAccessDecision {
    # Pure: what the report says about the output folder's permissions.
    param([string]$State, [string[]]$BroadReaders = @(), [string]$Path = '')
    $readers = @($BroadReaders | Where-Object { $_ })
    switch ($State) {
        'CreatedRestricted' {
            return [pscustomobject]@{ Status='OK'; Kind='Evidence'; Text='Created by this run; access limited to SYSTEM and Administrators.' }
        }
        'CreatedUnrestricted' {
            return [pscustomobject]@{ Status='WARNING'; Kind='Observation'; Text='Created by this run, but its permissions could not be restricted (see the log). Restrict access manually; the reports describe the server in detail.' }
        }
        'Created' {
            return [pscustomobject]@{ Status='INFO'; Kind='Evidence'; Text='Created by this run with inherited permissions (RestrictOutputAcl is off).' }
        }
    }
    if ($readers.Count -gt 0) {
        return [pscustomobject]@{ Status='WARNING'; Kind='Observation'
            Text=('Existing folder readable by ' + ($readers -join ', ') + '. The reports describe the server in detail. Restrict it with the command shown, or delete the folder so the next run recreates it restricted.')
            Command=(Get-RecommendationCommand 'FolderAcl' @{ Path = $Path }).Command }
    }
    return [pscustomobject]@{ Status='INFO'; Kind='Evidence'; Text='Existing folder; its permissions were left unchanged and do not grant read access to Everyone, Authenticated Users or Users.' }
}

function ConvertTo-RelaunchArgumentText {
    # Pure: turns the caller's bound parameters into PowerShell argument text
    # for the 64-bit relaunch (-Command). Strings are single-quoted with
    # embedded quotes doubled; booleans and switches keep their type. Any
    # other type throws, so a future parameter cannot be passed wrongly.
    param([System.Collections.IDictionary]$Parameters)
    $text = ''
    if ($null -eq $Parameters) { return $text }
    foreach ($key in @($Parameters.Keys | Sort-Object)) {
        $v = $Parameters[$key]
        if ($v -is [System.Management.Automation.SwitchParameter]) { $text += ' -' + $key + ':$' + ([bool]$v).ToString().ToLowerInvariant() }
        elseif ($v -is [bool]) { $text += ' -' + $key + ' $' + $v.ToString().ToLowerInvariant() }
        elseif ($v -is [int]) { $text += ' -' + $key + ' ' + $v.ToString([Globalization.CultureInfo]::InvariantCulture) }
        elseif ($v -is [string]) { $text += ' -' + $key + " '" + ($v -replace "'","''") + "'" }
        # A list of text (#386, -PkiAllowedTargets): 'a','b'.
        elseif ($v -is [string[]] -and $v.Count -gt 0) { $text += ' -' + $key + ' ' + (@($v | ForEach-Object { "'" + ($_ -replace "'","''") + "'" }) -join ',') }
        else {
            $typeName = '<null>'
            if ($null -ne $v) { $typeName = $v.GetType().FullName }
            throw ("Parameter '" + $key + "' has type " + $typeName + ", which the 64-bit relaunch cannot pass. Add support in ConvertTo-RelaunchArgumentText.")
        }
    }
    return $text
}

function Test-PrintBackupDue {
    # Pure (#244): the PrintBrm export runs on a print server before the
    # upgrade, when it is switched on. Only then does it draw on the pool.
    param([string]$Mode, [bool]$IsPrintServer, [bool]$Enabled)
    return ($Mode -ne 'Post' -and $IsPrintServer -and $Enabled)
}

function Get-SlowCheckBudget {
    # Pure (#244): minutes for the checks that share one clock: the print
    # export (when it applies), DISM and SFC. The Setup compatibility scan is
    # not in this pool: it has its own clock (Get-SlowCheckPlan).
    param([int]$SlowCheckBudget, [int]$PrintBackupTimeout, [bool]$PrintBackupApplies)
    $minutes = $SlowCheckBudget
    if ($PrintBackupApplies) { $minutes += $PrintBackupTimeout }
    return $minutes
}

function Get-SlowSecondsLeft {
    param([int]$BudgetMinutes, [double]$ElapsedSeconds)
    return [int](($BudgetMinutes * 60) - $ElapsedSeconds)
}

function Test-SlowCheckSkip {
    # Pure: a slow check needs at least one minute to be worth starting.
    param([int]$SecondsLeft)
    return ($SecondsLeft -lt 60)
}

function Get-SlowCheckPlan {
    # Pure (#244): what the main loop does with one slow check. The Setup
    # compatibility scan always gets its own full timeout and is never skipped
    # for budget: DISM, SFC and PrintBrm can overrun their own timeouts, so a
    # reserve taken from a shared pool would shrink. The others share one pool
    # and one clock. After a DISM or SFC timeout the scan may still be running
    # (it works in TiWorker.exe under TrustedInstaller, outside the process
    # tree that is stopped), so the later servicing check is skipped.
    param([string]$CheckId, [int]$PoolMinutes, [double]$PoolElapsedSeconds, [int]$CompatScanMinutes, [object[]]$CheckRuns = @())
    if ($CheckId -eq 'compatscan') { return [pscustomobject]@{ Skip = $false; Reason = ''; SecondsLeft = ($CompatScanMinutes * 60) } }
    if (@('dism', 'sfc') -contains $CheckId) {
        $timedOut = @(@($CheckRuns) | Where-Object { $_ -and @('dism', 'sfc') -contains $_.Id -and $_.Outcome -eq 'TimedOut' })
        if ($timedOut.Count -gt 0) { return [pscustomobject]@{ Skip = $true; Reason = 'ServicingMayBeRunning'; SecondsLeft = 0 } }
    }
    $left = Get-SlowSecondsLeft $PoolMinutes $PoolElapsedSeconds
    if (Test-SlowCheckSkip $left) { return [pscustomobject]@{ Skip = $true; Reason = 'BudgetUsedUp'; SecondsLeft = $left } }
    return [pscustomobject]@{ Skip = $false; Reason = ''; SecondsLeft = $left }
}

function Get-StopFailureText {
    # Pure (#244): added to a timeout row when the process could not be stopped.
    param([bool]$StillRunning)
    if ($StillRunning) { return 'The process could not be stopped and may still be running.' }
    return ''
}

function Get-NativeKillOutcome {
    # Pure (#244): was the process stopped after the time limit? The process
    # state decides; taskkill's own exit code is only reported (128 = the
    # process was already gone).
    param([bool]$HasExited, $TaskkillExitCode)
    $code = 'not run'; if ($null -ne $TaskkillExitCode) { $code = [string]$TaskkillExitCode }
    if ($HasExited) { return [pscustomobject]@{ StillRunning = $false; Text = ('stopped (taskkill exit code ' + $code + ')') } }
    return [pscustomobject]@{ StillRunning = $true; Text = ('still running after the stop (taskkill exit code ' + $code + ')') }
}

function Get-SlowCheckArea {
    # Pure (#261): the report area of a slow check, so a skipped print backup
    # or Setup scan is filed where its own results go, not under Windows health.
    param([string]$CheckId)
    switch ($CheckId) {
        'printbackup' { return 'PRINTING' }
        'compatscan'  { return 'COMPAT_SCAN' }
        default       { return 'WINDOWS_HEALTH' }
    }
}

function Add-SkippedSlowCheck {
    # Records a slow check that was not started, as a MANUAL finding and a
    # Skipped run, so the gap is visible. Reason: BudgetUsedUp (default) or
    # ServicingMayBeRunning (#244).
    param($Check, [int]$BudgetMinutes, [string]$Reason = 'BudgetUsedUp')
    $script:CurrentCheckId = $Check.Id
    if ($Reason -eq 'ServicingMayBeRunning') {
        Add-Result (Get-SlowCheckArea $Check.Id) $Check.Name 'MANUAL' 'Skipped - a previous DISM or SFC scan timed out and may still be running' 'The scan works in TiWorker.exe under the TrustedInstaller service, outside the process this script stops.' -Recommendation 'Wait until TiWorker.exe is idle (or restart the server in the change window), then run this check by hand or run the assessment again. A result read while another scan runs can be wrong, for example SFC reporting a repair waiting for a reboot.' -Kind 'Finding' -Source 'Get-SlowCheckPlan'
        $script:CheckRuns.Add([pscustomobject]@{ Id=$Check.Id; Name=$Check.Name; Phase='Slow'; Outcome='Skipped'; Duration='00:00:00'; Seconds=0; Message='A previous servicing scan may still be running' })
        $script:CurrentCheckId = 'core'
        return
    }
    Add-Result (Get-SlowCheckArea $Check.Id) $Check.Name 'MANUAL' 'Skipped - slow-check time budget used up' ('Budget=' + $BudgetMinutes + ' min') -Recommendation 'Run this check manually, or raise SlowCheckBudgetMinutes (and the SA job timeout).'
    $script:CheckRuns.Add([pscustomobject]@{ Id=$Check.Id; Name=$Check.Name; Phase='Slow'; Outcome='Skipped'; Duration='00:00:00'; Seconds=0; Message='Time budget used up' })
    $script:CurrentCheckId = 'core'
}

function Test-HttpSysBindingBlock {
    # Pure: true for a netsh "http show sslcert" block that describes a
    # binding. The header block ("SSL Certificate bindings:" and its dashes)
    # is not a binding. Labels stay English on localized Windows.
    param([string[]]$Lines)
    return (@($Lines | Where-Object { $_ -match '^\s*(IP:port|Hostname:port|Central Certificate Store)\s*:' }).Count -gt 0)
}

function Get-DefenderEndpointDecision {
    # Pure: the Defender for Endpoint sensor service (Sense) is part of
    # Windows Server 2019 and later even when the server was never
    # onboarded. Only an onboarded or running sensor is an EDR to plan for.
    param([string]$SenseState, $OnboardingState)
    if ([string]$OnboardingState -eq '1') { return [pscustomobject]@{ Status='WARNING'; Active=$true; Text='Onboarded (OnboardingState=1), service ' + $SenseState } }
    if ($SenseState -eq 'Running') { return [pscustomobject]@{ Status='WARNING'; Active=$true; Text='Sensor service running; onboarding state not readable' } }
    $state = 'not readable'; if ($null -ne $OnboardingState -and [string]$OnboardingState -ne '') { $state = [string]$OnboardingState }
    return [pscustomobject]@{ Status='INFO'; Active=$false; Text='Built-in sensor present, not onboarded (service ' + $SenseState + ', OnboardingState ' + $state + ')' }
}

function Get-SecurityToolDecision {
    # Pure: a security or monitoring tool with a kernel or filter driver can
    # break Windows Setup (a common cause of rollback), so it is a finding.
    # A user-mode tool without drivers rarely does; it is listed as an
    # observation to verify after the upgrade (#78).
    param([string[]]$Drivers = @(), [string]$Target = 'the target release')
    $drv = @($Drivers | Where-Object { $_ })
    if ($drv.Count -gt 0) {
        return [pscustomobject]@{ Kind = 'Finding'; Recommendation = ('Installs a driver (' + ($drv -join ', ') + '). Confirm this version supports ' + $Target + ' and whether the vendor wants it updated or stopped during Setup; drivers are a common cause of rollback.') }
    }
    return [pscustomobject]@{ Kind = 'Observation'; Recommendation = ('No driver found, so it rarely affects Setup. Check that it starts and reports again after the upgrade, and that the vendor supports ' + $Target + '.') }
}

function Get-DetectionProductName {
    # Pure: "<Label> <version>" from the first application that matched, so
    # the summary names the product and build that is installed.
    param($Match)
    $versions = @($Match.Apps | Where-Object { $_.Version } | ForEach-Object { ([string]$_.Version).Trim() } | Sort-Object -Unique)
    if ($versions.Count -gt 0) { return ($Match.Label + ' ' + ($versions -join '/')) }
    return [string]$Match.Label
}

function ConvertFrom-SiteDataJson {
    # Pure: parses the text of a site data file and checks its Schema field.
    # Throws a message meant for the report when the file cannot be used.
    param([string]$Text, [string]$Schema)
    if (-not $Text -or -not $Text.Trim()) { throw 'The file is empty.' }
    try { $obj = $Text | ConvertFrom-Json -ErrorAction Stop }
    catch { throw ('The file is not valid JSON: ' + $_.Exception.Message) }
    if ($null -eq $obj -or $obj -isnot [System.Management.Automation.PSCustomObject]) { throw 'The file must contain one JSON object.' }
    $found = $obj.PSObject.Properties | Where-Object { $_.Name -eq 'Schema' }
    if (-not $found -or [string]$found.Value -ne $Schema) { throw ('Schema must be "' + $Schema + '".') }
    return $obj
}

function Merge-DetectionPatternSet {
    # Pure: applies a pattern file (parsed JSON) to the built-in pattern table.
    # Per category, an entry whose Label matches a built-in entry replaces it,
    # Disabled = true removes it, and a new Label is added. Returns the merged
    # table, the changes made and the errors found; with errors, the caller
    # must keep the built-in table (nothing is applied in part).
    param([hashtable]$Default, $Override, [string[]]$Fields = $script:PatternFields)
    $errors = New-Object System.Collections.Generic.List[string]
    $changes = New-Object System.Collections.Generic.List[string]
    $merged = @{}
    foreach ($k in @($Default.Keys)) {
        $merged[$k] = @(foreach ($e in $Default[$k]) { $c = @{}; foreach ($f in @($e.Keys)) { $c[$f] = $e[$f] }; $c })
    }
    foreach ($prop in @($Override.PSObject.Properties)) {
        if ($prop.Name -eq 'Schema') { continue }
        $cat = @($Default.Keys | Where-Object { $_ -eq $prop.Name })
        if ($cat.Count -eq 0) { $errors.Add(('Unknown category "' + $prop.Name + '". Use: ' + ((@($Default.Keys) | Sort-Object) -join ', ') + '.')); continue }
        $cat = $cat[0]
        $entries = @($prop.Value)
        $n = 0
        foreach ($entry in $entries) {
            $n++
            $where = $cat + ' entry ' + $n
            if ($entry -isnot [System.Management.Automation.PSCustomObject]) { $errors.Add($where + ': must be an object.'); continue }
            $names = @($entry.PSObject.Properties | ForEach-Object { $_.Name })
            $unknown = @($names | Where-Object { $Fields -notcontains $_ })
            if ($unknown.Count -gt 0) { $errors.Add(($where + ': unknown field ' + ($unknown -join ', ') + '. Use: ' + ($Fields -join ', ') + '.')) ; continue }
            $label = [string]$entry.Label
            if (-not $label.Trim()) { $errors.Add($where + ': Label is required.'); continue }
            $where = $cat + ' "' + $label + '"'
            $idx = -1
            for ($i = 0; $i -lt $merged[$cat].Count; $i++) { if ($merged[$cat][$i].Label -ieq $label) { $idx = $i; break } }
            if ($names -contains 'Disabled') {
                if ($entry.Disabled -isnot [bool]) { $errors.Add($where + ': Disabled must be true or false.'); continue }
                if ($entry.Disabled) {
                    if ($idx -lt 0) { $errors.Add($where + ': cannot disable, there is no built-in entry with this Label.'); continue }
                    $merged[$cat] = @(for ($i = 0; $i -lt $merged[$cat].Count; $i++) { if ($i -ne $idx) { $merged[$cat][$i] } })
                    $changes.Add(($cat + ': disabled "' + $label + '"'))
                    continue
                }
            }
            $new = @{ Label = $label }
            $bad = $false
            foreach ($f in @('App','Service','Display','Driver')) {
                if ($names -notcontains $f) { continue }
                $value = $entry.$f
                if ($value -isnot [string] -or -not $value.Trim()) { $errors.Add($where + ': ' + $f + ' must be a non-empty text.'); $bad = $true; continue }
                try { $null = New-Object System.Text.RegularExpressions.Regex($value) }
                catch { $errors.Add(($where + ': ' + $f + ' is not a valid regular expression: ' + $_.Exception.InnerException.Message)); $bad = $true; continue }
                $new[$f] = $value
            }
            foreach ($f in @('Link','LinkTitle')) {
                if ($names -notcontains $f) { continue }
                $value = $entry.$f
                if ($value -isnot [string] -or -not $value.Trim()) { $errors.Add($where + ': ' + $f + ' must be a non-empty text.'); $bad = $true; continue }
                if ($f -eq 'Link' -and $value -notmatch '^https://[^\s"<>]+$') { $errors.Add($where + ': Link must be an https URL.'); $bad = $true; continue }
                $new[$f] = $value
            }
            if ($bad) { continue }
            if (@($new.Keys | Where-Object { @('App','Service','Display','Driver') -contains $_ }).Count -eq 0) { $errors.Add($where + ': needs at least one of App, Service, Display, Driver.'); continue }
            if ($idx -ge 0) { $merged[$cat][$idx] = $new; $changes.Add(($cat + ': replaced "' + $label + '"')) }
            else { $merged[$cat] = @($merged[$cat]) + @($new); $changes.Add(($cat + ': added "' + $label + '"')) }
        }
    }
    if ($changes.Count -eq 0 -and $errors.Count -eq 0) { $errors.Add('The file changes no pattern.') }
    return [pscustomobject]@{ Patterns = $merged; Changes = $changes.ToArray(); Errors = $errors.ToArray() }
}

function Get-ProfileSettingDecision {
    # Pure: checks a profile file (parsed JSON) against the settings it may
    # set. Each value is converted and validated with the parameter's own
    # attributes ($Attributes: name -> attribute list), so a profile cannot
    # set what the command line could not. Settings given as arguments
    # ($Bound) win and are listed as Ignored. With errors, apply nothing.
    param($Override, [hashtable]$Attributes, [string[]]$Allowed = $script:ProfileSettingNames, [string[]]$Bound = @())
    $errors = New-Object System.Collections.Generic.List[string]
    $ignored = New-Object System.Collections.Generic.List[string]
    $settings = [ordered]@{}
    foreach ($prop in @($Override.PSObject.Properties)) {
        if ($prop.Name -ne 'Schema' -and $prop.Name -ne 'Settings') { $errors.Add('Unknown field "' + $prop.Name + '". Use: Schema, Settings.') }
    }
    $block = $Override.PSObject.Properties | Where-Object { $_.Name -eq 'Settings' }
    if (-not $block -or $block.Value -isnot [System.Management.Automation.PSCustomObject]) {
        $errors.Add('Settings must be an object, for example "Settings": { "MinimumCFreeGB": 60 }.')
    } else {
        foreach ($s in @($block.Value.PSObject.Properties)) {
            $name = @($Allowed | Where-Object { $_ -eq $s.Name })
            if ($name.Count -eq 0) { $errors.Add(('"' + $s.Name + '" is not a profile setting. Use: ' + ($Allowed -join ', ') + '.')); continue }
            $name = $name[0]
            $attrs = New-Object 'System.Collections.ObjectModel.Collection[Attribute]'
            foreach ($a in @($Attributes[$name])) { if ($a -is [Attribute]) { $attrs.Add($a) } }
            try {
                $probe = New-Object System.Management.Automation.PSVariable($name, $s.Value, ([System.Management.Automation.ScopedItemOptions]::None), $attrs)
            } catch {
                $msg = $_.Exception.Message; if ($_.Exception.InnerException) { $msg = $_.Exception.InnerException.Message }
                $errors.Add(($name + ': value "' + [string]$s.Value + '" is not allowed. ' + $msg)); continue
            }
            # An empty list passes the pattern of a list parameter, because
            # there is no element to test (#386).
            if ($s.Value -is [array] -and @($s.Value).Count -eq 0) { $errors.Add(($name + ': an empty list is not allowed. Name at least one value.')); continue }
            if ($Bound -contains $name) { $ignored.Add($name); continue }
            $settings[$name] = $probe.Value
        }
    }
    if ($settings.Count -eq 0 -and $ignored.Count -eq 0 -and $errors.Count -eq 0) { $errors.Add('The file sets no setting.') }
    return [pscustomobject]@{ Settings = $settings; Ignored = $ignored.ToArray(); Errors = $errors.ToArray() }
}

function New-RedactionContext {
    # Holds the placeholder map for one run, so the same value always gets
    # the same placeholder (in the HTML, the JSON and both report writes).
    param([string]$ComputerName, [string]$DomainFqdn)
    $netbios = @()
    if ($DomainFqdn -and $DomainFqdn -match '\.') { $netbios += ($DomainFqdn -split '\.')[0] }
    if ($ComputerName) { $netbios += $ComputerName }
    return @{ Map = @{}; Counters = @{}; Originals = @{}; ComputerName = $ComputerName; DomainFqdn = $DomainFqdn; NetBios = $netbios; Literals = @{} }
}

# Names that never identify a site: built-in accounts and groups (#100).
$script:RedactionWellKnownNames = '^(SYSTEM|LocalSystem|LOCAL SERVICE|LocalService|NETWORK SERVICE|NetworkService|INTERACTIVE|Users|Administrators|Administrator|Everyone|Guest|Authenticated Users|Default Domain Policy|Default Domain Controllers Policy|Local Group Policy)$'
# Domain-relative RIDs of built-in domain accounts and groups (#156):
# Administrator, Guest, krbtgt, Domain Admins/Users/Guests/Computers/
# Controllers, Cert Publishers, Schema/Enterprise Admins, Group Policy
# Creator Owners, Read-only DCs, Cloneable DCs, Protected Users, Key Admins,
# Enterprise Key Admins, RAS and IAS Servers, Allowed/Denied RODC Password
# Replication Group.
$script:RedactionWellKnownRids = @(500,501,502,512,513,514,515,516,517,518,519,520,521,522,525,526,527,553,571,572)
# Public documentation and vendor domains kept in redacted reports (#100).
$script:RedactionKeepDomains = @('microsoft.com','windows.com','windowsupdate.com','trendmicro.com','broadcom.com','vmware.com','asp.net','microsoft.net','oracle.com','sap.com','citrix.com','apache.org','mysql.com','postgresql.org','ibm.com','veeam.com','commvault.com','crowdstrike.com','sentinelone.com','sophos.com','eset.com','kaspersky.com','trellix.com','mcafee.com','cisco.com','broadcom.net','tenable.com','nxlog.co','opentext.com')

function Add-RedactionLiteral {
    # Remembers a name seen during collection that must be replaced in a
    # redacted report wherever it appears (#100): accounts without a domain
    # prefix, GPO names, WMI filter names. Kept for every run (cheap).
    param([string]$Value, [ValidateSet('ACCOUNT','GPO','NAME','HOST')][string]$Kind)
    if (-not $Value) { return }
    $v = $Value.Trim()
    if ($Kind -eq 'ACCOUNT' -and $v -match '^(.+)\\(.+)$') {
        if ($Matches[1] -match '^(NT AUTHORITY|NT SERVICE|BUILTIN|IIS APPPOOL|NT VIRTUAL MACHINE|Window Manager|Font Driver Host)$') { return }
        $v = $Matches[2]
    }
    $v = $v.TrimStart('.').TrimStart('\\')
    if ($v.Length -lt 3 -or $v -match $script:RedactionWellKnownNames -or $v -match '^S-1-') { return }
    if (-not $script:Data.ContainsKey('RedactLiterals') -or $null -eq $script:Data.RedactLiterals) { $script:Data.RedactLiterals = @{} }
    $script:Data.RedactLiterals[$v] = $Kind
}

function Get-RedactionPlaceholder {
    param([hashtable]$Context, [string]$Kind, [string]$Value)
    $key = $Kind + '|' + $Value.ToLowerInvariant()
    if (-not $Context.Map.ContainsKey($key)) {
        $n = 1 + [int]$Context.Counters[$Kind]
        $Context.Counters[$Kind] = $n
        $Context.Map[$key] = $Kind + '-' + $n
        # The original, in its first-seen spelling, for the redaction key (#211).
        if ($Context.ContainsKey('Originals') -and $null -ne $Context.Originals) { $Context.Originals[$Kind + '-' + $n] = [pscustomobject]@{ Placeholder = ($Kind + '-' + $n); Kind = $Kind; Original = $Value } }
    }
    return $Context.Map[$key]
}

function ConvertTo-RedactionKeyLine {
    # Pure (#211): the lines of the redaction key, a ';' CSV with
    # Placeholder;Kind;Original, sorted by kind and number. A value that a
    # spreadsheet would run as a formula gets a leading apostrophe; values
    # with ';', quotes or line breaks are quoted.
    param([System.Collections.IDictionary]$Originals)
    $cell = {
        param([string]$v)
        if ($v -match '^[=+\-@\t\r]') { $v = "'" + $v }
        if ($v -match '[;"\r\n]') { $v = '"' + ($v -replace '"', '""') + '"' }
        return $v
    }
    $lines = @('Placeholder;Kind;Original')
    $rows = @($Originals.Values | Sort-Object @{ Expression = { [string]$_.Kind } }, @{ Expression = { [int](([string]$_.Placeholder) -replace '^.*-', '') } })
    foreach ($r in $rows) { $lines += ((& $cell ([string]$r.Placeholder)) + ';' + (& $cell ([string]$r.Kind)) + ';' + (& $cell ([string]$r.Original))) }
    return $lines
}

function Get-RedactionDomainKey {
    # One domain, one placeholder (#156): "CORP", "corp.example.test" and
    # "CORP.LOCALDOM" all map to the run's domain when their first label is
    # the domain's first label. Pure.
    param([hashtable]$Context, [string]$Name)
    if ($Context.DomainFqdn) {
        $first = ($Context.DomainFqdn -split '\.')[0]
        if ($Name -ieq $Context.DomainFqdn -or ($Name -split '\.')[0] -ieq $first) { return $Context.DomainFqdn }
    }
    return $Name
}

function Get-RedactionLiteralRegex {
    # The collected names (#100) as ONE compiled pattern, longest first, cached
    # in the context and rebuilt when names were added or removed (#243). The
    # old loop built one regex per name for every text: with 500 names the .NET
    # regex cache (15 entries) thrashed and each text took 170 ms. $null when
    # there are no names. The kind of a name is looked up when it matches, so a
    # changed kind needs no rebuild.
    param([hashtable]$Context)
    if (-not $Context.Literals -or $Context.Literals.Count -eq 0) { return $null }
    if ($Context.ContainsKey('LiteralRegex') -and $Context.LiteralRegex -and $Context.LiteralCount -eq $Context.Literals.Count) { return $Context.LiteralRegex }
    $names = @($Context.Literals.Keys | Sort-Object { $_.Length } -Descending | ForEach-Object { [regex]::Escape($_) })
    $options = [Text.RegularExpressions.RegexOptions]::IgnoreCase
    $regex = New-Object Text.RegularExpressions.Regex(('(?<![\w.-])(?:' + ($names -join '|') + ')(?![\w-])'), $options)
    $Context.LiteralRegex = $regex
    $Context.LiteralCount = $Context.Literals.Count
    return $regex
}

function Test-FourPartVersionContext {
    # Pure (#243, SE-43): is a four-part number in free text a product version
    # rather than an IPv4 address? Only the surroundings can tell, and only some
    # surroundings do: a version word before it (version, ver, build, release,
    # rev, update), an architecture after it ("(x64)", "x86"), or a first part
    # of 0, which no host address has. A bare number after a product name is
    # indistinguishable from an address and stays redacted: too much is better
    # than a leaked address.
    param([string]$Before, [string]$After, [string]$First)
    if ($Before -match '(?i)\b(?:version|ver\.?|build|release|rev(?:ision)?|update)[=: ]*$') { return $true }
    if ($After -match '(?i)^\s*\((?:x64|x86|amd64|arm64|64-bit|32-bit)\)' -or $After -match '(?i)^\s+(?:x64|x86|amd64|arm64)\b') { return $true }
    if ($First -eq '0') { return $true }
    return $false
}

function Hide-CommandLineSecret {
    # Pure: masks passwords and tokens in a command line before it is stored in
    # a result (scheduled-task actions). Runs whether or not redaction is on,
    # because a masked secret is never worth reporting. Over-masking is fine;
    # a leaked secret is not. Returns the text and whether anything changed.
    param([string]$Text)
    $mask = '********'
    $out = $Text
    if ($out) {
        $value = '("[^"]*"|''[^'']*''|\S+)'
        $rules = @(
            # -P x, -Password:x, -pwd=x, -Credential x
            ('(?i)((?<![\w-])-(?:p|pw|pwd|pass|passwd|password|secret|token|apikey|credential)(?:\s+|[:=]))' + $value),
            # /p:x, /password:x, /pwd x, /rp x (schtasks)
            ('(?i)((?<![\w/])/(?:p|pw|pwd|pass|passwd|password|rp)(?:\s+|[:=]))' + $value),
            # Password=x; Pwd=x; in connection strings and key=value text
            '(?i)(\b(?:pwd|password|passwd|secret|token|apikey|accountkey|sharedaccesskey)\s*=\s*)([^;"'']+)',
            # ConvertTo-SecureString 'x' -AsPlainText
            ('(?i)(ConvertTo-SecureString\s+)' + $value),
            # net use \\srv\share x /user:d\u   (password before the switches)
            ('(?i)(\bnet(?:\.exe)?"?\s+use\s+(?:[A-Za-z]:\s+)?\\\\\S+\s+)(?![/*-])' + $value),
            # net use \\srv\share /user:d\u x   (password after the switches)
            ('(?i)(\bnet(?:\.exe)?"?\s+use\s+[^;]*?/user:\S+\s+)(?![/*-])' + $value),
            # scheme://user:x@host
            '(?i)(://[^/\s:@]+:)([^/\s@]+)(?=@)'
        )
        foreach ($rule in $rules) { $out = [regex]::Replace($out, $rule, ('${1}' + $mask)) }
    }
    [pscustomobject]@{ Text = $out; Masked = ($out -ne $Text) }
}

function Register-RedactionHostAlias {
    # The short name of a host (sqlprod01 for sqlprod01.contoso.local) gets the
    # placeholder of its full name (GHSA-232q), for this text ($List, replaced
    # by the caller) and for every later one ($Context.Literals). Only a name
    # with a digit in it: web, mail or app would hit ordinary words.
    param([hashtable]$Context, [string]$Fqdn, [string]$Placeholder, $List)
    $alias = ($Fqdn -split '\.')[0]
    # The computer and domain names have their own placeholder, and the
    # redaction key must list the computer name itself.
    if (@($Context.NetBios | Where-Object { $_ -and $_ -ieq $alias }).Count -gt 0) { return }
    if ($alias -match '^[A-Za-z][A-Za-z0-9-]{2,}$' -and $alias -match '\d' -and -not $Context.Map.ContainsKey('HOST|' + $alias.ToLowerInvariant())) {
        $Context.Map['HOST|' + $alias.ToLowerInvariant()] = $Placeholder
        $Context.Literals[$alias] = 'HOST'
        $List.Add($alias)
    }
}

function Protect-ReportText {
    # Best-effort redaction of one text. Well-known names (BUILTIN, NT
    # AUTHORITY, S-1-5-32-*, 127.0.0.1, 0.0.0.0), versions and file paths are
    # kept. Pure apart from the shared placeholder map in $Context.
    param([string]$Text, [hashtable]$Context)
    if (-not $Text) { return $Text }
    $ctx = $Context
    $t = $Text
    $ic = [Text.RegularExpressions.RegexOptions]::IgnoreCase
    $newAliases = New-Object System.Collections.Generic.List[string]

    # Names collected during the run (#100), longest first so a GPO name is
    # replaced as a whole before word-level rules see its parts.
    $literalRegex = Get-RedactionLiteralRegex $ctx
    if ($literalRegex) {
        $t = $literalRegex.Replace($t, { param($m) Get-RedactionPlaceholder $ctx $ctx.Literals[$m.Value] $m.Value })
    }

    # Local group members: "name [WinNT://DOMAIN/name]"
    $t = [regex]::Replace($t, '([^\s|>\[\]][^|<>\[\]]*?) \[WinNT://([^/\]]+)/([^\]]+)\]', {
        param($m)
        $acct = Get-RedactionPlaceholder $ctx 'ACCOUNT' ($m.Groups[2].Value + '\' + $m.Groups[3].Value)
        $domKind = 'DOMAIN'; if ($m.Groups[2].Value -ieq $ctx.ComputerName) { $domKind = 'HOST' }
        $dom = Get-RedactionPlaceholder $ctx $domKind $m.Groups[2].Value
        return $acct + ' [WinNT://' + $dom + '/' + $acct + ']'
    })
    # Certificate thumbprints (40 hex characters)
    $t = [regex]::Replace($t, '(?<![0-9A-Fa-f])[0-9A-Fa-f]{40}(?![0-9A-Fa-f])', { param($m) Get-RedactionPlaceholder $ctx 'CERT' $m.Value })
    # Certificate subject and issuer names
    # Also locality, state, street, postal code, e-mail and serial number:
    # a city can identify a customer (#212). C= (country code) is kept.
    $t = [regex]::Replace($t, '\b(CN|OU|O|L|S|ST|STREET|PostalCode|E|EMAIL|SERIALNUMBER)=([^,|<>\]\r\n]*[^,|<>\]\r\n\s])', { param($m) $m.Groups[1].Value + '=' + (Get-RedactionPlaceholder $ctx 'NAME' $m.Groups[2].Value) })
    # Domain components of a distinguished name (#100, #99)
    # The DC= components together are the domain: one placeholder, the same
    # one the domain name gets elsewhere.
    $t = [regex]::Replace($t, '\bDC=[^,|<>\]\r\n\s]+(?:,DC=[^,|<>\]\r\n\s]+)*', {
        param($m)
        $fqdn = (@($m.Value -split ',' | ForEach-Object { $_.Substring(3) }) -join '.')
        return 'DC=' + (Get-RedactionPlaceholder $ctx 'DOMAIN' $fqdn)
    }, $ic)
    # MAC addresses
    $t = [regex]::Replace($t, '\b([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b', { param($m) Get-RedactionPlaceholder $ctx 'MAC' $m.Value })
    # Also written 0050.56ab.cdef or 005056ABCDEF (GHSA-232q). The plain form
    # needs a letter and a digit, so a 12-digit number is not taken for one.
    $t = [regex]::Replace($t, '(?<![0-9A-Fa-f.])[0-9A-Fa-f]{4}\.[0-9A-Fa-f]{4}\.[0-9A-Fa-f]{4}(?![0-9A-Fa-f])', { param($m) Get-RedactionPlaceholder $ctx 'MAC' $m.Value })
    $t = [regex]::Replace($t, '(?<![0-9A-Fa-f-])(?=[0-9A-Fa-f]*[A-Fa-f])(?=[0-9A-Fa-f]*\d)[0-9A-Fa-f]{12}(?![0-9A-Fa-f-])', { param($m) Get-RedactionPlaceholder $ctx 'MAC' $m.Value })
    # Resolved user-rights entries "DOMAIN\Name [S-1-5-21-...]" (#156). The
    # name can contain spaces and the domain can be a full DNS name, so the
    # word rules below miss them. Well-known domain RIDs (Domain Admins,
    # Group Policy Creator Owners, ...) keep their name; the domain part is
    # always replaced.
    $t = [regex]::Replace($t, '(?<![^\s|>(,;])([^\s|<>\[\]\\(,;][^|<>\[\]\r\n\\]*?)\\([^|<>\[\]\r\n\\]+?) \[(S-1-5-21-\d+-\d+-\d+-(\d+))\]', {
        param($m)
        $d = $m.Groups[1].Value
        if ($d -match '^(NT AUTHORITY|BUILTIN|NT SERVICE)$') { return $m.Value }
        $domKind = 'DOMAIN'; if ($d -ieq $ctx.ComputerName) { $domKind = 'HOST' }
        $rid = [int64]$m.Groups[4].Value
        if ($script:RedactionWellKnownRids -contains $rid) { return (Get-RedactionPlaceholder $ctx $domKind (Get-RedactionDomainKey $ctx $d)) + '\' + $m.Groups[2].Value + ' [' + $m.Groups[3].Value + ']' }
        return (Get-RedactionPlaceholder $ctx 'ACCOUNT' ($d + '\' + $m.Groups[2].Value)) + ' [' + $m.Groups[3].Value + ']'
    })
    # Domain SIDs (well-known S-1-5-32-*, S-1-5-18 etc. are kept)
    $t = [regex]::Replace($t, '\bS-1-5-21(-\d+){3,4}\b', { param($m) Get-RedactionPlaceholder $ctx 'SID' $m.Value })
    # Azure AD (Entra) account SIDs (GHSA-232q)
    $t = [regex]::Replace($t, '\bS-1-12-1(-\d+){4}\b', { param($m) Get-RedactionPlaceholder $ctx 'SID' $m.Value })
    # The user name in a profile path, C:\Users\jdoe\... (GHSA-232q); the
    # shared profiles keep their names.
    $t = [regex]::Replace($t, '(\\Users\\)([^\\/:*?"<>|\r\n;,]+(?=\\)|[^\\/:*?"<>|\s;,]+)', {
        param($m)
        $u = $m.Groups[2].Value
        if ($u -match '^(Public|Default|Default User|All Users|DefaultAppPool|\*|%.*%|(ACCOUNT|HOST|DOMAIN|NAME)-\d+)$') { return $m.Value }
        return $m.Groups[1].Value + (Get-RedactionPlaceholder $ctx 'ACCOUNT' $u)
    }, $ic)
    # A known domain with an account name of several words, Fabrikam\Jane Doe
    # (GHSA-232q): only when the name ends at a delimiter, so the words after
    # a short account name are not taken with it.
    $knownDomains = @($ctx.NetBios | Where-Object { $_ -and $_ -notmatch '^(DOMAIN|HOST)-\d+$' })
    if ($knownDomains.Count -gt 0) {
        $kd = ($knownDomains | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $t = [regex]::Replace($t, '(?<![\\:/\w.-])(?:' + $kd + ')\\[A-Za-z0-9._$-]+(?: [A-Za-z0-9._$-]+){1,3}(?=\s*(?:[|<>;,"''\])]|\r|\n|$))', { param($m) Get-RedactionPlaceholder $ctx 'ACCOUNT' $m.Value }, $ic)
    }
    # DOMAIN\user. Not after \ : or / (path segments). The domain part must be
    # a known NetBIOS name or an all-caps name that is not a well-known root.
    $skip = '^(BUILTIN|AUTHORITY|SERVICE|APPPOOL|HKLM|HKCU|HKU|HKCR|HKCC|SYSTEM|SOFTWARE)$'
    $t = [regex]::Replace($t, '(?<![\\:/\w.-])([A-Za-z0-9][A-Za-z0-9-]{1,14})\\([A-Za-z0-9._$-]{1,64})', {
        param($m)
        $d = $m.Groups[1].Value
        # Already handled by the user-rights rule (#156): a well-known name.
        if ($d -match '^(DOMAIN|HOST)-\d+$') { return $m.Value }
        if ($m.Groups[2].Value -match '^(ACCOUNT|HOST|DOMAIN|NAME|GPO)-\d+$') { return (Get-RedactionPlaceholder $ctx 'DOMAIN' $d) + '\' + $m.Groups[2].Value }
        $known = @($ctx.NetBios | Where-Object { $_ -and $_ -ieq $d }).Count -gt 0
        $caps = ($d -cmatch '^[A-Z0-9-]+$') -and ($d -notmatch $skip) -and ($d -match '[A-Z]')
        if ($known -or $caps) { return Get-RedactionPlaceholder $ctx 'ACCOUNT' $m.Value }
        return $m.Value
    })
    # UPN-style accounts and e-mail addresses
    $t = [regex]::Replace($t, '\b[\w.+-]+@[\w-]+(\.[\w-]+)+\b', { param($m) Get-RedactionPlaceholder $ctx 'ACCOUNT' $m.Value })
    # FQDNs in the server's domain, the domain itself, then the computer name
    if ($ctx.DomainFqdn) {
        $dom = [regex]::Escape($ctx.DomainFqdn)
        $t = [regex]::Replace($t, '\b[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.' + $dom + '\b', {
            param($m)
            $p = Get-RedactionPlaceholder $ctx 'HOST' $m.Value
            Register-RedactionHostAlias $ctx $m.Value $p $newAliases
            return $p
        }, $ic)
        # With any DNS suffix that follows (#156), so "CORP.LOCALDOM" is
        # replaced as a whole when only "corp" is known.
        $t = [regex]::Replace($t, '\b' + $dom + '(?:\.[A-Za-z0-9-]+)*\b', { param($m) Get-RedactionPlaceholder $ctx 'DOMAIN' (Get-RedactionDomainKey $ctx $m.Value) }, $ic)
    }
    # Any other host name with a public or internal top-level domain (#100),
    # except documentation and vendor domains used in report links.
    $tld = 'com|net|org|edu|gov|mil|int|info|biz|local|lan|corp|internal|intra|intranet|ad|home|cloud|online|dk|se|no|fi|is|de|nl|be|lu|fr|uk|ie|es|pt|it|ch|at|pl|cz|sk|hu|ee|lv|lt|eu|us|ca|au|nz|jp|cn|sg|hk|in|fo|gl|li|mt|cy|gr|ro|bg|hr|ba|mk|ua|ru|tr|il|ae|sa|za|ng|ke|br|ar|mx|cl|co|pe|kr|tw|th|vn|ph|io|ai|tv|ly|gg|app|dev|tech|group|site|store|shop|xyz|mobi|asia|blog|digital|agency|ltd|inc|llc|gmbh|industries|international|holdings|partners'
    $t = [regex]::Replace($t, '(?<![\w.@-])(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+(?:' + $tld + ')(?![\w-]|\.[A-Za-z0-9])', {
        param($m)
        $v = $m.Value
        foreach ($keep in $script:RedactionKeepDomains) { if ($v -ieq $keep -or $v.EndsWith('.' + $keep, [StringComparison]::OrdinalIgnoreCase)) { return $v } }
        $p = Get-RedactionPlaceholder $ctx 'HOST' $v
        Register-RedactionHostAlias $ctx $v $p $newAliases
        return $p
    }, $ic)
    foreach ($alias in $newAliases) {
        $t = [regex]::Replace($t, '(?<![\w.\\-])' + [regex]::Escape($alias) + '(?![\w-]|\.\w)', { param($m) Get-RedactionPlaceholder $ctx 'HOST' $m.Value }, $ic)
    }
    # UNC host names, \\SRV02\data (GHSA-232q); an address is left to the
    # IPv4 rule below, and \\?\ and \\.\ are device paths.
    $t = [regex]::Replace($t, '(?<![\w\\])\\\\([A-Za-z0-9][A-Za-z0-9_-]*)(?=\\|\s|$|["''|;,)<>])', {
        param($m)
        $h = $m.Groups[1].Value
        if ($h -match '^(HOST|DOMAIN)-\d+$' -or $h -match '^\d+$' -or $h -ieq 'localhost') { return $m.Value }
        return '\\' + (Get-RedactionPlaceholder $ctx 'HOST' $h)
    })
    # A host with no domain in a link, http://portal:8080/ (GHSA-232q).
    $t = [regex]::Replace($t, '\b((?:https?|ftps?|sftp|ldaps?|smb|ssh|rdp|file)://)([A-Za-z0-9][A-Za-z0-9_-]*)(?=[:/\s"''|;,)<>?#]|$)', {
        param($m)
        $h = $m.Groups[2].Value
        if ($h -match '^(HOST|DOMAIN)-\d+$' -or $h -match '^\d+$' -or $h -ieq 'localhost') { return $m.Value }
        return $m.Groups[1].Value + (Get-RedactionPlaceholder $ctx 'HOST' $h)
    }, $ic)
    foreach ($n in @($ctx.NetBios)) {
        if (-not $n) { continue }
        $kind = 'DOMAIN'; if ($n -ieq $ctx.ComputerName) { $kind = 'HOST' }
        # A domain name takes its DNS suffix with it ("CORP.LOCALDOM" as a
        # whole), so no part of the real name is left behind (#156).
        $tail = ''; if ($kind -eq 'DOMAIN') { $tail = '(?:\.[A-Za-z0-9-]+)*' }
        $t = [regex]::Replace($t, '(?<![\w-])' + [regex]::Escape($n) + $tail + '(?![\w])', {
            param($m)
            if ($kind -eq 'HOST') { return Get-RedactionPlaceholder $ctx 'HOST' $m.Value }
            return Get-RedactionPlaceholder $ctx 'DOMAIN' (Get-RedactionDomainKey $ctx $m.Value)
        }, $ic)
    }
    # Group Policy link paths: every OU after the (already replaced) domain (#100)
    $t = [regex]::Replace($t, '(?<!WinNT://)\b(DOMAIN-\d+|HOST-\d+)((?:/[^/|;<>"\[\]\r\n]*[^/|;<>"\[\]\r\n\s])+)', {
        param($m)
        $parts = @($m.Groups[2].Value.Split('/') | Where-Object { $_ } | ForEach-Object {
            $c = $_.Trim()
            if ($c -match '^(ACCOUNT|HOST|DOMAIN|NAME|GPO)-\d+$') { $c } else { Get-RedactionPlaceholder $ctx 'NAME' $c }
        })
        return $m.Groups[1].Value + '/' + ($parts -join '/')
    })
    # IPv4 (not version numbers, masks, loopback or the any-address). A
    # number after "version" (any case) or alone as a folder in a path
    # (\4.0.2.39\, but not the UNC host \\10.1.2.3\) is a version (#194).
    $text = $t
    # Followed by "+" it is a version with a build suffix, 11.0.16.1+1 (#213).
    # A dot after it ends a sentence, "Connected to 10.1.2.3." (GHSA-232q);
    # only a dot and a word character go on as a longer name.
    $t = [regex]::Replace($t, '(?<![\w.])(?<![Vv]ersion[=: ])(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?![\w+]|\.\w)', {
        param($m)
        $before = $(if ($m.Index -ge 1) { $text[$m.Index - 1] } else { [char]0 })
        $before2 = $(if ($m.Index -ge 2) { $text[$m.Index - 2] } else { [char]0 })
        $after = $(if ($m.Index + $m.Length -lt $text.Length) { $text[$m.Index + $m.Length] } else { [char]0 })
        if ($before -eq [char]'\' -and $before2 -ne [char]'\' -and $after -eq [char]'\') { return $m.Value }
        $lead = $text.Substring([math]::Max(0, $m.Index - 12), [math]::Min(12, $m.Index))
        $trail = $text.Substring($m.Index + $m.Length, [math]::Min(12, $text.Length - $m.Index - $m.Length))
        if (Test-FourPartVersionContext $lead $trail $m.Groups[1].Value) { return $m.Value }
        $o = @(1..4 | ForEach-Object { [int]$m.Groups[$_].Value })
        if (@($o | Where-Object { $_ -gt 255 }).Count -gt 0) { return $m.Value }
        if ($o[0] -eq 255 -or $m.Value -eq '0.0.0.0' -or $o[0] -eq 127) { return $m.Value }
        return Get-RedactionPlaceholder $ctx 'IP' $m.Value
    })
    # IPv6: contains '::' or at least five colons, and at least one hex letter or '::'
    $t = [regex]::Replace($t, '(?<![\w:.])(?:[0-9A-Fa-f]{0,4}:){2,7}[0-9A-Fa-f]{0,4}(?![\w:])', {
        param($m)
        $v = $m.Value
        $colons = ($v.ToCharArray() | Where-Object { $_ -eq ':' }).Count
        if ($v -eq '::' -or $v -eq '::1') { return $v }
        if (($v.Contains('::') -and $v.Length -gt 3) -or ($colons -ge 5 -and $v -match '[A-Fa-f]')) { return Get-RedactionPlaceholder $ctx 'IP' $v }
        return $v
    })
    return $t
}

function Protect-ReportHtml {
    # Redacts a finished HTML report (GHSA-232q-x6hc-mm39). The names to
    # replace were collected as plain text, but the page holds them HTML
    # encoded, so a name with & ' " < > or a letter such as ae, oe, aa was
    # never found. The text between the tags and the attribute values are
    # decoded, redacted with the same rules and map as the JSON, and encoded
    # again; a piece that did not change keeps its original bytes. Script and
    # style blocks and comments are redacted as they are. Pure apart from the
    # shared placeholder map in $Context.
    param([string]$Html, [hashtable]$Context)
    if (-not $Html) { return $Html }
    $sep = '<' + [string][char]1 + '>'
    $items = New-Object System.Collections.Generic.List[object]   # a literal string, or the index of a piece to redact
    $src = New-Object System.Collections.Generic.List[string]     # the piece as the rules see it (decoded)
    $raw = New-Object System.Collections.Generic.List[string]     # the piece as it was in the page
    $decoded = New-Object System.Collections.Generic.List[bool]
    $add = {
        param([string]$Piece, [bool]$Decode)
        $items.Add($src.Count)
        $raw.Add($Piece)
        $decoded.Add($Decode)
        if ($Decode) { $src.Add([System.Net.WebUtility]::HtmlDecode($Piece)) } else { $src.Add($Piece) }
    }
    foreach ($tok in [regex]::Matches($Html, '(?is)<(?:script|style)\b[^>]*>.*?</(?:script|style)\s*>|<!--.*?-->|<[^>]+>|[^<]+|<')) {
        $v = $tok.Value
        if ($v.Length -gt 1 -and $v[0] -eq '<' -and $v -match '(?is)^<(?:script|style)\b|^<!--') { & $add $v $false; continue }
        if ($v.Length -gt 1 -and $v[0] -eq '<') {
            $pos = 0
            foreach ($a in [regex]::Matches($v, '(\s[\w:.-]+\s*=\s*)(?:"([^"]*)"|''([^'']*)'')')) {
                $g = $a.Groups[2]; if (-not $g.Success) { $g = $a.Groups[3] }
                $items.Add($v.Substring($pos, $g.Index - $pos))
                & $add $g.Value $true
                $pos = $g.Index + $g.Length
            }
            $items.Add($v.Substring($pos))
            continue
        }
        if ($v -match '^\s*$' -or $v -eq '<') { $items.Add($v); continue }
        & $add $v $true
    }
    if ($src.Count -eq 0) { return $Html }
    $red = $null
    $parts = (Protect-ReportText ($src.ToArray() -join $sep) $Context).Split([string[]]@($sep), [StringSplitOptions]::None)
    if ($parts.Count -eq $src.Count) { $red = $parts }
    else {
        # A rule matched across two pieces: redact each piece on its own.
        $red = @(foreach ($s in $src) { Protect-ReportText $s $Context })
    }
    $sb = New-Object System.Text.StringBuilder
    foreach ($i in $items) {
        if ($i -is [string]) { [void]$sb.Append($i); continue }
        $n = [int]$i
        if ($red[$n] -ceq $src[$n]) { [void]$sb.Append($raw[$n]) }
        elseif ($decoded[$n]) { [void]$sb.Append([System.Net.WebUtility]::HtmlEncode($red[$n])) }
        else { [void]$sb.Append($red[$n]) }
    }
    return $sb.ToString()
}

function Protect-ReportObject {
    # Returns a redacted copy of strings, arrays, hashtables and objects.
    param($Value, [hashtable]$Context)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string]) { return (Protect-ReportText $Value $Context) }
    if ($Value -is [System.Collections.IDictionary]) {
        $copy = [ordered]@{}
        foreach ($k in @($Value.Keys)) {
            if ([string]$k -match '^(Version|FileVersion|DriverVersion|DisplayVersion|ProductVersion)$' -and [string]$Value[$k] -match '^\d+(\.\d+){1,3}$') { $copy[$k] = $Value[$k]; continue }
            $copy[$k] = Protect-ReportObject $Value[$k] $Context
        }
        return $copy
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $items = @(foreach ($i in $Value) { , (Protect-ReportObject $i $Context) })
        return ,$items
    }
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $copy = [ordered]@{}
        foreach ($p in $Value.PSObject.Properties) {
            # A version field that holds only a version number is not an
            # address (#194).
            if ($p.Name -match '^(Version|FileVersion|DriverVersion|DisplayVersion|ProductVersion)$' -and [string]$p.Value -match '^\d+(\.\d+){1,3}$') { $copy[$p.Name] = $p.Value; continue }
            $copy[$p.Name] = Protect-ReportObject $p.Value $Context
        }
        return [pscustomobject]$copy
    }
    return $Value
}

# SPECIAL servers (#152): kinds that are never a standard in-place upgrade.
# Each kind has its risks and options here, so a new kind is new data.
$script:WindowsServerReleaseOrder = @('2012R2','2016','2019','2022','2025')

function Get-SpecialServerDecision {
    # Pure (#152): which SPECIAL kind a server is, from what the baseline
    # collected. 'Undecided' when the cluster signals disagree: the report
    # then says MANUAL, never a silent standard report.
    param([int]$DomainRole, [bool]$ClusterFeature, [bool]$ClusterServiceActive, [bool]$ClusterKey, [bool]$BlockDomainController = $true)
    if ($DomainRole -ge 4 -and $BlockDomainController) { return 'DomainController' }
    if ($ClusterFeature -and $ClusterServiceActive -and $ClusterKey) { return 'Cluster' }
    if ($ClusterFeature -and ($ClusterServiceActive -xor $ClusterKey)) { return 'Undecided' }
    return ''
}

function Get-SpecialServerCheckId {
    # Pure (#152): the checks a SPECIAL short report keeps - what is needed
    # to describe the server and choose a plan.
    # sql and pki (#386): a clustered SQL Server or a CA on a domain
    # controller is common, and the fleet overview names the DBA and PKI
    # teams from their rows.
    return ,@('baseline','upgradepath','licensing','platform','performance','domain','cluster','special','storage','sql','pki')
}

function Get-SpecialServerContent {
    # Pure (#152): what the report tells the project and the customer about a
    # SPECIAL server - plain words, risks first, options to evaluate (not
    # instructions), each option with a Microsoft link.
    param([Parameter(Mandatory=$true)][string]$Kind, [string]$Source = '', [string]$Target = '')
    $t = Get-ReleaseDisplayName $Target
    $banner = 'Not a standard in-place upgrade. This server needs its own plan, extra time and coordination, and carries more risk: expensive and risky. Tell the project and the customer before planning the change.'
    switch ($Kind) {
        'Cluster' {
            $steps = -1
            $si = $script:WindowsServerReleaseOrder.IndexOf($Source); $ti = $script:WindowsServerReleaseOrder.IndexOf($Target)
            if ($si -ge 0 -and $ti -ge 0) { $steps = $ti - $si }
            $rolling = 'Cluster OS Rolling Upgrade: upgrade the nodes one at a time while the cluster keeps running. It moves one Windows Server version at a time.'
            if ($steps -gt 1) { $rolling += ' From ' + (Get-ReleaseDisplayName $Source) + ' to ' + $t + ' that means ' + $steps + ' rolling upgrades in a row, or a migration instead.' }
            return [pscustomobject]@{
                Kind = 'Cluster'; Title = 'Failover cluster node'; Banner = $banner
                Risks = @(
                    'Quorum: a node down for the upgrade plus one more failure can stop the whole cluster.',
                    'Mixed-version period: until every node is upgraded and the cluster functional level is raised, the cluster runs in a compatibility mode; plan to finish quickly.',
                    'Raising the cluster functional level cannot be undone.',
                    'Workload and vendor support: SQL Server failover cluster instances, Hyper-V, file server and Storage Spaces Direct each have their own rules and order of steps.',
                    'The way back is much harder than a VM snapshot: a snapshot of one node does not roll back the cluster.'
                )
                Options = @(
                    [pscustomobject]@{ Text = $rolling; Url = 'https://learn.microsoft.com/en-us/windows-server/failover-clustering/cluster-operating-system-rolling-upgrade'; Title = 'Microsoft: Cluster OS Rolling Upgrade' },
                    [pscustomobject]@{ Text = 'Build a new cluster on ' + $t + ' and migrate the roles to it (often simpler across several versions).'; Url = 'https://learn.microsoft.com/en-us/windows-server/failover-clustering/cluster-operating-system-rolling-upgrade'; Title = 'Microsoft: Cluster OS Rolling Upgrade (migration alternative)' },
                    [pscustomobject]@{ Text = 'Leave it on the current release for now (Extended Security Updates where available) and plan a replacement.'; Url = ''; Title = '' }
                )
            }
        }
        'DomainController' {
            return [pscustomobject]@{
                Kind = 'DomainController'; Title = 'Domain controller'; Banner = $banner
                Risks = @(
                    'Active Directory database and replication: a failed upgrade affects the whole domain, not just this server.',
                    'Roles on the same server (FSMO roles, global catalog, DNS, DHCP, certificate services) move or fail with it.',
                    'The way back: restoring a domain controller from a snapshot or image can cause a USN rollback that silently breaks replication. Virtualization safeguards reduce, but do not remove, this risk.',
                    'Clients and older servers may depend on protocols the new release no longer allows by default (SMB1, NTLMv1, older TLS).'
                )
                Options = @(
                    [pscustomobject]@{ Text = 'Microsoft''s recommended way: add a new domain controller on ' + $t + ' beside this one, move the roles, then demote and retire this one.'; Url = 'https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/deploy/upgrade-domain-controllers'; Title = 'Microsoft: Upgrade domain controllers to a newer version of Windows Server' },
                    [pscustomobject]@{ Text = 'In-place upgrade only as a planned, approved exception, with replication health, backups and a tested way back.'; Url = 'https://learn.microsoft.com/en-us/troubleshoot/windows-server/active-directory/detect-and-recover-from-usn-rollback'; Title = 'Microsoft: USN rollback (why snapshots are not a way back)' }
                )
            }
        }
    }
    throw ('Unknown SPECIAL kind: ' + $Kind)
}

function Get-OverallStatus {
    param([object[]]$Results)
    $findings = @($Results | Where-Object { $_.Kind -eq 'Finding' })
    foreach ($status in $script:FindingStatuses) {
        if (@($findings | Where-Object { $_.Status -eq $status }).Count -gt 0) { return $status }
    }
    return 'OK'
}

function Get-StatusRank {
    param([string]$Status)
    $i = $script:StatusOrder.IndexOf($Status)
    if ($i -lt 0) { return 99 }
    return $i
}
# =============================================================================
# 4b. CUMULATIVE UPDATE TABLE (#267, #457)
# =============================================================================
# The table maps a build and its update revision (UBR) to the monthly
# cumulative update: KB number, release date, months behind the newest one.
# It is a data file next to the script (cu-table.json), read like
# eol-snapshot.json, so the monthly refresh needs no script release. Pure
# functions only; reading the file and the registry is done by the check.

function ConvertTo-CuDateText {
    # A date as yyyy-MM-dd text. ConvertFrom-Json gives a [datetime] on
    # PowerShell 7 and a string on Windows PowerShell 5.1, so both are handled.
    # Returns '' for anything that is not a calendar date.
    param($Value)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd', $inv) }
    $parsed = [datetime]::MinValue
    if ([datetime]::TryParseExact([string]$Value, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::None, [ref]$parsed)) { return $parsed.ToString('yyyy-MM-dd', $inv) }
    return ''
}

function Get-CuTableSearchPath {
    # Pure: where the assessment looks for cu-table.json. An explicit
    # -CuTablePath comes first (a folder gets the file name added), then the
    # script's folder, then the report folder. Same order as the EOL snapshot.
    param([string]$Explicit, [string]$ScriptFolder, [string]$ReportFolder)
    $paths = @()
    if ($Explicit) {
        if ($Explicit -match '\.json$') { $paths += $Explicit } else { $paths += [IO.Path]::Combine($Explicit, 'cu-table.json') }
    }
    foreach ($folder in @($ScriptFolder, $ReportFolder)) {
        if ($folder) { $paths += [IO.Path]::Combine($folder, 'cu-table.json') }
    }
    return @($paths | Select-Object -Unique)
}

function Test-CuTableContent {
    # Pure: what is wrong with a table that was read from cu-table.json.
    # Returns the problems as text; an empty list means usable. A table with a
    # row that cannot be used is rejected as a whole, never half read: a
    # missing row would otherwise look like a server that is not in the table.
    param($Table)
    $problems = @()
    if ($null -eq $Table) { return @('The table is empty.') }
    if ([string]$Table.schema -ne 'IPU-CuTable/1') { $problems += ('Unknown schema "' + [string]$Table.schema + '", expected IPU-CuTable/1.') }
    if (-not (ConvertTo-CuDateText $Table.asOf)) { $problems += 'asOf is not a date (yyyy-MM-dd).' }
    if (-not $Table.releases) { return @($problems + 'There is no releases list.') }
    foreach ($release in @($Table.releases.PSObject.Properties)) {
        if ($release.Name -notmatch '^\d{4,5}$') { $problems += ('"' + $release.Name + '" is not a build number.'); continue }
        $rows = @($release.Value)
        if ($rows.Count -eq 0) { $problems += ('Build ' + $release.Name + ' has no rows.'); continue }
        $seen = @{}
        foreach ($row in $rows) {
            $ubr = 0
            $ubrText = [string]$row.ubr
            if ($ubrText -notmatch '^\d{1,6}$' -or -not [int]::TryParse($ubrText, [ref]$ubr)) { $problems += ('Build ' + $release.Name + ': ubr "' + $ubrText + '" is not a number.'); continue }
            $label = 'Build ' + $release.Name + '.' + $ubr
            if ($seen.ContainsKey($ubr)) { $problems += ($label + ' is listed twice.') }
            $seen[$ubr] = $true
            if ([string]$row.kb -notmatch '^KB\d{6,8}$') { $problems += ($label + ': kb "' + [string]$row.kb + '" is not like KB1234567.') }
            if (-not (ConvertTo-CuDateText $row.released)) { $problems += ($label + ': released is not a date (yyyy-MM-dd).') }
            if ($row.PSObject.Properties['type'] -and @('B', 'OOB', 'C', 'D', 'A', 'E') -notcontains [string]$row.type) { $problems += ($label + ': type "' + [string]$row.type + '" is not B, OOB, C, D, A or E.') }
        }
    }
    return @($problems)
}

function Get-CumulativeUpdateLookup {
    # Pure (#267): the build and UBR of the server against the table.
    #   $Table     the table read from cu-table.json, or $null when there is none
    #   $BuildText "<build>.<ubr>", e.g. 20348.2113, as the patch level check builds it
    # Kind says what was found:
    #   Found       the build and UBR are in the table; Kb, Released, Month and
    #               MonthsBehind (calendar months to the newest monthly release in
    #               the table for the same build; 0 = the newest) are set
    #   UnknownUbr  the build is in the table, the UBR is not: MANUAL, never OK
    #   NoRelease   the table has no rows for this build (2012 R2, a preview
    #               build, a release the table does not cover): INFO, the update
    #               date from Get-HotFix stays the only age
    #   BadBuild    the build text cannot be read: MANUAL
    #   NoTable     there is no table: INFO
    #   BadTable    the table fails Test-CuTableContent: MANUAL
    # A row type of C or D (preview) or OOB is a release too, so a server on
    # one is Found, but only type B (or no type) counts as "the newest".
    param($Table, [string]$BuildText)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $result = { param($Kind, $Status, $Value, $Details, $Advice) [pscustomobject]@{ Kind = $Kind; Status = $Status; Value = $Value; Details = @($Details); Recommendation = $Advice; Kb = ''; Released = ''; Month = ''; MonthsBehind = $null; NewestKb = ''; NewestUbr = $null; TableDate = '' } }
    if ($null -eq $Table) { return (& $result 'NoTable' 'INFO' 'No cumulative update table found; the cumulative update is not identified' @() 'Copy cu-table.json from the release next to the script (or give -CuTablePath) to have the installed cumulative update identified.') }
    $problems = @(Test-CuTableContent $Table)
    if ($problems.Count -gt 0) { return (& $result 'BadTable' 'MANUAL' 'The cumulative update table could not be used' $problems 'Replace cu-table.json with the copy from the release.') }
    $tableDate = ConvertTo-CuDateText $Table.asOf
    if ($BuildText -notmatch '^(\d{4,5})\.(\d{1,6})$') { return (& $result 'BadBuild' 'MANUAL' 'The build and update revision could not be read' @(('Build=' + $BuildText)) 'Check the installed cumulative update by hand: Settings, Windows Update, Update history, or winver.') }
    $build = $Matches[1]; $ubr = [int]$Matches[2]
    $rowsProperty = $Table.releases.PSObject.Properties[$build]
    if (-not $rowsProperty) {
        $r = & $result 'NoRelease' 'INFO' ('Build ' + $build + ' is not in the cumulative update table') @(('Build=' + $BuildText), ('TableDate=' + $tableDate)) ''
        $r.TableDate = $tableDate
        return $r
    }
    $rows = @($rowsProperty.Value | ForEach-Object { [pscustomobject]@{ Ubr = [int][string]$_.ubr; Kb = [string]$_.kb; Released = (ConvertTo-CuDateText $_.released); Type = $(if ($_.PSObject.Properties['type']) { [string]$_.type } else { 'B' }) } })
    $row = @($rows | Where-Object { $_.Ubr -eq $ubr }) | Select-Object -First 1
    if (-not $row) {
        $r = & $result 'UnknownUbr' 'MANUAL' ('Update revision ' + $BuildText + ' is not in the cumulative update table') @(('Build=' + $BuildText), ('TableDate=' + $tableDate)) 'The table may be older than the update, or the server runs a build that is not a monthly cumulative update. Identify the installed update by hand and compare it with the Microsoft update history.'
        $r.TableDate = $tableDate
        return $r
    }
    $monthly = @($rows | Where-Object { $_.Type -eq 'B' } | Sort-Object Released -Descending)
    $newest = $monthly | Select-Object -First 1
    if (-not $newest -or $newest.Released -lt $row.Released) { $newest = $row }
    $monthIndex = { param([string]$Date) ([int]$Date.Substring(0, 4)) * 12 + ([int]$Date.Substring(5, 2)) }
    $behind = (& $monthIndex $newest.Released) - (& $monthIndex $row.Released)
    $r = & $result 'Found' 'OK' ($row.Kb + ' released ' + $row.Released.Substring(0, 7)) @(('Build=' + $BuildText), ('KB=' + $row.Kb), ('Released=' + $row.Released), ('MonthsBehind=' + $behind.ToString($inv)), ('NewestInTable=' + $newest.Kb + ' (' + $newest.Released + ')'), ('TableDate=' + $tableDate)) ''
    $r.Kb = $row.Kb; $r.Released = $row.Released; $r.Month = $row.Released.Substring(0, 7); $r.MonthsBehind = $behind
    $r.NewestKb = $newest.Kb; $r.NewestUbr = $newest.Ubr; $r.TableDate = $tableDate
    return $r
}

function Get-CumulativeUpdateDecision {
    # Pure (#267, #458): the lookup -> the row to show. A server more than
    # $MaxMonthsBehind monthly releases behind the newest one in the table is a
    # WARNING; an update that cannot be identified is MANUAL; no table, or a
    # build the table does not cover, is only INFO (the update date from
    # Get-HotFix still gives the age). A table older than 60 days says so,
    # because "months behind" is measured against the newest row in it.
    param($Lookup, [int]$MaxMonthsBehind, [datetime]$Now)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $details = @($Lookup.Details)
    $advice = [string]$Lookup.Recommendation
    switch ($Lookup.Kind) {
        'Found' {
            $status = 'OK'; $kind = 'Observation'
            $value = $Lookup.Value
            if ($Lookup.MonthsBehind -gt $MaxMonthsBehind) {
                $status = 'WARNING'; $kind = 'Finding'
                $value = $Lookup.Value + ', ' + $Lookup.MonthsBehind.ToString($inv) + ' months behind'
                $advice = 'Install the latest cumulative update (' + $Lookup.NewestKb + ' or newer) before IPU; Setup and Dynamic Update are most reliable on a current source OS.'
            } elseif ($Lookup.MonthsBehind -gt 0) {
                $value = $Lookup.Value + ', ' + $Lookup.MonthsBehind.ToString($inv) + ' month(s) behind'
            }
            $result = [pscustomobject]@{ Status = $status; Kind = $kind; Value = $value; Details = $details; Recommendation = $advice }
        }
        'NoRelease' { $result = [pscustomobject]@{ Status = 'INFO'; Kind = 'Observation'; Value = $Lookup.Value; Details = $details; Recommendation = 'The age of the patch level comes from the update dates only. Compare the build with the Microsoft update history by hand.' } }
        'NoTable'   { $result = [pscustomobject]@{ Status = 'INFO'; Kind = 'Observation'; Value = $Lookup.Value; Details = $details; Recommendation = $advice } }
        default     { $result = [pscustomobject]@{ Status = $Lookup.Status; Kind = 'Finding'; Value = $Lookup.Value; Details = $details; Recommendation = $advice } }
    }
    if ($Lookup.TableDate -and @('Found', 'NoRelease', 'UnknownUbr') -contains $Lookup.Kind) {
        $tableDay = [datetime]::ParseExact($Lookup.TableDate, 'yyyy-MM-dd', $inv)
        $age = [int][math]::Floor(($Now.Date - $tableDay).TotalDays)
        if ($age -gt 60) { $result.Details = @($result.Details) + ('The table is dated ' + $Lookup.TableDate + ' (' + $age + ' days old); a newer cumulative update than the table knows may exist. Copy cu-table.json from the newest release.') }
    }
    return $result
}
# =============================================================================
# 5. CHECKS
# =============================================================================
function Register-AssessmentCheck {
    Register-Check -Id 'baseline' -Name 'Baseline inventory' -Script { Invoke-BaselineCheck }
    Register-Check -Id 'upgradepath' -Name 'Upgrade path, edition and media' -Script { Invoke-UpgradePathCheck }
    Register-Check -Id 'licensing' -Name 'Windows activation' -Script { Invoke-LicensingCheck }
    Register-Check -Id 'pendingreboot' -Name 'Pending reboot and uptime' -Script { Invoke-PendingRebootCheck }
    Register-Check -Id 'patchlevel' -Name 'Patch level' -Script { Invoke-PatchLevelCheck }
    Register-Check -Id 'history' -Name 'Previous upgrade history' -Script { Invoke-HistoryCheck }
    Register-Check -Id 'domain' -Name 'Domain role and access' -Script { Invoke-DomainCheck }
    Register-Check -Id 'grouppolicy' -Name 'Group Policy and AD groups' -Script { Invoke-GroupPolicyCheck }
    Register-Check -Id 'rdp' -Name 'RDP access, policy and evidence' -Script { Invoke-RdpPolicyAssessment }
    Register-Check -Id 'platform' -Name 'Platform and hardware' -Script { Invoke-PlatformCheck }
    Register-Check -Id 'performance' -Name 'CPU and memory' -Script { Invoke-PerformanceCheck }
    Register-Check -Id 'cluster' -Name 'Failover clustering' -Script { Invoke-ClusterCheck }
    Register-Check -Id 'special' -Name 'SPECIAL server (cluster node, domain controller)' -Script { Invoke-SpecialCheck }
    Register-Check -Id 'storage' -Name 'Storage' -Script { Invoke-StorageCheck }
    Register-Check -Id 'network' -Name 'Network, teaming, hosts and routes' -Script { Invoke-NetworkCheck }
    Register-Check -Id 'exchange' -Name 'Exchange Server' -Script { Invoke-ExchangeCheck }
    Register-Check -Id 'sql' -Name 'SQL Server' -Script { Invoke-SqlCheck }
    Register-Check -Id 'workloads' -Name 'Roles and workloads' -Script { Invoke-WorkloadsCheck }
    Register-Check -Id 'fileshares' -Name 'File shares' -Script { Invoke-FileSharesCheck }
    Register-Check -Id 'printers' -Name 'Print server: printers, ports and drivers' -Script { Invoke-PrintersCheck }
    Register-Check -Id 'iis' -Name 'IIS' -Script { Invoke-IisCheck }
    Register-Check -Id 'rds' -Name 'Remote Desktop Services roles' -Script { Invoke-RdsCheck }
    Register-Check -Id 'pki' -Name 'PKI, certificates and TLS bindings' -Script { Invoke-PkiCheck }
    Register-Check -Id 'agents' -Name 'Management agents (OpenText)' -Script { Invoke-AgentsCheck }
    Register-Check -Id 'antivirus' -Name 'Antivirus, EDR and security tools' -Script { Invoke-AntivirusCheck }
    Register-Check -Id 'backup' -Name 'Backup and VSS' -Script { Invoke-BackupCheck }
    Register-Check -Id 'services' -Name 'Services' -Script { Invoke-ServicesCheck }
    Register-Check -Id 'vmware' -Name 'VMware guest readiness' -Script { Invoke-VmwareCheck }
    Register-Check -Id 'drivers' -Name 'Non-Microsoft drivers' -Script { Invoke-DriversCheck }
    Register-Check -Id 'ports' -Name 'Listening ports' -Script { Invoke-PortsCheck }
    Register-Check -Id 'tasks' -Name 'Scheduled tasks' -Script { Invoke-TasksCheck }
    Register-Check -Id 'eolcandidates' -Name 'Products for end-of-life checks' -Script { Invoke-EolCandidatesCheck }
    Register-Check -Id 'eolsnapshot' -Name 'End-of-life snapshot' -Script { Invoke-EolSnapshotCheck }
    Register-Check -Id 'checklist' -Name 'Standard change checklist' -Script { Invoke-ChecklistCheck }
    # SLOW CHECKS (time-boxed, run after the checkpoint report is written)
    Register-Check -Id 'printbackup' -Name 'Print server backup (PrintBrm)' -Phase 'Slow' -Script { Invoke-PrintBackupCheck }
    Register-Check -Id 'dism' -Name 'DISM component store scan' -Phase 'Slow' -Script { Invoke-DismCheck }
    Register-Check -Id 'sfc' -Name 'SFC protected file verification' -Phase 'Slow' -Script { Invoke-SfcCheck }
    Register-Check -Id 'compatscan' -Name 'Setup compatibility scan' -Phase 'Slow' -Script { Invoke-CompatScanCheck }
}
# Chapter: Upgrade path, licensing and Windows health (docs/checks.md). The slow checks of this chapter run after the checkpoint report.
# Each check is one function; Register-AssessmentCheck (50-checks.ps1) lists them in run order.

function Invoke-BaselineCheck {
    $script:Data.OS       = @(Get-CimRequired 'Win32_OperatingSystem') | Select-Object -First 1
    $script:Data.CS       = @(Get-CimRequired 'Win32_ComputerSystem') | Select-Object -First 1
    $script:Data.BIOS     = @(Get-CimSafe 'Win32_BIOS') | Select-Object -First 1
    $script:Data.CPU      = @(Get-CimSafe 'Win32_Processor')
    $script:Data.Services = @(Get-CimRequired 'Win32_Service')
    $script:Data.Apps     = @(Get-InstalledApplication)
    $script:Data.CV       = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $script:Data.Features = $null
    $featureInventoryError = ''
    if (Test-CommandAvailable 'Get-WindowsFeature') {
        # Fill a local table and keep it only when the whole list was read:
        # an empty or partial table would read as "not installed" (#238).
        try {
            $featureTable = @{}
            foreach ($f in @(Get-WindowsFeature -ErrorAction Stop)) { $featureTable[$f.Name] = [bool]$f.Installed }
            $script:Data.Features = $featureTable
        } catch { $featureInventoryError = $_.Exception.Message }
    }
    # Drivers: file-system filter drivers (fltmc) and running kernel drivers.
    # Used to recognise AV/EDR/security products independently of their names.
    $flt = Invoke-NativeCapture (Join-Path $env:windir 'System32\fltMC.exe') @('filters') 60
    $script:Data.FilterDrivers = @($flt.Lines | Where-Object { $_ -match '^\s*([A-Za-z0-9_.-]+)\s+\d+\s+' } | ForEach-Object { ($_ -split '\s+' | Where-Object { $_ })[0] })
    $script:Data.KernelDrivers = @(Get-CimSafe 'Win32_SystemDriver' "State='Running'")
    $script:Data.DriverNames = @(@($script:Data.FilterDrivers) + @($script:Data.KernelDrivers | ForEach-Object { [string]$_.Name }) | Sort-Object -Unique)

    $platform = Get-PlatformClassification $script:Data.CS.Manufacturer $script:Data.CS.Model
    $script:Data.Platform = $platform

    # Snapshot used for the post-upgrade comparison (stored in the JSON).
    $script:Data.Snapshot = @{
        Services = @($script:Data.Services | ForEach-Object { [pscustomobject]@{ Name=[string]$_.Name; State=[string]$_.State; StartMode=[string]$_.StartMode } })
        Apps     = @($script:Data.Apps | ForEach-Object { [pscustomobject]@{ Name=$_.Name; Version=$_.Version } })
        # Hosts, Routes and Tasks are added by their checks, and only after a
        # read that worked (#478, like Features in #361): an empty list here
        # would read as "nothing there" in the post-upgrade comparison.
        Ports = @(); IPv4 = @(); Dns = @(); Adapters = @()
        Printers = @(); PrinterPorts = @(); PrinterDrivers = @()
    }
    # The list is added only when the inventory was read (#361). A list that was
    # not read is left out, not stored as empty, so the post-upgrade comparison
    # names it as not compared instead of reading it as "no features".
    if ($null -ne $script:Data.Features) { $script:Data.Snapshot.Features = @($script:Data.Features.Keys | Where-Object { $script:Data.Features[$_] } | Sort-Object) }

    if ($featureInventoryError) {
        Add-Result 'ASSESSMENT' 'FeatureInventory' 'MANUAL' 'Get-WindowsFeature failed' $featureInventoryError -Recommendation 'List the installed roles and features by hand (Server Manager, or Get-WindowsFeature in an elevated session). Until then the cluster, IIS and RDS rows are MANUAL, not "not installed", and other role checks (for example the AD CS role services) can miss a role.' -Source 'ServerManager'
    }
    # Uninstall entries that could not be read (#386): the application list,
    # and every check that looks for a product in it, may miss something.
    if ($script:AppReadFailures -gt 0) {
        Add-Result 'ASSESSMENT' 'ApplicationInventory' 'MANUAL' ($script:AppReadFailures.ToString() + ' uninstall entr' + $(if ($script:AppReadFailures -eq 1) { 'y' } else { 'ies' }) + ' could not be read') 'The list of installed applications may be incomplete, so a product (agent, antivirus, backup, database) can be missing from this report.' -Recommendation 'Compare the application rows with Programs and Features on the server. The log names each entry that failed.' -Kind 'Finding' -Source 'Uninstall registry keys'
    }
    if (-not $script:NumberCultureResolved.Known) {
        Add-Result 'ASSESSMENT' 'NumberCulture' 'INFO' ('Number format ''' + $NumberCultureName + ''' is not a culture on this server') 'Numbers use the invariant format (1,234.5).' -Recommendation 'Give -NumberCultureName a culture name that exists, for example da-DK or en-US.' -Source 'NumberCultureName'
    }
    Add-Result 'ASSESSMENT' 'CollectorVersion' 'INFO' $script:CollectorVersion 'Restructured 4.x edition' -Source 'Script constant'
    Add-Result 'ASSESSMENT' 'Target' 'INFO' (Get-ReleaseDisplayName $TargetServerVersion) ('MediaLanguage=' + $(if ($TargetMediaLanguage) { $TargetMediaLanguage } else { 'not set' })) -Source 'SETTINGS'
    Add-Result 'ASSESSMENT' 'ExecutionContext' 'INFO' ('Identity=' + [Security.Principal.WindowsIdentity]::GetCurrent().Name) @(('PowerShell=' + $PSVersionTable.PSVersion),('LanguageMode=' + $ExecutionContext.SessionState.LanguageMode)) -Source 'Runtime'
    if ($script:Is32BitHost) {
        Add-Result 'COLLECTOR' '32-bit PowerShell host' 'ACTION' 'Running in 32-bit PowerShell on 64-bit Windows and could not relaunch as 64-bit' -Recommendation 'Registry and System32 reads are redirected, so application, SQL and tool results are unreliable. Run the script as a file under 64-bit PowerShell and re-assess.' -Source 'Environment.Is64BitProcess'
    }
    Add-Result 'ASSESSMENT' 'ReportDestination' 'INFO' $ReportDirectory @(('Evidence copies (unredacted): ' + $EvidenceRoot), ('Policy evidence: ' + $(if ($EnableRDPPolicyEvidence) { Get-EvidenceFolderPath $EvidenceRoot 'Policy' $PolicyEvidenceRoot } else { 'disabled' }))) -Source 'SETTINGS'
    $folderState = $script:OutputFolderState
    if (-not $folderState) { $folderState = 'Existing' }
    $readers = @()
    if ($folderState -eq 'Existing') { $readers = @(Get-BroadFolderReader $ReportDirectory) }
    $access = Get-OutputFolderAccessDecision $folderState $readers $ReportDirectory
    if ($access.PSObject.Properties['Command'] -and $access.Command) {
        Add-Result 'ASSESSMENT' 'OutputFolderAccess' $access.Status $ReportDirectory $access.Text -Kind $access.Kind -Source 'Get-Acl' -Command $access.Command -CommandKind 'Change'
    } else {
        Add-Result 'ASSESSMENT' 'OutputFolderAccess' $access.Status $ReportDirectory $access.Text -Kind $access.Kind -Source 'Get-Acl'
    }
}

function Invoke-UpgradePathCheck {
    $os = $script:Data.OS; $cv = $script:Data.CV
    $buildText = [string]$os.BuildNumber
    if ($cv.UBR) { $buildText += '.' + $cv.UBR }
    $source = Get-WindowsServerRelease $os.BuildNumber $os.Caption
    $script:Data.SourceRelease = $source
    Add-Result 'UPGRADE_PATH' 'CurrentOS' 'INFO' $os.Caption @(('Build=' + $buildText),('Release=' + (Get-ReleaseDisplayName $source)),('Architecture=' + $os.OSArchitecture)) -Source 'Win32_OperatingSystem'
    $life = Get-SupportLifecycleDecision $source (Get-Date)
    $script:Data.SourceSupport = $life
    $lifeKind = ''; if ($life.Status -eq 'WARNING') { $lifeKind = 'Observation' }
    Add-Result 'UPGRADE_PATH' 'SourceEndOfSupport' $life.Status $life.Value ('EndOfExtendedSupport=' + $life.EndDate) -Recommendation $life.Text -Kind $lifeKind -Source 'Microsoft Lifecycle (fixed dates in the script)' -Link $script:DocLinks.Lifecycle.Url -LinkTitle $script:DocLinks.Lifecycle.Title

    # The cluster check runs later; read membership here directly so the path
    # decision already knows about it.
    $clustered = $false
    if ((Get-FeatureState 'Failover-Clustering') -eq $true) {
        $clusSvc = @($script:Data.Services | Where-Object { $_.Name -eq 'ClusSvc' -and $_.StartMode -ne 'Disabled' })
        $clusterKey = Test-Path 'HKLM:\Cluster'
        if ($clusSvc.Count -gt 0 -and $clusterKey) { $clustered = $true }
    }
    # A PKI server never gets a target its site policy rules out (#322).
    $pkiAllowed = @()
    if (Test-PkiServer (Get-FeatureState 'ADCS-Cert-Authority') @($script:Data.Services | ForEach-Object { [string]$_.Name })) { $pkiAllowed = ConvertTo-ReleaseList $PkiAllowedTargets }
    $path = Get-UpgradePathDecision $source $TargetServerVersion $clustered -AllowedTargets $pkiAllowed
    if ($AssessmentMode -eq 'Post' -and $source -and $source -eq $TargetServerVersion -and -not $clustered) {
        $path = [pscustomobject]@{ Status = 'INFO'; Text = ('Now ' + (Get-ReleaseDisplayName $source) + ' (post-upgrade run).') }
    }
    Add-Result 'UPGRADE_PATH' 'TargetUpgradePath' $path.Status $path.Text ('Target=' + (Get-ReleaseDisplayName $TargetServerVersion)) -Source 'Microsoft supported upgrade paths (installation media)' -Link $script:DocLinks.InPlaceUpgrade.Url -LinkTitle $script:DocLinks.InPlaceUpgrade.Title

    $edition = Get-EditionDecision $cv.EditionID $cv.InstallationType $TargetServerVersion
    $mediaText = $edition.MediaImage
    if (-not $mediaText) { $mediaText = 'Not determined' }
    Add-Result 'UPGRADE_PATH' 'EditionAndInstallationType' $edition.Status ('Edition=' + $edition.Edition + ', ' + $edition.Variant) @(('EditionID=' + $cv.EditionID),('InstallationType=' + $cv.InstallationType)) -Recommendation $edition.Text -Source 'HKLM CurrentVersion'

    # Install language (what Setup compares), not the system locale.
    $installLang = ConvertFrom-LanguageId (Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language' 'InstallLanguage').Value 16
    if (-not $installLang) { $installLang = ConvertFrom-LanguageId ([string]$os.OSLanguage) 10 }
    $uiLang = ConvertFrom-LanguageId (Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language' 'Default').Value 16
    $systemLocale = ''
    try { if (Test-CommandAvailable 'Get-WinSystemLocale') { $systemLocale = (Get-WinSystemLocale).Name } } catch { Write-Swallowed $_ }
    $script:Data.InstallLanguage = $installLang
    $langDetails = @(('DefaultUILanguage=' + $uiLang),('SystemLocale=' + $systemLocale + ' (not relevant for media)'))
    if (-not $installLang) {
        Add-Result 'UPGRADE_PATH' 'InstallLanguage' 'MANUAL' 'Install language could not be determined' $langDetails -Recommendation 'Confirm the installed OS language; IPU cannot change language.' -Source 'Nls\Language InstallLanguage'
    } elseif ($TargetMediaLanguage -and $TargetMediaLanguage -ne $installLang) {
        Add-Result 'UPGRADE_PATH' 'InstallLanguage' 'BLOCKER' ('Installed=' + $installLang + ', TargetMedia=' + $TargetMediaLanguage) $langDetails -Recommendation ('Changing language during IPU is not supported. Use ' + $installLang + ' installation media.') -Source 'Nls\Language InstallLanguage'
    } else {
        Add-Result 'UPGRADE_PATH' 'InstallLanguage' 'OK' ('Installed=' + $installLang) $langDetails -Recommendation ('Installation media must be ' + $installLang + '.') -Source 'Nls\Language InstallLanguage'
    }
    $mediaLine = $mediaText
    if ($installLang) { $mediaLine += ' - ' + $installLang + ' media' }
    $script:Data.RecommendedMedia = $mediaLine
    Add-Result 'UPGRADE_PATH' 'RecommendedInstallationImage' 'INFO' $mediaLine 'Select exactly this image in Setup.' -Source 'Derived from edition, installation type and install language'

    # Boot from VHD
    if (Test-CommandAvailable 'Get-Partition') {
        try {
            $cp = Get-Partition -DriveLetter C -ErrorAction Stop
            $disk = Get-Disk -Number $cp.DiskNumber -ErrorAction Stop
            if ([string]$disk.BusType -match 'File Backed Virtual') {
                Add-Result 'UPGRADE_PATH' 'BootFromVHD' 'BLOCKER' ('BusType=' + $disk.BusType) -Recommendation 'In-place upgrade of Windows Server booted from VHD is not supported.' -Source 'Get-Disk'
            }
        } catch { Write-Swallowed $_ }
    }
}

function Invoke-LicensingCheck {
    $statusNames = @{ 0='Unlicensed'; 1='Licensed'; 2='OOBGrace'; 3='OOTGrace'; 4='NonGenuineGrace'; 5='Notification'; 6='ExtendedGrace' }
    $products = @()
    $queryError = ''
    try {
        $products = @(Get-CimInstance -Query "SELECT Name,Description,LicenseStatus,LicenseIsAddon,PartialProductKey,ProductKeyChannel,GracePeriodRemaining,DiscoveredKeyManagementServiceMachineName,DiscoveredKeyManagementServiceMachinePort,KeyManagementServiceMachine,KeyManagementServicePort FROM SoftwareLicensingProduct WHERE ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" -ErrorAction Stop)
    } catch {
        # Older builds do not expose ProductKeyChannel; retry with all columns.
        try {
            $products = @(Get-CimInstance -Query "SELECT * FROM SoftwareLicensingProduct WHERE ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f'" -ErrorAction Stop |
                Where-Object { $_.PartialProductKey })
        } catch { $queryError = $_.Exception.Message }
    }
    # SilentlyContinue: Optional: no KMS host set on the server is the normal case (DNS discovery).
    $spp = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SoftwareProtectionPlatform' -ErrorAction SilentlyContinue
    $kms = 'Not set on this server (a KMS client finds its host via DNS)'
    if ($spp.KeyManagementServiceName) { $kms = [string]$spp.KeyManagementServiceName; if ($spp.KeyManagementServicePort) { $kms += ':' + $spp.KeyManagementServicePort } }
    $script:Data.KmsEndpoint = $kms

    if ($queryError) {
        Add-Result 'LICENSING' 'CurrentActivation' 'MANUAL' 'Activation state could not be queried' @($queryError,('KMS=' + $kms)) -Recommendation 'Validate activation manually (slmgr /dlv). A query failure does not prove Windows is unlicensed.' -Source 'SoftwareLicensingProduct'
        return
    }
    $os = Select-OsLicenseProduct $products
    $primary = $os.Primary
    # An ESU licence is its own row, never the OS licence (#248).
    foreach ($addOn in @($os.AddOns)) {
        $addOnState = $statusNames[[int]$addOn.LicenseStatus]; if (-not $addOnState) { $addOnState = 'Unknown(' + $addOn.LicenseStatus + ')' }
        Add-Result 'LICENSING' ('Add-on licence: ' + [string]$addOn.Name) 'INFO' $addOnState ('PartialProductKey=' + $addOn.PartialProductKey) -Recommendation 'An add-on licence (for example Extended Security Updates) is not the Windows licence. Confirm what happens to it on the target release.' -Kind 'Observation' -Source 'SoftwareLicensingProduct'
    }
    if (-not $primary) {
        Add-Result 'LICENSING' 'CurrentActivation' 'ACTION' 'No installed Windows license with a product key was returned' ('KMS=' + $kms) -Recommendation 'Resolve Windows activation before IPU.' -Source 'SoftwareLicensingProduct'
        return
    }
    $state = $statusNames[[int]$primary.LicenseStatus]; if (-not $state) { $state = 'Unknown(' + $primary.LicenseStatus + ')' }
    $channel = [string]$primary.ProductKeyChannel
    if (-not $channel) {
        $d = [string]$primary.Description
        if ($d -match 'VOLUME_KMSCLIENT') { $channel = 'Volume:GVLK (KMS client)' } elseif ($d -match 'VOLUME_MAK') { $channel = 'Volume:MAK' } elseif ($d -match 'OEM') { $channel = 'OEM' } elseif ($d -match 'RETAIL') { $channel = 'Retail' } else { $channel = 'Unknown' }
    }
    $script:Data.ActivationKind = Get-ActivationChannelKind $channel ([string]$primary.Description)
    # What actually activated the server (#171): the KMS host the client
    # found (via DNS) or the one set on the server, and the days until the
    # activation must be renewed.
    $discHost = [string](Get-OptionalProperty $primary 'DiscoveredKeyManagementServiceMachineName')
    $discPort = [string](Get-OptionalProperty $primary 'DiscoveredKeyManagementServiceMachinePort')
    $confHost = [string](Get-OptionalProperty $primary 'KeyManagementServiceMachine')
    $confPort = [string](Get-OptionalProperty $primary 'KeyManagementServicePort')
    if (-not $confHost -and $spp.KeyManagementServiceName) { $confHost = [string]$spp.KeyManagementServiceName; $confPort = [string]$spp.KeyManagementServicePort }
    $grace = $null; if ($null -ne $primary.GracePeriodRemaining) { $grace = [int64]$primary.GracePeriodRemaining }
    $act = Get-ActivationDecision $script:Data.ActivationKind ([int]$primary.LicenseStatus) $state $channel $grace $discHost $discPort $confHost $confPort $KmsRenewWarnDays
    if ($act.KmsHost) { foreach ($h in @($act.KmsHost, ($act.KmsHost -split '\.')[0]) | Select-Object -Unique) { Add-RedactionLiteral $h 'HOST' }; $script:Data.KmsEndpoint = $act.KmsEndpoint } elseif ($script:Data.ActivationKind -eq 'KMS') { $script:Data.KmsEndpoint = 'found via DNS' }
    $script:Data.ActivationSummary = $act.Value
    $details = @(('Channel=' + $channel), ('PartialProductKey=' + $primary.PartialProductKey)) + @($act.Details)
    Add-Result 'LICENSING' 'CurrentActivation' $act.Status $act.Value $details -Recommendation $act.Text -Source 'SoftwareLicensingProduct (only the last 5 key characters are read)'
    if ($channel -match 'OEM') {
        Add-Result 'LICENSING' 'OEMLicense' 'WARNING' $channel -Recommendation 'An OEM licence is tied to the original hardware and release. Confirm the target licence/key before IPU.' -Source 'SoftwareLicensingProduct'
    }
}

function Invoke-PendingRebootCheck {
    $hard = @(); $soft = @()
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $hard += 'CBS RebootPending' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\PackagesPending') { $hard += 'CBS PackagesPending' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $hard += 'Windows Update RebootRequired' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Updates\UpdateExeVolatile') {
        $v = Get-RegistryValueSafe 'HKLM:\SOFTWARE\Microsoft\Updates\UpdateExeVolatile' 'Flags'
        if ($v.Exists -and [int]$v.Value -ne 0) { $hard += 'UpdateExeVolatile' }
    }
    $active = (Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName' 'ComputerName').Value
    $pending = (Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName' 'ComputerName').Value
    if ($active -and $pending -and $active -ne $pending) { $hard += ('Pending computer rename ' + $active + ' -> ' + $pending) }
    if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Netlogon\JoinDomain') { $hard += 'Pending domain join' }
    $renamePaths = @()
    foreach ($name in @('PendingFileRenameOperations','PendingFileRenameOperations2')) {
        $v = Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' $name
        if ($v.Exists -and @($v.Value | Where-Object { $_ }).Count -gt 0) { $soft += $name; $renamePaths += @($v.Value) }
    }
    $renameShown = ConvertTo-PendingRenamePath $renamePaths 5
    try {
        $ccm = Invoke-CimMethod -Namespace 'root\ccm\ClientSDK' -ClassName CCM_ClientUtilities -MethodName DetermineIfRebootPending -ErrorAction Stop
        if ($ccm -and ($ccm.RebootPending -or $ccm.IsHardRebootPending)) { $hard += 'ConfigMgr client reboot pending' }
    } catch { Write-Swallowed $_ }

    if ($hard.Count -gt 0) {
        Add-Result 'WINDOWS_HEALTH' 'PendingReboot' 'ACTION' ($hard -join ' | ') (@($soft) + @($renameShown)) -Recommendation 'Reboot, then re-run the assessment before starting the IPU.' -Source 'CBS, Windows Update, ComputerName, Netlogon, ConfigMgr' -Command (Get-RecommendationCommand 'Restart').Command -CommandKind 'Change'
    } elseif ($soft.Count -gt 0 -and $AssessmentMode -eq 'Post' -and (Test-PendingRenameHarmless $renamePaths)) {
        Add-Result 'WINDOWS_HEALTH' 'PendingReboot' 'INFO' ($soft -join ' | ') (@('Files waiting to be replaced: ') + @($renameShown)) -Recommendation 'Only installer leftovers (MSI rollback files, Edge updater): cleared at the next reboot. Expected after an upgrade with agent updates.' -Source 'Session Manager'
    } elseif ($soft.Count -gt 0) {
        Add-Result 'WINDOWS_HEALTH' 'PendingReboot' 'WARNING' ($soft -join ' | ') (@('Files waiting to be replaced: ') + @($renameShown)) -Recommendation 'The paths show which product left the pending rename (often AV or an agent update). Reboot in the pre-change window; if the same entries come back, ask that product''s owner.' -Source 'Session Manager' -Command (Get-RecommendationCommand 'PendingRename').Command -CommandKind 'Check'
    } else {
        Add-Result 'WINDOWS_HEALTH' 'PendingReboot' 'OK' 'No pending-reboot indicators detected' -Source 'CBS, Windows Update, Session Manager, ComputerName, Netlogon'
    }

    $boot = ConvertTo-DateTimeValue $script:Data.OS.LastBootUpTime
    if (-not $boot) { throw ('LastBootUpTime could not be read: ' + $script:Data.OS.LastBootUpTime) }
    $days = [math]::Floor(((Get-Date) - $boot).TotalDays)
    if ($days -ge $UptimeWarningDays) {
        Add-Result 'WINDOWS_HEALTH' 'Uptime' 'WARNING' ('UptimeDays=' + $days) ('LastBoot=' + $boot.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)) -Recommendation 'Do a controlled reboot before the change window and re-run the assessment. A long-unrebooted server can hide reboot-time problems that would otherwise surface mid-upgrade.' -Source 'Win32_OperatingSystem'
    } else {
        Add-Result 'WINDOWS_HEALTH' 'Uptime' 'OK' ('UptimeDays=' + $days) ('LastBoot=' + $boot.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)) -Source 'Win32_OperatingSystem'
    }
}

function Add-CumulativeUpdateResult {
    # Reads cu-table.json (-CuTablePath, then next to the script, then the
    # report folder; a file read, no network call) and adds the row that names
    # the installed cumulative update. A file that cannot be read is MANUAL.
    param([string]$BuildText)
    $scriptFolder = ''
    if ($script:ScriptFolder) { $scriptFolder = $script:ScriptFolder }
    $searched = @(Get-CuTableSearchPath $CuTablePath $scriptFolder $ReportDirectory)
    $found = ''
    foreach ($candidate in $searched) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $found = $candidate; break }
    }
    if ($CuTablePath -and -not $found) {
        Add-Result 'WINDOWS_HEALTH' 'CumulativeUpdate' 'MANUAL' 'The cumulative update table named with -CuTablePath was not found' @(('Looked in: ' + ($searched -join '; '))) -Recommendation 'Check the path, or copy cu-table.json from the release next to the script.' -Source 'cu-table.json'
        return
    }
    $table = $null
    if ($found) {
        try { $table = Get-Content -LiteralPath $found -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
        catch {
            Add-Result 'WINDOWS_HEALTH' 'CumulativeUpdate' 'MANUAL' 'The cumulative update table could not be read' @($found, $_.Exception.Message) -Recommendation 'Replace cu-table.json with the copy from the release.' -Source 'cu-table.json'
            return
        }
    }
    $lookup = Get-CumulativeUpdateLookup $table $BuildText
    $d = Get-CumulativeUpdateDecision $lookup $MaxPatchMonthsBehind (Get-Date)
    $details = @($d.Details)
    if ($found) { $details += ('Table=' + $found) }
    Add-Result 'WINDOWS_HEALTH' 'CumulativeUpdate' $d.Status $d.Value $details -Recommendation $d.Recommendation -Kind $d.Kind -Source 'cu-table.json, CurrentVersion registry (UBR)'
}

function Invoke-PatchLevelCheck {
    $fixes = @()
    # SilentlyContinue: An empty or failed list is reported as MANUAL below ('No dated update history').
    foreach ($f in @(Get-HotFix -ErrorAction SilentlyContinue | Where-Object { $_.InstalledOn })) {
        $d = $null; try { $d = [datetime]$f.InstalledOn } catch { Write-Swallowed $_ }
        $description = ''; if ($f.PSObject.Properties['Description']) { $description = [string]$f.Description }
        $fixes += [pscustomobject]@{ Id = [string]$f.HotFixID; Date = $d; Description = $description }
    }
    # The build with its update revision (UBR) is the cumulative level itself (#257).
    # Read here, not from the baseline inventory: this check runs its own queries
    # and must still run when the baseline did not complete (#360).
    $buildText = ''
    $cvKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $build = Get-RegistryValueSafe $cvKey 'CurrentBuildNumber'
    $ubr = Get-RegistryValueSafe $cvKey 'UBR'
    if ($build.Exists -and $build.Value) { $buildText = [string]$build.Value }
    if ($ubr.Exists -and $null -ne $ubr.Value -and $buildText) { $buildText += '.' + $ubr.Value }
    # The installed cumulative update from the table next to the script (#267).
    # Its own row, before the update-date verdict below, which can return early.
    Add-CumulativeUpdateResult $buildText
    $patch = Get-PatchLevelDecision $fixes (Get-Date) $MaxPatchAgeDays $buildText
    if ($patch.Kind -eq 'NoHistory') {
        Add-Result 'WINDOWS_HEALTH' 'LatestUpdate' 'MANUAL' $patch.Value -Recommendation 'Confirm the server has the latest cumulative and servicing stack updates before IPU.' -Source 'Get-HotFix'
        return
    }
    $value = $patch.Value
    $patchDetails = @($patch.Details)
    $patchAdvice = 'Install the latest cumulative update before IPU; Setup and Dynamic Update are most reliable on a current source OS.'
    if ($script:Data.SourceSupport -and $script:Data.SourceSupport.Ended) {
        $patchDetails += ('SourceOutOfSupportSince=' + $script:Data.SourceSupport.EndDate)
        $patchAdvice += ' The source OS is out of support since ' + $script:Data.SourceSupport.EndDate + ', so without ESU no newer updates exist; install the last available ones.'
    }
    if ($patch.Status -eq 'WARNING') {
        Add-Result 'WINDOWS_HEALTH' 'LatestUpdate' 'WARNING' $value $patchDetails -Recommendation $patchAdvice -Source 'Get-HotFix'
    } else {
        Add-Result 'WINDOWS_HEALTH' 'LatestUpdate' 'OK' $value @($patch.Details) -Source 'Get-HotFix, CurrentVersion registry (UBR)'
    }
}

function Invoke-HistoryCheck {
    $found = $false
    # HKLM\SYSTEM\Setup always exists: a failed read fails the check (#306),
    # it must not look like a server that was never upgraded.
    foreach ($key in @(Get-ChildItem 'HKLM:\SYSTEM\Setup' -ErrorAction Stop | Where-Object { $_.PSChildName -like 'Source OS*' } | Sort-Object PSChildName)) {
        $p = Get-ItemProperty $key.PSPath -ErrorAction Stop
        $found = $true
        $installed = ''
        if ($p.InstallDate) { try { $installed = (New-Object DateTime 1970,1,1,0,0,0,([DateTimeKind]::Utc)).AddSeconds([int64]$p.InstallDate).ToLocalTime().ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } catch { Write-Swallowed $_ } }
        Add-Result 'UPGRADE_HISTORY' $key.PSChildName 'INFO' ('Product=' + $p.ProductName) @(('Build=' + $p.CurrentBuild),('InstallDate=' + $installed)) -Source $key.Name
    }
    # Only Source OS registry keys and C:\Windows.old show a completed
    # upgrade. C:\Windows\Panther\setupact.log exists on every server (the
    # original installation writes it), so it is shown as the OS install trace
    # only. C:\$WINDOWS.~BT is left by an aborted setup or a compatibility scan.
    $upgradeHints = @()
    $sysRoot = (Get-SystemDrive) + '\'
    $windowsOld = $sysRoot + 'Windows.old'
    if (Test-Path -LiteralPath $windowsOld) { $upgradeHints += ($windowsOld + ' exists') }
    $osInstall = ''
    $installDate = ConvertTo-DateTimeValue $script:Data.OS.InstallDate
    if ($installDate) { $osInstall = $installDate.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    Add-Result 'UPGRADE_HISTORY' 'OSInstallDate' 'INFO' $osInstall 'Date of the current OS installation (or of the last in-place upgrade).' -Source 'Win32_OperatingSystem.InstallDate'
    if ($found -or $upgradeHints.Count -gt 0) {
        if ($AssessmentMode -eq 'Post') {
            Add-Result 'UPGRADE_HISTORY' 'PreviousUpgradeEvidence' 'INFO' ('PriorOSRecords=' + $found) $upgradeHints -Recommendation 'Expected in a post-upgrade run: this server has just been upgraded.' -Kind 'Observation' -Source 'HKLM\SYSTEM\Setup, C:\Windows.old'
        } else {
            Add-Result 'UPGRADE_HISTORY' 'PreviousUpgradeEvidence' 'WARNING' ('PriorOSRecords=' + $found) $upgradeHints -Recommendation 'This server has been upgraded in place before. Stacked upgrades carry older settings and drivers along; pay extra attention to the Setup compatibility result and test thoroughly afterwards.' -Kind 'Observation' -Source 'HKLM\SYSTEM\Setup, C:\Windows.old'
        }
    } else {
        Add-Result 'UPGRADE_HISTORY' 'PreviousUpgradeEvidence' 'INFO' 'No previous in-place upgrade recorded' 'Cleanup can remove this evidence; absence does not prove the server was never upgraded.' -Source 'HKLM\SYSTEM\Setup, C:\Windows.old'
    }
    $btFolder = $sysRoot + '$WINDOWS.~BT'
    $btLog = $btFolder + '\Sources\Panther\setupact.log'
    if (Test-Path -LiteralPath $btFolder) {
        $btDate = ''
        if (Test-Path -LiteralPath $btLog) { $btDate = 'setupact.log LastWrite=' + (Get-Item -LiteralPath $btLog).LastWriteTime.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture) }
        Add-Result 'UPGRADE_HISTORY' 'SetupWorkingFolder' 'INFO' ($btFolder + ' exists') $btDate -Recommendation 'Left by an earlier Setup run: a compatibility scan or an aborted upgrade. If no scan was run, read the Panther logs to see why an upgrade stopped.' -Kind 'Observation' -Source 'C:\$WINDOWS.~BT'
    }
}

function Invoke-DismCheck {
    if (-not $RunDISMScanHealth) {
        Add-Result 'WINDOWS_HEALTH' 'DISM ScanHealth' 'MANUAL' 'Skipped by configuration' -Recommendation 'Run the read-only scan before final IPU approval.'
        $script:CurrentCheckMessage = 'Not configured: switched off with -RunDISMScanHealth $false'
        $script:CurrentCheckOutcome = 'Skipped'; return
    }
    $timeout = [math]::Min($DISMTimeoutMinutes * 60, $script:SlowSecondsLeft)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-NativeCapture (Join-Path $env:windir 'System32\dism.exe') @('/English','/Online','/Cleanup-Image','/ScanHealth') $timeout
    $sw.Stop()
    $duration = 'Duration=' + (Format-Duration $sw.Elapsed)
    if ($r.TimedOut) {
        Add-Result 'WINDOWS_HEALTH' 'DISM ScanHealth' 'MANUAL' ('Stopped after ' + [math]::Round($timeout/60) + ' minutes') @($duration, (Get-StopFailureText $r.StillRunning)) -Recommendation 'Run "DISM /Online /Cleanup-Image /ScanHealth" manually outside the SA job.' -Source 'dism.exe'
        $script:CurrentCheckOutcome = 'TimedOut'; return
    }
    if ($r.Error) { throw $r.Error }
    $verdict = Get-DismVerdict $r.Output $r.ExitCode
    $summary = @($r.Lines | Where-Object { $_ -notmatch '^\[=*' -and $_ -notmatch '%' } | Select-Object -Last 3) -join ' | '
    Add-Result 'WINDOWS_HEALTH' 'DISM ScanHealth' $verdict.Status ('ExitCode=' + $r.ExitCode) @($duration,$summary,('Basis=' + $verdict.Basis)) -Recommendation $verdict.Recommendation -Source 'dism.exe /English /Online /Cleanup-Image /ScanHealth'
}

function Invoke-SfcCheck {
    if (-not $RunSFCVerifyOnly) {
        Add-Result 'WINDOWS_HEALTH' 'SFC VerifyOnly' 'MANUAL' 'Skipped by configuration' -Recommendation 'Run the read-only verification before final IPU approval.'
        $script:CurrentCheckMessage = 'Not configured: switched off with -RunSFCVerifyOnly $false'
        $script:CurrentCheckOutcome = 'Skipped'; return
    }
    $timeout = [math]::Min($SFCTimeoutMinutes * 60, $script:SlowSecondsLeft)
    $started = Get-Date
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-NativeCapture (Join-Path $env:windir 'System32\sfc.exe') @('/verifyonly') $timeout
    $sw.Stop()
    $duration = 'Duration=' + (Format-Duration $sw.Elapsed)
    if ($r.TimedOut) {
        Add-Result 'WINDOWS_HEALTH' 'SFC VerifyOnly' 'MANUAL' ('Stopped after ' + [math]::Round($timeout/60) + ' minutes') @($duration, (Get-StopFailureText $r.StillRunning)) -Recommendation 'Run "sfc /verifyonly" manually outside the SA job.' -Source 'sfc.exe'
        $script:CurrentCheckOutcome = 'TimedOut'; return
    }
    if ($r.Error) { throw $r.Error }
    $cbs = @()
    $stamp = $started.AddMinutes(-1).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    foreach ($line in (Read-FileTail (Join-Path $env:windir 'Logs\CBS\CBS.log'))) {
        if ($line.Length -ge 16 -and $line.Substring(0,16) -ge $stamp) { $cbs += $line }
    }
    $verdict = Get-SfcVerdict $r.Output $cbs
    $summary = @($r.Lines | Where-Object { $_ -notmatch '\d{1,3}\s*%' } | Select-Object -Last 2) -join ' | '
    $rec = @{ OK=''; ACTION='Resolve protected-file integrity violations (DISM /RestoreHealth, then sfc /scannow in a change) and re-run before IPU.'; WARNING='SFC did not check anything: a Windows repair is waiting for a reboot (see the pending-reboot row). Reboot, then re-run the assessment. This is not evidence of damaged files.'; MANUAL='Result could not be classified; review the output and CBS.log.' }[$verdict.Status]
    Add-Result 'WINDOWS_HEALTH' 'SFC VerifyOnly' $verdict.Status ('ExitCode=' + $r.ExitCode + ', Basis=' + $verdict.Basis) @($duration,$summary) -Recommendation $rec -Source 'sfc.exe /verifyonly, CBS.log'
}

function Invoke-CompatScanCheck {
    if ($AssessmentMode -eq 'Post') { $script:CurrentCheckMessage = 'Not applicable after the upgrade'; $script:CurrentCheckOutcome = 'Skipped'; return }
    if (-not $TargetMediaPath) {
        Add-Result 'COMPAT_SCAN' 'SetupCompatibilityScan' 'INFO' 'Not run - no installation media given' ('Optional. To let Windows Setup check this server with Microsoft''s own compatibility rules, run again with -TargetMediaPath set to the ' + (Get-ReleaseDisplayName $TargetServerVersion) + ' ISO, or a folder or share with the installation files.') -Source 'SETTINGS' -Link $script:DocLinks.SetupOptions.Url -LinkTitle $script:DocLinks.SetupOptions.Title
        $script:CurrentCheckMessage = 'Not configured: no installation media given (-TargetMediaPath)'
        $script:CurrentCheckOutcome = 'Skipped'; return
    }
    $timeout = [math]::Min($CompatScanTimeoutMinutes * 60, $script:SlowSecondsLeft)
    $mountedIso = $null
    try {
        $mediaRoot = $TargetMediaPath
        if ($TargetMediaPath -match '\.iso$') {
            if (-not (Test-Path -LiteralPath $TargetMediaPath)) { throw ('ISO not found: ' + $TargetMediaPath) }
            # An ISO the operator had mounted before the run stays mounted (#386).
            $wasAttached = $false
            if (Test-CommandAvailable 'Get-DiskImage') { try { $wasAttached = [bool](Get-DiskImage -ImagePath $TargetMediaPath -ErrorAction Stop).Attached } catch { Write-Swallowed $_ } }
            $image = Mount-DiskImage -ImagePath $TargetMediaPath -PassThru -ErrorAction Stop
            if (-not $wasAttached) { $mountedIso = $image }
            $letter = ($image | Get-Volume -ErrorAction Stop).DriveLetter
            if (-not $letter) { throw 'The mounted ISO received no drive letter.' }
            $mediaRoot = $letter + ':\'
        }
        $setupExe = Join-Path $mediaRoot 'setup.exe'
        if (-not (Test-Path -LiteralPath $setupExe)) { throw ('setup.exe not found in ' + $mediaRoot) }

        # Pick the image that matches this server's edition and installation
        # type; a mismatch is itself a finding (wrong media).
        $imageFile = @('sources\install.wim','sources\install.esd') | ForEach-Object { Join-Path $mediaRoot $_ } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (-not $imageFile) { throw 'No install.wim or install.esd found in the media.' }
        $wantEdition = ([string]$script:Data.CV.EditionID -replace '(Core|Cor)$','')
        $wantType = [string]$script:Data.CV.InstallationType
        $index = 0; $imageNames = @(); $imageLanguages = ''
        foreach ($img in @(Get-WindowsImage -ImagePath $imageFile -ErrorAction Stop)) {
            $detail = Get-WindowsImage -ImagePath $imageFile -Index $img.ImageIndex -ErrorAction Stop
            $imageNames += ('[' + $img.ImageIndex + '] ' + $img.ImageName)
            if (-not $index -and [string]$detail.EditionId -eq $wantEdition -and [string]$detail.InstallationType -eq $wantType) {
                $index = [int]$img.ImageIndex; $imageLanguages = (@($detail.Languages) -join ',')
            }
        }
        if (-not $index) {
            Add-Result 'COMPAT_SCAN' 'MatchingImage' 'ACTION' ('No image for ' + $wantEdition + ' / ' + $wantType + ' in the media') $imageNames -Recommendation 'The media does not contain an image matching this server''s edition and installation type. Use the correct media; IPU cannot switch edition down or between Core and Desktop Experience.' -Source $imageFile
            return
        }
        Add-Result 'COMPAT_SCAN' 'MatchingImage' 'OK' ('Index ' + $index) @(('Languages=' + $imageLanguages),($imageNames -join ' | ')) -Source $imageFile
        if ($script:Data.InstallLanguage -and $imageLanguages -and -not (Test-MediaLanguageMatch @($imageLanguages -split ',') $script:Data.InstallLanguage)) {
            Add-Result 'COMPAT_SCAN' 'MediaLanguage' 'BLOCKER' ('Media=' + $imageLanguages + ', Installed=' + $script:Data.InstallLanguage) '' -Recommendation 'Changing language during IPU is not supported. Use media in the installed language.' -Source $imageFile
        }

        $arguments = Get-CompatScanArgument $index $TargetServerVersion
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-NativeCapture $setupExe $arguments $timeout
        # Media that asks for the licence terms (#482) says so at once; the
        # scan then runs a second time with the switch. Still scan only.
        if (-not $r.TimedOut -and -not $r.Error -and (Test-CompatScanEulaRetry $r.ExitCode $arguments)) {
            Write-AssessmentLog 'INFO' 'COMPATSCAN' 'Setup asked for /eula accept; running the scan again with it.'
            $arguments = Get-CompatScanArgument $index $TargetServerVersion $true
            $r = Invoke-NativeCapture $setupExe $arguments $timeout
        }
        $sw.Stop()
        if ($r.TimedOut) {
            Add-Result 'COMPAT_SCAN' 'SetupCompatibilityScan' 'MANUAL' ('Stopped after ' + [math]::Round($timeout/60) + ' minutes') @(('Duration=' + (Format-Duration $sw.Elapsed)), (Get-StopFailureText $r.StillRunning)) -Recommendation 'Run the scan manually: setup.exe /auto upgrade /quiet /compat scanonly /imageindex <n>.' -Source 'setup.exe'
            $script:CurrentCheckOutcome = 'TimedOut'; return
        }
        if ($r.Error) { throw $r.Error }
        $decision = Get-CompatScanDecision $r.ExitCode

        # Keep Setup's CompatData XML and list the hard blocks it names.
        $evidence = Join-Path $ReportDirectory ($script:SafeComputerName + '-CompatData')
        $blocks = @()
        $panther = (Get-SystemDrive) + '\$WINDOWS.~BT\Sources\Panther'
        # SilentlyContinue: Setup writes no CompatData file when it finds nothing; the verdict comes from the exit code.
        $xmlFiles = @(Get-ChildItem -LiteralPath $panther -Filter 'CompatData*.xml' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge (Get-Date).AddSeconds(-1 * ($sw.Elapsed.TotalSeconds + 60)) })
        if ($xmlFiles.Count -gt 0) {
            $null = Initialize-OutputFolder $evidence
            foreach ($x in $xmlFiles) {
                Copy-Item -LiteralPath $x.FullName -Destination $evidence -Force
                try {
                    [xml]$doc = Get-Content -LiteralPath $x.FullName -Raw
                    foreach ($node in @($doc.SelectNodes('//*[@BlockingType="Hard"]'))) {
                        $owner = $node.ParentNode
                        $label = @($owner.Attributes['Name'],$owner.Attributes['Title'],$owner.Attributes['Id'] | Where-Object { $_ } | ForEach-Object { $_.Value }) | Select-Object -First 1
                        if (-not $label) { $label = $owner.LocalName }
                        $blocks += $label
                    }
                } catch { Write-Swallowed $_ }
            }
        }
        $details = @(('Duration=' + (Format-Duration $sw.Elapsed)),('ImageIndex=' + $index))
        if ($blocks.Count -gt 0) { $details += ('Hard blocks: ' + (@($blocks | Sort-Object -Unique) -join ', ')) }
        if ($xmlFiles.Count -gt 0) { $details += ('CompatData copied to ' + $evidence) }
        Add-Result 'COMPAT_SCAN' 'SetupCompatibilityScan' $decision.Status ($decision.Code + ' - ' + $decision.Text) $details -Recommendation $(if ($decision.Status -eq 'OK') { '' } else { 'Read the CompatData XML (and Panther setuperr.log) to see exactly what Setup objects to, fix it, and re-run the scan.' }) -Source ('setup.exe /compat scanonly from ' + $TargetMediaPath)
    } finally {
        if ($mountedIso) { try { Dismount-DiskImage -ImagePath $TargetMediaPath -ErrorAction Stop | Out-Null } catch { Write-Swallowed $_ } }
    }
}
# Chapter: Workloads and applications (docs/checks.md).
# Each check is one function; Register-AssessmentCheck (50-checks.ps1) lists them in run order.

function Invoke-DomainCheck {
    $cs = $script:Data.CS
    $role = [int]$cs.DomainRole
    $roleNames = @{ 0='Workgroup computer (standalone)'; 1='Member workstation'; 2='Workgroup server (standalone)'; 3='Member server'; 4='Backup domain controller'; 5='Primary domain controller' }
    $script:Data.DomainRoleText = Get-DomainRoleText $role ([string]$cs.Domain)
    if ($role -ge 4) {
        $status = 'WARNING'; $rec = 'Domain controller: follow the AD DS upgrade guidance (adprep, FSMO, replication health) and engage the AD team.'
        # With -BlockDomainControllerIPU (the default) a domain controller is
        # SPECIAL (#152): the SPECIAL section carries the plan; this row is
        # evidence only.
        if ($BlockDomainControllerIPU) { $status = 'INFO'; $rec = 'Domain controller: not a standard in-place upgrade (site policy) - see the SPECIAL section.' }
        Add-Result 'DOMAIN_CONTROLLER' 'DomainController' $status $roleNames[$role] ('Domain=' + $cs.Domain) -Recommendation $rec -Source 'Win32_ComputerSystem.DomainRole'
    }

    if ($cs.PartOfDomain) {
        Add-Result 'ACCESS' 'DomainMembership' 'INFO' ('Domain=' + $cs.Domain) ('Role=' + $roleNames[$role]) -Source 'Win32_ComputerSystem'
        if ($role -lt 4) {
            $secure = $null
            if (Test-CommandAvailable 'Test-ComputerSecureChannel') { try { $secure = Test-ComputerSecureChannel -ErrorAction Stop } catch { Write-Swallowed $_ } }
            if ($secure -eq $true) { Add-Result 'ACCESS' 'DomainSecureChannel' 'OK' 'Secure channel verified' -Source 'Test-ComputerSecureChannel' }
            elseif ($secure -eq $false) { Add-Result 'ACCESS' 'DomainSecureChannel' 'ACTION' 'Secure channel test failed' -Recommendation 'Repair the domain trust before IPU; a broken trust can leave you without domain logon after the upgrade.' -Source 'Test-ComputerSecureChannel' }
            else { Add-Result 'ACCESS' 'DomainSecureChannel' 'MANUAL' 'Secure channel could not be tested' -Recommendation 'Verify domain logon manually before the change.' -Source 'Test-ComputerSecureChannel' }
        }
    } else {
        Add-Result 'ACCESS' 'DomainMembership' 'WARNING' ('Workgroup=' + $cs.Domain) ('Role=' + $script:Data.DomainRoleText) -Recommendation 'Workgroup server: confirm it is onboarded in CyberArk/PAM and that local fallback credentials work before IPU.' -Source 'Win32_ComputerSystem'
    }

    # User Account Control (#75). Information, not a finding: UAC does not
    # block an in-place upgrade.
    $uacKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    $uacValues = @{}
    foreach ($n in @('EnableLUA','ConsentPromptBehaviorAdmin','PromptOnSecureDesktop','FilterAdministratorToken')) { $uacValues[$n] = (Get-RegistryValueSafe $uacKey $n).Value }
    $uac = Get-UacDecision $uacValues.EnableLUA $uacValues.ConsentPromptBehaviorAdmin $uacValues.PromptOnSecureDesktop $uacValues.FilterAdministratorToken
    $script:Data.UacSummary = $uac.Text
    if ($script:Data.Snapshot) { $script:Data.Snapshot.Uac = $uac.Text }
    Add-Result 'ACCESS' 'UAC' 'INFO' $uac.Text (@($uacValues.Keys | Sort-Object | ForEach-Object { $_ + '=' + $(if ($null -eq $uacValues[$_]) { '(default)' } else { [string]$uacValues[$_] }) }) -join ', ') -Source ($uacKey -replace '^HKLM:','HKLM')

    # On a domain controller "local" accounts are the domain's accounts, and
    # listing them can take minutes (#241): skip the lookup there. Elsewhere
    # ask for the one account by SID instead of listing all of them.
    $rid500 = $null
    if ($script:Data.CS -and [int]$script:Data.CS.DomainRole -ge 4) {
        Add-Result 'ACCESS' 'BuiltInAdministrator' 'INFO' 'Not looked up on a domain controller' 'Its accounts are the domain accounts; the domain Administrator account is the one to record.' -Source 'Win32_ComputerSystem'
    } else {
        $rid500 = @(Get-CimSafe 'Win32_UserAccount' "LocalAccount=True AND SID LIKE '%-500'") | Where-Object { $_.SID -match '-500$' } | Select-Object -First 1
    }
    if ($rid500) {
        Add-Result 'ACCESS' 'BuiltInAdministrator' 'INFO' ('Name=' + $rid500.Name) @(('Disabled=' + $rid500.Disabled),('SID=' + $rid500.SID)) -Recommendation 'Record the (possibly renamed) built-in Administrator and confirm PAM/console fallback.' -Source 'Win32_UserAccount'
    }
    $admins = Get-LocalGroupMembersBySid 'S-1-5-32-544'
    foreach ($member in $admins) { Add-Result 'ACCESS' 'LocalAdministratorsMember' 'INFO' $member -Source 'Local group S-1-5-32-544' }
    if ($admins.Count -eq 0) { Add-Result 'ACCESS' 'LocalAdministratorsMember' 'MANUAL' 'No members returned' -Recommendation 'Enumerate local Administrators manually.' -Kind 'Finding' -Source 'Local group S-1-5-32-544' }
}

function Invoke-ExchangeCheck {
    $exchangeServices = @($script:Data.Services | Where-Object { $_.Name -match '^MSExchange(IS|Transport|FrontEndTransport|ServiceHost|ADTopology|EdgeSync|MailboxAssistants|RPC)$' })
    $setupKeys = @()
    foreach ($v in @('v15','v14','v8.0')) {
        $k = 'HKLM:\SOFTWARE\Microsoft\ExchangeServer\' + $v + '\Setup'
        $p = Get-RegistryValueSafe $k 'MsiInstallPath'
        if ($p.Exists) { $setupKeys += ($v + ': ' + $p.Value) }
    }
    if ($exchangeServices.Count -gt 0) {
        Add-Result 'EXCHANGE' 'ExchangeServerRole' 'BLOCKER' ('Exchange services: ' + (@($exchangeServices | ForEach-Object { $_.Name }) -join ', ')) $setupKeys -Recommendation 'Microsoft does not support an in-place OS upgrade on a server with Exchange installed. Build a new Exchange server on the target OS and migrate.' -Source 'Win32_Service, ExchangeServer\Setup'
    } elseif ($setupKeys.Count -gt 0) {
        Add-Result 'EXCHANGE' 'ExchangeComponents' 'ACTION' 'Exchange setup registration found without Exchange server services' $setupKeys -Recommendation 'Probably Exchange Management Tools only. Confirm with the messaging team; if a server role is installed, IPU is not supported.' -Source 'ExchangeServer\Setup'
    }
}

function Invoke-SqlCheck {
    $instances = @()
    foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server','HKLM:\SOFTWARE\Wow6432Node\Microsoft\Microsoft SQL Server')) {
        foreach ($type in @('SQL','RS','OLAP')) {
            # SilentlyContinue: No Instance Names key means no instance of this type (absence is normal).
            $names = Get-ItemProperty (Join-Path $root ('Instance Names\' + $type)) -ErrorAction SilentlyContinue
            if (-not $names) { continue }
            foreach ($prop in @($names.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' })) {
                # SilentlyContinue: A missing Setup key leaves the version empty, which is reported as MANUAL below.
                $setup = Get-ItemProperty (Join-Path $root ([string]$prop.Value + '\Setup')) -ErrorAction SilentlyContinue
                # PatchLevel is what is installed now (service pack, CU, GDR);
                # Version is the level of the last setup run (#386).
                $version = [string]$setup.PatchLevel
                if (-not $version) { $version = [string]$setup.Version }
                $instances += [pscustomobject]@{ Instance=$prop.Name; Type=$type; Id=[string]$prop.Value; Version=$version; Edition=[string]$setup.Edition; Root=$root }
            }
        }
    }
    $instances = @($instances | Sort-Object Type,Instance,Id -Unique)
    $script:Data.SqlSummary = ''
    if ($instances.Count -eq 0) { return }
    # Named instances are often named after the application or the customer (#195).
    foreach ($i in $instances) { if ($script:SqlDefaultInstanceNames -notcontains $i.Instance) { Add-RedactionLiteral $i.Instance 'NAME'; Add-RedactionLiteral $i.Id 'NAME' } }
    $summary = @()
    foreach ($i in $instances) {
        $major = 0
        [void][int]::TryParse((($i.Version -split '\.')[0]), [ref]$major)
        $typeName = @{ SQL='Database Engine'; RS='Reporting Services'; OLAP='Analysis Services' }[$i.Type]
        if ($major -le 0) {
            Add-Result 'SQL' ($typeName + ': ' + $i.Instance) 'MANUAL' 'Version not found' ('InstanceId=' + $i.Id) -Recommendation 'Determine the SQL Server version and check it against the target OS support matrix.' -Source ($i.Root + '\Instance Names')
            continue
        }
        $d = Get-SqlSupportDecision $major $TargetServerVersion ([string]$i.Version)
        $summary += ($i.Instance + '=' + $d.Release)
        Add-Result 'SQL' ($typeName + ': ' + $i.Instance) $d.Status $d.Release @(('Version=' + $i.Version),('Edition=' + $i.Edition),('InstanceId=' + $i.Id)) -Recommendation $d.Text -Source 'SQL Server instance registry; Microsoft SQL Server / Windows compatibility matrix'
    }
    $script:Data.SqlSummary = ($summary -join ', ')
}

function Invoke-WorkloadsCheck {
    if ($null -eq $script:Data.Features) {
        Add-Result 'ROLES' 'Inventory' 'MANUAL' 'Get-WindowsFeature unavailable' -Recommendation 'List installed roles/features manually.' -Kind 'Finding' -Source 'ServerManager'
    } else {
        foreach ($name in @($script:Data.Features.Keys | Where-Object { $script:Data.Features[$_] } | Sort-Object)) {
            Add-Result 'ROLES' $name 'INFO' 'Installed' -Source 'Get-WindowsFeature'
        }
    }
    $roleChecks = @(
        @{ Name='DNS';        Label='DNS Server';  Rec='Confirm DNS zones are AD-integrated or replicated, and that clients can use another DNS server during the window.' },
        @{ Name='DHCP';       Label='DHCP Server'; Rec='Back up DHCP (Export-DhcpServer) and confirm failover/partner coverage for the change window.' },
        @{ Name='Print-Server'; Label='Print Server'; Rec='See the Print server section: printers, ports, drivers and the PrintBrm backup.' },
        @{ Name='Hyper-V';    Label='Hyper-V host'; Rec='All guests are affected. Plan guest shutdown/migration and confirm vSwitch teaming is SET, not LBFO.' },
        @{ Name='FS-DFS-Replication'; Label='DFS Replication'; Rec='Confirm DFSR health and backlog before IPU; plan to monitor replication afterwards.' },
        @{ Name='WDS';        Label='Windows Deployment Services'; Rec='Validate WDS/PXE dependencies with the deployment team.' },
        @{ Name='UpdateServices'; Label='WSUS'; Rec='Back up the WSUS database/content and confirm the upgrade method with the patch team.' },
        @{ Name='ADFS-Federation'; Label='AD FS'; Rec='AD FS farms are normally upgraded by adding new servers to the farm. Engage the identity team.' },
        @{ Name='NPAS';       Label='Network Policy Server'; Rec='Export the NPS configuration before IPU.' },
        @{ Name='FS-FileServer'; Label='File Server'; Rec='Document shares and permissions; confirm users are informed of the outage.' }
    )
    foreach ($rc in $roleChecks) {
        if ((Get-FeatureState $rc.Name) -eq $true) { Add-Result 'WORKLOAD' $rc.Label 'WARNING' 'Installed' -Recommendation $rc.Rec -Source 'Get-WindowsFeature' }
    }

    # Application workloads (pattern table in section 2), matched on names
    # and service names only - not executable paths - to avoid false positives.
    foreach ($m in (Find-DetectionMatch $script:DetectionPatterns.Workloads $script:Data.Apps $script:Data.Services)) {
        Add-Result 'WORKLOAD' $m.Label 'WARNING' ('Applications=' + @($m.Apps).Count + ', Services=' + @($m.Services).Count) (Get-DetectionEvidence $m) -Recommendation ('Engage the application owner and confirm ' + $m.Label + ' supports ' + (Get-ReleaseDisplayName $TargetServerVersion) + '.') -Source 'Uninstall registry and Win32_Service names'
    }

    # VDI hosts (#376): owned by the VDI / Endpoint Team; site policy -BlockVdiIPU.
    foreach ($m in (Find-DetectionMatch $script:DetectionPatterns.Vdi $script:Data.Apps $script:Data.Services)) {
        $vdi = Get-VdiPolicyDecision $m.Label ([bool]$BlockVdiIPU)
        Add-Result 'WORKLOAD' ('VDI: ' + $m.Label) $vdi.Status $vdi.Text (Get-DetectionEvidence $m) -Recommendation $vdi.Recommendation -Source 'Uninstall registry, Win32_Service; site policy BlockVdiIPU'
    }

    # Features removed or no longer developed in the target release, or in a
    # release the upgrade passes on the way (#464).
    $lifecycleSource = [string]$script:Data.SourceRelease
    $installed = @()
    if ($null -ne $script:Data.Features) { $installed = @($script:Data.Features.Keys | Where-Object { $script:Data.Features[$_] }) }
    # Some removed components are DISM optional features that Get-WindowsFeature
    # does not list. They are read only when a row for this upgrade names one.
    $optional = @(); $optionalRead = $true
    $dismNames = Get-FeatureLifecycleDismName $lifecycleSource $TargetServerVersion
    if ($dismNames.Count -gt 0) {
        $optionalError = ''
        try {
            if (Test-CommandAvailable 'Get-WindowsOptionalFeature') {
                $optional = @(Get-WindowsOptionalFeature -Online -ErrorAction Stop | Where-Object { [string]$_.State -match '^Enable' } | ForEach-Object { [string]$_.FeatureName })
            } else {
                $dism = Invoke-NativeCapture (Join-Path $env:windir 'System32\dism.exe') @('/English','/Online','/Get-Features','/Format:Table') 180
                if ($dism.TimedOut -or $dism.ExitCode -ne 0) { throw ('dism.exe /Get-Features ' + $(if ($dism.TimedOut) { 'timed out' } else { 'returned exit code ' + $dism.ExitCode })) }
                $optional = @(ConvertFrom-DismFeatureTable $dism.Lines)
            }
        } catch { $optionalRead = $false; $optionalError = $_.Exception.Message }
        if (-not $optionalRead) {
            $dismCommand = Get-RecommendationCommand 'DismFeatures'
            Add-Result 'FEATURE_LIFECYCLE' 'OptionalFeatureInventory' 'MANUAL' 'The DISM optional features could not be read' $optionalError -Recommendation ('Check by hand, in an elevated prompt, that none of these features is enabled: ' + ($dismNames -join ', ') + ' (dism /online /get-features). Windows Setup refuses to upgrade while one of them is.') -Kind 'Finding' -Source 'Get-WindowsOptionalFeature / dism.exe' -Command $dismCommand.Command -CommandKind $dismCommand.Kind
        }
    }
    if ($null -ne $script:Data.Features -or $optional.Count -gt 0) {
        foreach ($f in (Get-FeatureLifecycleFinding $installed $TargetServerVersion $lifecycleSource $optional)) {
            if ($f.Command) {
                Add-Result 'FEATURE_LIFECYCLE' $f.Name $f.Status $f.Message '' -Recommendation $f.Text -Kind $f.Kind -Source 'Microsoft: features removed or no longer developed' -Command $f.Command -CommandKind 'Change' -Link $f.Link -LinkTitle ('Microsoft: ' + $f.Name)
            } else {
                Add-Result 'FEATURE_LIFECYCLE' $f.Name $f.Status $f.Message '' -Recommendation $f.Text -Kind $f.Kind -Source 'Microsoft: features removed or no longer developed'
            }
        }
    }
    # The list is short on purpose: only what Microsoft documents and this
    # script can recognise. Setup's own scan is the fuller answer (#464).
    $coverage = 'This check knows ' + @($script:FeatureLifecycle | ForEach-Object { $_.Feature } | Sort-Object -Unique).Count + ' roles and features that Microsoft removed or stopped developing between Windows Server 2016 and ' + (Get-ReleaseDisplayName $TargetServerVersion) + '. It is not a complete list.'
    if ($TargetMediaPath) {
        Add-Result 'FEATURE_LIFECYCLE' 'Coverage' 'INFO' 'Known removed and deprecated features checked' $coverage -Recommendation 'The row SetupCompatibilityScan holds what Windows Setup itself says about this server; it is the more reliable of the two.' -Source 'Script table'
    } else {
        Add-Result 'FEATURE_LIFECYCLE' 'Coverage' 'INFO' 'Known removed and deprecated features checked' $coverage -Recommendation ('For a more reliable answer, run the Pre assessment again with -TargetMediaPath set to the ' + (Get-ReleaseDisplayName $TargetServerVersion) + ' installation media: Windows Setup then checks the server with Microsoft''s own rules, without changing it, and names what blocks the upgrade.') -Source 'Script table'
    }
    $browser = @($script:Data.Services | Where-Object { $_.Name -eq 'Browser' -and $_.State -eq 'Running' })
    if ($browser.Count -gt 0) {
        Add-Result 'FEATURE_LIFECYCLE' 'Computer Browser service' 'WARNING' 'Running' '' -Recommendation 'The Computer Browser protocol is no longer developed by Microsoft. Find out what depends on network browsing (often old SMB1 clients).' -Kind 'Observation' -Source 'Win32_Service'
    }
    foreach ($a in $script:Data.Apps) {
        Add-Result 'APPLICATIONS' $a.Name 'INFO' ('Version=' + $a.Version) @(('Publisher=' + $a.Publisher),('InstallDate=' + $a.InstallDate)) -Source 'Uninstall registry (no Win32_Product)'
    }
}

function Invoke-FileSharesCheck {
    # #95: what is shared, from where and to whom, so owners can plan and
    # test, and the post-upgrade run can report a share that is gone.
    $role = Get-FeatureState 'FS-FileServer'
    if (-not (Test-CommandAvailable 'Get-SmbShare')) {
        if ($role -eq $true) { Add-Result 'FILE_SHARES' 'FileShares' 'MANUAL' 'Get-SmbShare is not available' -Recommendation 'List the shares manually (net share) and record their share permissions before the change.' -Kind 'Finding' -Source 'SmbShare module' }
        return
    }
    $printing = (Get-FeatureState 'Print-Server') -eq $true
    $shares = @(Get-SmbShare -ErrorAction Stop | Where-Object { -not $_.Special -and ($printing -or $_.Name -ne 'print$') } | Sort-Object Name)
    if ($shares.Count -eq 0) {
        $note = 'No shares besides the default administrative shares'
        if ($role -eq $true) { Add-Result 'FILE_SHARES' 'FileShares' 'INFO' $note 'The File Server role is installed but shares nothing.' -Source 'Get-SmbShare' }
        else { Add-Result 'FILE_SHARES' 'FileShares' 'INFO' $note -Source 'Get-SmbShare' }
        # An empty list is still a list that was read (#386): without it the
        # post-upgrade run says the shares could not be compared.
        if ($script:Data.Snapshot) { $script:Data.Snapshot.Shares = @() }
        return
    }
    Add-Result 'FILE_SHARES' 'FileShares' 'WARNING' ('Count=' + $shares.Count) (@($shares | ForEach-Object { $_.Name }) -join ', ') -Recommendation 'Shared folders must be reachable again right after the upgrade. Test access from a client with the share owners, and keep this list (with permissions) for the comparison afterwards.' -Source 'Get-SmbShare'
    foreach ($sh in $shares) {
        Add-RedactionLiteral ([string]$sh.Name) 'NAME'
        if ($sh.Description) { Add-RedactionLiteral ([string]$sh.Description) 'NAME' }
        $access = @()
        if (Test-CommandAvailable 'Get-SmbShareAccess') {
            try {
                $access = @(Get-SmbShareAccess -Name $sh.Name -ErrorAction Stop | ForEach-Object { [string]$_.AccountName + ': ' + [string]$_.AccessRight + $(if ([string]$_.AccessControlType -eq 'Deny') { ' (Deny)' } else { '' }) })
            } catch { Write-Swallowed $_ }
        }
        $details = @(('Path=' + $sh.Path))
        if ($sh.Description) { $details += ('Description=' + $sh.Description) }
        $details += ('Share permissions: ' + $(if ($access.Count) { $access -join '; ' } else { 'not readable' }))
        Add-Result 'FILE_SHARES' ('Share: ' + $sh.Name) 'INFO' ([string]$sh.Path) $details -Source 'Get-SmbShare, Get-SmbShareAccess'
    }
    if ($script:Data.Snapshot) { $script:Data.Snapshot.Shares = @($shares | ForEach-Object { [string]$_.Name }) }
}

function Invoke-PrintersCheck {
    # #148: what a print server holds, so it can be checked after the
    # upgrade and the driver work planned. Read-only.
    $role = (Get-FeatureState 'Print-Server') -eq $true
    $script:Data.PrintServer = $false
    $script:Data.PrintInventoryFailed = $false
    try { $inv = Get-PrinterInventory }
    catch {
        $spooler = @($script:Data.Services | Where-Object { $_.Name -eq 'Spooler' }) | Select-Object -First 1
        $startMode = ''; if ($spooler) { $startMode = [string]$spooler.StartMode }
        if ((Get-PrinterReadFailureDecision $role $startMode ($null -ne $spooler)) -eq 'Manual') {
            # Not read is not "none" (#260): the print backup must not call
            # this "not a print server", and the Post run must not compare
            # against printer lists that were never filled.
            $script:Data.PrintInventoryFailed = $true
            if ($script:Data.Snapshot) { foreach ($list in 'Printers', 'PrinterPorts', 'PrinterDrivers') { $script:Data.Snapshot.Remove($list) } }
            Add-Result 'PRINTING' 'Printers' 'MANUAL' 'Could not read the printers' $_.Exception.Message -Recommendation 'Check that the Print Spooler service runs, and list printers, ports and drivers in Print Management before the change.' -Kind 'Finding' -Source 'PrintManagement, Win32_Printer'
        } else {
            Add-Result 'PRINTING' 'PrintServer' 'OK' 'Not a print server' 'Print Server role not installed and the Print Spooler service is disabled or missing' -Source 'Win32_Service'
        }
        return
    }
    $printers = @($inv.Printers | Where-Object { $_ -and [string]$_.DriverName -notmatch $script:VirtualPrinterDrivers } | Sort-Object Name)
    $shared = @($printers | Where-Object { $_.Shared })
    if (-not $role -and $shared.Count -eq 0) {
        Add-Result 'PRINTING' 'PrintServer' 'OK' 'Not a print server' ('Print Server role not installed, shared printers=0, local printers=' + $printers.Count) -Source $inv.Source
        return
    }
    $script:Data.PrintServer = $true
    $target = Get-ReleaseDisplayName $TargetServerVersion
    Add-Result 'PRINTING' 'Printers' 'WARNING' ('Count=' + $printers.Count + ', shared=' + $shared.Count) ('Print Server role=' + $role) -Recommendation 'Keep the PrintBrm backup and this list. After the upgrade, print a test page on each shared printer and test from a client; the post-upgrade run reports printers and ports that are gone.' -Source $inv.Source
    foreach ($p in $printers) { Add-RedactionLiteral $p.Name 'NAME'; if ($p.ShareName) { Add-RedactionLiteral $p.ShareName 'NAME' } }
    foreach ($p in $printers) {
        $details = @(('Share=' + $(if ($p.Shared -and $p.ShareName) { $p.ShareName } else { '(not shared)' })), ('Published in AD=' + $p.Published))
        Add-Result 'PRINTING' ('Printer: ' + $p.Name) 'INFO' ('Driver=' + $p.DriverName + '; Port=' + $p.PortName) $details -Source $inv.Source
    }

    # Ports in use by a printer, and every LPR port.
    $usedNames = @($printers | ForEach-Object { @(([string]$_.PortName) -split ',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $ports = @($inv.Ports | Where-Object { $_ -and ($usedNames -contains [string]$_.Name -or (Get-PrinterPortKind $_.Description $_.Monitor $_.Protocol) -eq 'LPR port monitor') } | Sort-Object Name)
    foreach ($pt in $ports) { Add-RedactionLiteral $pt.Name 'NAME'; if ($pt.Address -and $pt.Address -notmatch '^[0-9.:]+$') { Add-RedactionLiteral $pt.Address 'HOST' } }
    foreach ($pt in $ports) {
        $kind = Get-PrinterPortKind $pt.Description $pt.Monitor $pt.Protocol
        $details = @()
        if ($pt.Address) { $details += ('Address=' + $pt.Address + $(if ($pt.PortNumber) { ':' + $pt.PortNumber } else { '' })) }
        if ($pt.Queue) { $details += ('Queue=' + $pt.Queue) }
        if ($pt.Monitor) { $details += ('Monitor=' + $pt.Monitor) }
        if ($kind -eq 'LPR port monitor') {
            Add-Result 'PRINTING' ('Port: ' + $pt.Name) 'WARNING' $kind $details -Recommendation 'Microsoft deprecated LPR/LPD and plans to remove it. Move the printer to a Standard TCP/IP port (RAW, or LPR protocol on the standard port) and test before the upgrade.' -Kind 'Observation' -Source 'Get-PrinterPort' -Link 'https://learn.microsoft.com/en-us/windows/whats-new/deprecated-features' -LinkTitle 'Deprecated Windows features'
        } else {
            Add-Result 'PRINTING' ('Port: ' + $pt.Name) 'INFO' $kind $details -Source 'Get-PrinterPort'
        }
    }
    if ((Get-FeatureState 'Print-LPD-Service') -eq $true) {
        Add-Result 'PRINTING' 'LPD Service' 'WARNING' 'Installed' 'UNIX and other clients can print to this server over LPD.' -Recommendation 'Microsoft deprecated LPR/LPD and plans to remove it. Find the clients that use it and move them to IPP or a Standard TCP/IP port.' -Kind 'Observation' -Source 'Get-WindowsFeature' -Link 'https://learn.microsoft.com/en-us/windows/whats-new/deprecated-features' -LinkTitle 'Deprecated Windows features'
    }

    # Drivers.
    foreach ($r in @(Get-PrinterDriverDecision $inv.Drivers $target $TargetServerVersion)) {
        if ($r.Item -eq 'PrinterDrivers' -and $r.Status -eq 'WARNING') { Add-Result 'PRINTING' $r.Item $r.Status $r.Value $r.Details -Recommendation $r.Recommendation -Source $inv.Source -Link $script:PrinterDriverDocUrl -LinkTitle 'End of servicing plan for third-party printer drivers' }
        else { Add-Result 'PRINTING' $r.Item $r.Status $r.Value $r.Details -Recommendation $r.Recommendation -Source $inv.Source }
    }

    # Port monitors and print processors.
    try {
        foreach ($r in @(Get-PrintComponentDecision (Get-PrintMonitorInventory) $target)) {
            Add-Result 'PRINTING' $r.Item $r.Status $r.Value $r.Details -Recommendation $r.Recommendation -Source 'HKLM\SYSTEM\CurrentControlSet\Control\Print'
        }
    } catch {
        Add-Result 'PRINTING' 'PrintComponents' 'MANUAL' 'Could not read the port monitors and print processors' $_.Exception.Message -Recommendation 'Check Print Management > Print Servers > Ports and the registry key HKLM\SYSTEM\CurrentControlSet\Control\Print\Monitors for monitors that are not from Microsoft.' -Kind 'Finding' -Source 'HKLM\SYSTEM\CurrentControlSet\Control\Print'
    }

    if ($script:Data.Snapshot) {
        $script:Data.Snapshot.Printers = @($printers | ForEach-Object { [string]$_.Name })
        $script:Data.Snapshot.PrinterPorts = @($ports | ForEach-Object { [string]$_.Name })
        $script:Data.Snapshot.PrinterDrivers = @($printers | ForEach-Object { [pscustomobject]@{ Printer = [string]$_.Name; Driver = [string]$_.DriverName } })
    }
}

function Invoke-IisCheck {
    $iisState = Get-FeatureState 'Web-Server'
    if ($null -eq $iisState) { Add-Result 'IIS' 'Web-Server' 'MANUAL' 'Feature state unknown: the role inventory failed' -Recommendation 'Check by hand whether IIS is installed (Get-WindowsFeature Web-Server, or the W3SVC service).' -Source 'Get-WindowsFeature'; return }
    if ($iisState -ne $true) { Add-Result 'IIS' 'Web-Server' 'OK' 'Not installed' -Source 'Get-WindowsFeature'; return }
    Add-Result 'IIS' 'Web-Server' 'WARNING' 'Installed' -Recommendation 'Immediately before the IPU, run the appcmd.exe add backup command shown (the copy in this report is from assessment time), and keep site, binding and certificate documentation.' -Source 'Get-WindowsFeature' -Command (Get-RecommendationCommand 'IisBackup').Command -CommandKind 'Change' -Link $script:DocLinks.AppCmd.Url -LinkTitle $script:DocLinks.AppCmd.Title
    if ($EnableIISConfigEvidence) {
        try {
            $dest = Join-Path (Initialize-EvidenceFolder 'IIS') ($script:SafeComputerName + '-IPU-IIS-' + (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture))
            $copy = Save-IISConfigEvidence -Destination $dest -Zip $CreatePolicyEvidenceZip
            Add-Result 'IIS' 'ConfigurationCopy' 'OK' $copy.Location @(('Files=' + ($copy.Files -join ', ')), ('applicationHost.config SHA256=' + $copy.ApplicationHostSha256)) -Recommendation 'Restore: copy the files back to %windir%\System32\inetsrv\config, or put them in a folder under inetsrv\backup and run "appcmd restore backup <folder>". See the user guide.' -Source 'inetsrv\config (copied, not changed)'
            if ($copy.SharedConfigPath) {
                Add-Result 'IIS' 'SharedConfiguration' 'WARNING' ('Enabled: ' + $copy.SharedConfigPath) 'The local files only point to the shared location.' -Recommendation 'Back up the shared configuration at that path as well, and confirm every server that uses it before the change.' -Kind 'Observation' -Source 'redirection.config'
            }
        } catch {
            Add-Result 'IIS' 'ConfigurationCopy' 'MANUAL' 'Could not copy the IIS configuration' $_.Exception.Message -Recommendation 'Back up the IIS configuration manually before the change: appcmd add backup PreIPU, or copy %windir%\System32\inetsrv\config.' -Kind 'Finding' -Source 'inetsrv\config'
        }
    } else {
        Add-Result 'IIS' 'ConfigurationCopy' 'INFO' 'Not taken (EnableIISConfigEvidence is off)' -Source 'SETTINGS'
    }
    $iisManual = 'List the sites and bindings by hand (appcmd list site, or IIS Manager) before the change.'
    if (-not (Get-Module -ListAvailable WebAdministration)) {
        Add-Result 'IIS' 'Sites' 'MANUAL' 'Sites and bindings not listed (WebAdministration module missing)' -Recommendation $iisManual -Kind 'Finding' -Source 'WebAdministration'
        return
    }
    $sites = @()
    try { Import-Module WebAdministration -ErrorAction Stop; $sites = @(Get-Website -ErrorAction Stop) }
    catch {
        Write-Swallowed $_
        Add-Result 'IIS' 'Sites' 'MANUAL' 'Sites and bindings could not be read' $_.Exception.Message -Recommendation $iisManual -Kind 'Finding' -Source 'WebAdministration'
        return
    }
    foreach ($site in $sites) {
        $bindings = @($site.Bindings.Collection | ForEach-Object { $_.protocol + ':' + $_.bindingInformation }) -join ' | '
        Add-Result 'IIS' ('Site: ' + $site.Name) 'INFO' ('State=' + $site.State) @(('Path=' + $site.PhysicalPath),('Bindings=' + $bindings)) -Source 'WebAdministration'
    }
}

function Invoke-RdsCheck {
    $rdsh = Get-FeatureState 'RDS-RD-Server'
    $rdlic = Get-FeatureState 'RDS-Licensing'
    if ($null -eq $rdsh -or $null -eq $rdlic) { Add-Result 'RDS' 'RDSRoles' 'MANUAL' 'Feature state unknown: the role inventory failed' -Recommendation 'Check by hand whether the Remote Desktop Session Host and Licensing roles are installed (Get-WindowsFeature RDS-*).' -Source 'Get-WindowsFeature'; return }
    if ($rdsh -eq $true) { Add-Result 'RDS' 'RDSessionHost' 'ACTION' 'Installed' -Recommendation ('Plan a longer IPU window, record the licensing configuration, and confirm RDS CALs are valid for ' + (Get-ReleaseDisplayName $TargetServerVersion) + ' (CALs must be the same or newer release as the server).') -Source 'Get-WindowsFeature' }
    else { Add-Result 'RDS' 'RDSessionHost' 'OK' 'Not installed' -Source 'Get-WindowsFeature' }
    if ($rdlic -eq $true) { Add-Result 'RDS' 'RDLicensingServer' 'ACTION' 'Installed' -Recommendation 'This is an RD Licensing server. Upgrading it affects every RDS host that uses it; confirm installed CALs and the order of upgrades with the RDS owner.' -Source 'Get-WindowsFeature' }
    if ($rdsh -eq $true -or $rdlic -eq $true) {
        $ts = @(Get-CimSafe 'Win32_TerminalServiceSetting' '' 'root\cimv2\TerminalServices') | Select-Object -First 1
        if ($ts) {
            $mode = @{ 2='PerDevice'; 4='PerUser'; 5='NotConfigured' }[[int]$ts.LicensingType]
            $servers = @()
            try { $servers = @((Invoke-CimMethod -InputObject $ts -MethodName GetSpecifiedLicenseServerList -ErrorAction Stop).SpecifiedLSList) } catch { Write-Swallowed $_ }
            Add-Result 'RDS' 'LicensingConfiguration' 'INFO' ('Mode=' + $mode) ('LicenseServers=' + ($servers -join ',')) -Source 'Win32_TerminalServiceSetting'
        }
    }
}

function Invoke-EolCandidatesCheck {
    # Which products with an end-of-life date are on the server (#286, ADR
    # 0003). Only reads: uninstall entries, service command lines, file version
    # resources, one registry value. A product is never run to ask its version.
    $found = @(Find-EolAppCandidate $script:EolDetection $script:Data.Apps)
    $targets = @(Get-EolServiceTarget $script:EolDetection $script:Data.Services)
    foreach ($d in @($script:EolDetection)) {
        if (-not $d.Probe) { continue }
        foreach ($pattern in @($d.Probe)) {
            $r = Resolve-EolProbePath $pattern
            foreach ($p in @($r.Paths)) { $targets += [pscustomobject]@{ Product = [string]$d.Product; Name = [string]$d.Name; Path = $p; Source = 'File probe'; Evidence = (Split-Path -Leaf $p) } }
            if ($r.Error) { $found += [pscustomobject]@{ Product = [string]$d.Product; Name = [string]$d.Name; Version = ''; Source = 'File probe'; Evidence = $pattern; Error = $r.Error } }
        }
    }
    foreach ($t in $targets) {
        $v = Get-FileVersionText $t.Path
        $found += [pscustomobject]@{ Product = $t.Product; Name = $t.Name; Version = $v.Version; Source = $t.Source; Evidence = $t.Evidence; Error = $v.Error }
    }
    $netfxError = ''
    try {
        $nd = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction Stop
        $fx = ConvertFrom-DotNetFrameworkRelease $nd.Release
        if ($fx) { $found += [pscustomobject]@{ Product = 'dotnetfx'; Name = '.NET Framework'; Version = $fx; Source = 'Registry'; Evidence = 'NDP\v4\Full Release' } }
    } catch { if (-not (Test-NotFoundError $_)) { $netfxError = $_.Exception.Message } }

    $script:Data.EolCandidates = @(Merge-EolCandidate $found)
    foreach ($c in $script:Data.EolCandidates) {
        $name = @($script:EolDetection | Where-Object { $_.Product -eq $c.Product } | ForEach-Object { $_.Name })[0]
        if (-not $name) { $name = $(if ($c.Product -eq 'dotnetfx') { '.NET Framework' } else { $c.Product }) }
        Add-Result 'APPLICATIONS' ('EOL candidate: ' + $name) 'INFO' $c.Version ($c.Source + ': ' + $c.Evidence) -Kind 'Observation' -Source 'Uninstall registry, service files, file versions'
    }
    # A product seen but without a version is a MANUAL finding, not silence.
    $have = @{}; foreach ($c in $script:Data.EolCandidates) { $have[$c.Product] = $true }
    $reported = @{}
    foreach ($f in @($found | Where-Object { -not $_.Version })) {
        if ($have.ContainsKey($f.Product) -or $reported.ContainsKey($f.Product)) { continue }
        $reported[$f.Product] = $true
        $why = 'The version could not be read.'
        if ($f.PSObject.Properties['Error'] -and $f.Error) { $why = [string]$f.Error }
        Add-Result 'APPLICATIONS' ('EOL detection: ' + $f.Name) 'MANUAL' ($f.Name + ' found, version not known') ($f.Source + ': ' + $f.Evidence + '. ' + $why) -Recommendation ('Read the version of ' + $f.Name + ' by hand (its file properties or its own documentation) and check its end-of-life date. The assessment never runs a product to ask.') -Kind 'Finding' -Source $f.Source
    }
    if ($netfxError) {
        Add-Result 'APPLICATIONS' 'EOL detection: .NET Framework' 'MANUAL' '.NET Framework version could not be read' $netfxError -Recommendation 'Check the .NET Framework version by hand (Release value under HKLM\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full).' -Kind 'Finding' -Source 'Registry'
    }
}

function Invoke-EolSnapshotCheck {
    $scriptFolder = ''
    if ($script:ScriptFolder) { $scriptFolder = $script:ScriptFolder }
    $searched = @(Get-EolSnapshotSearchPath $EolSnapshotPath $scriptFolder $ReportDirectory)
    $found = ''; $asOf = ''; $readError = ''; $snap = $null
    foreach ($candidate in $searched) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $found = $candidate; break }
    }
    if ($found) {
        try {
            $snap = Get-Content -LiteralPath $found -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $asOf = $snap.asOf
            if ($asOf -is [datetime]) { $asOf = $asOf.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
            $asOf = [string]$asOf
        } catch { $readError = $_.Exception.Message }
    }
    $today = Get-Date
    $d = Get-EolSnapshotDecision $searched $found $asOf $readError ([bool]$EolSnapshotPath) $today
    Add-Result 'APPLICATIONS' 'EOL snapshot' $d.Status $d.Value $d.Details -Recommendation $d.Recommendation -Kind $d.Kind -Source 'eol-snapshot.json'
    # With a readable snapshot, every product the eolcandidates check found gets a verdict (#275).
    if (-not $found -or $readError -or -not $snap) { return }
    foreach ($c in @($script:Data.EolCandidates)) {
        $v = Get-EolCandidateVerdict $c $snap $today
        $recommendation = Get-EolRecommendation $v
        $kind = Get-EolResultKind $v
        Add-Result 'APPLICATIONS' ('EOL: ' + $v.Name + ' ' + $c.Version) $v.Status $v.Text ($c.Source + ': ' + $c.Evidence) -Recommendation $recommendation -Kind $kind -Source 'eol-snapshot.json'
    }
}

function Invoke-PrintBackupCheck {
    # #148: PrintBrm -B exports printers, ports, drivers and queues into one
    # file. It only reads the spooler configuration. The file is not redacted
    # and is never part of the report.
    if ($AssessmentMode -eq 'Post') { $script:CurrentCheckMessage = 'Not applicable: not needed after the upgrade'; $script:CurrentCheckOutcome = 'Skipped'; return }
    $cmd = Get-PrintBackupCommand
    if ($script:Data['PrintInventoryFailed']) {
        Add-Result 'PRINTING' 'PrintBackup' 'MANUAL' 'Not taken: the printers could not be read, so it is not known whether this is a print server' -Recommendation 'If this server shares printers, export the print configuration before the change, to a drive with enough free space, and keep the file off the server.' -Kind 'Finding' -Source 'Printer inventory' -Command $cmd -CommandKind 'Check'
        return
    }
    if (-not $script:Data.PrintServer) { $script:CurrentCheckMessage = 'Not applicable: not a print server'; $script:CurrentCheckOutcome = 'Skipped'; return }
    if (-not $EnablePrintBackup) {
        Add-Result 'PRINTING' 'PrintBackup' 'MANUAL' 'Not taken (EnablePrintBackup is off)' -Recommendation 'Export the print configuration before the change, to a drive with enough free space, and keep the file off the server.' -Kind 'Finding' -Source 'SETTINGS' -Command $cmd -CommandKind 'Check'
        return
    }
    $brm = Join-Path $env:windir 'System32\spool\tools\PrintBrm.exe'
    if (-not (Test-Path -LiteralPath $brm -PathType Leaf)) {
        Add-Result 'PRINTING' 'PrintBackup' 'MANUAL' 'PrintBrm.exe not found' $brm -Recommendation 'Export the printers with Print Management (Export printers to a file) before the change, and keep the file off the server.' -Kind 'Finding' -Source 'PrintBrm.exe'
        return
    }
    # The export and PrintBrm's staging copy both go to the evidence folder
    # (#260), so one free-space check covers them. A network path has no
    # Win32_LogicalDisk row: the export still runs, and the row says the
    # space was not checked.
    $where = Get-FreeSpaceRoot $EvidenceRoot
    $root = $where.Root
    if ($where.Kind -eq 'Drive') {
        $disk = @(Get-CimRequired 'Win32_LogicalDisk' ("DeviceID='" + $root + "'")) | Select-Object -First 1
        if (-not $disk -or $null -eq $disk.FreeSpace) { throw ('Could not read the free space of ' + $root) }
        $space = Get-PrintBackupSpaceDecision (Get-PrintDriverStoreSize) ([long]$disk.FreeSpace)
    } else {
        $estimate = [math]::Round(([double](Get-PrintDriverStoreSize) / 1GB), 2)
        $space = [pscustomobject]@{ Proceed = $true; Text = ('Estimate ' + $estimate + ' GB (spool\drivers); the free space of ' + $root + ' was not checked (not a local drive)') }
    }
    if (-not $space.Proceed) {
        Add-Result 'PRINTING' 'PrintBackup' 'MANUAL' ('Skipped: not enough free space on ' + $root) $space.Text -Recommendation 'Run the export to a drive or share with enough free space before the change, and keep the file off the server.' -Kind 'Finding' -Source 'spool\drivers, Win32_LogicalDisk' -Command $cmd -CommandKind 'Check'
        return
    }
    $timeout = [math]::Min($PrintBackupTimeoutMinutes * 60, $script:SlowSecondsLeft)
    $dest = Join-Path (Initialize-EvidenceFolder 'Printers') ($script:SafeComputerName + '-IPU-Print-' + (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture))
    $null = Initialize-OutputFolder $dest
    $file = Join-Path $dest ($script:SafeComputerName + '-printers.printerExport')
    # PrintBrm stages the driver packages in %TEMP% before it writes the file.
    # Give it a folder of this run (#260): the space check above covers it,
    # and it is removed afterwards whatever happens, also after a timeout.
    $staging = Join-Path $dest 'staging'
    $null = Initialize-OutputFolder $staging
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-NativeCapture $brm @('-B', '-F', $file) $timeout @{ TEMP = $staging; TMP = $staging }
    $sw.Stop()
    $duration = 'Duration=' + (Format-Duration $sw.Elapsed)
    # SilentlyContinue: this run's own staging folder; when PrintBrm still holds it, the row below names it.
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
    $stagingLeft = ''; if (Test-Path -LiteralPath $staging) { $stagingLeft = 'Staging folder could not be removed, delete it by hand: ' + $staging }
    if ($r.TimedOut) {
        # A cut-off export is not a backup; remove this run's partial file.
        # SilentlyContinue: this run's own partial file; a file that stays is harmless and sits in the named folder.
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
        Add-Result 'PRINTING' 'PrintBackup' 'MANUAL' ('Stopped after ' + [math]::Round($timeout / 60) + ' minutes') @(@($duration, $space.Text, (Get-StopFailureText $r.StillRunning), $stagingLeft) | Where-Object { $_ }) -Recommendation 'Run the export by hand outside the SA job, before the change, and keep the file off the server.' -Kind 'Finding' -Source 'PrintBrm.exe -B' -Command $cmd -CommandKind 'Check'
        $script:CurrentCheckOutcome = 'TimedOut'; return
    }
    if ($r.Error) { throw $r.Error }
    if ($r.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $file -PathType Leaf)) {
        Add-Result 'PRINTING' 'PrintBackup' 'MANUAL' ('PrintBrm failed (exit code ' + $r.ExitCode + ')') @(@($duration, (@($r.Lines | Select-Object -Last 3) -join ' | '), $stagingLeft) | Where-Object { $_ }) -Recommendation 'Read the PrintBrm output and the PrintBrm event log (Applications and Services Logs > Microsoft > Windows > PrintBRM), then export by hand before the change.' -Kind 'Finding' -Source 'PrintBrm.exe -B' -Command $cmd -CommandKind 'Check'
        return
    }
    $size = [math]::Round(([double](Get-Item -LiteralPath $file).Length / 1MB), 1)
    Add-Result 'PRINTING' 'PrintBackup' 'OK' $file @(@(('SizeMB=' + $size), $duration, $space.Text, $stagingLeft) | Where-Object { $_ }) -Recommendation 'Copy the file off the server before the change: a backup on C: does not survive a failed upgrade that needs a rebuild. It holds the full print configuration and is not redacted. Restore: PrintBrm -R -F <file> (see the user guide).' -Source 'PrintBrm.exe -B (reads the spooler configuration)'
}
# Chapter: Hardware and virtualization (docs/checks.md).
# Each check is one function; Register-AssessmentCheck (50-checks.ps1) lists them in run order.

function Invoke-PlatformCheck {
    $cs = $script:Data.CS; $bios = $script:Data.BIOS
    $platform = $script:Data.Platform
    if ($platform.Type -eq 'Virtual') {
        Add-Result 'PLATFORM' 'PhysicalOrVirtual' 'OK' ('Virtual (' + $platform.Hypervisor + ')') @(('Manufacturer=' + $cs.Manufacturer),('Model=' + $cs.Model)) -Source 'Win32_ComputerSystem'
        if ($platform.Hypervisor -match 'AWS|Google|Azure') {
            Add-Result 'PLATFORM' 'CloudProvider' 'MANUAL' $platform.Hypervisor -Recommendation 'Microsoft defers cloud IPU support to the provider. Follow the provider''s documented in-place upgrade procedure and licensing rules.' -Source 'Platform classification'
        }
        return
    }
    if ($platform.Type -eq 'Unknown') {
        Add-Result 'PLATFORM' 'PhysicalOrVirtual' 'MANUAL' 'Could not be determined' -Recommendation 'Confirm the platform manually.' -Source 'Win32_ComputerSystem'
        return
    }
    Add-Result 'PLATFORM' 'PhysicalOrVirtual' 'MANUAL' 'Physical' @(('Manufacturer=' + $cs.Manufacturer),('Model=' + $cs.Model)) -Recommendation ('Validate model, firmware, storage controller and NIC driver support for ' + (Get-ReleaseDisplayName $TargetServerVersion) + ' with the OEM, and confirm a bare-metal recovery path.') -Source 'Local inventory cannot prove OEM certification'

    $product = @(Get-CimSafe 'Win32_ComputerSystemProduct') | Select-Object -First 1
    $board = @(Get-CimSafe 'Win32_BaseBoard') | Select-Object -First 1
    Add-Result 'HARDWARE' 'SystemIdentification' 'INFO' ('Model=' + $cs.Model) @(('SerialOrServiceTag=' + $bios.SerialNumber),('SKU=' + $cs.SystemSKUNumber),('Product=' + $product.Name + ' ' + $product.Version)) -Source 'Win32_ComputerSystem, Win32_BIOS'
    if ($board) { Add-Result 'HARDWARE' 'BaseBoard' 'INFO' ('Manufacturer=' + $board.Manufacturer) @(('Product=' + $board.Product),('Version=' + $board.Version)) -Source 'Win32_BaseBoard' }
    if ($bios) {
        $biosDate = [string]$bios.ReleaseDate
        $releaseDate = ConvertTo-DateTimeValue $bios.ReleaseDate
        if ($releaseDate) { $biosDate = $releaseDate.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
        Add-Result 'HARDWARE' 'BIOS' 'INFO' ('Version=' + $bios.SMBIOSBIOSVersion) @(('Manufacturer=' + $bios.Manufacturer),('ReleaseDate=' + $biosDate)) -Source 'Win32_BIOS'
    }
    $fw = Get-FirmwareMode
    Add-Result 'HARDWARE' 'FirmwareMode' 'INFO' $fw.Text -Source $fw.Source
    $i = 0
    foreach ($cpu in $script:Data.CPU) { $i++; Add-Result 'HARDWARE' ('CPU-' + $i) 'INFO' $cpu.Name @(('Cores=' + $cpu.NumberOfCores),('Logical=' + $cpu.NumberOfLogicalProcessors)) -Source 'Win32_Processor' }

    # One read of the slow driver provider, shared with the drivers check (#258).
    if (-not $script:Data.ContainsKey('PnpDrivers')) { $script:Data.PnpDrivers = Read-PnpSignedDriver }
    $allDrivers = @($script:Data.PnpDrivers.Items)
    if ($script:Data.PnpDrivers.Error) {
        Add-Result 'HARDWARE' 'DeviceDriverList' 'MANUAL' 'The device driver list could not be read' $script:Data.PnpDrivers.Error -Recommendation 'The network and storage controller drivers are not shown below. List them by hand (driverquery /v, or Device Manager) before the change.' -Source 'Win32_PnPSignedDriver'
    }
    $netDrivers = @($allDrivers | Where-Object { $_.DeviceClass -eq 'NET' })
    foreach ($nic in @(Get-CimSafe 'Win32_NetworkAdapter' | Where-Object { $_.PhysicalAdapter -eq $true })) {
        $drv = @($netDrivers | Where-Object { $_.DeviceID -eq $nic.PNPDeviceID }) | Select-Object -First 1
        $drvText = 'Driver not correlated'
        if ($drv) { $drvText = 'Provider=' + $drv.DriverProviderName + ', Version=' + $drv.DriverVersion + ', Date=' + $drv.DriverDate }
        Add-Result 'HARDWARE' ('NIC: ' + $nic.Name) 'INFO' ('MAC=' + $nic.MACAddress) $drvText -Source 'Win32_NetworkAdapter, Win32_PnPSignedDriver'
    }
    $storageDrivers = @($allDrivers | Where-Object { $_.DeviceClass -eq 'SCSIAdapter' -or $_.DeviceClass -eq 'HDC' })
    foreach ($drv in @($storageDrivers | Sort-Object DeviceName,DriverVersion -Unique)) {
        Add-Result 'HARDWARE' ('Storage controller: ' + $drv.DeviceName) 'INFO' ('Provider=' + $drv.DriverProviderName) @(('Version=' + $drv.DriverVersion),('Date=' + $drv.DriverDate)) -Source 'Win32_PnPSignedDriver'
    }
}

function Invoke-PerformanceCheck {
    $cs = $script:Data.CS
    $logical = [int]$cs.NumberOfLogicalProcessors
    if ($logical -le 1) { Add-Result 'PERFORMANCE' 'LogicalProcessors' 'ACTION' $logical -Recommendation 'Add CPU before IPU; setup on a single logical CPU is very slow.' -Source 'Win32_ComputerSystem' }
    elseif ($logical -eq 2) { Add-Result 'PERFORMANCE' 'LogicalProcessors' 'WARNING' $logical -Recommendation 'Setup will be noticeably slower on 2 logical CPUs; consider adding CPU temporarily for the change window.' -Source 'Win32_ComputerSystem' }
    else { Add-Result 'PERFORMANCE' 'LogicalProcessors' 'OK' $logical -Source 'Win32_ComputerSystem' }
    $ramGB = [math]::Round(([double]$cs.TotalPhysicalMemory / 1GB),2)
    if ($ramGB -lt $MinimumMemoryGB) { Add-Result 'PERFORMANCE' 'MemoryGB' 'WARNING' (Format-Number $ramGB) -Recommendation ('Below the project threshold of ' + $MinimumMemoryGB + ' GB; consider adding memory before IPU.') -Source 'Win32_ComputerSystem' }
    else { Add-Result 'PERFORMANCE' 'MemoryGB' 'OK' (Format-Number $ramGB) -Source 'Win32_ComputerSystem' }
}

function Invoke-VmwareCheck {
    if ($script:Data.Platform.Hypervisor -ne 'VMware') {
        Add-Result 'VMWARE' 'Applicability' 'INFO' ('Not a VMware VM (' + $script:Data.Platform.Type + ')') -Source 'Platform classification'
        return
    }
    $tools = @($script:Data.Apps | Where-Object { $_.Name -eq 'VMware Tools' }) | Select-Object -First 1
    $version = ''
    if ($tools) { $version = [string]$tools.Version }
    else {
        $exe = Join-Path $env:ProgramFiles 'VMware\VMware Tools\vmtoolsd.exe'
        if (Test-Path -LiteralPath $exe) { $version = [string](Get-Item -LiteralPath $exe).VersionInfo.ProductVersion }
    }
    $decision = Get-VMwareToolsDecision $version $TargetServerVersion
    $toolsSvc = @($script:Data.Services | Where-Object { $_.Name -eq 'VMTools' }) | Select-Object -First 1
    $svcText = 'VMTools service not found'
    if ($toolsSvc) { $svcText = 'VMTools service ' + $toolsSvc.State + ', ' + $toolsSvc.StartMode }
    # How far behind the newest release (#279). It can raise an OK to a WARNING
    # (far behind) or MANUAL (not in the list); it never lowers a finding.
    $age = Get-VMwareToolsAgeDecision $version ([string]$script:FactSources.VMwareToolsReleases.Verified)
    $toolsStatus = $decision.Status; $toolsAdvice = $decision.Text; $toolsDetails = @($svcText)
    if ($age.Text) { $toolsDetails += $age.Text }
    if ($decision.Status -eq 'OK' -and ($age.Status -eq 'WARNING' -or $age.Status -eq 'MANUAL')) {
        $toolsStatus = $age.Status
        if ($age.Status -eq 'WARNING') { $toolsAdvice = 'VMware Tools is far behind the newest release. Update it before IPU: old VMware drivers (PVSCSI, VMXNET3) are a common cause of a rollback. ' + $decision.Text }
    }
    Add-Result 'VMWARE' 'VMwareTools' $toolsStatus ('Version=' + $version) $toolsDetails -Recommendation $toolsAdvice -Source 'Uninstall registry / vmtoolsd.exe; Broadcom KB 304809 (release dates)'

    $fw = Get-FirmwareMode
    $firmware = 'Not determined'; if ($fw.Mode -eq 'UEFI') { $firmware = 'EFI' } elseif ($fw.Mode -eq 'BIOS') { $firmware = 'BIOS' }
    Add-Result 'VMWARE' 'VMFirmware' 'INFO' $firmware @(('BIOS version=' + $script:Data.BIOS.SMBIOSBIOSVersion), ('Detected=' + $fw.Text)) -Recommendation 'BIOS-firmware VMs upgrade in place; Secure Boot and vTPM need EFI firmware.' -Source ($fw.Source + ', Win32_BIOS')

    foreach ($drv in @($script:Data.KernelDrivers | Where-Object { $_.Name -match '^(pvscsi|vmxnet3|vmxnet3ndis6|vsepflt|vnetflt|vnetWFP|vmci|vsock|vm3dmp|vmmemctl|vmhgfs|vmrawdsk|vmusbmouse|vmmouse|glxgi)' } | Sort-Object Name)) {
        $fileVersion = ''
        $path = ([string]$drv.PathName -replace '^\\\?\?\\','' -replace '^\\SystemRoot', $env:windir -replace '^(?i)system32', (Join-Path $env:windir 'System32'))
        try { if ($path -and (Test-Path -LiteralPath $path)) { $fileVersion = (Get-Item -LiteralPath $path).VersionInfo.FileVersion } } catch { Write-Swallowed $_ }
        Add-Result 'VMWARE' ('Driver: ' + $drv.Name) 'INFO' $drv.DisplayName ('FileVersion=' + $fileVersion) -Source 'Win32_SystemDriver'
    }

    $hostText = 'Confirm the ESXi host version supports ' + (Get-ReleaseDisplayName $TargetServerVersion) + ' guests (VMware Compatibility Guide).'
    if ($TargetServerVersion -eq '2025') { $hostText = 'Windows Server 2025 is certified on vSphere 7.0 U3 and 8.0.x. Confirm the host (and any vMotion/DRS target) runs one of these.' }
    # The ESXi version is not read from the guest (#279): it stays a question
    # for the virtualization team, with the host's own support status.
    $hostText += ' Ask the virtualization team which ESXi version hosts this VM, and whether that version is itself still supported.'
    Add-Result 'CHECKLIST' 'VMware host version' 'MANUAL' 'Not visible from inside the guest' '' -Recommendation $hostText -Kind 'Checklist'
    Add-Result 'CHECKLIST' 'VMware guest OS setting' 'MANUAL' 'After the upgrade' '' -Recommendation ('After IPU, power off the VM and change its Guest OS version to Microsoft Windows Server ' + $TargetServerVersion + ' (64-bit), as Broadcom''s IPU KB 374927 instructs.') -Kind 'Checklist'
    Add-Result 'VMWARE' 'BroadcomGuidance' 'INFO' 'Broadcom KB 374927' 'Broadcom recommends a new VM with a clean install over an in-place upgrade of the guest OS.' -Recommendation 'Company decision; listed so the choice to do an IPU is made knowingly.' -Kind 'Observation' -Source 'knowledge.broadcom.com/external/article/374927'
}

function Invoke-DriversCheck {
    $unsigned = @()
    $pnp = @(); $pnpError = ''
    # One read of the slow driver provider, shared with the platform check (#258).
    if (-not $script:Data.ContainsKey('PnpDrivers')) { $script:Data.PnpDrivers = Read-PnpSignedDriver }
    $pnpError = [string]$script:Data.PnpDrivers.Error
    if (-not $pnpError) { $pnp = @($script:Data.PnpDrivers.Items | Where-Object { $_.DeviceName -and $_.DriverProviderName -and $_.DriverProviderName -notmatch '^Microsoft' }) }
    else {
        Add-Result 'DRIVERS' 'DeviceDrivers' 'MANUAL' 'The device driver list could not be read' $pnpError -Recommendation 'List the third-party drivers by hand (driverquery /v, or Device Manager) before the change; old drivers are the most common cause of IPU rollback.' -Kind 'Finding' -Source 'Win32_PnPSignedDriver'
    }
    foreach ($d in @($pnp | Sort-Object DeviceName,DriverVersion -Unique)) {
        $date = [string]$d.DriverDate
        $driverDate = ConvertTo-DateTimeValue $d.DriverDate
        if ($driverDate) { $date = $driverDate.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
        Add-Result 'DRIVERS' ('Device: ' + $d.DeviceName) 'INFO' ('Provider=' + $d.DriverProviderName) @(('Version=' + $d.DriverVersion),('Date=' + $date),('Class=' + $d.DeviceClass),('Signed=' + $d.IsSigned)) -Source 'Win32_PnPSignedDriver'
        if ($d.IsSigned -eq $false) { $unsigned += $d.DeviceName }
    }
    $kernelCount = 0
    foreach ($drv in @($script:Data.KernelDrivers | Sort-Object Name)) {
        $path = ([string]$drv.PathName -replace '^\\\?\?\\','' -replace '^\\SystemRoot', $env:windir -replace '^(?i)system32', (Join-Path $env:windir 'System32'))
        if (-not $path -or -not (Test-Path -LiteralPath $path)) { continue }
        $info = $null
        try { $info = (Get-Item -LiteralPath $path).VersionInfo } catch { Write-Swallowed $_; continue }
        if ($info.CompanyName -and $info.CompanyName -notmatch 'Microsoft') {
            $kernelCount++
            Add-Result 'DRIVERS' ('Kernel driver: ' + $drv.Name) 'INFO' ('Company=' + $info.CompanyName) @(('FileVersion=' + $info.FileVersion),('Path=' + $path)) -Source 'Win32_SystemDriver'
        }
    }
    $devicesText = 'NonMicrosoftDevices=' + @($pnp | Sort-Object DeviceName -Unique).Count
    if ($pnpError) { $devicesText = 'NonMicrosoftDevices=unknown' }
    Add-Result 'DRIVERS' 'Summary' 'INFO' ($devicesText + ', NonMicrosoftKernelDrivers=' + $kernelCount) -Recommendation 'Old third-party drivers are the most common cause of IPU rollback (0xC1900101). Update them, especially storage, network and security drivers, before IPU.' -Source 'Win32_PnPSignedDriver, Win32_SystemDriver'
    if ($unsigned.Count -gt 0) {
        Add-Result 'DRIVERS' 'UnsignedDrivers' 'WARNING' ('Count=' + $unsigned.Count) ($unsigned -join ', ') -Recommendation 'Unsigned drivers may not load after the upgrade. Replace them with signed versions before IPU.' -Source 'Win32_PnPSignedDriver'
    }
}
# Chapter: Storage, clustering and network (docs/checks.md).
# Each check is one function; Register-AssessmentCheck (50-checks.ps1) lists them in run order.

function Invoke-ClusterCheck {
    $clusSvcPresent = @($script:Data.Services | Where-Object { $_.Name -eq 'ClusSvc' -and $_.StartMode -ne 'Disabled' }).Count -gt 0
    $feature = Resolve-ClusterFeatureState (Get-FeatureState 'Failover-Clustering') $clusSvcPresent ([bool](Test-Path 'HKLM:\Cluster'))
    if ($null -eq $feature) { Add-Result 'CLUSTER' 'FailoverClustering' 'MANUAL' 'Feature state unknown: the role inventory failed' -Recommendation 'Confirm by hand whether this server is a cluster node (Get-Cluster, the Cluster service) before planning an IPU.' -Source 'Get-WindowsFeature'; return }
    if ($feature -ne $true) { Add-Result 'CLUSTER' 'FailoverClustering' 'OK' 'Feature not installed' -Source 'Get-WindowsFeature'; return }
    if (-not (Test-CommandAvailable 'Get-Cluster')) {
        Add-Result 'CLUSTER' 'FailoverClustering' 'ACTION' 'Feature installed; cluster cmdlets unavailable' -Recommendation 'Confirm cluster membership before planning an IPU.' -Source 'Get-WindowsFeature'
        return
    }
    $cluster = $null
    try { $cluster = Get-Cluster -ErrorAction Stop } catch { Write-Swallowed $_ }
    if (-not $cluster) {
        Add-Result 'CLUSTER' 'FailoverClustering' 'WARNING' 'Feature installed but no cluster membership found' -Recommendation 'Remove the feature if unused, or confirm the node is not part of a cluster.' -Source 'Get-Cluster'
        return
    }
    # Reported as SPECIAL with its own plan (#152); names are site data.
    Add-RedactionLiteral ([string]$cluster.Name) 'HOST'
    Add-Result 'CLUSTER' 'ClusterMembership' 'INFO' ('Cluster=' + $cluster.Name) -Recommendation 'Cluster node: not a standard in-place upgrade - see the SPECIAL section.' -Source 'Get-Cluster'
    # The details are optional, but one that cannot be read is named, never
    # left out silently (#306).
    $unread = @()
    try { foreach ($n in @(Get-ClusterNode -ErrorAction Stop)) { Add-RedactionLiteral ([string]$n.Name) 'HOST'; Add-Result 'CLUSTER' ('Node: ' + $n.Name) 'INFO' ('State=' + $n.State) -Source 'Get-ClusterNode' } } catch { $unread += ('nodes: ' + $_.Exception.Message) }
    try { foreach ($g in @(Get-ClusterGroup -ErrorAction Stop | Sort-Object Name)) { Add-Result 'CLUSTER' ('Group: ' + $g.Name) 'INFO' ('State=' + $g.State) ('Owner=' + $g.OwnerNode) -Source 'Get-ClusterGroup' } } catch { $unread += ('roles: ' + $_.Exception.Message) }
    try { $q = Get-ClusterQuorum -ErrorAction Stop; if ($q) { Add-Result 'CLUSTER' 'Quorum' 'INFO' ('Type=' + $q.QuorumType) ('Resource=' + $q.QuorumResource) -Source 'Get-ClusterQuorum' } } catch { $unread += ('quorum: ' + $_.Exception.Message) }
    try { foreach ($csv in @(Get-ClusterSharedVolume -ErrorAction Stop)) { Add-Result 'CLUSTER' ('CSV: ' + $csv.Name) 'INFO' ('State=' + $csv.State) ('Owner=' + $csv.OwnerNode) -Source 'Get-ClusterSharedVolume' } } catch { $unread += ('shared volumes: ' + $_.Exception.Message) }
    try { foreach ($r in @(Get-ClusterResource -ErrorAction Stop | Where-Object { [string]$_.ResourceType -eq 'Physical Disk' })) { Add-Result 'CLUSTER' ('Disk: ' + $r.Name) 'INFO' ('State=' + $r.State) ('Group=' + $r.OwnerGroup) -Source 'Get-ClusterResource' } } catch { $unread += ('disks: ' + $_.Exception.Message) }
    if ($unread.Count -gt 0) {
        Add-Result 'CLUSTER' 'ClusterDetails' 'MANUAL' ('Not readable: ' + $unread.Count + ' of 5 detail lists') $unread -Recommendation 'Read the nodes, roles, quorum and storage in Failover Cluster Manager before planning; the SPECIAL plan depends on them.' -Source 'Failover Clustering cmdlets'
    }
}

function Invoke-SpecialCheck {
    # #152: a cluster node or a domain controller is not a standard IPU. The
    # main flow has decided the kind after the baseline; this check writes
    # the SPECIAL row and what the report tells the project and the customer.
    $kind = [string]$script:Data.SpecialKind
    if (-not $kind) { return }
    if ($kind -eq 'Undecided') {
        Add-Result 'SPECIAL' 'ClusterMembership' 'MANUAL' 'Cluster membership could not be decided' 'The Failover Clustering feature is installed, but the cluster service and the cluster registry key disagree.' -Recommendation 'Check in Failover Cluster Manager whether this server is a cluster node. A cluster node is not a standard in-place upgrade.' -Source 'Get-WindowsFeature, Win32_Service, HKLM:\Cluster'
        return
    }
    $content = Get-SpecialServerContent $kind ([string]$script:Data.SourceRelease) $TargetServerVersion
    $facts = Get-SpecialServerFact $kind
    $content | Add-Member -NotePropertyName Facts -NotePropertyValue @($facts) -Force
    $script:Data.Special = $content
    $first = @($content.Options | Where-Object { $_.Url }) | Select-Object -First 1
    Add-Result 'SPECIAL' $content.Title 'SPECIAL' 'Not a standard in-place upgrade: expensive and risky' @($facts) -Recommendation 'Separate plan needed. Tell the project and the customer. See the SPECIAL section for the risks and the options.' -Source 'Domain role, cluster' -Link $first.Url -LinkTitle $first.Title
}

function Invoke-StorageCheck {
    # The system drive, not a fixed C: (#258). The row names (CFreeSpace,
    # PartitionAfterC) stay, so results from different versions compare.
    $sys = Get-SystemDrive
    $c = @(Get-CimRequired 'Win32_LogicalDisk' ("DeviceID='" + $sys + "'")) | Select-Object -First 1
    $sizeGB = [math]::Round(([double]$c.Size / 1GB),2)
    $freeGB = [math]::Round(([double]$c.FreeSpace / 1GB),2)
    $script:Data.CSummary = 'Size ' + (Format-Number $sizeGB) + ' GB, free ' + (Format-Number $freeGB) + ' GB'
    if ($sys -ne 'C:') { $script:Data.CSummary += ' (system drive ' + $sys + ')' }
    # For the Summary (#448). Replaced below once the layout has been read.
    $script:Data.CExtension = Get-CExtensionSummary $sys @() '' $false
    if ($freeGB -lt $MinimumCFreeGB) {
        $needed = [math]::Ceiling(($MinimumCFreeGB - $freeGB) / $ExtendBlockGB) * $ExtendBlockGB
        Add-Result 'STORAGE' 'CFreeSpace' 'ACTION' $script:Data.CSummary ('RequiredExpansionGB=' + $needed) -Recommendation ('Extend ' + $sys + ' by at least ' + $needed + ' GB to reach the ' + $MinimumCFreeGB + ' GB free-space target.') -Source 'Win32_LogicalDisk' -Command (Get-RecommendationCommand 'CFreeSpace').Command -CommandKind 'Check'
    } else {
        Add-Result 'STORAGE' 'CFreeSpace' 'OK' $script:Data.CSummary -Source 'Win32_LogicalDisk'
    }

    # Data volumes (#443): drive letters and mount points other than the
    # system drive. A failed query stops the check (not completed), so a
    # missing list never reads as "no volume is low".
    $dataVolumes = @(Get-DataVolumeDecision (Get-CimRequired 'Win32_Volume' 'DriveType=3') $sys $DataVolumeMinFreePercent)
    $script:Data.DataVolumeSummary = (Get-DataVolumeSummary $dataVolumes $DataVolumeMinFreePercent $script:NumberCulture).Text
    foreach ($dv in $dataVolumes) {
        $item = 'DataVolume ' + $dv.Name
        $about = @(); if ($dv.Label) { $about += ('Label=' + $dv.Label) }; if ($dv.FileSystem) { $about += ('FileSystem=' + $dv.FileSystem) }
        if ($dv.Kind -eq 'Unknown') {
            Add-Result 'STORAGE' $item 'MANUAL' 'Size or free space could not be read' $about -Recommendation ('Check the free space of ' + $dv.Name + ' by hand. A volume that is nearly full cannot be extended while the fallback snapshot of the upgrade exists.') -Kind 'Finding' -Source 'Win32_Volume'
            continue
        }
        $value = 'Size ' + (Format-Number $dv.SizeGB) + ' GB, free ' + (Format-Number $dv.FreeGB) + ' GB (' + (Format-Number $dv.FreePercent 1) + ' %)'
        if ($dv.Kind -eq 'Low') {
            Add-Result 'STORAGE' $item 'WARNING' $value ($about + @(('ExtendGB=' + $dv.ExtendGB), ('Threshold=' + $DataVolumeMinFreePercent + ' % free'))) -Recommendation ('Less than ' + $DataVolumeMinFreePercent + ' % free. On a virtual machine a disk cannot be extended while a snapshot exists, and the fallback snapshot of the upgrade stays during the change and often for days after it, until the upgrade is approved. If ' + $dv.Name + ' needs more space, extend it before the snapshot is taken (about ' + $dv.ExtendGB + ' GB reaches ' + $DataVolumeMinFreePercent + ' % free). If another team owns the volume (database, application), tell them now.') -Source 'Win32_Volume'
        } else {
            Add-Result 'STORAGE' $item 'OK' $value $about -Source 'Win32_Volume'
        }
    }

    if (-not (Test-CommandAvailable 'Get-Disk')) {
        foreach ($d in @(Get-CimSafe 'Win32_DiskDrive' | Sort-Object Index)) { Add-Result 'STORAGE' ('Disk' + $d.Index) 'INFO' ('SizeGB=' + (Format-Number ($d.Size/1GB))) ('Model=' + $d.Model) -Source 'Win32_DiskDrive' }
        return
    }
    $cp = Get-Partition -DriveLetter $sys.Substring(0, 1)
    $after = @(Get-Partition -DiskNumber $cp.DiskNumber | Where-Object { $_.Offset -gt $cp.Offset } | Sort-Object Offset)
    if ($after.Count -gt 0) {
        $desc = @($after | ForEach-Object { 'P' + $_.PartitionNumber + ':' + [math]::Round($_.Size/1MB) + 'MB:' + $_.Type })
        Add-Result 'STORAGE' 'PartitionAfterC' 'WARNING' 'Yes' $desc -Recommendation 'A partition after C: (often WinRE) blocks simple extension of C:. Plan the layout change before the window if C: needs to grow.' -Source 'Get-Partition'
    } else {
        Add-Result 'STORAGE' 'PartitionAfterC' 'OK' 'No' -Source 'Get-Partition'
    }
    # Recovery partition layout (#161): reagentc /info is read-only.
    $winRe = $null
    $ra = Invoke-NativeCapture (Join-Path $env:windir 'System32\reagentc.exe') @('/info') 60
    if ($ra.TimedOut -or $ra.Error -or ($null -ne $ra.ExitCode -and [int]$ra.ExitCode -ne 0)) {
        Add-Result 'STORAGE' 'WinREStatus' 'MANUAL' 'reagentc /info failed' ([string]$ra.Error + ' ExitCode=' + $ra.ExitCode) -Recommendation 'Run "reagentc /info" as administrator to see where WinRE is before changing partitions.' -Kind 'Finding' -Source 'reagentc /info'
    } else {
        $winRe = ConvertFrom-ReagentcInfo $ra.Output (Read-ReAgentXml)
        if ($null -eq $winRe.Partition -and $null -eq $winRe.Enabled) {
            Add-Result 'STORAGE' 'WinREStatus' 'MANUAL' 'The Windows RE status could not be read' -Recommendation 'Run "reagentc /info" as administrator to see where WinRE is before changing partitions.' -Kind 'Finding' -Source 'reagentc /info, ReAgent.xml'
        } else {
            $where = 'Location not reported'; if ($null -ne $winRe.Partition) { $where = 'Disk' + $winRe.Disk + ' P' + $winRe.Partition }
            $state = 'Unknown'; if ($winRe.Enabled -eq $true) { $state = 'Enabled' } elseif ($winRe.Enabled -eq $false) { $state = 'Disabled' }
            Add-Result 'STORAGE' 'WinREStatus' 'INFO' ($state + ', ' + $where) -Source 'reagentc /info'
        }
    }
    # The first Get-Partition of this check (without SilentlyContinue) already stops the check when the layout cannot be read; it is then reported as not completed.
    $layout = @(Get-Partition -DiskNumber $cp.DiskNumber -ErrorAction SilentlyContinue | ForEach-Object {
        [pscustomobject]@{ PartitionNumber = $_.PartitionNumber; Offset = [double]$_.Offset; SizeMB = [double]$_.Size / 1MB; IsRecovery = (([string]$_.GptType -eq '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}') -or ([string]$_.Type -eq 'Recovery') -or ([int]$_.MbrType -eq 39)) }
    })
    $wrePart = $null; if ($winRe -and $winRe.Disk -eq $cp.DiskNumber) { $wrePart = $winRe.Partition }
    $rd = Get-RecoveryPartitionDecision $layout ([int]$cp.PartitionNumber) $wrePart $AssessmentMode
    $script:Data.CExtension = Get-CExtensionSummary $sys @($layout | Where-Object { $_.Offset -gt [double]$cp.Offset } | Sort-Object Offset) $rd.Kind $true
    if ($rd.Kind -eq 'AfterC') {
        Add-Result 'STORAGE' 'RecoveryPartitionAfterC' $rd.Status $rd.Value -Recommendation $rd.Text -Source 'Get-Partition, reagentc /info' -Command (Get-RecommendationCommand 'RemoveRecoveryPartition' @{ Disk = $cp.DiskNumber; Partition = $rd.PartitionNumber }).Command -CommandKind 'Change' -Link $script:DocLinks.WinReResize.Url -LinkTitle $script:DocLinks.WinReResize.Title
    } elseif ($rd.Kind -eq 'LikelyNew') {
        Add-Result 'STORAGE' 'RecoveryPartitionAfterC' $rd.Status $rd.Value -Recommendation $rd.Text -Source 'Get-Partition' -Command (Get-RecommendationCommand 'SetupNoRecoveryPartition').Command -CommandKind 'Change' -Link $script:DocLinks.SetupOptions.Url -LinkTitle $script:DocLinks.SetupOptions.Title
    } elseif ($rd.Kind -eq 'Unknown') {
        Add-Result 'STORAGE' 'RecoveryPartitionAfterC' $rd.Status $rd.Value -Recommendation $rd.Text -Kind 'Finding' -Source 'Get-Partition'
    } else {
        Add-Result 'STORAGE' 'RecoveryPartitionAfterC' 'OK' $rd.Value -Source 'Get-Partition'
    }
    try {
        # Worked out from the partition layout: Get-PartitionSupportedSize
        # computes the shrink size too and can take minutes on a large volume (#241).
        $diskSize = [double](Get-Disk -Number $cp.DiskNumber -ErrorAction Stop).Size
        $spaceAfterC = Get-SpaceAfterPartition ([double]$cp.Offset) ([double]$cp.Size) @($layout | ForEach-Object { $_.Offset }) $diskSize
        Add-Result 'STORAGE' 'CExtendableNowGB' 'INFO' (Format-Number ($spaceAfterC / 1GB)) 'Currently available contiguous space only.' -Source 'Get-Partition, Get-Disk'
    } catch { Write-Swallowed $_ }

    $total = 0
    $recoveryGuid = '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}'
    foreach ($d in @(Get-Disk | Sort-Object Number)) {
        $total += [double]$d.Size
        $parts = @()
        # SilentlyContinue: a disk without partitions (raw, offline) is normal; the disk row below still lists it.
        foreach ($p in @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | Sort-Object Offset)) {
            $vol = $null; $volError = ''
            try { $vol = $p | Get-Volume -ErrorAction Stop } catch { $volError = $_.Exception.Message; Write-Swallowed $_ }
            $t = 'P' + $p.PartitionNumber + ':' + $p.Type + ':' + [math]::Round($p.Size/1MB) + 'MB'
            if ($p.DriveLetter) { $t += ':' + $p.DriveLetter + ':' }
            $paths = @($p.AccessPaths | Where-Object { $_ -and $_ -notmatch '^\\\\\?\\Volume' -and $_ -notmatch '^[A-Z]:\\$' })
            if ($paths.Count -gt 0) { $t += ':MountedAt=' + ($paths -join ',') }
            if ($vol -and $vol.FileSystemLabel) { $t += ':Label=' + $vol.FileSystemLabel }
            if ($vol -and $vol.FileSystem) { $t += ':' + $vol.FileSystem }
            $parts += $t

            # System partition (EFI or System Reserved) and WinRE recovery
            # partition free space - Setup writes boot files and WinRE to them.
            $isRecovery = ([string]$p.GptType -eq $recoveryGuid) -or ([string]$p.Type -eq 'Recovery') -or ([int]$p.MbrType -eq 39)
            if (($p.IsSystem -or $isRecovery) -and -not $vol) {
                # Free space is what Setup needs here; a partition whose volume cannot be read is not "fine" (#242).
                $unreadName = 'SystemPartition'
                if ($isRecovery) { $unreadName = 'RecoveryPartition' }
                Add-Result 'STORAGE' $unreadName 'MANUAL' ('Disk' + $d.Number + ' P' + $p.PartitionNumber + ': free space not readable') $volError -Recommendation 'Check the free space of this partition by hand (diskpart, or mountvol) before the change; Setup writes boot files and WinRE to it.' -Kind 'Finding' -Source 'Get-Partition, Get-Volume'
            }
            if (($p.IsSystem -or $isRecovery) -and $vol -and $vol.Size -gt 0) {
                $freeMB = [math]::Round($vol.SizeRemaining/1MB)
                $kindName = 'SystemPartition'; $limit = $SystemPartitionMinFreeMB
                $rec = 'Free space on the system (EFI/System Reserved) partition is below the project threshold of ' + $SystemPartitionMinFreeMB + ' MB. Setup writes boot files here; a full system partition is a known cause of upgrade failure. Free space or enlarge it before IPU.'
                if ($isRecovery) { $kindName = 'RecoveryPartition'; $limit = $RecoveryPartitionMinFreeMB; $rec = 'Less than ' + $RecoveryPartitionMinFreeMB + ' MB free on the WinRE recovery partition, the space Microsoft asks for when servicing WinRE. Not an IPU blocker by itself, but WinRE updates may fail.' }
                $value = 'Disk' + $d.Number + ' P' + $p.PartitionNumber + ': ' + [math]::Round($vol.Size/1MB) + ' MB, free ' + $freeMB + ' MB'
                if ($freeMB -lt $limit) {
                    if ($isRecovery) { Add-Result 'STORAGE' $kindName 'WARNING' $value '' -Recommendation $rec -Kind 'Observation' -Source 'Get-Partition, Get-Volume' }
                    else { Add-Result 'STORAGE' $kindName 'WARNING' $value '' -Recommendation $rec -Source 'Get-Partition, Get-Volume' }
                } else {
                    Add-Result 'STORAGE' $kindName 'OK' $value -Source 'Get-Partition, Get-Volume'
                }
            }
        }
        Add-Result 'STORAGE' ('Disk' + $d.Number) 'INFO' ('SizeGB=' + (Format-Number ($d.Size/1GB))) @(('BusType=' + $d.BusType),('Style=' + $d.PartitionStyle),('Offline=' + $d.IsOffline),($parts -join ' | ')) -Source 'Get-Disk, Get-Partition, Get-Volume'
    }
    Add-Result 'STORAGE' 'AllocatedDiskCapacity' 'INFO' ('TotalGB=' + (Format-Number ($total/1GB))) 'Rough indication of VM snapshot exposure; growth depends on changed blocks.' -Source 'Get-Disk'
}

function Invoke-NetworkCheck {
    # VLAN IDs come from the NetAdapter module (optional, #94), by MAC (#149).
    $vlanByMac = @{}
    if (Test-CommandAvailable 'Get-NetAdapter') {
        try {
            foreach ($na in @(Get-NetAdapter -ErrorAction Stop)) {
                if ($na -and $na.MacAddress) { $vlanByMac[(ConvertTo-MacKey ([string]$na.MacAddress))] = $na.VlanID }
            }
        } catch { Write-Swallowed $_ }
    }
    foreach ($n in @(Get-CimRequired 'Win32_NetworkAdapterConfiguration' 'IPEnabled=True')) {
        $a = @(Get-CimSafe 'Win32_NetworkAdapter' ('Index=' + $n.Index)) | Select-Object -First 1
        $name = [string]$a.NetConnectionID; if (-not $name) { $name = [string]$n.Description }
        $rec = ConvertTo-NetworkAdapterRecord $n $name $vlanByMac[(ConvertTo-MacKey ([string]$n.MACAddress))]
        $script:Data.Snapshot.IPv4 += $rec.IPv4
        $script:Data.Snapshot.Dns += $rec.Dns
        $script:Data.Snapshot.Adapters += $rec
        Add-Result 'NETWORK' $name 'INFO' ('IPv4=' + ($rec.IPv4 -join ',') + ' / ' + ($rec.Mask -join ',')) (Get-NetworkAdapterDetail $rec) -Source 'Win32_NetworkAdapterConfiguration'
    }

    # A local copy of the full network configuration (#149), for the network
    # team if the upgrade resets an adapter. Read-only commands.
    if ($EnableNetworkEvidence) {
        try {
            $dest = Join-Path (Initialize-EvidenceFolder 'Network') ($script:SafeComputerName + '-IPU-Network-' + (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture))
            $copy = Save-NetworkEvidence -Destination $dest -Zip $CreatePolicyEvidenceZip
            $script:Data.NetworkEvidence = $copy.Location
            $keep = 'Copy it off the server before the change: it holds the full IP configuration, is not redacted and must not be shared outside the team. netsh-interface-dump.txt is a netsh script that can put the configuration back (read it first; see the user guide).'
            $hostsHash = @(); if ($copy.HostsSha256) { $hostsHash = @('hosts.txt SHA-256=' + $copy.HostsSha256) }
            if (@($copy.Failed).Count -gt 0) {
                Add-Result 'NETWORK' 'NetworkEvidence' 'MANUAL' $copy.Location (@(('Saved=' + ($copy.Files -join ', '))) + $hostsHash + @($copy.Failed | ForEach-Object { 'Failed: ' + $_ })) -Recommendation ('Run the failed commands by hand and keep their output with the file. ' + $keep) -Kind 'Finding' -Source 'ipconfig, route, netsh, hosts file (read-only)'
            } else {
                Add-Result 'NETWORK' 'NetworkEvidence' 'OK' $copy.Location (@(('Files=' + ($copy.Files -join ', '))) + $hostsHash) -Recommendation $keep -Source 'ipconfig, route, netsh, hosts file (read-only)'
            }
        } catch {
            Add-Result 'NETWORK' 'NetworkEvidence' 'MANUAL' 'Could not save the network configuration' $_.Exception.Message -Recommendation 'Before the change, save the output of "ipconfig /all", "route print" and "netsh -c interface dump" by hand and keep it off the server.' -Kind 'Finding' -Source 'ipconfig, route, netsh'
        }
    } else {
        Add-Result 'NETWORK' 'NetworkEvidence' 'INFO' 'Not taken (EnableNetworkEvidence is off)' -Source 'SETTINGS'
    }

    # NIC teaming. Microsoft: disable LBFO teaming before IPU and re-enable
    # after. An LBFO team bound to a Hyper-V vSwitch is not supported on
    # Windows Server 2022/2025 Hyper-V - convert to Switch Embedded Teaming.
    $vSwitchDescriptions = @()
    if (Test-CommandAvailable 'Get-VMSwitch') {
        try { $vSwitchDescriptions = @(Get-VMSwitch -ErrorAction Stop | Where-Object { $_.NetAdapterInterfaceDescription } | ForEach-Object { [string]$_.NetAdapterInterfaceDescription }) } catch { Write-Swallowed $_ }
        try {
            foreach ($set in @(Get-VMSwitchTeam -ErrorAction Stop)) {
                Add-Result 'NETWORK' ('SET: ' + $set.Name) 'INFO' 'Switch Embedded Teaming' ('Members=' + (@($set.NetAdapterInterfaceDescription) -join ', ')) -Source 'Get-VMSwitchTeam'
            }
        } catch { Write-Swallowed $_ }
    }
    $teams = @(); $lbfoError = ''
    if (Test-CommandAvailable 'Get-NetLbfoTeam') {
        try { $teams = @(Get-NetLbfoTeam -ErrorAction Stop) }
        catch { if (-not (Test-NotFoundError $_)) { $lbfoError = $_.Exception.Message; Write-Swallowed $_ } }
    } else { $lbfoError = 'Get-NetLbfoTeam is not available (NetLbfo module)' }
    foreach ($t in $teams) {
        # SilentlyContinue: only decides whether the team is bound to a vSwitch; no adapter means "not bound".
        $teamNic = Get-NetAdapter -Name $t.Name -ErrorAction SilentlyContinue
        $boundToVSwitch = ($teamNic -and $vSwitchDescriptions -contains [string]$teamNic.InterfaceDescription)
        $details = @(('Mode=' + $t.TeamingMode),('LoadBalancing=' + $t.LoadBalancingAlgorithm),('Members=' + (@($t.Members) -join ',')))
        # A Hyper-V switch on LBFO is supported up to 2019 and removed from 2022 on (#332).
        if ($boundToVSwitch -and $TargetServerVersion -ne '2019') {
            Add-Result 'NETWORK' ('LBFO team: ' + $t.Name) 'ACTION' 'LBFO team bound to a Hyper-V virtual switch' $details -Recommendation 'LBFO under a Hyper-V vSwitch is not supported on Windows Server 2022/2025. Convert to Switch Embedded Teaming (SET) as a separate, planned change before IPU.' -Source 'Get-NetLbfoTeam, Get-VMSwitch' -Command (Get-RecommendationCommand 'LbfoTeams').Command -CommandKind 'Check'
        } else {
            Add-Result 'NETWORK' ('LBFO team: ' + $t.Name) 'ACTION' ('Status=' + $t.Status) $details -Recommendation 'Microsoft requires NIC Teaming to be disabled before IPU and re-enabled afterwards. Plan console access - the team carries the server''s IP configuration.' -Source 'Get-NetLbfoTeam' -Command (Get-RecommendationCommand 'LbfoTeams').Command -CommandKind 'Check'
        }
    }
    if ($lbfoError) {
        # An LBFO team that was not seen is an upgrade blocker; never report "none" when the query failed (#242).
        Add-Result 'NETWORK' 'NICTeaming' 'MANUAL' 'LBFO teams could not be read' $lbfoError -Recommendation 'Run Get-NetLbfoTeam (or look in Server Manager > NIC Teaming) by hand. Microsoft requires NIC Teaming to be disabled before IPU.' -Kind 'Finding' -Source 'Get-NetLbfoTeam'
    } elseif ($teams.Count -eq 0) { Add-Result 'NETWORK' 'NICTeaming' 'OK' 'No LBFO team detected' -Source 'Get-NetLbfoTeam' }

    # Hosts file (#412): every active line is judged offline by
    # Get-HostsEntryDecision (own name, domain, domain controller, duplicate,
    # block, malformed line). A file that cannot be read is MANUAL, and the
    # checks below still run. The run does not collect the domain controllers
    # of an ordinary member server, so none are passed.
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $hostsExists = Test-Path -LiteralPath $hostsPath
    $hostsLines = @(); $hostsError = ''
    if ($hostsExists) {
        try { $hostsLines = @(Get-Content -LiteralPath $hostsPath -ErrorAction Stop) }
        catch { $hostsError = $_.Exception.Message; Write-Swallowed $_ }
    }
    $hostsDomain = ''
    if ($script:Data.CS -and $script:Data.CS.PartOfDomain) { $hostsDomain = [string]$script:Data.CS.Domain }
    $hostsJudged = Get-HostsEntryDecision -Lines $hostsLines -FileExists $hostsExists -ReadError $hostsError -ComputerName $script:ComputerName -DomainName $hostsDomain -DomainControllers @()
    $hostsTexts = @()
    foreach ($e in @($hostsJudged.Entries)) {
        $hostsTexts += $e.Text
        Add-Result 'NETWORK_DEPENDENCY' ('Hosts line ' + $e.LineNo) $e.Status $e.Value $e.Details -Recommendation $e.Recommendation -Source $hostsPath
    }
    $hostsDetails = $hostsJudged.Details
    if ($hostsJudged.State -eq 'Entries') { $hostsDetails = $hostsPath }
    Add-Result 'NETWORK_DEPENDENCY' 'HostsFile' $hostsJudged.Status $hostsJudged.Value $hostsDetails -Recommendation $hostsJudged.Recommendation -Source $hostsPath
    # A file that could not be read leaves the list out; a missing or empty file is an empty list (#478).
    if (-not $hostsError -and $script:Data.Snapshot) { $script:Data.Snapshot.Hosts = @($hostsTexts) }

    # Static routes - persistent and active manual (NetMgmt), excluding defaults.
    if (-not (Test-CommandAvailable 'Get-NetRoute')) {
        Add-Result 'NETWORK_DEPENDENCY' 'StaticRoutes' 'MANUAL' 'Get-NetRoute unavailable' -Recommendation 'Run "route print" and document persistent routes manually.' -Source 'NetTCPIP'
        return
    }
    $seen = @{}; $routes = @(); $routeError = ''
    # No persistent route (or none matching) is an ObjectNotFound answer: empty, not failed (#242).
    $persistentRoutes = @()
    try { $persistentRoutes = @(Get-NetRoute -PolicyStore PersistentStore -ErrorAction Stop) }
    catch { if (-not (Test-NotFoundError $_)) { $routeError = $_.Exception.Message; Write-Swallowed $_ } }
    $activeRoutes = @()
    try { $activeRoutes = @(Get-NetRoute -ErrorAction Stop | Where-Object { [string]$_.Protocol -eq 'NetMgmt' }) }
    catch { if (-not (Test-NotFoundError $_)) { $routeError = $_.Exception.Message; Write-Swallowed $_ } }
    foreach ($r in $persistentRoutes) {
        if ($r.DestinationPrefix -in @('0.0.0.0/0','::/0')) { continue }
        $k = [string]$r.DestinationPrefix + '|' + $r.NextHop + '|' + $r.InterfaceIndex
        if (-not $seen.ContainsKey($k)) { $seen[$k] = $true; $routes += [pscustomobject]@{ R=$r; Source='Persistent' } }
    }
    foreach ($r in $activeRoutes) {
        if ($r.DestinationPrefix -in @('0.0.0.0/0','::/0')) { continue }
        $k = [string]$r.DestinationPrefix + '|' + $r.NextHop + '|' + $r.InterfaceIndex
        if (-not $seen.ContainsKey($k)) { $seen[$k] = $true; $routes += [pscustomobject]@{ R=$r; Source='ActiveOnly' } }
    }
    $routeTexts = @()
    foreach ($x in $routes) {
        $routeTexts += ([string]$x.R.DestinationPrefix + ' via ' + $x.R.NextHop)
        Add-Result 'NETWORK_DEPENDENCY' ('Route ' + $x.R.DestinationPrefix) 'INFO' ('NextHop=' + $x.R.NextHop) @(('Interface=' + $x.R.InterfaceAlias),('Metric=' + $x.R.RouteMetric),('Source=' + $x.Source)) -Source 'Get-NetRoute'
    }
    if ($routeError) {
        # The routes list is left out of the snapshot: the post-upgrade comparison then names it as not compared (#239, #478).
        Add-Result 'NETWORK_DEPENDENCY' 'StaticRoutes' 'MANUAL' 'Static routes could not be read completely' @($routeError, ('Routes found=' + $routes.Count)) -Recommendation 'Run "route print" and Get-NetRoute -PolicyStore PersistentStore by hand and document the persistent routes.' -Kind 'Finding' -Source 'Get-NetRoute'
    } elseif ($routes.Count -gt 0) {
        $activeOnly = @($routes | Where-Object { $_.Source -eq 'ActiveOnly' }).Count
        Add-Result 'NETWORK_DEPENDENCY' 'StaticRoutes' 'MANUAL' ('Routes=' + $routes.Count) ('ActiveOnly(non-persistent)=' + $activeOnly) -Recommendation 'Confirm each static route is still needed and test it after IPU. Active-only routes are lost at reboot; persistent routes break if the interface index changes (teaming/driver changes).' -Source 'Get-NetRoute'
    } else {
        Add-Result 'NETWORK_DEPENDENCY' 'StaticRoutes' 'OK' 'No non-default persistent or manual routes' -Source 'Get-NetRoute'
    }
    if (-not $routeError -and $script:Data.Snapshot) { $script:Data.Snapshot.Routes = @($routeTexts) }
}

function Invoke-PortsCheck {
    if (-not (Test-CommandAvailable 'Get-NetTCPConnection')) {
        $script:Data.Snapshot.Remove('Ports')
        Add-Result 'PORTS' 'ListeningPorts' 'MANUAL' 'Get-NetTCPConnection unavailable' -Recommendation 'List the listening ports by hand (netstat -ano) for the post-upgrade test plan.' -Kind 'Finding' -Source 'NetTCPIP'
        return
    }
    $procNames = @{}
    # SilentlyContinue: process names only label the owners; a process that ended meanwhile is normal.
    foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) { $procNames[[int]$proc.Id] = $proc.ProcessName }
    $svcByPid = @{}
    foreach ($svc in $script:Data.Services) {
        if ($svc.ProcessId -and [int]$svc.ProcessId -gt 0) {
            $key = [int]$svc.ProcessId
            if (-not $svcByPid.ContainsKey($key)) { $svcByPid[$key] = @() }
            $svcByPid[$key] += [string]$svc.Name
        }
    }
    $owners = @{}
    $endpoints = @()
    # A failed query stops the check (reported as not completed); only "nothing found" is an empty list (#242).
    $tcpListeners = @()
    try { $tcpListeners = @(Get-NetTCPConnection -State Listen -ErrorAction Stop) } catch { if (-not (Test-NotFoundError $_)) { throw } }
    foreach ($c in $tcpListeners) { $endpoints += [pscustomobject]@{ Key=('TCP:' + $c.LocalPort); Port=[int]$c.LocalPort; ProcessId=[int]$c.OwningProcess } }
    if (Test-CommandAvailable 'Get-NetUDPEndpoint') {
        $udpEndpoints = @()
        try { $udpEndpoints = @(Get-NetUDPEndpoint -ErrorAction Stop) } catch { if (-not (Test-NotFoundError $_)) { throw } }
        foreach ($u in $udpEndpoints) { $endpoints += [pscustomobject]@{ Key=('UDP:' + $u.LocalPort); Port=[int]$u.LocalPort; ProcessId=[int]$u.OwningProcess } }
    }
    # Ports from the Windows dynamic range (49152+) change between boots and
    # are left out so the before/after comparison stays meaningful.
    foreach ($ep in @($endpoints | Where-Object { $_.Port -lt 49152 })) {
        $owner = ''
        if ($svcByPid.ContainsKey($ep.ProcessId)) { $owner = 'Service ' + (@($svcByPid[$ep.ProcessId]) -join '/') }
        elseif ($procNames.ContainsKey($ep.ProcessId)) { $owner = 'Process ' + $procNames[$ep.ProcessId] }
        if (-not $owners.ContainsKey($ep.Key)) { $owners[$ep.Key] = @() }
        if ($owner -and $owners[$ep.Key] -notcontains $owner) { $owners[$ep.Key] += $owner }
    }
    foreach ($k in @($owners.Keys | Sort-Object { [int](($_ -split ':')[1]) }, { $_ })) {
        Add-Result 'PORTS' $k 'INFO' (@($owners[$k]) -join ', ') -Source 'Get-NetTCPConnection, Get-NetUDPEndpoint'
    }
    $script:Data.Snapshot.Ports = @($owners.Keys | Sort-Object)
    # Who opened each port, so the comparison can pair a closed port with a
    # disabled service (#158).
    $po = [ordered]@{}; foreach ($k in @($owners.Keys | Sort-Object)) { $po[$k] = (@($owners[$k]) -join ', ') }
    $script:Data.Snapshot.PortOwners = $po
    Add-Result 'PORTS' 'Summary' 'INFO' ('ListeningPorts=' + $owners.Count) 'Use this list for the post-upgrade test plan. Dynamic ports (49152+) are not listed.' -Source 'Get-NetTCPConnection, Get-NetUDPEndpoint'
}
# Chapter: Access, certificates and security (docs/checks.md).
# Each check is one function; Register-AssessmentCheck (50-checks.ps1) lists them in run order.

function Invoke-GroupPolicyCheck {
    # #80: which GPOs apply, which are filtered out and why, WMI filters on the
    # Windows version (they can stop or start matching after the upgrade),
    # the computer's AD groups, and when policy last applied.
    $domainMember = [bool]$script:Data.CS.PartOfDomain
    $gp = $null; $gpError = ''
    try { $gp = ConvertFrom-GpResultXml (Get-GpResultXml) } catch { $gpError = $_.Exception.Message; Write-Swallowed $_ }
    # gpresult run as SYSTEM can answer "does not have RSoP data" on 2012 R2
    # to 2019 (#160). The Group Policy service's own record of the applied
    # GPOs is the fallback; MANUAL stays only when both fail.
    $gpSource = 'gpresult'
    if (-not $gp -and $domainMember) {
        $fbEntries = 0; $fbNamed = 0; $fbError = ''; $fbMissing = $false
        try {
            $entries = Get-GpoListRegistryEntry
            $fbEntries = @($entries | Where-Object { $_ }).Count
            $fallback = ConvertFrom-GpoListEntry @($entries)
            $fbNamed = @($fallback.Gpos).Count
            if ($fbNamed -gt 0) { $gp = $fallback; $gpSource = 'registry' }
        } catch {
            $fbError = $_.Exception.Message
            $fbMissing = ($_.Exception -is [System.Management.Automation.ItemNotFoundException])
            Write-Swallowed $_
        }
        # Say what the fallback found, so a MANUAL row can be followed up (#215).
        if (-not $gp) { $gpError = ($gpError + ' | ' + (Get-GpoFallbackNote $fbEntries $fbNamed $fbError $fbMissing)).Trim(' |') }
    }
    $groups = @(); $filters = @{}; $adError = ''; $adRead = $true; $filterError = ''
    if ($domainMember) {
        try {
            # Assign first: the function returns the list as one object.
            $groups = Get-AdComputerGroup
            $groups = @($groups | Where-Object { $_ })
        } catch { $adRead = $false; $adError = $_.Exception.Message; Write-Swallowed $_ }
        # Its own read (#259): a failed WMI filter lookup must not throw away
        # the AD groups that were just read, or call the domain unreachable.
        if ($adRead -and $gp) {
            try { $filters = Get-WmiFilterQuery @($gp.Gpos | ForEach-Object { $_.Guid }) }
            catch { $filters = @{}; $filterError = $_.Exception.Message; if (-not $filterError) { $filterError = 'The lookup failed without a message' }; Write-Swallowed $_ }
        }
    }
    # Where the computer object is in AD (#99): the OU decides which GPOs link.
    $dn = ''
    if ($domainMember -and $adRead) {
        try { $dn = Get-AdComputerDn } catch { Write-Swallowed $_ }
    }
    if ($dn) {
        $script:Data.AdLocation = ConvertTo-AdLocation $dn
        Add-Result 'GROUP_POLICY' 'ComputerOU' 'INFO' $script:Data.AdLocation ('DistinguishedName=' + $dn) -Source 'AD computer object (distinguishedName)'
        if ($script:Data.Snapshot) { $script:Data.Snapshot.Ou = $dn }
    } elseif (-not $domainMember) {
        $script:Data.AdLocation = 'Not applicable (workgroup)'
    } elseif ($adRead) {
        $script:Data.AdLocation = 'Not readable'
    } else {
        $script:Data.AdLocation = 'Not readable (domain not reachable)'
    }
    $last = $null
    if ($domainMember) { $last = Get-GroupPolicyLastApplied }
    foreach ($row in (Get-GroupPolicyDecision $domainMember ($null -ne $gp) $adRead $last (Get-Date) $GroupPolicyMaxAgeDays $gpError $adError $filterError)) {
        Add-Result 'GROUP_POLICY' $row.Item $row.Status $row.Value $row.Details -Recommendation $row.Recommendation -Kind $row.Kind -Source 'gpresult, Active Directory, Group Policy state'
    }
    if ($gpSource -eq 'registry') {
        Add-Result 'GROUP_POLICY' 'GroupPolicySource' 'INFO' 'Applied GPOs read from the Group Policy state in the registry' @('gpresult: ' + $gpError, 'Only applied GPOs are recorded there: GPOs filtered out (and why) are not listed.') -Source 'HKLM\...\Group Policy\State\Machine\GPO-List'
    }
    if ($gp) {
        $target = Get-ReleaseDisplayName $TargetServerVersion
        foreach ($g in @($gp.Gpos)) {
            Add-RedactionLiteral $g.Name 'GPO'
            if ($g.FilterName) { Add-RedactionLiteral $g.FilterName 'NAME' }
            $state = 'Applied'; if (-not $g.Applied) { $state = $g.Reason }
            $details = @(('Linked at ' + (@($g.Links) -join '; ')))
            $filter = $filters[$g.Guid]
            if ($filter) {
                Add-RedactionLiteral $filter.Name 'NAME'
                $details += ('WMI filter: ' + $filter.Name)
                foreach ($q in @($filter.Queries)) { $details += ('Query: ' + $q.Query) }
            } elseif ($g.FilterName) { $details += ('WMI filter: ' + $g.FilterName) }
            $osDependent = $filter -and @($filter.Queries | Where-Object { Test-WmiFilterOsDependent $_.Query }).Count -gt 0
            if ($osDependent) {
                Add-Result 'GROUP_POLICY' ('GPO: ' + $g.Name) 'WARNING' ($state + ' - WMI filter depends on the Windows version') $details -Recommendation ('After the upgrade the server reports ' + $target + '. Check that this filter still matches (or still excludes) it as intended, before the change.') -Source 'gpresult, WMI filter in AD'
            } else {
                Add-Result 'GROUP_POLICY' ('GPO: ' + $g.Name) 'INFO' $state $details -Source $gpSource
            }
        }
        if (-not $domainMember) {
            Add-Result 'GROUP_POLICY' 'ADGroup' 'INFO' 'Not applicable (workgroup)' -Source 'Win32_ComputerSystem'
        }
        if ($script:Data.Snapshot) {
            $script:Data.Snapshot.Gpos = @($gp.Gpos | Where-Object { $_.Applied } | ForEach-Object { $_.Name } | Sort-Object -Unique)
        }
    } elseif (-not $domainMember) {
        # Workgroup server and gpresult failed: still only local policy.
        Add-Result 'GROUP_POLICY' 'LocalPolicy' 'MANUAL' 'Could not list the local policy (gpresult)' $gpError -Recommendation (Get-LocalPolicyAdvice (Test-LgpoAvailable) $EnableRDPPolicyEvidence) -Kind 'Finding' -Source 'gpresult'
    }
    # The AD groups come from AD, not gpresult: list them even when no GPO
    # list could be read (#160).
    if ($domainMember -and $adRead) {
        foreach ($n in $groups) { Add-Result 'GROUP_POLICY' 'ADGroup' 'INFO' $n -Source 'AD tokenGroups (nested groups included)' }
        if ($script:Data.Snapshot) { $script:Data.Snapshot.Groups = @($groups) }
    }
}

function Invoke-PkiCheck {
    $adcs = @()
    foreach ($f in @('ADCS-Cert-Authority','ADCS-Web-Enrollment','ADCS-Enroll-Web-Pol','ADCS-Enroll-Web-Svc','ADCS-Device-Enrollment','ADCS-Online-Cert')) {
        if ((Get-FeatureState $f) -eq $true) { $adcs += $f }
    }
    $certSvc = @($script:Data.Services | Where-Object { $_.Name -eq 'CertSvc' }) | Select-Object -First 1
    if ($adcs -contains 'ADCS-Cert-Authority' -or $certSvc) {
        Add-Result 'PKI' 'CertificationAuthority' 'ACTION' 'Certification Authority detected' $adcs -Recommendation 'Engage the PKI team: verify CA database and private-key backup, AIA/CDP dependencies, and a tested recovery procedure before IPU.' -Source 'Get-WindowsFeature, CertSvc'
        # Site policy (#322): the PKI team allows an in-place upgrade only to
        # the releases in PkiAllowedTargets. Pre runs only.
        if ($AssessmentMode -ne 'Post') {
            $pkiSource = $script:Data.SourceRelease
            if (-not $pkiSource -and $script:Data.OS) { $pkiSource = Get-WindowsServerRelease $script:Data.OS.BuildNumber $script:Data.OS.Caption }
            $policy = Get-PkiTargetDecision $pkiSource $TargetServerVersion (ConvertTo-ReleaseList $PkiAllowedTargets)
            if ($policy.Kind -ne 'Allowed') { Add-Result 'PKI' 'PkiSitePolicy' $policy.Status $policy.Text ('PkiAllowedTargets=' + ((ConvertTo-ReleaseList $PkiAllowedTargets) -join ',')) -Recommendation $policy.Recommendation -Kind 'Finding' -Source 'Site policy (PkiAllowedTargets)' }
        }
        $active = (Get-RegistryValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Services\CertSvc\Configuration' 'Active').Value
        if ($active) {
            $ca = $null
            try { $ca = Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Services\CertSvc\Configuration\' + $active) -ErrorAction Stop } catch { Write-Swallowed $_ }
            $type = ''; if ($ca) { $type = Get-CaTypeName $ca.CAType }
            if ($type) {
                Add-Result 'PKI' ('CA: ' + $active) 'INFO' ('Type=' + $type) @(('DB=' + $ca.DBDirectory),('Log=' + $ca.DBLogDirectory)) -Source 'CertSvc configuration'
            } else {
                # An unreadable configuration must not look like an enterprise root CA (#242).
                Add-Result 'PKI' ('CA: ' + $active) 'MANUAL' 'The CA configuration or its type could not be read' -Recommendation 'Check the CA type, database and log folders by hand (certutil -getreg CA) before the change.' -Kind 'Finding' -Source 'CertSvc configuration'
            }
        }
    } elseif ($adcs.Count -gt 0) {
        Add-Result 'PKI' 'ADCSRoleServices' 'ACTION' ($adcs -join ', ') -Recommendation 'Engage the PKI team and confirm configuration/recovery requirements before IPU.' -Source 'Get-WindowsFeature'
    }

    # Certificate index across the stores that services bind from.
    $index = @{}
    foreach ($store in @('My','Remote Desktop','WebHosting')) {
        # SilentlyContinue: the WebHosting and Remote Desktop stores do not exist until used; a missing store is empty.
        foreach ($cert in @(Get-ChildItem ('Cert:\LocalMachine\' + $store) -ErrorAction SilentlyContinue)) {
            $thumb = ConvertTo-NormalizedThumbprint $cert.Thumbprint
            if ($index.ContainsKey($thumb)) { continue }
            $index[$thumb] = [pscustomobject]@{ Cert=$cert; Store=$store }
            $days = [math]::Floor(($cert.NotAfter - (Get-Date)).TotalDays)
            Add-Result 'CERTIFICATES' $thumb 'INFO' ('Subject=' + $cert.Subject) @(('Store=' + $store),('Issuer=' + $cert.Issuer),('NotAfter=' + $cert.NotAfter.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)),('HasPrivateKey=' + $cert.HasPrivateKey)) -Source ('Cert:\LocalMachine\' + $store)
            if ($days -lt 0) {
                Add-Result 'CERTIFICATES' ('Expired: ' + $thumb) 'WARNING' ('ExpiredDaysAgo=' + [math]::Abs($days)) ('Subject=' + $cert.Subject) -Recommendation 'Determine whether it is still bound; renew/remove through the owning team.' -Kind 'Observation' -Source ('Cert:\LocalMachine\' + $store)
            } elseif ($days -le $CertificateWarningDays) {
                Add-Result 'CERTIFICATES' ('Expiring: ' + $thumb) 'WARNING' ('ExpiresInDays=' + $days) ('Subject=' + $cert.Subject) -Recommendation 'Confirm ownership and renewal plan. Bound certificates are evaluated separately below.' -Kind 'Observation' -Source ('Cert:\LocalMachine\' + $store)
            }
        }
    }

    # IIS HTTPS bindings.
    $httpsBindings = @()
    if ((Get-FeatureState 'Web-Server') -eq $true) {
        $bindingsManual = 'Check the HTTPS bindings and their certificates by hand (IIS Manager, or netsh http show sslcert) before the change.'
        if (-not (Get-Module -ListAvailable WebAdministration)) {
            Add-Result 'CERTIFICATES' 'IIS https bindings' 'MANUAL' 'HTTPS bindings not listed (WebAdministration module missing)' -Recommendation $bindingsManual -Kind 'Finding' -Source 'WebAdministration'
        } else {
            try { Import-Module WebAdministration -ErrorAction Stop; $httpsBindings = @(Get-WebBinding -Protocol https -ErrorAction Stop) }
            catch {
                if (-not (Test-NotFoundError $_)) {
                    Write-Swallowed $_
                    Add-Result 'CERTIFICATES' 'IIS https bindings' 'MANUAL' 'HTTPS bindings could not be read' $_.Exception.Message -Recommendation $bindingsManual -Kind 'Finding' -Source 'Get-WebBinding'
                }
            }
        }
    }
    if ($httpsBindings.Count -gt 0) {
        foreach ($b in $httpsBindings) {
            $thumb = ConvertTo-NormalizedThumbprint $b.certificateHash
            $entry = $null
            if ($thumb -and $index.ContainsKey($thumb)) { $entry = $index[$thumb] }
            $item = 'IIS https ' + $b.bindingInformation
            if (-not $thumb) {
                Add-Result 'CERTIFICATES' $item 'MANUAL' 'No certificate hash on binding (possibly Centralized Certificate Store)' ('Store=' + $b.certificateStoreName) -Recommendation 'Verify the binding certificate manually.' -Source 'Get-WebBinding'
            } elseif (-not $entry) {
                Add-Result 'CERTIFICATES' $item 'ACTION' ('Thumbprint=' + $thumb) ('BindingStore=' + $b.certificateStoreName) -Recommendation 'The bound certificate is not in My, WebHosting or Remote Desktop. Fix the binding before IPU.' -Source 'Get-WebBinding'
            } else {
                $days = [math]::Floor(($entry.Cert.NotAfter - (Get-Date)).TotalDays)
                $details = @(('Subject=' + $entry.Cert.Subject),('Store=' + $entry.Store),('DaysLeft=' + $days))
                if ($days -lt 0) { Add-Result 'CERTIFICATES' $item 'ACTION' ('Thumbprint=' + $thumb) $details -Recommendation 'IIS binding uses an expired certificate. Resolve with the application owner before IPU.' -Source 'Get-WebBinding' }
                elseif ($days -le $CertificateWarningDays) { Add-Result 'CERTIFICATES' $item 'WARNING' ('Thumbprint=' + $thumb) $details -Recommendation 'Renew soon and verify the binding after IPU.' -Source 'Get-WebBinding' }
                else { Add-Result 'CERTIFICATES' $item 'OK' ('Thumbprint=' + $thumb) $details -Source 'Get-WebBinding' }
            }
        }
    }

    # RDP listener certificate.
    $rdp = @(Get-CimSafe 'Win32_TSGeneralSetting' "TerminalName='RDP-tcp'" 'root\cimv2\TerminalServices') | Select-Object -First 1
    if ($rdp) {
        $thumb = ConvertTo-NormalizedThumbprint $rdp.SSLCertificateSHA1Hash
        if ($thumb -and $index.ContainsKey($thumb)) {
            $c = $index[$thumb].Cert
            $st = 'OK'; if ($c.NotAfter -lt (Get-Date)) { $st = 'WARNING' }
            Add-Result 'CERTIFICATES' 'RDP-Tcp certificate' $st ('Thumbprint=' + $thumb) @(('Subject=' + $c.Subject),('NotAfter=' + $c.NotAfter.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))) -Recommendation 'Verify RDP connects after IPU.' -Kind 'Observation' -Source 'Win32_TSGeneralSetting'
        } elseif ($thumb) {
            Add-Result 'CERTIFICATES' 'RDP-Tcp certificate' 'MANUAL' ('Thumbprint=' + $thumb) 'Not found in My, Remote Desktop or WebHosting' -Recommendation 'Verify the RDP certificate configuration.' -Kind 'Finding' -Source 'Win32_TSGeneralSetting'
        }
    }

    # WinRM HTTPS listeners.
    foreach ($listener in @(Get-ChildItem WSMan:\localhost\Listener -ErrorAction SilentlyContinue)) {
        $keys = @{}; foreach ($k in $listener.Keys) { if ($k -match '^(\w+)=(.*)$') { $keys[$matches[1]] = $matches[2] } }
        if ($keys['Transport'] -eq 'HTTPS') {
            $thumb = ''
            try { $thumb = ConvertTo-NormalizedThumbprint (Get-Item (Join-Path $listener.PSPath 'CertificateThumbprint') -ErrorAction Stop).Value } catch { Write-Swallowed $_ }
            Add-Result 'CERTIFICATES' ('WinRM HTTPS ' + $keys['Address']) 'INFO' ('Thumbprint=' + $thumb) -Recommendation 'Confirm WinRM HTTPS still works after IPU if it is used for management.' -Source 'WSMan:\localhost\Listener'
        }
    }

    # HTTP.sys SSL bindings - preserved verbatim as evidence.
    $netsh = Invoke-NativeCapture (Join-Path $env:windir 'System32\netsh.exe') @('http','show','sslcert') 60
    $block = @(); $n = 0
    foreach ($line in @($netsh.Output -split '\r?\n') + @('')) {
        if ($line.Trim()) { $block += $line.Trim() }
        elseif ($block.Count -gt 0) {
            if (Test-HttpSysBindingBlock $block) { $n++; Add-Result 'CERTIFICATES' ('HTTP.sys binding ' + $n) 'INFO' ($block -join ' | ') -Source 'netsh http show sslcert' }
            $block = @()
        }
        else { $block = @() }
    }
}

function Invoke-AgentsCheck {
    $matches_ = Find-DetectionMatch $script:DetectionPatterns.Agents $script:Data.Apps $script:Data.Services
    foreach ($pattern in $script:DetectionPatterns.Agents) {
        $m = @($matches_ | Where-Object { $_.Label -eq $pattern.Label }) | Select-Object -First 1
        if (-not $m) {
            Add-Result 'AGENTS' $pattern.Label 'MANUAL' 'Not identified' '' -Recommendation 'Confirm in the backend whether this agent is expected on this server. If it is installed under another name, add the name to the detection patterns.' -Kind 'Observation' -Source 'Uninstall registry, Win32_Service'
            continue
        }
        foreach ($app in $m.Apps) { Add-Result 'AGENTS' $pattern.Label 'INFO' $app.Name ('Version=' + $app.Version) -Source 'Uninstall registry' }
        foreach ($svc in $m.Services) {
            $st = 'OK'; if ($svc.State -ne 'Running') { $st = 'WARNING' }
            Add-Result 'AGENTS' ($pattern.Label + ' service') $st $svc.DisplayName @(('State=' + $svc.State),('StartMode=' + $svc.StartMode)) -Recommendation 'A stopped agent will not report after IPU either; investigate before the change.' -Kind 'Observation' -Source 'Win32_Service'
        }
    }
}

function Invoke-AntivirusCheck {
    $target = Get-ReleaseDisplayName $TargetServerVersion
    $protected = $false

    # Microsoft Defender Antivirus. Record WHY its state could not be read
    # instead of silently treating it as absent.
    $defenderService = @($script:Data.Services | Where-Object { $_.Name -eq 'WinDefend' }) | Select-Object -First 1
    if (-not $defenderService) {
        Add-Result 'ANTIVIRUS' 'Microsoft Defender Antivirus' 'INFO' 'Not installed (WinDefend service absent)' -Source 'Win32_Service'
    } elseif (-not (Test-CommandAvailable 'Get-MpComputerStatus')) {
        Add-Result 'ANTIVIRUS' 'Microsoft Defender Antivirus' 'INFO' ('Service ' + $defenderService.State + '; status cmdlet not available on this OS') -Source 'Win32_Service'
    } else {
        try {
            $mp = Get-MpComputerStatus -ErrorAction Stop
            $age = $null
            if ($mp.AntivirusSignatureLastUpdated) { $age = [math]::Floor(((Get-Date) - $mp.AntivirusSignatureLastUpdated).TotalDays) }
            $mode = ''
            if ($mp.PSObject.Properties['AMRunningMode']) { $mode = ', Mode=' + $mp.AMRunningMode }
            $value = 'AVEnabled=' + $mp.AntivirusEnabled + ', RealTime=' + $mp.RealTimeProtectionEnabled + $mode
            if ($mp.AntivirusEnabled -and $mp.RealTimeProtectionEnabled) {
                $protected = $true
                if ($null -ne $age -and $age -le $AVMaxAgeDays) { Add-Result 'ANTIVIRUS' 'Microsoft Defender Antivirus' 'OK' $value ('SignatureAgeDays=' + $age) -Source 'Get-MpComputerStatus' }
                else { Add-Result 'ANTIVIRUS' 'Microsoft Defender Antivirus' 'WARNING' $value ('SignatureAgeDays=' + $age) -Recommendation 'Update Defender signatures before IPU.' -Source 'Get-MpComputerStatus' }
            } else {
                Add-Result 'ANTIVIRUS' 'Microsoft Defender Antivirus' 'INFO' $value 'Passive or disabled - expected when another product is primary.' -Source 'Get-MpComputerStatus'
            }
        } catch {
            Write-Swallowed $_
            Add-Result 'ANTIVIRUS' 'Microsoft Defender Antivirus' 'INFO' ('Service ' + $defenderService.State + ', ' + $defenderService.StartMode) ('Status not readable: ' + $_.Exception.Message) -Recommendation 'Usually means Defender is disabled because another product is primary.' -Source 'Get-MpComputerStatus'
        }
    }

    # Third-party AV/EDR by product name, service and driver.
    $epp = Find-DetectionMatch $script:DetectionPatterns.EndpointProtection $script:Data.Apps $script:Data.Services $script:Data.DriverNames
    $products = @()
    foreach ($m in $epp) {
        $running = @($m.Services | Where-Object { $_.State -eq 'Running' }).Count
        $val = 'Applications=' + @($m.Apps).Count + ', Services=' + @($m.Services).Count + ' (' + $running + ' running), Drivers=' + @($m.Drivers).Count
        if ($m.Label -like 'Microsoft Defender for Endpoint*') {
            $sense = @($m.Services | Where-Object { $_.Name -eq 'Sense' }) | Select-Object -First 1
            $senseState = 'absent'; if ($sense) { $senseState = [string]$sense.State }
            $onboarding = (Get-RegistryValueSafe 'HKLM:\SOFTWARE\Microsoft\Windows Advanced Threat Protection\Status' 'OnboardingState').Value
            $d = Get-DefenderEndpointDecision $senseState $onboarding
            if (-not $d.Active) {
                Add-Result 'ANTIVIRUS' $m.Label 'INFO' $d.Text (Get-DetectionEvidence $m) -Source 'Win32_Service, Windows Advanced Threat Protection\Status'
                continue
            }
            $val = $d.Text
        }
        $protected = $true
        $products += (Get-DetectionProductName $m)
        Add-Result 'ANTIVIRUS' $m.Label 'WARNING' $val (Get-DetectionEvidence $m) -Recommendation ('Confirm this version supports ' + $target + ' and get the vendor''s IPU procedure. Many AV/EDR agents must be upgraded before, or paused during, Setup; their drivers are a common cause of rollback.') -Source 'Uninstall registry, Win32_Service, drivers' -Link $m.Link -LinkTitle $m.LinkTitle
    }
    $script:Data.EndpointProducts = $products
    if (-not $protected) {
        Add-Result 'ANTIVIRUS' 'EndpointProtection' 'MANUAL' 'No active antivirus or EDR recognised' '' -Recommendation 'Verify endpoint protection manually. If a product is installed under an unknown name, add it to the detection patterns.' -Source 'Get-MpComputerStatus, uninstall registry, services, drivers'
    }

    foreach ($m in (Find-DetectionMatch $script:DetectionPatterns.SecurityTools $script:Data.Apps $script:Data.Services $script:Data.DriverNames)) {
        $tool = Get-SecurityToolDecision @($m.Drivers) $target
        Add-Result 'SECURITY' $m.Label 'WARNING' ('Applications=' + @($m.Apps).Count + ', Services=' + @($m.Services).Count + ', Drivers=' + @($m.Drivers).Count) (Get-DetectionEvidence $m) -Recommendation $tool.Recommendation -Kind $tool.Kind -Source 'Uninstall registry, Win32_Service, drivers'
    }

    if (Test-CommandAvailable 'Get-AppLockerPolicy') {
        try {
            $policy = Get-AppLockerPolicy -Effective -ErrorAction Stop
            $count = 0; foreach ($c in $policy.RuleCollections) { $count += [int]$c.Count }
            if ($count -gt 0) { Add-Result 'SECURITY' 'AppLocker' 'WARNING' ('EffectiveRules=' + $count) '' -Recommendation 'Confirm Windows Setup ($WINDOWS.~BT) and post-upgrade binaries are allowed.' -Source 'Get-AppLockerPolicy' }
            else { Add-Result 'SECURITY' 'AppLocker' 'INFO' 'No effective rules' -Source 'Get-AppLockerPolicy' }
        } catch { Write-Swallowed $_; Add-Result 'SECURITY' 'AppLocker' 'MANUAL' 'The effective AppLocker policy could not be read' $_.Exception.Message -Recommendation 'Check Local Security Policy > Application Control Policies by hand: Setup and the new binaries must be allowed.' -Kind 'Finding' -Source 'Get-AppLockerPolicy' }
    }
    if (Test-CommandAvailable 'Get-BitLockerVolume') {
        # The system drive (#258); the row keeps its name 'BitLocker C:'.
        $sysDrive = Get-SystemDrive
        try {
            $bl = Get-BitLockerVolume -MountPoint $sysDrive -ErrorAction Stop
            if ([string]$bl.ProtectionStatus -eq 'On') { Add-Result 'SECURITY' 'BitLocker C:' 'WARNING' ('Protection=On, Method=' + $bl.EncryptionMethod) '' -Recommendation 'Confirm the recovery key is escrowed and retrievable before IPU.' -Source 'Get-BitLockerVolume' }
            else { Add-Result 'SECURITY' 'BitLocker C:' 'INFO' ('Protection=' + $bl.ProtectionStatus) -Source 'Get-BitLockerVolume' }
        } catch { Write-Swallowed $_; Add-Result 'SECURITY' 'BitLocker C:' 'MANUAL' ('The BitLocker state of ' + $sysDrive + ' could not be read') $_.Exception.Message -Recommendation ('Run manage-bde -status ' + $sysDrive + ' by hand; confirm the recovery key is escrowed if protection is on.') -Kind 'Finding' -Source 'Get-BitLockerVolume' }
    }
    if (Test-CommandAvailable 'Confirm-SecureBootUEFI') {
        try { Add-Result 'SECURITY' 'SecureBoot' 'INFO' ('Enabled=' + (Confirm-SecureBootUEFI -ErrorAction Stop)) -Source 'Confirm-SecureBootUEFI' }
        catch {
            $sb = Get-SecureBootDecision $_.Exception.GetType().Name $_.Exception.Message
            if ($sb.Kind -eq 'LegacyBios') { Add-Result 'SECURITY' 'SecureBoot' $sb.Status $sb.Value -Source 'Confirm-SecureBootUEFI' }
            else { Write-Swallowed $_; Add-Result 'SECURITY' 'SecureBoot' $sb.Status $sb.Value $_.Exception.Message -Recommendation 'Run Confirm-SecureBootUEFI in an elevated session by hand.' -Kind 'Finding' -Source 'Confirm-SecureBootUEFI' }
        }
    }
    if (Test-CommandAvailable 'Get-Tpm') {
        try { $tpm = Get-Tpm -ErrorAction Stop; Add-Result 'SECURITY' 'TPM' 'INFO' ('Present=' + $tpm.TpmPresent) ('Ready=' + $tpm.TpmReady) -Source 'Get-Tpm' } catch { Write-Swallowed $_; Add-Result 'SECURITY' 'TPM' 'MANUAL' 'The TPM state could not be read' $_.Exception.Message -Recommendation 'Run Get-Tpm (or tpm.msc) by hand.' -Kind 'Finding' -Source 'Get-Tpm' }
    }
    if (@($script:Data.FilterDrivers).Count -gt 0) {
        Add-Result 'SECURITY' 'FileSystemFilterDrivers' 'INFO' ('Count=' + @($script:Data.FilterDrivers).Count) (@($script:Data.FilterDrivers) -join ', ') -Recommendation 'If a previous IPU failed with 0xC1900101 (driver), review the non-Microsoft filter drivers.' -Source 'fltmc filters'
    }
}

# ---------------------------------------------------------------------------
# RDP access / policy evidence (called by the 'rdp' check)
# ---------------------------------------------------------------------------
# Local policy backup (LGPO /b and /parse only, never an import) and the computer RSoP, into the evidence folder.
function Save-RdpPolicyEvidence {
    param($root, $lgpoRoot, $stamp, $review)
    # LGPO backup (local policy only; never imports).
    # An empty -LgpoExe skips LGPO on purpose (#150). Windows PowerShell
    # rejects Test-Path with an empty path, so test for it first.
    if (-not $LgpoExe) {
        Add-Result 'POLICY_EVIDENCE' 'LocalGroupPolicyBackup' 'INFO' 'LGPO disabled (-LgpoExe is empty) - local policy backup skipped' -Source 'Parameter'
    } elseif (Test-Path -LiteralPath $LgpoExe -PathType Leaf) {
        $r = Invoke-NativeCapture $LgpoExe @('/b',$lgpoRoot,'/n',('Pre-IPU-' + $stamp)) 120
        $r.Output | Out-File -LiteralPath (Join-Path $root 'LGPO-Backup-Output.txt') -Encoding UTF8
        if ($r.ExitCode -eq 0) { Add-Result 'POLICY_EVIDENCE' 'LocalGroupPolicyBackup' 'OK' $lgpoRoot -Source 'LGPO.exe /b' }
        else { Add-Result 'POLICY_EVIDENCE' 'LocalGroupPolicyBackup' 'MANUAL' ('ExitCode=' + $r.ExitCode) $r.Error -Recommendation 'Review the LGPO output if a restorable local-policy copy is required.' -Kind 'Finding' -Source 'LGPO.exe /b' }
        foreach ($pol in @(
            @{ Scope='Machine'; Mode='/m'; Path=(Join-Path $env:windir 'System32\GroupPolicy\Machine\Registry.pol') },
            @{ Scope='User'; Mode='/u'; Path=(Join-Path $env:windir 'System32\GroupPolicy\User\Registry.pol') })) {
            if (Test-Path -LiteralPath $pol.Path) {
                $parsed = Join-Path $root ('Local-Policy-' + $pol.Scope + '-RegistryPol.txt')
                (Invoke-NativeCapture $LgpoExe @('/parse',$pol.Mode,$pol.Path) 60).Output | Out-File -LiteralPath $parsed -Encoding UTF8
                Add-Result 'POLICY_EVIDENCE' ('LocalRegistryPolicy-' + $pol.Scope) 'INFO' $parsed -Source 'LGPO.exe /parse'
            }
        }
    } else {
        Add-Result 'POLICY_EVIDENCE' 'LocalGroupPolicyBackup' 'INFO' 'LGPO.exe not present - local policy backup skipped' $LgpoExe -Recommendation 'Optional: place LGPO.exe at this path to keep a restorable local-policy backup.' -Source 'File check'
    }

    # Resultant Set of Policy.
    $gpresult = Join-Path $env:windir 'System32\gpresult.exe'
    $gpText = Invoke-NativeCapture $gpresult @('/Scope','Computer','/Z') 180
    $gpText.Output | Out-File -LiteralPath (Join-Path $root 'GPResult-Computer.txt') -Encoding UTF8
    $gpHtml = Invoke-NativeCapture $gpresult @('/Scope','Computer','/H',(Join-Path $root 'GPResult-Computer.html'),'/F') 180
    if ($gpText.ExitCode -eq 0 -or $gpHtml.ExitCode -eq 0) { Add-Result 'POLICY_EVIDENCE' 'ComputerRSoP' 'OK' (Join-Path $root 'GPResult-Computer.html') -Source 'gpresult' }
    else { $review.Add('gpresult did not return computer policy'); Add-Result 'POLICY_EVIDENCE' 'ComputerRSoP' 'MANUAL' ('Exit=' + $gpText.ExitCode + '/' + $gpHtml.ExitCode) -Recommendation 'Collect RSoP manually.' -Kind 'Finding' -Source 'gpresult' }
}

# Is incoming RDP enabled, by policy and in effect.
function Invoke-RdpEnablementAssessment {
    param($hard, $review, $policyPath, $tsPath)
    $polDeny = Get-RegistryValueSafe $policyPath 'fDenyTSConnections'
    $effDeny = Get-RegistryValueSafe $tsPath 'fDenyTSConnections'
    if ($polDeny.Exists -and [int]$polDeny.Value -eq 1) { $hard.Add('Group Policy disables incoming RDP') }
    if ($effDeny.Exists -and [int]$effDeny.Value -ne 0) { $hard.Add('Incoming RDP is disabled (fDenyTSConnections)') }
    if (-not $effDeny.Exists) { $review.Add('RDP enablement value not found') }
    Add-Result 'RDP' 'RemoteConnections' 'INFO' ('Policy=' + $(if ($polDeny.Exists) { $polDeny.Value } else { 'NotConfigured' })) ('Effective=' + $(if ($effDeny.Exists) { $effDeny.Value } else { 'Unknown' })) -Source 'Terminal Services registry'
}

# Listener port and Network Level Authentication (a security observation, not an IPU blocker).
function Invoke-RdpNlaAssessment {
    param($port, $policyPath, $tcpPath)
    $nla = Get-RegistryValueSafe $tcpPath 'UserAuthentication'
    $script:Data.NlaState = 'Unknown'
    if ($nla.Exists) { $script:Data.NlaState = $(if ([int]$nla.Value -eq 0) { 'Off' } else { 'On' }) }
    if ($nla.Exists -and $script:Data.Snapshot) { $script:Data.Snapshot.Nla = $script:Data.NlaState }
    Add-Result 'RDP' 'Listener' 'INFO' ('Port=' + $port) ('NLA=' + $(if ($nla.Exists) { $nla.Value } else { 'Unknown' })) -Source 'RDP-Tcp registry'
    if ($nla.Exists -and [int]$nla.Value -eq 0) {
        $nlaPolicy = Get-RegistryValueSafe $policyPath 'UserAuthentication'
        if ($nlaPolicy.Exists) {
            Add-Result 'RDP' 'NetworkLevelAuthentication' 'WARNING' 'Disabled' 'Not an IPU blocker - a security observation. Set by Group Policy.' -Recommendation 'RDP accepts connections before the user is authenticated. NLA is set by Group Policy: change the GPO (Require user authentication for remote connections by using Network Level Authentication), not the server.' -Kind 'Observation' -Source 'Terminal Services policy UserAuthentication'
        } else {
            Add-Result 'RDP' 'NetworkLevelAuthentication' 'WARNING' 'Disabled' 'Not an IPU blocker - a security observation.' -Recommendation 'RDP accepts connections before the user is authenticated. Enable NLA unless a documented client requirement prevents it.' -Kind 'Observation' -Source 'RDP-Tcp UserAuthentication' -Command (Get-RecommendationCommand 'EnableNla').Command -CommandKind 'Change'
        }
    }
}

# TermService, the TCP listener and the firewall rule.
function Invoke-RdpListenerAssessment {
    param($hard, $review, $port)
    $svc = @($script:Data.Services | Where-Object { $_.Name -eq 'TermService' }) | Select-Object -First 1
    if (-not $svc) { $hard.Add('TermService not found') }
    elseif ($svc.StartMode -eq 'Disabled') { $hard.Add('TermService is disabled') }
    elseif ($svc.State -ne 'Running') { $review.Add('TermService is not running') }

    $listening = $false; $listenerUnknown = $false
    if (Test-CommandAvailable 'Get-NetTCPConnection') {
        try { $listening = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction Stop).Count -gt 0 }
        catch {
            # No listener raises ObjectNotFound; any other error means the query failed, which says nothing about the port (#242).
            if (-not (Test-NotFoundError $_)) { $listenerUnknown = $true; Write-Swallowed $_; $review.Add('The listener query failed: ' + $_.Exception.Message) }
        }
    }
    if (-not $listening -and -not $listenerUnknown) { $hard.Add('Nothing listening on TCP/' + $port) }

    # Firewall: only relevant when at least one profile is enabled.
    if (Test-CommandAvailable 'Get-NetFirewallRule') {
        try {
            $enabledProfiles = @(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop | Where-Object { [string]$_.Enabled -eq 'True' })
            if ($enabledProfiles.Count -eq 0) {
                Add-Result 'RDP' 'FirewallRDPAllow' 'INFO' 'Windows Firewall disabled on all profiles' -Source 'Get-NetFirewallProfile'
            } else {
                $rules = @(Get-NetFirewallRule -PolicyStore ActiveStore -ErrorAction Stop | Where-Object { [string]$_.Direction -eq 'Inbound' -and [string]$_.Enabled -eq 'True' -and [string]$_.Action -eq 'Allow' -and ($_.Name -like 'RemoteDesktop*' -or $_.DisplayGroup -match 'Remote Desktop') })
                if ($rules.Count -gt 0) { Add-Result 'RDP' 'FirewallRDPAllow' 'OK' ('EnabledAllowRules=' + $rules.Count) -Source 'Get-NetFirewallRule' }
                else { $review.Add('No enabled standard Remote Desktop firewall rule (a custom rule may exist)'); Add-Result 'RDP' 'FirewallRDPAllow' 'WARNING' 'No enabled standard RDP allow rule' -Recommendation 'Check for a custom rule and upstream firewalls.' -Kind 'Observation' -Source 'Get-NetFirewallRule' }
            }
        } catch { $review.Add('Firewall rules could not be read') }
    }
}

# User rights and Remote Desktop Users.
function Invoke-RdpUserRightAssessment {
    param($hard, $review, $root, $folderOk)
    # User rights. A populated Deny right is normal hardening and is recorded
    # as evidence only; an empty Allow right is a real problem.
    if ($folderOk) {
        $inf = Join-Path $root 'Effective-User-Rights.inf'
        $null = Invoke-NativeCapture (Join-Path $env:windir 'System32\secedit.exe') @('/export','/cfg',$inf,'/areas','USER_RIGHTS','/quiet') 120
        if (Test-Path -LiteralPath $inf) {
            $lines = @(Get-Content -LiteralPath $inf)
            foreach ($right in @('SeRemoteInteractiveLogonRight','SeDenyRemoteInteractiveLogonRight')) {
                $line = @($lines | Where-Object { $_ -match ('^\s*' + $right + '\s*=') }) | Select-Object -First 1
                $accounts = @()
                if ($line) { foreach ($a in @(((($line -split '=',2)[1]).Trim()) -split ',' | Where-Object { $_.Trim() })) { $accounts += (Resolve-PolicyAccountName $a) } }
                if ($right -eq 'SeRemoteInteractiveLogonRight' -and $accounts.Count -eq 0) { $hard.Add('Nobody holds "Allow log on through Remote Desktop Services"') }
                $text = 'No identities'; if ($accounts.Count -gt 0) { $text = $accounts -join ' | ' }
                Add-Result 'RDP' $right 'INFO' $text -Recommendation 'Check the change engineer''s account (and nested groups) against Allow and Deny.' -Source 'secedit /export'
            }
        } else { $review.Add('User rights could not be exported') }
    }
    $rdu = Get-LocalGroupMembersBySid 'S-1-5-32-555'
    Add-Result 'RDP' 'RemoteDesktopUsersGroup' 'INFO' $(if ($rdu.Count -gt 0) { $rdu -join ' | ' } else { 'No members' }) -Source 'Local group S-1-5-32-555'
}

# Drive redirection (machine policy, listener, loaded user policies): adds the reasons it is blocked to $driveBlock.
function Find-RdpDriveBlock {
    param($driveBlock, $policyPath, $tcpPath)
    $polCdm = Get-RegistryValueSafe $policyPath 'fDisableCdm'
    $tcpCdm = Get-RegistryValueSafe $tcpPath 'fDisableCdm'
    if ($polCdm.Exists -and [int]$polCdm.Value -eq 1) { $driveBlock.Add('Machine policy fDisableCdm=1') }
    if ($tcpCdm.Exists -and [int]$tcpCdm.Value -eq 1) { $driveBlock.Add('RDP-Tcp fDisableCdm=1') }
    # SilentlyContinue: Loaded user hives only add per-user policy evidence; the machine settings are read above.
    foreach ($sid in @(Get-ChildItem Registry::HKEY_USERS -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^S-1-5-21-[\d-]+$' } | ForEach-Object { $_.PSChildName })) {
        $u = Get-RegistryValueSafe ('Registry::HKEY_USERS\' + $sid + '\Software\Policies\Microsoft\Windows NT\Terminal Services') 'fDisableCdm'
        if ($u.Exists -and [int]$u.Value -eq 1) { $driveBlock.Add('User ' + (Resolve-PolicyAccountName $sid) + ' fDisableCdm=1') }
    }
}

# The RDP verdict (GO, REVIEW, NO-GO) and the drive redirection row.
function Add-RdpVerdictResult {
    param($hard, $review, $driveBlock)
    if ($hard.Count -gt 0) {
        $script:Data.RdpSummary = 'NO-GO: ' + ($hard -join '; ')
        Add-Result 'RDP' 'RDPAccessReadiness' 'ACTION' 'NO-GO' @(($hard -join ' | '),($review -join ' | ')) -Recommendation 'Fix the local RDP block and test an end-to-end logon, or plan console-only access for the change.' -Source 'Registry, service, listener, user rights'
    } elseif ($review.Count -gt 0) {
        $script:Data.RdpSummary = 'REVIEW: ' + ($review -join '; ')
        Add-Result 'RDP' 'RDPAccessReadiness' 'MANUAL' 'REVIEW' ($review -join ' | ') -Recommendation 'Test an end-to-end RDP logon with the account that will be used in the change window.' -Source 'Registry, service, listener, firewall'
    } else {
        $script:Data.RdpSummary = 'GO (no local blocker)'
        Add-Result 'RDP' 'RDPAccessReadiness' 'OK' 'GO' 'No local RDP blocker detected' -Recommendation 'Upstream firewalls, PAM and credentials are outside this check.' -Source 'Registry, service, listener, firewall'
    }
    if ($driveBlock.Count -gt 0) {
        $script:Data.DriveRedirection = 'BLOCKED: ' + ($driveBlock -join '; ')
        Add-Result 'RDP' 'DriveRedirection' 'WARNING' 'BLOCKED' ($driveBlock -join ' | ') -Recommendation 'If you plan to copy media or tools over an RDP-mapped drive, use another route (SA file transfer, share, mounted ISO).' -Source 'Terminal Services policy'
    } else {
        $script:Data.DriveRedirection = 'Allowed locally'
        Add-Result 'RDP' 'DriveRedirection' 'OK' 'ALLOWED LOCALLY' 'Destination/client policy not tested' -Source 'Terminal Services policy'
    }
}

# The CSV of the RDP rows, the optional zip and the evidence location row.
function Close-RdpPolicyEvidence {
    param($root, $zip)
    try {
        # -NoTypeInformation only on Windows PowerShell: obsolete, and warns, on 7.4+ (#430).
        $typeArgs = @{}
        if ($PSVersionTable.PSVersion.Major -lt 6) { $typeArgs['NoTypeInformation'] = $true }
        @($script:Results | Where-Object { $_.Area -in @('RDP','POLICY_EVIDENCE') }) | Export-Csv -LiteralPath (Join-Path $root 'RDP-Policy-Assessment.csv') -Delimiter ';' -Encoding UTF8 @typeArgs
    } catch { Write-Swallowed $_ }
    if ($CreatePolicyEvidenceZip) {
        try {
            if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
            New-ZipFromFolder $root $zip
            $script:Data.PolicyEvidence = $zip
        } catch { Add-Result 'POLICY_EVIDENCE' 'EvidenceArchive' 'MANUAL' 'ZIP creation failed' $_.Exception.Message -Recommendation 'Retrieve the folder directly.' -Kind 'Finding' }
    }
    Add-Result 'POLICY_EVIDENCE' 'EvidenceLocation' 'INFO' $script:Data.PolicyEvidence $root -Source 'Local filesystem'
}

function Invoke-RdpPolicyAssessment {
    if (-not $EnableRDPPolicyEvidence) {
        Add-Result 'RDP' 'RDPAccessReadiness' 'MANUAL' 'REVIEW' 'Policy evidence disabled in SETTINGS' -Recommendation 'Test RDP end-to-end before relying on it during the change.'
        $script:Data.RdpSummary = 'REVIEW (not assessed)'; $script:Data.DriveRedirection = 'Not assessed'
        return
    }
    $hard = New-Object System.Collections.Generic.List[string]
    $review = New-Object System.Collections.Generic.List[string]
    $driveBlock = New-Object System.Collections.Generic.List[string]

    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture)
    $root = Join-Path (Get-EvidenceFolderPath $EvidenceRoot 'Policy' $PolicyEvidenceRoot) ($script:SafeComputerName + '-IPU-Policy-' + $stamp)
    $lgpoRoot = Join-Path $root 'LGPO-Backup'
    $zip = $root + '.zip'
    $script:Data.PolicyEvidence = $root
    $folderOk = $true
    try {
        $null = Initialize-EvidenceFolder 'Policy'
        $null = Initialize-OutputFolder $root
        New-Item -ItemType Directory -Path $lgpoRoot -Force | Out-Null
    }
    catch { $folderOk = $false; $review.Add('Evidence folder could not be created'); Add-Result 'POLICY_EVIDENCE' 'EvidenceFolder' 'MANUAL' $root $_.Exception.Message -Recommendation 'Make the evidence folder writable and re-run.' -Kind 'Finding' }

    if ($folderOk) { Save-RdpPolicyEvidence $root $lgpoRoot $stamp $review }

    $policyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services'
    $tsPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
    $tcpPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp'

    Invoke-RdpEnablementAssessment $hard $review $policyPath $tsPath

    $port = 3389
    $portValue = Get-RegistryValueSafe $tcpPath 'PortNumber'
    if ($portValue.Exists) { $port = [int]$portValue.Value }
    Invoke-RdpNlaAssessment $port $policyPath $tcpPath
    Invoke-RdpListenerAssessment $hard $review $port
    Invoke-RdpUserRightAssessment $hard $review $root $folderOk
    Find-RdpDriveBlock $driveBlock $policyPath $tcpPath
    Add-RdpVerdictResult $hard $review $driveBlock
    if ($folderOk) { Close-RdpPolicyEvidence $root $zip }
}
# Chapter: Backup, services and checklist (docs/checks.md).
# Each check is one function; Register-AssessmentCheck (50-checks.ps1) lists them in run order.

function Invoke-BackupCheck {
    $backup = Find-DetectionMatch $script:DetectionPatterns.Backup $script:Data.Apps $script:Data.Services
    foreach ($m in $backup) {
        Add-Result 'BACKUP' $m.Label 'INFO' ('Applications=' + @($m.Apps).Count + ', Services=' + @($m.Services).Count) (Get-DetectionEvidence $m) -Source 'Uninstall registry, Win32_Service'
    }
    if ($backup.Count -eq 0) {
        Add-Result 'BACKUP' 'GuestBackupAgent' 'INFO' 'No recognized in-guest backup agent' 'VM-level backup is invisible from inside the guest; this does not mean the server is unprotected.' -Source 'Uninstall registry, Win32_Service'
    }

    $vss = Invoke-NativeCapture (Join-Path $env:windir 'System32\vssadmin.exe') @('list','writers') 120
    $writers = ConvertFrom-VssWriterOutput $vss.Lines
    if ($vss.TimedOut -or $writers.Count -eq 0) {
        Add-Result 'BACKUP' 'VSSWriters' 'MANUAL' 'VSS writer state could not be read' @(('TimedOut=' + $vss.TimedOut),$vss.Error) -Recommendation 'Run "vssadmin list writers" manually; failed writers break application-consistent backups and snapshots.' -Kind 'Finding' -Source 'vssadmin list writers'
    }
    $failed = 0; $unclassified = @()
    $noError = Get-VssNoErrorText $writers
    foreach ($w in $writers) {
        $st = Get-VssWriterStatus $w $noError
        if ($st -eq 'ACTION') { $failed++ }
        # A writer whose last-error text cannot be judged (#476) is listed as
        # INFO; the MANUAL finding below counts all of them once. A MANUAL
        # evidence row is refused by Add-Result and ended the check.
        if ($st -eq 'MANUAL') {
            $unclassified += $w.Name
            Add-Result 'BACKUP' ('VSS writer: ' + $w.Name) 'INFO' ('[' + $w.StateCode + '] ' + $w.StateText) @($w.LastError, 'Last error not classified; see VSSWritersUnclassified') -Kind 'Evidence' -Source 'vssadmin list writers'
        } else {
            Add-Result 'BACKUP' ('VSS writer: ' + $w.Name) $st ('[' + $w.StateCode + '] ' + $w.StateText) $w.LastError -Kind 'Evidence' -Source 'vssadmin list writers'
        }
    }
    if ($unclassified.Count -gt 0) {
        Add-Result 'BACKUP' 'VSSWritersUnclassified' 'MANUAL' ('Writers=' + $unclassified.Count) $unclassified -Recommendation 'These writers are stable, but their last-error text is empty or in a wording the script cannot judge. Run "vssadmin list writers" and confirm that each of them reports no error.' -Kind 'Finding' -Source 'vssadmin list writers'
    }
    if ($failed -gt 0) {
        Add-Result 'BACKUP' 'VSSWriters' 'ACTION' ('FailedWriters=' + $failed) -Recommendation 'Resolve VSS writer errors (often fixed by restarting the owning service) so the pre-change backup/snapshot is application-consistent.' -Source 'vssadmin list writers'
    }
    foreach ($prov in @(Get-CimSafe 'Win32_ShadowProvider')) {
        $st = 'OK'; $rec = ''
        if ($prov.Name -notmatch '^Microsoft (Software|File Share) Shadow Copy provider') { $st = 'WARNING'; $rec = 'Third-party VSS provider: confirm it supports the target OS.' }
        Add-Result 'BACKUP' ('VSS provider: ' + $prov.Name) $st ('Version=' + $prov.Version) -Recommendation $rec -Kind 'Observation' -Source 'Win32_ShadowProvider'
    }
}

function Invoke-ServicesCheck {
    $auto = @($script:Data.Services | Where-Object { $_.StartMode -eq 'Auto' })
    $autoStopped = @($auto | Where-Object { $_.State -ne 'Running' })
    Add-Result 'SERVICES' 'AutomaticServices' 'INFO' ('Total=' + $auto.Count) ('NotRunning=' + $autoStopped.Count) -Recommendation 'Save this list. After IPU, compare which Automatic services are running to spot what did not come back.' -Source 'Win32_Service'
    foreach ($s in @($script:Data.Services | Where-Object { $_.StartName })) { Add-RedactionLiteral ([string]$s.StartName) 'ACCOUNT' }
    foreach ($s in @($script:Data.Services | Where-Object { $_.StartMode -in @('Auto','Manual') } | Sort-Object StartMode,DisplayName)) {
        Add-Result 'SERVICES' $s.Name 'INFO' $s.DisplayName @(('State=' + $s.State),('StartMode=' + $s.StartMode),('LogOnAs=' + $s.StartName)) -Source 'Win32_Service'
    }
}

function Invoke-TasksCheck {
    if (-not (Test-CommandAvailable 'Get-ScheduledTask')) {
        # Not a clean result (#478): the tasks were not listed, and the snapshot gets no Tasks list.
        Add-Result 'TASKS' 'ScheduledTasks' 'MANUAL' 'Get-ScheduledTask unavailable' -Recommendation 'List the scheduled tasks by hand (schtasks /query /fo list /v) and note the ones outside \Microsoft, with the account each runs as.' -Kind 'Finding' -Source 'ScheduledTasks module'
        return
    }
    $named = @(); $perUser = 0; $taskNames = @()
    foreach ($t in @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -notlike '\Microsoft\*' } | Sort-Object TaskPath,TaskName)) {
        $user = [string]$t.Principal.UserId
        if (-not $user) { $user = [string]$t.Principal.GroupId }
        $actions = @($t.Actions | ForEach-Object { (([string]$_.Execute) + ' ' + ([string]$_.Arguments)).Trim() } | Where-Object { $_ }) -join '; '
        # Credentials on a task's command line never go into a report (GHSA-3xmq-62gm-6hxj).
        $hidden = Hide-CommandLineSecret $actions
        $actions = $hidden.Text
        $fullName = $t.TaskPath + $t.TaskName
        $isBuiltIn = Test-BuiltInTaskAccount $user ([string]$t.Principal.LogonType)
        if ($user -and -not $isBuiltIn) { Add-RedactionLiteral $user 'ACCOUNT' }
        # A task folder is named by whoever made it, often after the customer
        # or the product (GHSA-232q).
        foreach ($segment in @(([string]$t.TaskPath) -split '\\' | Where-Object { $_ })) { Add-RedactionLiteral $segment 'NAME' }
        $taskNames += $fullName
        # Windows' own per-user feed tasks: one line for all of them (#214).
        if (Test-WindowsPerUserTask $fullName) { $perUser++; continue }
        $detail = @(('State=' + $t.State),('Action=' + $actions))
        if ($hidden.Masked) { $detail += 'Note=A password or token in the arguments was masked.' }
        Add-Result 'TASKS' $fullName 'INFO' ('RunAs=' + $user) $detail -Source 'Get-ScheduledTask'
        if ($user -and -not $isBuiltIn) { $named += ($fullName + ' (' + $user + ')') }
    }
    # Only now, after every task was read (#478).
    if ($script:Data.Snapshot) { $script:Data.Snapshot.Tasks = @($taskNames) }
    if ($perUser -gt 0) {
        Add-Result 'TASKS' 'WindowsPerUserTasks' 'INFO' ('Count=' + $perUser) 'User_Feed_Synchronization-{GUID}: created by Windows for each user who signed in; they run as that user.' -Recommendation 'Not relevant for the upgrade.' -Source 'Get-ScheduledTask'
    }
    if ($named.Count -gt 0) {
        Add-Result 'TASKS' 'TasksWithNamedAccounts' 'WARNING' ('Count=' + $named.Count) $named -Recommendation 'These tasks run as named accounts with stored credentials. Confirm the passwords are known/managed and test the tasks after IPU.' -Kind 'Observation' -Source 'Get-ScheduledTask'
    }
}

function Invoke-ChecklistCheck {
    $isVM = ($script:Data.Platform.Type -eq 'Virtual')
    $fallback = 'Confirm a tested bare-metal recovery path and a recent successful backup.'
    if ($isVM) { $fallback = 'Confirm a recent successful backup externally, snapshot eligibility (' + $script:Data.Platform.Hypervisor + ') and the approved snapshot procedure.' }
    Add-Result 'CHECKLIST' 'Backup and fallback' 'MANUAL' 'Cannot be proven from inside the guest' -Recommendation $fallback -Kind 'Checklist'
    Add-Result 'CHECKLIST' 'Credentials and console access' 'MANUAL' 'Not provable by an unattended inventory' -Recommendation 'Validate domain logon, PAM checkout and local fallback credentials, plus console (vCenter/iLO/iDRAC) access in case network logon fails.' -Kind 'Checklist'
    $lic = Get-TargetLicensingDecision ([string]$script:Data.ActivationKind) ([string]$script:Data.KmsEndpoint) $TargetServerVersion
    Add-Result 'CHECKLIST' 'Target licensing' 'MANUAL' $lic.Value -Recommendation $lic.Text -Kind 'Checklist'
    $media = $script:Data.RecommendedMedia; if (-not $media) { $media = 'See Upgrade path section' }
    Add-Result 'CHECKLIST' 'Installation media' 'MANUAL' $media -Recommendation 'Use media with the exact edition, installation type and language listed. Start Setup with /ResizeRecoveryPartition Disable, so Setup does not shrink C: to add a recovery partition after it (#161). Optional pre-flight: setup.exe /auto upgrade /compat scanonly with the same media.' -Kind 'Checklist' -Command (Get-RecommendationCommand 'SetupNoRecoveryPartition').Command -CommandKind 'Change' -Link $script:DocLinks.SetupOptions.Url -LinkTitle $script:DocLinks.SetupOptions.Title
    Add-Result 'CHECKLIST' 'Application owner sign-off' 'MANUAL' 'Required for every listed workload' -Recommendation 'Get sign-off from each workload owner, including a post-upgrade test plan.' -Kind 'Checklist'
    Add-Result 'CHECKLIST' 'Monitoring and management agents' 'MANUAL' 'Backend communication cannot be proven locally' -Recommendation 'Confirm SA, UD and Operations agents are reporting in the backend before the change; verify again afterwards.' -Kind 'Checklist'
}
# =============================================================================
# 6. HTML/JSON REPORT
# =============================================================================
function ConvertTo-HtmlText {
    param([object]$Value)
    if ($null -eq $Value) { return '' }
    return [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

function New-StatusBadge {
    param([string]$Status)
    return '<span class="badge s-' + (ConvertTo-HtmlText $Status.ToLowerInvariant()) + '">' + (ConvertTo-HtmlText $Status) + '</span>'
}

function Get-AreaName {
    param([string]$Area)
    if ($script:AreaMap.ContainsKey($Area)) { return $script:AreaMap[$Area].Name }
    return $Area
}

function Get-ResultText {
    param($Results, [string]$Area, [string]$Item)
    $r = @($Results | Where-Object { $_.Area -eq $Area -and $_.Item -eq $Item }) | Select-Object -First 1
    if (-not $r) { return '' }
    return (@($r.Value,$r.Details) | Where-Object { $_ }) -join ' | '
}

function Get-CoverageNotice {
    # Pure: splits the checks that did not complete into problems (failed,
    # timed out, or skipped because the time budget ran out - their areas are
    # incomplete) and checks not run by choice (switched off, no media,
    # not applicable), each with a plain-language sentence.
    param([object[]]$CheckRuns, [string]$Target = 'the target release')
    $problems = @(); $byChoice = @()
    foreach ($run in @($CheckRuns)) {
        if ($run.Outcome -eq 'Completed') { continue }
        $msg = [string]$run.Message
        if ($run.Outcome -eq 'Skipped' -and $msg -like 'Not applicable*') { continue }
        if ($run.Outcome -eq 'Skipped' -and $msg -like 'Not configured*') {
            if ($run.Id -eq 'compatscan') {
                $byChoice += ('Microsoft''s own upgrade check (Setup compatibility scan) was not run, because no ' + $Target + ' installation media was given. This is optional: to include it, run the assessment again with -TargetMediaPath set to the ISO, or a folder or share with the installation files.')
            } else {
                $byChoice += ($run.Name + ' was switched off for this run (' + ($msg -replace '^Not configured:\s*','') + '). Run it before the final go/no-go.')
            }
            continue
        }
        $why = 'did not finish'
        if ($run.Outcome -eq 'Failed') { $why = 'stopped with an error' }
        elseif ($run.Outcome -eq 'TimedOut') { $why = 'ran out of time' }
        # Only the budget skip blames the budget (#206); any other skip says why.
        elseif ($run.Outcome -eq 'Skipped' -and $msg -eq 'Time budget used up') { $why = 'was not started, the time budget was used up' }
        elseif ($run.Outcome -eq 'Skipped') { $why = $(if ($msg) { 'was skipped (' + $msg + ')' } else { 'was skipped' }) }
        $problems += ($run.Name + ' ' + $why)
    }
    return [pscustomobject]@{ Problems = $problems; ByChoice = $byChoice }
}

function Get-ProfileAclNote {
    # Pure (#261): RestrictOutputAcl from a profile file reaches the evidence
    # folders, but the report folder was created (or found) before the file
    # was read. '' when the profile does not set it.
    param([bool]$ProfileSetsIt, [string]$FolderState)
    if (-not $ProfileSetsIt) { return '' }
    $state = $FolderState; if (-not $state) { $state = 'unknown' }
    return ('RestrictOutputAcl: applies to the evidence folders only. The report folder was set up before the profile was read (' + $state + '); to change it, pass -RestrictOutputAcl as an argument.')
}

function Get-SaLogPathField {
    # Pure (#261): the LogPath field of the SA line names the log only when it
    # was written, so a FAILED line never points to a file that is not there.
    param([string]$LogPath, [bool]$Exists)
    if ($LogPath -and $Exists) { return $LogPath }
    return ''
}

function Get-CheckRunCount {
    # Pure (#261): the counts for the SA line. NotCompleted is what left a gap
    # (failed, timed out, or not started because the time budget ran out), the
    # same split as the coverage notice. Skipped is what was not run by choice
    # or does not apply (switched off, no media, not a print server, a SPECIAL
    # short report): it is not a gap.
    param([object[]]$CheckRuns)
    # No list, or a list with an empty entry, counts as nothing (#386).
    $runs = @(@($CheckRuns) | Where-Object { $_ })
    if ($runs.Count -eq 0) { return [pscustomobject]@{ Total = 0; NotCompleted = 0; Skipped = 0 } }
    $notCompleted = @((Get-CoverageNotice $runs).Problems).Count
    $other = @($runs | Where-Object { $_.Outcome -ne 'Completed' }).Count
    return [pscustomobject]@{ Total = $runs.Count; NotCompleted = $notCompleted; Skipped = ($other - $notCompleted) }
}

function New-RecommendationHtml {
    # The "What to do" cell: recommendation text, then the command (labelled
    # Check or Change, with a copy button) and the documentation link (#79).
    param($Row)
    $html = ConvertTo-HtmlText $Row.Recommendation
    if ($Row.PSObject.Properties['Command'] -and $Row.Command) {
        $label = 'Check'; $hint = 'read-only'
        if ($Row.CommandKind -eq 'Change') { $label = 'Change'; $hint = 'run in the change window' }
        $cmd = ConvertTo-HtmlText $Row.Command
        $html += '<div class="cmd"><span class="ck ck-' + $label.ToLowerInvariant() + '" title="' + $hint + '">' + $label + '</span><code>' + $cmd + '</code><button type="button" class="copy" data-cmd="' + ($cmd -replace "`n", '&#10;') + '" aria-label="Copy the ' + $label.ToLowerInvariant() + ' command">Copy</button></div>'
    }
    if ($Row.PSObject.Properties['Link'] -and $Row.Link) {
        $title = $Row.LinkTitle; if (-not $title) { $title = $Row.Link }
        $html += '<div class="more">Read more: <a class="ext" href="' + (ConvertTo-HtmlText $Row.Link) + '" target="_blank" rel="noopener noreferrer">' + (ConvertTo-HtmlText $title) + '</a></div>'
    }
    return $html
}

function New-FindingTable {
    param($Rows, [switch]$WithCheckbox, [string]$Caption = 'Findings')
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<div class="scroll"><table><caption class="sr">' + (ConvertTo-HtmlText $Caption) + '</caption><thead><tr>')
    if ($WithCheckbox) { [void]$sb.Append('<th scope="col" class="cb">Done</th>') }
    [void]$sb.Append('<th scope="col">Status</th><th scope="col">Area</th><th scope="col">Item</th><th scope="col">Finding</th><th scope="col">What to do</th></tr></thead><tbody>')
    foreach ($r in $Rows) {
        [void]$sb.Append('<tr>')
        # A printable tick box: the glyph is hidden from screen readers, which
        # read the visible word "open" instead.
        if ($WithCheckbox) { [void]$sb.Append('<td class="cb"><span aria-hidden="true">&#x2610;</span> <span class="cbt">open</span></td>') }
        $finding = (@($r.Value,$r.Details) | Where-Object { $_ }) -join ' | '
        [void]$sb.Append('<td class="nw">' + (New-StatusBadge $r.Status) + '</td><td class="nw">' + (ConvertTo-HtmlText (Get-AreaName $r.Area)) + '</td><td class="item">' + (ConvertTo-HtmlText $r.Item) + '</td><td class="txt">' + (ConvertTo-HtmlText $finding) + '</td><td class="txt">' + (New-RecommendationHtml $r) + '</td></tr>')
    }
    [void]$sb.Append('</tbody></table></div>')
    return $sb.ToString()
}

function Get-ReportFact {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'CheckRuns', Justification = 'Used inside the factValue script block, which the analyzer does not follow.')]
    param([object[]]$Results, [object[]]$CheckRuns, [string]$Target, [bool]$isPost)
    # A fact a check sets: 'None detected' when the check completed without
    # finding anything, 'Not assessed' when the check did not complete.
    $factValue = {
        param($Value, [string]$CheckId)
        if ($Value) { return [string]$Value }
        $run = @($CheckRuns | Where-Object { $_.Id -eq $CheckId }) | Select-Object -First 1
        if ($run -and $run.Outcome -eq 'Completed') { return 'None detected' }
        return 'Not assessed'
    }
    $eppNames = @($Results | Where-Object { $_.Area -eq 'ANTIVIRUS' -and $_.Item -eq 'Microsoft Defender Antivirus' -and ($_.Status -eq 'OK' -or $_.Status -eq 'WARNING') } | ForEach-Object { $_.Item })
    if ($script:Data.EndpointProducts) { $eppNames += @($script:Data.EndpointProducts) }
    else { $eppNames += @($Results | Where-Object { $_.Area -eq 'ANTIVIRUS' -and $_.Status -eq 'WARNING' -and $_.Item -ne 'Microsoft Defender Antivirus' } | ForEach-Object { $_.Item }) }
    $epp = $eppNames -join ', '

    $facts = @(
        @('Current OS', (Get-ResultText $Results 'UPGRADE_PATH' 'CurrentOS')),
        @('Target', $target),
        @('Upgrade path', (Get-ResultText $Results 'UPGRADE_PATH' 'TargetUpgradePath')),
        @('Installation image to use', $script:Data.RecommendedMedia),
        @('Windows activation', (Get-ResultText $Results 'LICENSING' 'CurrentActivation')),
        @('Platform', (Get-ResultText $Results 'PLATFORM' 'PhysicalOrVirtual')),
        @('Domain role', $script:Data.DomainRoleText),
        @('AD location (OU)', $script:Data.AdLocation),
        @('UAC', $script:Data.UacSummary),
        @('SQL Server', (& $factValue $script:Data.SqlSummary 'sql')),
        @('Endpoint protection', (& $factValue $epp 'antivirus')),
        @('VMware Tools', (Get-ResultText $Results 'VMWARE' 'VMwareTools')),
        @('Setup compatibility scan', (Get-ResultText $Results 'COMPAT_SCAN' 'SetupCompatibilityScan')),
        @('RDP access', (Get-RdpAccessFact)),
        @('RDP drive redirection', $script:Data.DriveRedirection),
        @('C: drive', $script:Data.CSummary),
        @('C: extension', $script:Data.CExtension),
        @('Other drives low on space', $script:Data.DataVolumeSummary),
        @('Memory GB / logical CPUs', ((Get-ResultText $Results 'PERFORMANCE' 'MemoryGB') + ' / ' + (Get-ResultText $Results 'PERFORMANCE' 'LogicalProcessors'))),
        @('Evidence copies (unredacted)', $EvidenceRoot),
        @('Policy evidence', $script:Data.PolicyEvidence),
        @('Network evidence', $script:Data.NetworkEvidence),
        @('Machine-readable result', $(if ($WriteJson) { $script:JsonPath } else { 'Disabled' }))
    )
    if ($isPost) {
        $facts = @(
            @('Current OS', (Get-ResultText $Results 'UPGRADE_PATH' 'CurrentOS')),
            @('Target', $target),
            @('Upgrade result', (Get-ResultText $Results 'POST_UPGRADE' 'UpgradeReachedTarget')),
            @('Baseline', (Get-ResultText $Results 'POST_UPGRADE' 'Baseline')),
            @('Windows activation', (Get-ResultText $Results 'LICENSING' 'CurrentActivation')),
            @('RDP access', (Get-RdpAccessFact)),
            @('UAC', $script:Data.UacSummary),
            @('C: drive', $script:Data.CSummary),
            @('C: extension', $script:Data.CExtension),
            @('Other drives low on space', $script:Data.DataVolumeSummary),
            @('Endpoint protection', (& $factValue $epp 'antivirus'))
        )
    }
    return $facts
}

function Add-ReportHead {
    param($sb, [bool]$isPost)
    $e = ${function:ConvertTo-HtmlText}
    [void]$sb.AppendLine('<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">')
    [void]$sb.AppendLine('<title>' + (& $e $(if ($isPost) { 'IPU Post-Upgrade' } else { 'IPU Assessment' })) + ' - ' + (& $e $script:ComputerName) + '</title>')
    [void]$sb.AppendLine(@'
<style>
/* Colour tokens. Contrast (WCAG 2.1) is checked by the tests: text >= 4.5:1, focus outline >= 3:1, in both themes. */
:root{--ink:#16202e;--muted:#5d6a79;--line:#dde3ea;--bg:#f3f5f8;--panel:#ffffff;--navy:#16365f;--heading:#16365f;--th-bg:#eef2f7;--th-ink:#30475f;--focus:#16365f;--partial-bg:#fff4d6;--partial-ink:#5c4400;--partial-line:#e6c46a;--special:#0f4c5c;--blocker:#7a1717;--action:#b42318;--warning:#9a5800;--manual:#5b47a0;--ok:#17703a;--info:#4a6578;--change-ink:#b42318}
@media (prefers-color-scheme: dark){:root{--ink:#e6edf5;--muted:#a9b6c4;--line:#2c3947;--bg:#0e141b;--panel:#16202b;--heading:#a9c8f0;--th-bg:#1e2a37;--th-ink:#c5d3e0;--focus:#8fb8ff;--partial-bg:#3a2e0b;--partial-ink:#ffe08a;--partial-line:#7a6220;--change-ink:#ff9d8f}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.5 "Segoe UI",Arial,sans-serif}
a{color:var(--heading)}a:focus-visible{outline:3px solid var(--focus);outline-offset:2px}.partial a{color:inherit}
.wrap{max-width:1440px;margin:auto;padding:24px 16px}
.hero{background:var(--navy);color:#fff;padding:24px 28px;border-radius:12px}
.hero h1{margin:0 0 6px;font-size:24px;font-weight:600;text-wrap:balance}.hero p{margin:3px 0;color:#d5e1ee}
.verdict{margin-top:12px;font-size:16px}.verdict .badge{font-size:14px;padding:5px 12px}
.partial{background:var(--partial-bg);border:1px solid var(--partial-line);color:var(--partial-ink);border-radius:10px;padding:12px 16px;margin:14px 0;font-weight:600}
.cards{display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:10px;margin:16px 0}
.card{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:12px 14px;color:inherit;text-decoration:none;display:block}a.card:hover{border-color:var(--heading)}a.card:focus-visible{outline:3px solid var(--focus);outline-offset:2px}a.card b::after{content:" \2192";font-size:14px;color:var(--muted)}
.cmd{margin-top:6px;display:flex;flex-wrap:wrap;gap:6px;align-items:flex-start}.cmd code{flex:1 1 260px;font:12px/1.45 Consolas,'Cascadia Mono',monospace;background:var(--th-bg);color:var(--ink);border:1px solid var(--line);border-radius:6px;padding:4px 6px;overflow-wrap:anywhere;white-space:pre-wrap}
.ck{font-size:11px;font-weight:700;border-radius:4px;padding:2px 6px;border:1px solid var(--line);color:var(--ink)}.ck-change{border-color:var(--change-ink);color:var(--change-ink)}
.copy{display:none;font:inherit;font-size:12px;border:1px solid var(--line);background:var(--panel);color:var(--ink);border-radius:6px;padding:2px 8px;cursor:pointer}.js .copy{display:inline-block}.copy:focus-visible{outline:3px solid var(--focus);outline-offset:2px}
.more{margin-top:4px;font-size:12px}.more a{color:var(--heading)}
.chapters-note{color:var(--muted);margin:18px 2px 6px}.js-only{display:none}.js .js-only{display:inline}.tgl{font:inherit;font-size:12px;border:1px solid var(--line);background:var(--panel);color:var(--ink);border-radius:6px;padding:2px 8px;cursor:pointer}.tgl:focus-visible{outline:3px solid var(--focus);outline-offset:2px}
.note{background:var(--panel);border:1px solid var(--info);border-radius:10px;padding:12px 16px;margin:14px 0}.card b{display:block;font-size:24px;font-weight:650;font-variant-numeric:tabular-nums}.card small{color:var(--muted);font-size:12px;text-transform:uppercase;letter-spacing:.04em}
section,details{background:var(--panel);border:1px solid var(--line);border-radius:10px;margin:14px 0}
section{padding:18px 20px}h2{font-size:18px;margin:0 0 6px;color:var(--heading)}.lead{color:var(--muted);margin:0 0 12px}
summary{cursor:pointer;font-size:16px;font-weight:600;color:var(--heading);padding:14px 20px}summary:focus-visible{outline:3px solid var(--focus);outline-offset:2px;border-radius:8px}details>div{padding:0 20px 18px}
.badge{display:inline-block;color:#fff;font-weight:700;font-size:11px;letter-spacing:.03em;padding:3px 8px;border-radius:999px;white-space:nowrap}
.s-special{background:var(--special)}.s-blocker{background:var(--blocker)}.s-action{background:var(--action)}.s-warning{background:var(--warning)}.s-manual{background:var(--manual)}.s-ok{background:var(--ok)}.s-info{background:var(--info)}
.scroll{width:100%;overflow-x:auto}table{width:100%;border-collapse:collapse;min-width:860px}
th,td{text-align:left;vertical-align:top;border-bottom:1px solid var(--line);padding:8px;font-variant-numeric:tabular-nums}
th{background:var(--th-bg);color:var(--th-ink);font-size:11px;text-transform:uppercase;letter-spacing:.04em}
.nw{white-space:nowrap}.txt{overflow-wrap:anywhere}.item{min-width:150px;overflow-wrap:break-word}.cb{width:64px;white-space:nowrap;color:var(--muted)}.cb span[aria-hidden]{font-size:18px}.cbt{font-size:11px}
.sr{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}
.facts{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:0 24px}.fact{border-bottom:1px solid var(--line);padding:8px 0}.fact b{display:block;color:var(--muted);font-size:12px;font-weight:600}
.special{border-color:var(--special)}.special h3{font-size:15px;margin:14px 0 4px;color:var(--heading)}.special-banner{font-size:15px}.legend p{margin:6px 0}.muted{color:var(--muted)}footer{padding:16px 2px;color:var(--muted);font-size:12px}
@media(max-width:900px){.cards{grid-template-columns:repeat(2,1fr)}.facts{grid-template-columns:1fr}}
@media print{.copy{display:none!important}a.ext::after{content:" (" attr(href) ")";font-size:9px;overflow-wrap:anywhere}:root{--ink:#16202e;--muted:#5d6a79;--line:#dde3ea;--bg:#ffffff;--panel:#ffffff;--heading:#16365f;--th-bg:#eef2f7;--th-ink:#30475f;--partial-bg:#fff4d6;--partial-ink:#5c4400;--partial-line:#e6c46a;--change-ink:#b42318}body{background:#fff;color:#16202e}.wrap{max-width:none;padding:0}details{break-inside:avoid}.scroll{overflow:visible}table{min-width:0;font-size:10px}}
</style></head><body><div class="wrap">
'@)
}

function Add-ReportHero {
    param($sb, [string]$Title, [string]$Target, [string]$Duration, [string]$OverallStatus, [datetime]$CompletedTime, [bool]$isPost, [bool]$Partial, $Coverage)
    $e = ${function:ConvertTo-HtmlText}
    [void]$sb.AppendLine('<div class="hero"><h1>' + (& $e $title) + '</h1>')
    [void]$sb.AppendLine('<p><strong>' + (& $e $script:ComputerName) + '</strong> &nbsp;&rarr;&nbsp; ' + (& $e $target) + '</p>')
    [void]$sb.AppendLine('<p>Started ' + (& $e $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)) + ' &nbsp;|&nbsp; Completed ' + (& $e $CompletedTime.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)) + ' &nbsp;|&nbsp; Runtime ' + (& $e $duration) + ' &nbsp;|&nbsp; Collector ' + (& $e $script:CollectorVersion) + '</p>')
    [void]$sb.AppendLine('<p class="verdict">' + $(if ($isPost) { 'Overall post-upgrade result: ' } else { 'Overall IPU assessment: ' }) + (New-StatusBadge $OverallStatus) + '</p></div>')
    if ($Partial) {
        [void]$sb.AppendLine('<div class="partial">PARTIAL REPORT - the slow checks (DISM, SFC, Setup compatibility scan) had not finished when this was written. If this is the newest report, the SA job was stopped before they completed.</div>')
    }
    if ($script:LogWriteFailures -gt 0) {
        [void]$sb.AppendLine('<div class="partial">The collector log is incomplete: ' + $script:LogWriteFailures + ' line(s) could not be written to ' + (& $e $script:LogPath) + '.</div>')
    }
    if (@($coverage.Problems).Count -gt 0) {
        [void]$sb.AppendLine('<div class="partial">Not fully assessed: ' + (& $e (@($coverage.Problems) -join '; ')) + '. The results for these areas may be incomplete - absence of findings there is not evidence of readiness. Details: <a href="#coverage">Collector coverage</a>.</div>')
    }
    foreach ($note in @($coverage.ByChoice)) { [void]$sb.AppendLine('<div class="note"><strong>Not run by choice:</strong> ' + (& $e $note) + '</div>') }
}

function Add-ReportCardRow {
    param($sb, $Counts, $Checklist, [object[]]$CheckRuns)
    $e = ${function:ConvertTo-HtmlText}
    # Counter cards link to the rows behind them (#77); a zero is not a link.
    $cardTarget = @{ SPECIAL = 'special'; BLOCKER = 'decision'; ACTION = 'decision'; WARNING = 'planning'; MANUAL = 'planning' }
    $card = {
        param([string]$Label, $Count, [string]$Anchor, [string]$What)
        if ($Anchor -and [int]("0" + ([string]$Count -replace '\s.*$','')) -gt 0) {
            return ('<a class="card" href="#' + $Anchor + '" aria-label="' + (& $e ([string]$Count + ' ' + $What + ' - go to the list')) + '"><small>' + (& $e $Label) + '</small><b>' + (& $e ([string]$Count)) + '</b></a>')
        }
        return ('<div class="card"><small>' + (& $e $Label) + '</small><b>' + (& $e ([string]$Count)) + '</b></div>')
    }
    [void]$sb.AppendLine('<div class="cards">')
    # The SPECIAL card only when there is one (#152), so the usual six cards
    # keep their layout.
    foreach ($s in $script:FindingStatuses) { if ($s -eq 'SPECIAL' -and $counts[$s] -eq 0) { continue }; [void]$sb.AppendLine((& $card $s $counts[$s] $cardTarget[$s] ($s + ' findings'))) }
    [void]$sb.AppendLine((& $card 'Checklist items' $checklist.Count 'checklist' 'checklist items'))
    [void]$sb.AppendLine((& $card 'Checks run' (([string]@($CheckRuns | Where-Object { $_.Outcome -eq 'Completed' }).Count) + ' / ' + @($CheckRuns).Count) 'coverage' 'checks completed') + '</div>')
}

function Add-ReportSummary {
    param($sb, $Facts)
    $e = ${function:ConvertTo-HtmlText}
    [void]$sb.AppendLine('<section><h2>Summary</h2><div class="facts">')
    foreach ($f in $facts) {
        $v = [string]$f[1]; if (-not $v) { $v = 'Not reported' }
        [void]$sb.AppendLine('<div class="fact"><b>' + (& $e $f[0]) + '</b>' + (& $e $v) + '</div>')
    }
    [void]$sb.AppendLine('</div></section>')

    # Status meaning right after the Summary, before the tables that use it (#96).
    [void]$sb.AppendLine('<section class="legend"><h2>Status meaning</h2>')
    [void]$sb.AppendLine('<p>' + (New-StatusBadge 'SPECIAL') + ' Not a standard in-place upgrade (cluster node, domain controller): a separate plan, extra time and coordination, more risk. Tell the project and the customer.</p>')
    [void]$sb.AppendLine('<p>' + (New-StatusBadge 'BLOCKER') + ' The selected IPU path or standard procedure does not apply.</p>')
    [void]$sb.AppendLine('<p>' + (New-StatusBadge 'ACTION') + ' Must be fixed or investigated before IPU.</p>')
    [void]$sb.AppendLine('<p>' + (New-StatusBadge 'WARNING') + ' Planning risk.</p>')
    [void]$sb.AppendLine('<p>' + (New-StatusBadge 'MANUAL') + ' Needs human or external verification, or the check could not complete.</p>')
    [void]$sb.AppendLine('<p>' + (New-StatusBadge 'OK') + ' Check passed. ' + (New-StatusBadge 'INFO') + ' Documentation only. Rows marked <em>Observation</em> in the sections below have a status for visibility but do not affect the overall result.</p></section>')
}

function Add-ReportSpecial {
    param($sb, $Special)
    $e = ${function:ConvertTo-HtmlText}
    if ($special) {
        [void]$sb.AppendLine('<section id="special" class="special"><h2>' + (New-StatusBadge 'SPECIAL') + ' ' + (& $e $special.Title) + ' - not a standard in-place upgrade</h2>')
        [void]$sb.AppendLine('<p class="special-banner"><strong>' + (& $e $special.Banner) + '</strong></p>')
        [void]$sb.AppendLine('<h3>What this server is</h3><ul>')
        foreach ($f in @($special.Facts)) { [void]$sb.AppendLine('<li>' + (& $e $f) + '</li>') }
        [void]$sb.AppendLine('</ul><h3>Risks</h3><ul>')
        foreach ($r in @($special.Risks)) { [void]$sb.AppendLine('<li>' + (& $e $r) + '</li>') }
        [void]$sb.AppendLine('</ul><h3>Options to evaluate</h3><ul>')
        foreach ($o in @($special.Options)) {
            $link = ''; if ($o.Url) { $link = ' <a class="ext" href="' + (& $e $o.Url) + '" rel="noopener">' + (& $e $o.Title) + '</a>' }
            [void]$sb.AppendLine('<li>' + (& $e $o.Text) + $link + '</li>')
        }
        [void]$sb.AppendLine('</ul><p class="lead">This report is short on purpose: the standard checks were not run, because the standard procedure does not apply. Plan this server separately.</p></section>')
    }
}

function Add-ReportFindingSection {
    param($sb, [bool]$isPost, $Decision, $Planning, $Checklist)
    if ($isPost) { [void]$sb.AppendLine('<section id="decision"><h2>Must be resolved</h2><p class="lead">Problems found after the upgrade, including what changed compared with the pre-upgrade snapshot.</p>') }
    else { [void]$sb.AppendLine('<section id="decision"><h2>IPU decision - must be resolved</h2><p class="lead">BLOCKER: this server cannot follow the standard IPU path as configured. ACTION: must be fixed or investigated before the change.</p>') }
    if ($decision.Count -eq 0) { [void]$sb.AppendLine('<p>No BLOCKER or ACTION findings.</p>') } else { [void]$sb.AppendLine((New-FindingTable $decision -WithCheckbox -Caption 'Findings that must be resolved')) }
    [void]$sb.AppendLine('</section>')

    if ($isPost) { [void]$sb.AppendLine('<section id="planning"><h2>Verify</h2><p class="lead">WARNING: check that this is expected. MANUAL: needs a human or external check.</p>') }
    else { [void]$sb.AppendLine('<section id="planning"><h2>IPU planning - validate before the change</h2><p class="lead">WARNING: risk to plan for. MANUAL: needs a human or external check.</p>') }
    if ($planning.Count -eq 0) { [void]$sb.AppendLine('<p>No planning findings.</p>') } else { [void]$sb.AppendLine((New-FindingTable $planning -WithCheckbox -Caption 'Findings to validate before the change')) }
    [void]$sb.AppendLine('</section>')

    if ($checklist.Count -gt 0) {
        [void]$sb.AppendLine('<section id="checklist"><h2>Standard change checklist</h2><p class="lead">Required for every IPU. These do not affect the overall status.</p>')
        [void]$sb.AppendLine((New-FindingTable $checklist -WithCheckbox -Caption 'Standard change checklist'))
        [void]$sb.AppendLine('</section>')
    }
}

function Add-ReportChapterSection {
    param($sb, [object[]]$Results, [object[]]$CheckRuns, $Coverage)
    $e = ${function:ConvertTo-HtmlText}
    [void]$sb.AppendLine('<p class="chapters-note">Chapters with findings to act on are open; the others hold inventory and evidence - open them as needed. Printing includes every chapter.<span class="js-only"> <button type="button" class="tgl" data-open="1">Expand all</button> <button type="button" class="tgl" data-open="0">Collapse all</button></span></p>')
    foreach ($chapter in $script:ChapterOrder) {
        $areas = @($script:AreaMap.Keys | Where-Object { $script:AreaMap[$_].Chapter -eq $chapter })
        $rows = @($Results | Where-Object { $areas -contains $_.Area -and $_.Kind -ne 'Checklist' } | Sort-Object @{Expression={Get-AreaName $_.Area}},@{Expression={Get-StatusRank $_.Status}},Item)
        if ($rows.Count -eq 0 -and $chapter -ne 'Assessment and Collector') { continue }
        $open = ''
        # Open when the chapter holds a finding to act on (#97); inventory and
        # evidence chapters start closed.
        if (@($rows | Where-Object { $_.Kind -eq 'Finding' -and $_.Status -in $script:FindingStatuses }).Count -gt 0) { $open = ' open' }
        $chapterId = ''
        if ($chapter -eq 'Assessment and Collector') {
            $chapterId = ' id="coverage"'
            if (@($coverage.Problems).Count -gt 0) { $open = ' open' }
        }
        [void]$sb.AppendLine('<details' + $chapterId + $open + '><summary>' + (& $e $chapter) + ' (' + $rows.Count + ')</summary><div>')
        if ($chapter -eq 'Assessment and Collector') {
            [void]$sb.AppendLine('<h2>Collector coverage</h2><div class="scroll"><table><caption class="sr">Collector coverage: outcome of every check</caption><thead><tr><th scope="col">Check</th><th scope="col">Phase</th><th scope="col">Outcome</th><th scope="col">Duration</th><th scope="col">Message</th></tr></thead><tbody>')
            foreach ($run in $CheckRuns) {
                $st = 'OK'; if ($run.Outcome -eq 'Failed') { $st = 'MANUAL' } elseif ($run.Outcome -ne 'Completed') { $st = 'WARNING' }
                [void]$sb.AppendLine('<tr><td>' + (& $e $run.Name) + '</td><td>' + (& $e $run.Phase) + '</td><td class="nw">' + (New-StatusBadge $st) + ' ' + (& $e $run.Outcome) + '</td><td class="nw">' + (& $e $run.Duration) + '</td><td class="txt">' + (& $e $run.Message) + '</td></tr>')
            }
            [void]$sb.AppendLine('</tbody></table></div><h2 style="margin-top:16px">Records</h2>')
        }
        if ($rows.Count -gt 0) {
            [void]$sb.AppendLine('<div class="scroll"><table><caption class="sr">' + (& $e ($chapter + ': all records')) + '</caption><thead><tr><th scope="col">Status</th><th scope="col">Area</th><th scope="col">Item</th><th scope="col">Value</th><th scope="col">Details</th><th scope="col">Recommendation</th><th scope="col">Source</th></tr></thead><tbody>')
            foreach ($r in $rows) {
                $kindNote = ''; if ($r.Kind -eq 'Observation') { $kindNote = '<br><em class="muted">Observation</em>' }
                [void]$sb.AppendLine('<tr><td class="nw">' + (New-StatusBadge $r.Status) + $kindNote + '</td><td class="nw">' + (& $e (Get-AreaName $r.Area)) + '</td><td class="item">' + (& $e $r.Item) + '</td><td class="txt">' + (& $e $r.Value) + '</td><td class="txt">' + (& $e $r.Details) + '</td><td class="txt">' + (New-RecommendationHtml $r) + '</td><td class="txt muted">' + (& $e $r.Source) + '</td></tr>')
            }
            [void]$sb.AppendLine('</tbody></table></div>')
        }
        [void]$sb.AppendLine('</div></details>')
    }
}

function Add-ReportFooter {
    param($sb, [object[]]$Results)
    $e = ${function:ConvertTo-HtmlText}
    [void]$sb.AppendLine('<footer>Collector ' + (& $e $script:CollectorVersion) + ' | ' + @($Results).Count + ' records | Read-only local assessment. It does not prove backups, credentials, licensing or application/vendor support. Commands are shown, never run, by this script.</footer></div>')
    # Copy buttons (#79). Without JavaScript the buttons stay hidden and the
    # command text can be selected as usual.
    [void]$sb.AppendLine('<script type="text/javascript">document.documentElement.className+=" js";document.addEventListener("click",function(e){var b=e.target;if(!b||!b.classList||!b.classList.contains("copy"))return;var t=b.getAttribute("data-cmd");var done=function(){b.textContent="Copied";setTimeout(function(){b.textContent="Copy"},1500)};if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t).then(done,function(){})}else{var a=document.createElement("textarea");a.value=t;document.body.appendChild(a);a.select();try{document.execCommand("copy");done()}catch(x){}document.body.removeChild(a)}});document.addEventListener("click",function(e){var b=e.target;if(!b||!b.classList||!b.classList.contains("tgl"))return;var o=b.getAttribute("data-open")==="1";var d=document.querySelectorAll("details");for(var i=0;i<d.length;i++){d[i].open=o}});var closedForPrint=[];window.addEventListener("beforeprint",function(){closedForPrint=[];var d=document.querySelectorAll("details:not([open])");for(var i=0;i<d.length;i++){d[i].open=true;closedForPrint.push(d[i])}});window.addEventListener("afterprint",function(){for(var i=0;i<closedForPrint.length;i++){closedForPrint[i].open=false}closedForPrint=[]});</script>')
    [void]$sb.AppendLine('</body></html>')
}

function New-IPUReportHtml {
    param(
        [object[]]$Results,
        [object[]]$CheckRuns,
        [string]$OverallStatus,
        [datetime]$CompletedTime,
        [switch]$Partial
    )
    $ErrorActionPreference = 'Stop'
    $findings = @($Results | Where-Object { $_.Kind -eq 'Finding' })
    $counts = @{}
    foreach ($s in $script:FindingStatuses) { $counts[$s] = @($findings | Where-Object { $_.Status -eq $s }).Count }
    $decision = @($findings | Where-Object { $_.Status -in @('SPECIAL','BLOCKER','ACTION') } | Sort-Object @{Expression={Get-StatusRank $_.Status}},Area,Item)
    $planning = @($findings | Where-Object { $_.Status -in @('WARNING','MANUAL') } | Sort-Object @{Expression={Get-StatusRank $_.Status}},Area,Item)
    $checklist = @($Results | Where-Object { $_.Kind -eq 'Checklist' })
    $coverage = Get-CoverageNotice $CheckRuns (Get-ReleaseDisplayName $TargetServerVersion)
    $duration = Format-Duration ($CompletedTime - $script:CollectionStarted)
    $target = Get-ReleaseDisplayName $TargetServerVersion
    $isPost = ($AssessmentMode -eq 'Post')
    $title = 'Windows Server IPU Readiness Assessment'
    if ($isPost) { $title = 'Windows Server Post-Upgrade Verification' }

    $facts = Get-ReportFact $Results $CheckRuns $target $isPost

    $sb = New-Object System.Text.StringBuilder
    Add-ReportHead $sb $isPost
    Add-ReportHero $sb $title $target $duration $OverallStatus $CompletedTime $isPost $Partial.IsPresent $coverage
    Add-ReportCardRow $sb $counts $checklist $CheckRuns
    Add-ReportSummary $sb $facts
    # SPECIAL server (#152): plain words for the project and the customer,
    # the facts to choose a plan, the risks, then the options to evaluate.
    Add-ReportSpecial $sb $script:Data.Special
    Add-ReportFindingSection $sb $isPost $decision $planning $checklist
    Add-ReportChapterSection $sb $Results $CheckRuns $coverage
    Add-ReportFooter $sb $Results
    return $sb.ToString()
}

function Protect-LogText {
    # Pure apart from the placeholder map (#329): the run log, redacted line by
    # line with the same rules and map as the report, so HOST-2 in the log is
    # HOST-2 in the report. The header line has nothing to redact.
    param([string]$Text, [hashtable]$Context)
    if (-not $Text) { return $Text }
    $lines = @($Text -split '\r?\n')
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($l in $lines) { $out.Add((Protect-ReportText $l $Context)) }
    return ($out.ToArray() -join [Environment]::NewLine)
}

function Write-RedactedLogCopy {
    # A redacted copy of a run log (#329). The original is never changed; the
    # copy's name comes from the redacted report, never from the computer name.
    # Throws when the log cannot be read or the copy cannot be written.
    param([Parameter(Mandatory=$true)][string]$LogPath, [Parameter(Mandatory=$true)][string]$Destination, [Parameter(Mandatory=$true)][hashtable]$Context)
    $text = [IO.File]::ReadAllText($LogPath)
    [IO.File]::WriteAllText($Destination, (Protect-LogText $text $Context), (New-Object System.Text.UTF8Encoding($false)))
}

function Write-AssessmentReport {
    param([switch]$Partial)
    $completed = Get-Date
    $results = $script:Results.ToArray()
    $overall = Get-OverallStatus $results
    $html = New-IPUReportHtml -Results $results -CheckRuns $script:CheckRuns.ToArray() -OverallStatus $overall -CompletedTime $completed -Partial:$Partial
    if ($RedactReport) { $html = Protect-ReportHtml $html (Get-RedactionContext) }
    if ($html.Length -lt 2048 -or $html -notmatch '(?is)^\s*<!doctype html' -or $html -notmatch '(?is)</html>\s*$') {
        throw ('HTML validation failed (length {0}).' -f $html.Length)
    }
    $temp = $script:ReportPath + '.writing'
    [IO.File]::WriteAllText($temp,$html,(New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temp -Destination $script:ReportPath -Force -ErrorAction Stop
    $info = Get-Item -LiteralPath $script:ReportPath -ErrorAction Stop
    Write-AssessmentLog 'INFO' 'REPORT' ('Written. Partial={0} | Overall={1} | Bytes={2}' -f [bool]$Partial,$overall,$info.Length)
    $jsonOutcome = 'Disabled'
    if ($WriteJson) {
        try {
            Write-AssessmentJson -Results $results -Overall $overall -Completed $completed -Partial:$Partial
            $jsonOutcome = 'Written'; if ($Partial) { $jsonOutcome = 'Partial' }
        } catch {
            $jsonOutcome = 'Failed'
            Write-AssessmentLog 'WARNING' 'JSON' ('JSON result could not be written: ' + $_.Exception.Message)
        }
    }
    # A redacted copy of the log beside the redacted reports (#329), at the
    # end of the run only. The log itself stays unredacted for troubleshooting;
    # lines written after this point are not in the copy.
    if ($RedactReport -and -not $Partial) {
        $logCopy = [IO.Path]::ChangeExtension($script:ReportPath, '.log')
        try {
            Write-AssessmentLog 'INFO' 'REDACTION' ('Redacted copy of this log: ' + (Split-Path -Leaf $logCopy))
            Write-RedactedLogCopy $script:LogPath $logCopy (Get-RedactionContext)
        } catch { Write-AssessmentLog 'WARNING' 'REDACTION' ('Redacted log copy could not be written: ' + $_.Exception.Message) }
    }
    # The key to the placeholders (#211), after the HTML, the JSON and the log
    # copy so it holds every placeholder they use.
    if ($RedactReport -and $WriteRedactionKey) {
        $keyPath = Join-Path (Split-Path -Parent $script:ReportPath) ('DO-NOT-SHARE-' + $script:SafeComputerName + $script:ReportSuffix + '-REDACTION-KEY.csv')
        try { $null = Write-RedactionKey (Get-RedactionContext) $keyPath }
        catch { Write-AssessmentLog 'WARNING' 'REDACTION' ('Redaction key could not be written: ' + $_.Exception.Message) }
    }
    return [pscustomobject]@{ Overall=$overall; Completed=$completed; Bytes=$info.Length; JsonOutcome=$jsonOutcome }
}

function New-AssessmentJsonObject {
    # The machine-readable result: used by Merge-IPUAssessments.ps1 for the
    # fleet overview, and as the baseline for the post-upgrade comparison.
    param([object[]]$Results, [string]$Overall, [datetime]$Completed, [switch]$Partial)
    $counts = [ordered]@{}
    foreach ($s in $script:FindingStatuses) { $counts[$s] = @($Results | Where-Object { $_.Kind -eq 'Finding' -and $_.Status -eq $s }).Count }
    $snapshot = $script:Data.Snapshot
    if (-not $snapshot) { $snapshot = @{} }
    return [pscustomobject][ordered]@{
        Schema              = 'IPU-Assessment/1'
        CollectorVersion    = $script:CollectorVersion
        ComputerName        = $script:ComputerName
        Mode                = $AssessmentMode
        TargetServerVersion = $TargetServerVersion
        Started             = $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        Completed           = $Completed.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        UtcOffset           = (Format-UtcOffset ([TimeZoneInfo]::Local.GetUtcOffset($Completed)))
        Partial             = [bool]$Partial
        Redacted            = $false
        Overall             = $Overall
        Counts              = [pscustomobject]$counts
        Facts               = [pscustomobject][ordered]@{
            CurrentOS        = (Get-ResultText $Results 'UPGRADE_PATH' 'CurrentOS')
            SourceRelease    = $script:Data.SourceRelease
            UpgradePath      = (Get-ResultText $Results 'UPGRADE_PATH' 'TargetUpgradePath')
            RecommendedMedia = $script:Data.RecommendedMedia
            Platform         = (Get-ResultText $Results 'PLATFORM' 'PhysicalOrVirtual')
            DomainRole       = $script:Data.DomainRoleText
            Uac              = $script:Data.UacSummary
            Nla              = $(if ($script:Data.NlaState) { [string]$script:Data.NlaState } else { 'Unknown' })
            AdLocation       = $script:Data.AdLocation
            SqlServer        = $script:Data.SqlSummary
            Activation       = $script:Data.ActivationSummary
            CDrive           = $script:Data.CSummary
            CExtension       = [string]$script:Data.CExtension
            LowDataVolumes   = [string]$script:Data.DataVolumeSummary
            CompatScan       = (Get-ResultText $Results 'COMPAT_SCAN' 'SetupCompatibilityScan')
        }
        Results             = @($Results | Select-Object CheckId,Area,Item,Status,Kind,Value,Details,Recommendation,Source,Command,CommandKind,Link,LinkTitle)
        CheckRuns           = @($script:CheckRuns.ToArray() | Select-Object Id,Name,Phase,Outcome,Duration,Message)
        EolCandidates       = @($script:Data.EolCandidates | Where-Object { $_ } | Select-Object Product,Version,Source,Evidence)
        Snapshot            = [pscustomobject]$snapshot
        Special             = $(if ($script:Data.Special) { [pscustomobject][ordered]@{ Kind = $script:Data.Special.Kind; Title = $script:Data.Special.Title; Banner = $script:Data.Special.Banner; Facts = @($script:Data.Special.Facts); Risks = @($script:Data.Special.Risks); Options = @($script:Data.Special.Options | ForEach-Object { [pscustomobject][ordered]@{ Text = $_.Text; Url = $_.Url; Title = $_.Title } }) } } else { $null })
    }
}

function Get-RedactionLiteralFromResult {
    # Pure (#101): the names a run collected for redaction, recovered from
    # the rows of an existing result - task run-as accounts, service logon
    # accounts, GPO names and WMI filter names. Returns value/kind pairs.
    param([object[]]$Results)
    $found = @()
    foreach ($r in @($Results)) {
        if ($r.Area -eq 'TASKS' -and [string]$r.Value -match '^RunAs=(.+)$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'ACCOUNT' } }
        # Task folders: the part of \Folder\Task before the task name (GHSA-232q).
        if ($r.Area -eq 'TASKS' -and [string]$r.Item -match '^\\(.+)\\[^\\]*$') { foreach ($segment in ($Matches[1] -split '\\')) { $found += [pscustomobject]@{ Value = $segment; Kind = 'NAME' } } }
        if ($r.Area -eq 'SERVICES' -and [string]$r.Details -match '(?:^|\|\s*)LogOnAs=([^|]+)') { $found += [pscustomobject]@{ Value = $Matches[1].Trim(); Kind = 'ACCOUNT' } }
        if ($r.Area -eq 'GROUP_POLICY' -and [string]$r.Item -match '^GPO: (.+)$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'GPO' } }
        if ($r.Area -eq 'GROUP_POLICY' -and [string]$r.Details -match '(?:^|\|\s*)WMI filter: ([^|]+)') { $found += [pscustomobject]@{ Value = $Matches[1].Trim(); Kind = 'NAME' } }
        # Cluster and node names (#152).
        if ($r.Area -eq 'CLUSTER' -and [string]$r.Item -match '^Node: (.+)$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'HOST' } }
        if ($r.Area -eq 'CLUSTER' -and $r.Item -eq 'ClusterMembership' -and [string]$r.Value -match '^Cluster=(.+)$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'HOST' } }
        # The KMS host that activated the server (#171).
        # Like the live run, the host name and its first label (#124).
        if ($r.Area -eq 'LICENSING' -and (@($r.Details) -join ' | ') -match 'KMS host: ([^\s:|(]+)') { foreach ($h in @($Matches[1], ($Matches[1] -split '\.')[0]) | Select-Object -Unique) { $found += [pscustomobject]@{ Value = $h; Kind = 'HOST' } } }
        # File shares (#172): the share name from the per-share row, and its
        # description.
        if ($r.Area -eq 'FILE_SHARES' -and [string]$r.Item -match '^Share: (.+)$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'NAME' } }
        if ($r.Area -eq 'FILE_SHARES' -and (@($r.Details) -join ' | ') -match '(?:^|\|\s*)Description=([^|]+)') { $found += [pscustomobject]@{ Value = $Matches[1].Trim(); Kind = 'NAME' } }
        # Named SQL Server instances and their instance ids (#195).
        if ($r.Area -eq 'SQL' -and [string]$r.Item -match '^(?:Database Engine|Reporting Services|Analysis Services): (.+)$' -and $script:SqlDefaultInstanceNames -notcontains $Matches[1]) {
            $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'NAME' }
            if ((@($r.Details) -join ' | ') -match '(?:^|\|\s*)InstanceId=([^|\s]+)') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'NAME' } }
        }
        # Print servers (#148): printer, share and port names, port host names.
        if ($r.Area -eq 'PRINTING' -and [string]$r.Item -match '^(?:Printer|Port): (.+)$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'NAME' } }
        if ($r.Area -eq 'PRINTING' -and (@($r.Details) -join ' | ') -match '(?:^|\|\s*)Share=([^|]+)' -and $Matches[1].Trim() -ne '(not shared)') { $found += [pscustomobject]@{ Value = $Matches[1].Trim(); Kind = 'NAME' } }
        if ($r.Area -eq 'PRINTING' -and (@($r.Details) -join ' | ') -match '(?:^|\|\s*)Address=([^|:\s]+)' -and $Matches[1] -notmatch '^[0-9.]+$') { $found += [pscustomobject]@{ Value = $Matches[1]; Kind = 'HOST' } }
    }
    return ,$found
}

function Hide-TaskActionInResult {
    # Reports made before 4.9.0 still hold the passwords of scheduled-task
    # command lines (GHSA-3xmq-62gm-6hxj, #451). Masks the Action= detail of
    # every TASKS row of a loaded result with Hide-CommandLineSecret, adds the
    # same note the live run adds, and returns the original/masked pairs so the
    # caller can mask the same text in the HTML. Changes the rows it is given.
    param([object[]]$Results)
    $pairs = @()
    foreach ($r in @($Results)) {
        if ($r.Area -ne 'TASKS' -or -not $r.PSObject.Properties['Details']) { continue }
        $details = @($r.Details)
        $changed = $false
        for ($i = 0; $i -lt $details.Count; $i++) {
            if ([string]$details[$i] -notmatch '(?s)^Action=(.*)$') { continue }
            $original = $Matches[1]
            $hidden = Hide-CommandLineSecret $original
            if (-not $hidden.Masked) { continue }
            $details[$i] = 'Action=' + $hidden.Text
            $pairs += [pscustomobject]@{ Original = $original; Masked = $hidden.Text }
            $changed = $true
        }
        if ($changed) {
            $details += 'Note=A password or token in the arguments was masked.'
            $r.Details = $details
        }
    }
    return $pairs
}

function Invoke-RedactExisting {
    # -RedactExisting (#101): writes REDACTED- copies of existing reports
    # without collecting anything. The originals are not changed. Returns the
    # exit code: 0 when at least one report was redacted.
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { [Console]::Out.WriteLine('RedactExisting: not found: ' + $Path); return 1 }
    $item = Get-Item -LiteralPath $Path
    if ($item.PSIsContainer) {
        $jsonFiles = @(Get-ChildItem -LiteralPath $Path -File | Where-Object { $_.Name -match '-IPU-(Assessment|PostUpgrade)\.json$' -and $_.Name -notlike 'REDACTED-*' })
    } elseif ($item.Name -match '-IPU-(Assessment|PostUpgrade)\.(json|html)$') {
        # SilentlyContinue: No JSON beside the HTML is reported just below (no report found).
        $jsonFiles = @(Get-Item -LiteralPath ([IO.Path]::ChangeExtension($item.FullName, '.json')) -ErrorAction SilentlyContinue)
    } else { $jsonFiles = @() }
    if ($jsonFiles.Count -eq 0) { [Console]::Out.WriteLine('RedactExisting: no *-IPU-Assessment.json or *-IPU-PostUpgrade.json report found in ' + $Path); return 1 }
    # One placeholder map for the whole folder (#157): a server keeps the
    # same placeholder in its pre- and post-upgrade report, and different
    # servers get different ones. The key file (#211) is the only place the
    # map is written to disk.
    $shared = @{ Map = @{}; Counters = @{}; Originals = @{} }
    $jsonFiles = @($jsonFiles | Sort-Object Name)
    # Number the servers first, in name order (#172): HOST-1..HOST-n in the
    # file names, before other host names in the reports take numbers.
    $names = @()
    foreach ($jf in $jsonFiles) { try { $names += [string]([IO.File]::ReadAllText($jf.FullName) | ConvertFrom-Json).ComputerName } catch { Write-Swallowed $_ } }
    foreach ($n in @($names | Where-Object { $_ } | Sort-Object -Unique)) { $null = Get-RedactionPlaceholder $shared 'HOST' $n }
    $stampAll = (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture)
    $done = 0
    foreach ($jf in $jsonFiles) {
        try {
            $obj = [IO.File]::ReadAllText($jf.FullName) | ConvertFrom-Json
            if ($obj.Schema -ne 'IPU-Assessment/1') { throw 'not an IPU-Assessment/1 result' }
            if ($obj.PSObject.Properties['Redacted'] -and $obj.Redacted) { [Console]::Out.WriteLine('RedactExisting: already redacted, skipped: ' + $jf.Name); continue }
            $domain = ''
            $member = @($obj.Results | Where-Object { $_.Area -eq 'ACCESS' -and $_.Item -eq 'DomainMembership' -and [string]$_.Value -match '^Domain=' }) | Select-Object -First 1
            if ($member) { $domain = ([string]$member.Value).Substring(7) }
            # Passwords in task command lines of reports made before 4.9.0 (#451):
            # masked in the rows here and in the HTML below, whatever the rules
            # find afterwards.
            $maskPairs = @(Hide-TaskActionInResult @($obj.Results))
            $script:Data = @{}
            foreach ($l in (Get-RedactionLiteralFromResult @($obj.Results))) { Add-RedactionLiteral $l.Value $l.Kind }
            $ctx = New-RedactionContext ([string]$obj.ComputerName) $domain
            $ctx.Map = $shared.Map; $ctx.Counters = $shared.Counters; $ctx.Originals = $shared.Originals
            if ($script:Data.RedactLiterals) { foreach ($k in @($script:Data.RedactLiterals.Keys)) { $ctx.Literals[$k] = $script:Data.RedactLiterals[$k] } }
            $suffix = '-IPU-Assessment'; if ($jf.Name -match '-IPU-PostUpgrade\.json$') { $suffix = '-IPU-PostUpgrade' }
            # The placeholder in the file name pairs a server's pre and post
            # copies (#157), e.g. REDACTED-<time>-HOST-2-IPU-PostUpgrade.json.
            $hostTag = 'HOST-0'; if ($obj.ComputerName) { $hostTag = Get-RedactionPlaceholder $ctx 'HOST' ([string]$obj.ComputerName) }
            $base = Join-Path $jf.DirectoryName ('REDACTED-' + $stampAll + '-' + $hostTag + $suffix)
            $n = 2; $first = $base
            while (Test-Path -LiteralPath ($base + '.json')) { $base = $first + '-' + $n; $n++ }
            $red = Protect-ReportObject $obj $ctx
            $red | Add-Member -NotePropertyName Redacted -NotePropertyValue $true -Force
            [IO.File]::WriteAllText($base + '.json', (ConvertTo-ReportJson $red), (New-Object System.Text.UTF8Encoding($false)))
            $html = [IO.Path]::ChangeExtension($jf.FullName, '.html')
            $note = ''; $written = '.json'
            if (Test-Path -LiteralPath $html) {
                $page = [IO.File]::ReadAllText($html)
                foreach ($pair in $maskPairs) { $page = $page.Replace((ConvertTo-HtmlText $pair.Original), (ConvertTo-HtmlText $pair.Masked)) }
                [IO.File]::WriteAllText($base + '.html', (Protect-ReportHtml $page $ctx), (New-Object System.Text.UTF8Encoding($false)))
                $written += '/.html'
            } else { $note += ' (no HTML report next to it)' }
            # The run log beside the report (#329), with the same placeholders.
            $log = [IO.Path]::ChangeExtension($jf.FullName, '.log')
            if (Test-Path -LiteralPath $log) {
                try { Write-RedactedLogCopy $log ($base + '.log') $ctx; $written += '/.log' }
                catch { $note += ' (the log could not be redacted: ' + $_.Exception.Message + ')' }
            }
            [Console]::Out.WriteLine('RedactExisting: ' + $jf.Name + ' -> ' + (Split-Path -Leaf $base) + $written + $note)
            $done++
        } catch {
            [Console]::Out.WriteLine('RedactExisting: could not redact ' + $jf.Name + ': ' + $_.Exception.Message)
        }
    }
    if ($done -gt 0) {
        [Console]::Out.WriteLine('RedactExisting: ' + $done + ' report(s) redacted. Redaction is best effort - read the copies before sharing them.')
        if ($WriteRedactionKey) {
            $folder = $(if ($item.PSIsContainer) { $item.FullName } else { $item.DirectoryName })
            $keyPath = Join-Path $folder ('DO-NOT-SHARE-REDACTION-KEY-' + $stampAll + '.csv')
            try {
                $null = Write-RedactionKey $shared $keyPath
                [Console]::Out.WriteLine('RedactExisting: redaction key written: ' + (Split-Path -Leaf $keyPath) + ' - it holds the real names. Keep it in the team; share only the REDACTED-* files.')
            } catch { [Console]::Out.WriteLine('RedactExisting: the redaction key could not be written: ' + $_.Exception.Message) }
        }
        return 0
    }
    return 1
}

function Write-RedactionKey {
    # Writes the redaction key (#211): which placeholder stands for which
    # original. UTF-8 with BOM so Excel shows non-ASCII names. Access is
    # limited to SYSTEM, Administrators and the current user (best effort).
    param([Parameter(Mandatory=$true)][hashtable]$Context, [Parameter(Mandatory=$true)][string]$Path)
    $originals = @{}
    if ($Context.ContainsKey('Originals') -and $Context.Originals) { $originals = $Context.Originals }
    $lines = ConvertTo-RedactionKeyLine $originals
    [IO.File]::WriteAllText($Path, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
    try {
        $security = New-Object System.Security.AccessControl.FileSecurity
        $security.SetAccessRuleProtection($true, $false)
        $sids = @('S-1-5-18', 'S-1-5-32-544', [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value) | Select-Object -Unique
        foreach ($sid in $sids) {
            $identity = New-Object System.Security.Principal.SecurityIdentifier($sid)
            $security.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($identity, [System.Security.AccessControl.FileSystemRights]::FullControl, [System.Security.AccessControl.AccessControlType]::Allow)))
        }
        Set-Acl -LiteralPath $Path -AclObject $security -ErrorAction Stop
    } catch { Write-Swallowed $_ }
    return $Path
}

function Get-RedactionContext {
    # One context per run, so placeholders match between the checkpoint and
    # the final report, and between the HTML and the JSON.
    if (-not $script:RedactionContext) {
        $domain = ''
        if ($script:Data.CS -and $script:Data.CS.PartOfDomain) { $domain = [string]$script:Data.CS.Domain }
        $script:RedactionContext = New-RedactionContext $script:ComputerName $domain
    }
    # Names collected so far (the checkpoint and the final report share them).
    if ($script:Data.RedactLiterals) {
        foreach ($k in @($script:Data.RedactLiterals.Keys)) { $script:RedactionContext.Literals[$k] = $script:Data.RedactLiterals[$k] }
    }
    return $script:RedactionContext
}

function ConvertTo-ReportJson {
    # The result as JSON text (#467). Windows PowerShell 3.0 and 4.0 fail in
    # the step that indents the output when a string value ends in a
    # backslash (a drive root such as X:\): "The converted JSON string is in
    # bad format". -Compress skips that step, so it is the fallback. The
    # compact file reads the same. A second failure goes to the caller.
    param([object]$Object, [int]$Depth = 6)
    try { return (ConvertTo-Json -InputObject $Object -Depth $Depth) }
    catch {
        Write-AssessmentLog 'WARNING' 'JSON' ('Indented JSON failed (' + $_.Exception.Message + '); writing compact JSON instead.')
        return (ConvertTo-Json -InputObject $Object -Depth $Depth -Compress)
    }
}

function Write-AssessmentJson {
    param([object[]]$Results, [string]$Overall, [datetime]$Completed, [switch]$Partial)
    $obj = New-AssessmentJsonObject -Results $Results -Overall $Overall -Completed $Completed -Partial:$Partial
    if ($RedactReport) {
        $obj = Protect-ReportObject $obj (Get-RedactionContext)
        $obj.Redacted = $true
    }
    $json = ConvertTo-ReportJson $obj
    # A Pre run writes the file the Post run compares against. Re-running Pre
    # (after the upgrade, or stopped after a checkpoint) must not silently
    # replace a complete baseline: keep it as a dated copy first (#239).
    if ($AssessmentMode -eq 'Pre' -and $script:JsonPath -eq $script:BaselinePath -and $null -eq $script:BaselineKept -and (Test-Path -LiteralPath $script:JsonPath)) {
        try {
            $existing = Get-Content -LiteralPath $script:JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if (Test-BaselineKeepCopy $existing ([bool]$Partial) (Get-ReleaseDisplayName $script:Data.SourceRelease)) {
                $kept = $script:JsonPath -replace '\.json$', ('-' + (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture) + '.json')
                Copy-Item -LiteralPath $script:JsonPath -Destination $kept -ErrorAction Stop
                $script:BaselineKept = $kept
                Write-AssessmentLog 'INFO' 'BASELINE' ('Kept the earlier pre-upgrade result as ' + $kept)
            }
        } catch { Write-AssessmentLog 'WARNING' 'BASELINE' ('Could not keep the earlier pre-upgrade result: ' + $_.Exception.Message) }
    }
    $temp = $script:JsonPath + '.writing'
    [IO.File]::WriteAllText($temp,$json,(New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temp -Destination $script:JsonPath -Force -ErrorAction Stop
}

function Import-SiteDataFile {
    # Reads -PatternFile and -ProfileFile (both optional) and applies them,
    # all or nothing. Without either file, nothing changes and no row is
    # written. A file that cannot be used gives a MANUAL finding.
    if ($PatternFile) {
        $hash = ''
        try {
            $text = [IO.File]::ReadAllText($PatternFile)
            try { $hash = (Get-FileHash -LiteralPath $PatternFile -Algorithm SHA256 -ErrorAction Stop).Hash } catch { Write-Swallowed $_ }
            $obj = ConvertFrom-SiteDataJson $text 'IPU-Patterns/1'
            $merge = Merge-DetectionPatternSet $script:DetectionPatterns $obj
            if (@($merge.Errors).Count -gt 0) { throw (@($merge.Errors) -join ' | ') }
            $script:DetectionPatterns = $merge.Patterns
            Add-Result 'COLLECTOR' 'Pattern file' 'INFO' ('Applied, ' + @($merge.Changes).Count + ' change(s)') (@($merge.Changes) + @('SHA256=' + $hash)) -Source $PatternFile
            Write-AssessmentLog 'INFO' 'SITEDATA' ('Pattern file applied: ' + $PatternFile + ' | ' + (@($merge.Changes) -join '; '))
        } catch {
            Add-Result 'COLLECTOR' 'Pattern file' 'MANUAL' 'Not applied; the built-in detection patterns were used' @($_.Exception.Message, $(if ($hash) { 'SHA256=' + $hash })) -Recommendation 'Fix the file (user guide, "Site data files") and re-run. Until then, products your site added to the file are not detected.' -Kind 'Finding' -Source $PatternFile
            Write-AssessmentLog 'WARNING' 'SITEDATA' ('Pattern file not applied: ' + $_.Exception.Message)
        }
    }
    if ($ProfileFile) {
        $hash = ''
        try {
            $text = [IO.File]::ReadAllText($ProfileFile)
            try { $hash = (Get-FileHash -LiteralPath $ProfileFile -Algorithm SHA256 -ErrorAction Stop).Hash } catch { Write-Swallowed $_ }
            $obj = ConvertFrom-SiteDataJson $text 'IPU-Profile/1'
            $attributes = @{}
            foreach ($n in $script:ProfileSettingNames) {
                # SilentlyContinue: A setting name without a variable has no attributes to check.
                $v = Get-Variable -Name $n -ErrorAction SilentlyContinue
                if ($v) { $attributes[$n] = @($v.Attributes) }
            }
            $decision = Get-ProfileSettingDecision $obj $attributes $script:ProfileSettingNames $script:BoundParameterNames
            if (@($decision.Errors).Count -gt 0) { throw (@($decision.Errors) -join ' | ') }
            $details = @()
            foreach ($k in @($decision.Settings.Keys)) {
                Set-Variable -Name $k -Value $decision.Settings[$k] -Scope Script
                $details += ($k + '=' + (@($decision.Settings[$k]) -join ','))
            }
            foreach ($k in @($decision.Ignored)) { $details += ($k + ': the argument given to the script was used') }
            # The report folder exists before the profile is read (#261): say so
            # instead of applying the setting silently to the evidence folders only.
            $aclNote = Get-ProfileAclNote $decision.Settings.Contains('RestrictOutputAcl') ([string]$script:OutputFolderState)
            if ($aclNote) { $details += $aclNote }
            if ($decision.Settings.Contains('NumberCultureName')) {
                $script:NumberCultureResolved = Resolve-NumberCulture ([string]$decision.Settings['NumberCultureName'])
                $script:NumberCulture = $script:NumberCultureResolved.Culture
            }
            Add-Result 'COLLECTOR' 'Profile file' 'INFO' ('Applied, ' + $decision.Settings.Count + ' setting(s)') ($details + @('SHA256=' + $hash)) -Source $ProfileFile
            Write-AssessmentLog 'INFO' 'SITEDATA' ('Profile file applied: ' + $ProfileFile + ' | ' + ($details -join '; '))
        } catch {
            Add-Result 'COLLECTOR' 'Profile file' 'MANUAL' 'Not applied; the built-in defaults and the arguments were used' @($_.Exception.Message, $(if ($hash) { 'SHA256=' + $hash })) -Recommendation 'Fix the file (user guide, "Site data files") and re-run. Until then, thresholds and policy are the built-in defaults, not your site''s.' -Kind 'Finding' -Source $ProfileFile
            Write-AssessmentLog 'WARNING' 'SITEDATA' ('Profile file not applied: ' + $_.Exception.Message)
        }
    }
}

function Invoke-PostUpgradeComparison {
    $script:CurrentCheckId = 'postcompare'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $outcome = 'Completed'; $message = ''
    try {
        $reached = ($script:Data.SourceRelease -eq $TargetServerVersion)
        if ($reached) { Add-Result 'POST_UPGRADE' 'UpgradeReachedTarget' 'OK' ('Now ' + (Get-ReleaseDisplayName $script:Data.SourceRelease)) -Source 'Win32_OperatingSystem build' }
        else { Add-Result 'POST_UPGRADE' 'UpgradeReachedTarget' 'ACTION' ('Now ' + (Get-ReleaseDisplayName $script:Data.SourceRelease) + ', expected ' + (Get-ReleaseDisplayName $TargetServerVersion)) '' -Recommendation 'The upgrade did not complete or was rolled back. Read C:\$WINDOWS.~BT\Sources\Panther\setuperr.log and C:\Windows\Panther\setuperr.log.' -Source 'Win32_OperatingSystem build' }

        if (-not (Test-Path -LiteralPath $script:BaselinePath)) {
            Add-Result 'POST_UPGRADE' 'Baseline' 'MANUAL' 'No pre-upgrade result found' $script:BaselinePath -Recommendation 'Without the pre-upgrade JSON the before/after comparison cannot run. Compare services, ports and routes manually with the pre-upgrade HTML report.' -Source 'File check'
            return
        }
        $baseline = Get-Content -LiteralPath $script:BaselinePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($baseline.Redacted) {
            Add-Result 'POST_UPGRADE' 'Baseline' 'MANUAL' 'The pre-upgrade result is redacted' $script:BaselinePath -Recommendation 'A redacted result has its names and addresses replaced, so it cannot be compared with this server. Keep an unredacted pre-upgrade run (without -RedactReport) as the baseline and redact only copies you share.' -Source 'File check'
            return
        }
        # What the comparison cannot cover (#239): an empty or partial baseline,
        # a SPECIAL short report, a check that did not complete, a baseline
        # taken after the upgrade. "Comparison OK" only when nothing is left out.
        $coverage = @(Get-BaselineCoverageRow $baseline $script:ComputerName (Get-ReleaseDisplayName $TargetServerVersion))
        foreach ($c in $coverage) { Add-Result 'POST_UPGRADE' $c.Item $c.Status $c.Value $c.Details -Recommendation $c.Recommendation -Kind 'Finding' -Source 'Pre-upgrade result' }
        # Not a Pre result of this server, or no snapshot in it (#480): nothing
        # is compared. Every difference would be a false one.
        # The MANUAL rows above say why and what to do.
        if (-not (Test-BaselineComparable $coverage)) {
            Write-AssessmentLog 'WARNING' 'POSTCOMPARE' ('Nothing compared: the pre-upgrade file cannot be used: ' + $script:BaselinePath)
            return
        }
        Add-Result 'POST_UPGRADE' 'Baseline' 'INFO' ('Pre-upgrade run ' + $baseline.Completed + ' (collector ' + $baseline.CollectorVersion + ')') @(('Overall then=' + $baseline.Overall),('OS then=' + $baseline.Facts.CurrentOS)) -Source $script:BaselinePath
        if ($baseline.Partial) {
            Add-Result 'POST_UPGRADE' 'BaselineComplete' 'WARNING' 'The pre-upgrade result was a partial (checkpoint) report' '' -Recommendation 'The snapshot data is still complete (it is collected by the fast checks); only the slow checks were missing.' -Kind 'Observation' -Source $script:BaselinePath
        }
        $before = $baseline.Snapshot
        # Baselines from 4.3.0 and older have no NLA in the snapshot: read it
        # from the pre-upgrade RDP listener row (#158).
        if ($before -and -not $before.PSObject.Properties['Nla']) {
            $listener = @($baseline.Results | Where-Object { $_.Area -eq 'RDP' -and $_.Item -eq 'Listener' }) | Select-Object -First 1
            if ($listener -and (@($listener.Details) -join ' ') -match 'NLA=(\d)') { $before | Add-Member -NotePropertyName Nla -NotePropertyValue $(if ($Matches[1] -eq '0') { 'Off' } else { 'On' }) -Force }
        }
        if ($before -and $before.PSObject.Properties['Nla']) { $script:Data.NlaBefore = [string]$before.Nla }
        # And what THIS run could not read (#306): such a list is left out of
        # the comparison, not read as empty, which would call every entry lost.
        $after = [pscustomobject]$script:Data.Snapshot
        $gaps = @(Get-CurrentListGap $before $after $script:CheckRuns.ToArray())
        if ($gaps.Count -gt 0) {
            Add-Result 'POST_UPGRADE' 'CurrentCoverage' 'MANUAL' ($gaps.Count.ToString() + ' list(s) could not be read in this run') @($gaps | ForEach-Object { $_.List + ' (' + $_.Reason + ')' }) -Recommendation 'These lists were read before the upgrade but not now, so they are left out of the comparison instead of showing every entry as lost. See the COLLECTOR rows for the check that failed, fix the cause and run Post again, or compare these lists by hand with the pre-upgrade report.' -Kind 'Finding' -Source 'This run'
            $before = Get-SnapshotWithoutList $before @($gaps | ForEach-Object { $_.List })
        }
        $diffs = Compare-IPUSnapshot $before $after
        foreach ($d in $diffs) { Add-Result 'POST_UPGRADE' $d.Item $d.Status $d.Value $d.Details -Recommendation $d.Recommendation -Source 'Pre-upgrade snapshot vs now' }
        if ($diffs.Count -eq 0 -and $coverage.Count -eq 0 -and $gaps.Count -eq 0) { Add-Result 'POST_UPGRADE' 'Comparison' 'OK' 'No lost services, ports, routes, IP/DNS settings, hosts entries, applications, features or tasks' -Source 'Pre-upgrade snapshot vs now' }
    } catch {
        $outcome = 'Failed'; $message = $_.Exception.Message
        Add-Result 'COLLECTOR' 'Post-upgrade comparison' 'MANUAL' 'Check did not complete' $message -Recommendation 'Compare manually with the pre-upgrade report.' -Kind 'Finding'
    } finally {
        $sw.Stop()
        $script:CheckRuns.Add([pscustomobject]@{ Id='postcompare'; Name='Post-upgrade comparison'; Phase='Fast'; Outcome=$outcome; Duration=(Format-Duration $sw.Elapsed); Seconds=[math]::Round($sw.Elapsed.TotalSeconds,1); Message=$message })
        $script:CurrentCheckId = 'core'
    }
}


# =============================================================================
# 7. MAIN
# =============================================================================
function Invoke-Assessment {
    $header = 'ComputerName;RunStatus;AssessmentStatus;ReportPath;LogPath;ReportSizeKB;Records;Started;Completed;Duration;CollectorVersion;Message'
    # An output folder that cannot be written is found now, not after up to an
    # hour of checks (#250): the log file is the first thing written.
    $folderError = ''; $runBusy = $false
    try {
        $script:OutputFolderState = Initialize-OutputFolder $ReportDirectory
        # Before the log is rewritten: a second run must not wipe the first run's log (#244).
        $script:RunLock = Enter-RunLock ($script:LogPath + '.lock')
        if ($script:RunLock) { [IO.File]::WriteAllText($script:LogPath,('Timestamp;Level;Phase;Message' + [Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false))) }
        else { $runBusy = $true }
    } catch { $folderError = $_.Exception.Message }
    if ($runBusy) {
        $now = Get-Date
        [Console]::Out.WriteLine($header)
        [Console]::Out.WriteLine((@(
            $script:ComputerName,'FAILED','MANUAL','','','',0,
            $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),$now.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),
            (Format-Duration ($now - $script:CollectionStarted)),$script:CollectorVersion,
            ('Nothing was assessed: another assessment run on this server is using ' + $ReportDirectory + ' (' + $script:LogPath + '.lock). Wait for it to finish, or give this run another -ReportDirectory.')
        ) | ForEach-Object { ConvertTo-SAField $_ }) -join ';')
        $script:ExitCode = 1
        return
    }
    if ($folderError) {
        Exit-RunLock $script:RunLock
        $now = Get-Date
        [Console]::Out.WriteLine($header)
        [Console]::Out.WriteLine((@(
            $script:ComputerName,'FAILED','MANUAL','','','',0,
            $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),$now.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),
            (Format-Duration ($now - $script:CollectionStarted)),$script:CollectorVersion,
            ('Nothing was assessed: the report folder cannot be written (' + $ReportDirectory + '): ' + $folderError + ' Give -ReportDirectory a folder the account can write to.')
        ) | ForEach-Object { ConvertTo-SAField $_ }) -join ';')
        $script:ExitCode = 1
        return
    }
    Write-AssessmentLog 'INFO' 'START' ('Collector={0} | Mode={1} | Target={2} | PowerShell={3}' -f $script:CollectorVersion,$AssessmentMode,$TargetServerVersion,$PSVersionTable.PSVersion)

    # Prerequisites first (#94): stop with a clear message instead of failing
    # deep inside a check when something required is missing.
    $state = Get-PrerequisiteState
    $prereq = Get-PrerequisiteDecision $state.PowerShellVersion $state.DotNetRelease $state.IsElevated $state.MissingModules
    Write-AssessmentLog 'INFO' 'PREREQ' ('PowerShell={0} | .NET release={1} | Elevated={2} | MissingModules={3}' -f $state.PowerShellVersion,$state.DotNetRelease,$state.IsElevated,(@($state.MissingModules) -join ','))
    foreach ($o in @($prereq.Optional)) { Add-Result 'COLLECTOR' 'Prerequisites' 'MANUAL' $o -Recommendation 'Install the missing component (or the Windows feature that provides it) and run again, or review the affected area manually.' -Kind 'Finding' -Source 'Get-Module -ListAvailable' }
    if (-not $prereq.CanRun) {
        $missingText = 'Missing: ' + (@($prereq.Required) -join ' ')
        Write-AssessmentLog 'ERROR' 'PREREQ' $missingText
        foreach ($r in @($prereq.Required)) { Add-Result 'COLLECTOR' 'Prerequisites' 'MANUAL' 'Not assessed: a required component is missing' $r -Recommendation 'Fix this and run the assessment again. Nothing was collected.' -Kind 'Finding' -Source 'Prerequisites check' }
        $reportPath = ''
        try { $null = Write-AssessmentReport; $reportPath = $script:ReportPath } catch { Write-Swallowed $_ }
        $now = Get-Date
        [Console]::Out.WriteLine($header)
        [Console]::Out.WriteLine((@(
            $script:ComputerName,'FAILED','MANUAL',$reportPath,(Get-SaLogPathField $script:LogPath (Test-Path -LiteralPath $script:LogPath)),'',$script:Results.Count,
            $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),$now.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),
            (Format-Duration ($now - $script:CollectionStarted)),$script:CollectorVersion,$missingText
        ) | ForEach-Object { ConvertTo-SAField $_ }) -join ';')
        $script:ExitCode = 1
        Exit-RunLock $script:RunLock
        return
    }

    # Anything that throws outside a check (site data, registering checks, the
    # SPECIAL decision, skipping a slow check) must still end in a report and an SA
    # result line, not in a bare error (#251).
    $runFailure = ''
    try {
        Import-SiteDataFile
        Register-AssessmentCheck
        $skip = @()
        if ($AssessmentMode -eq 'Post') { $skip = @('checklist','compatscan') }
        # The baseline first: it decides whether this is a SPECIAL server (#152).
        $baselineCheck = @($script:Checks | Where-Object { $_.Id -eq 'baseline' }) | Select-Object -First 1
        if ($baselineCheck) { Invoke-Check $baselineCheck; $skip += 'baseline' }
        $script:Data.SpecialKind = ''
        if ($AssessmentMode -ne 'Post') {
            try { $script:Data.SpecialKind = Get-SpecialServerState } catch { $script:Data.SpecialKind = 'Undecided'; Write-Swallowed $_ }
        }
        if ($script:Data.SpecialKind -eq 'Cluster' -or $script:Data.SpecialKind -eq 'DomainController') {
            # Short report: only what is needed to choose a plan.
            $keep = Get-SpecialServerCheckId
            Write-AssessmentLog 'INFO' 'SPECIAL' ('Kind=' + $script:Data.SpecialKind + ' | short report with checks: ' + ($keep -join ','))
            foreach ($c in @($script:Checks | Where-Object { $keep -notcontains $_.Id -and $skip -notcontains $_.Id })) {
                $script:CheckRuns.Add([pscustomobject]@{ Id=$c.Id; Name=$c.Name; Phase=$c.Phase; Outcome='Skipped'; Duration='00:00:00'; Seconds=0; Message='Not applicable: SPECIAL server, short report' })
                $skip += $c.Id
            }
        }
        foreach ($check in @($script:Checks | Where-Object { $_.Phase -eq 'Fast' -and $skip -notcontains $_.Id })) { Invoke-Check $check }
        if ($AssessmentMode -eq 'Post') { Invoke-PostUpgradeComparison }

        try { $null = Write-AssessmentReport -Partial } catch { Write-AssessmentLog 'WARNING' 'REPORT' ('Checkpoint report failed: ' + $_.Exception.Message) }

        # PrintBrm, DISM and SFC share one pool; the Setup scan has its own clock (#244).
        $poolMinutes = Get-SlowCheckBudget $SlowCheckBudgetMinutes $PrintBackupTimeoutMinutes (Test-PrintBackupDue $AssessmentMode ([bool]$script:Data.PrintServer) ([bool]$EnablePrintBackup))
        $compatMinutes = 0; if ($TargetMediaPath -and $AssessmentMode -eq 'Pre') { $compatMinutes = $CompatScanTimeoutMinutes }
        $slowWatch = [Diagnostics.Stopwatch]::StartNew()
        foreach ($check in @($script:Checks | Where-Object { $_.Phase -eq 'Slow' -and $skip -notcontains $_.Id })) {
            $plan = Get-SlowCheckPlan $check.Id $poolMinutes $slowWatch.Elapsed.TotalSeconds $compatMinutes $script:CheckRuns.ToArray()
            if ($plan.Skip) {
                Add-SkippedSlowCheck $check $poolMinutes $plan.Reason
                continue
            }
            $script:SlowSecondsLeft = $plan.SecondsLeft
            Invoke-Check $check
        }

    } catch {
        $runFailure = $_.Exception.GetType().Name + ': ' + $_.Exception.Message
        Write-AssessmentLog 'ERROR' 'RUN' ($runFailure + ' | Line ' + $_.InvocationInfo.ScriptLineNumber)
        try { Add-Result 'COLLECTOR' 'Assessment run' 'MANUAL' 'The run stopped early' $runFailure -Recommendation 'Read the log, fix the cause and run again. Checks that had not run yet are missing from this report; absence of findings is NOT evidence of a clean server.' -Source 'Invoke-Assessment' } catch { Write-Swallowed $_ }
    }

    $records = $script:Results.Count
    # Skips by choice or not applicable are not gaps (#261): counted apart.
    $runCount = Get-CheckRunCount $script:CheckRuns.ToArray()
    $runStatus = 'SUCCEEDED'; if ($runFailure) { $runStatus = 'FAILED' }
    try {
        $final = Write-AssessmentReport
        # A JSON that was asked for and not written is a failed run: the fleet overview and the Post baseline need that file.
        if ($WriteJson -and $final.JsonOutcome -eq 'Failed') { $runStatus = 'FAILED' }
        $specialNote = ''
        if ($script:Data.Special) { $specialNote = 'SPECIAL server (' + $script:Data.Special.Title + '): short report, separate plan needed. ' }
        $msg = $specialNote + 'Mode=' + $AssessmentMode + ', Checks=' + $runCount.Total + ', NotCompleted=' + $runCount.NotCompleted + ', Skipped=' + $runCount.Skipped + (Get-JsonOutcomeText $WriteJson $final.JsonOutcome $script:JsonPath) + '. Retrieve the HTML via the approved SA process.'
        if ($runFailure) { $msg = 'The run stopped early (' + $runFailure + '). ' + $msg }
        [Console]::Out.WriteLine($header)
        [Console]::Out.WriteLine((@(
            $script:ComputerName,$runStatus,$final.Overall,$script:ReportPath,$script:LogPath,
            ([Math]::Round($final.Bytes/1KB,1)).ToString('N1',$script:NumberCulture),$records,
            $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),$final.Completed.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),
            (Format-Duration ($final.Completed - $script:CollectionStarted)),$script:CollectorVersion,$msg
        ) | ForEach-Object { ConvertTo-SAField $_ }) -join ';')
        $script:ExitCode = $(if ($runFailure -or $runStatus -eq 'FAILED') { 1 } else { 0 })
    } catch {
        $msg = $_.Exception.GetType().Name + ': ' + $_.Exception.Message
        Write-AssessmentLog 'ERROR' 'FAILED' $msg
        # SilentlyContinue: Clean-up of our own temp file while reporting a failure.
        Remove-Item -LiteralPath ($script:ReportPath + '.writing') -Force -ErrorAction SilentlyContinue
        $now = Get-Date
        [Console]::Out.WriteLine($header)
        [Console]::Out.WriteLine((@(
            $script:ComputerName,'FAILED',(Get-OverallStatus $script:Results.ToArray()),$script:ReportPath,(Get-SaLogPathField $script:LogPath (Test-Path -LiteralPath $script:LogPath)),'',$records,
            $script:CollectionStarted.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),$now.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture),
            (Format-Duration ($now - $script:CollectionStarted)),$script:CollectorVersion,$msg
        ) | ForEach-Object { ConvertTo-SAField $_ }) -join ';')
        $script:ExitCode = 1
    }
    Exit-RunLock $script:RunLock
}

if ($env:IPU_ASSESSMENT_LIBRARY_ONLY -eq '1') { return }

if ($RedactExisting) { exit (Invoke-RedactExisting $RedactExisting) }

# A 32-bit PowerShell host on 64-bit Windows sees redirected registry
# (Wow6432Node) and System32 (SysWOW64) views, which would silently give wrong
# application, SQL and tool results. Relaunch in 64-bit PowerShell when the
# script has a file path; otherwise continue and flag it in the report.
$script:Is32BitHost = ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess)
if ($script:Is32BitHost -and $env:IPU_ASSESSMENT_RELAUNCHED -ne '1') {
    $selfPath = $MyInvocation.MyCommand.Path
    $ps64 = Join-Path $env:windir 'Sysnative\WindowsPowerShell\v1.0\powershell.exe'
    if ($selfPath -and (Test-Path -LiteralPath $ps64)) {
        $env:IPU_ASSESSMENT_RELAUNCHED = '1'
        # Pass through every parameter the caller gave, typed correctly. If
        # building the command fails, carry on in this 32-bit host: the
        # baseline reports it (#251).
        $relaunchCommand = ''
        try {
            $argText = ConvertTo-RelaunchArgumentText $PSBoundParameters
            $relaunchCommand = "& '" + ($selfPath -replace "'","''") + "'" + $argText + '; exit $LASTEXITCODE'
        } catch { Write-Swallowed $_ }
        if ($relaunchCommand) {
            & $ps64 -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $relaunchCommand
            exit $LASTEXITCODE
        }
    }
}

$script:ExitCode = 1
$null = Invoke-Assessment
exit $script:ExitCode
