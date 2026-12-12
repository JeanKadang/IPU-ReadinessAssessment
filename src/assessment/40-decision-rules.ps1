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
