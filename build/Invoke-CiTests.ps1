<#
    Runs the Pester suite in CI. Works under Windows PowerShell 5.1 and
    PowerShell 7. Every failed test and failed block is also written as a
    GitHub annotation, so failures are readable from the checks API without
    downloading the full log.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'GitHub workflow commands must be written to the host stream.')]
[CmdletBinding()]
param(
    [string]$Path = './tests',
    [switch]$Coverage,
    # With -Coverage (#127): fail below this share of src/*.ps1 commands, and
    # fail when a function in src/ has no executed command at all.
    [ValidateRange(0, 100)][double]$MinimumCoverage = 0,
    # #256: run the suite under Set-StrictMode -Version 2 to find hidden
    # defects (a misspelled variable, a missing property). A finder, not a
    # gate: failures become warning annotations and the run exits 0.
    [switch]$StrictModeFinder
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath 'src/Windows-IPU-Readiness-Assessment.ps1')) {
    Write-Host '::error title=Missing script::src/Windows-IPU-Readiness-Assessment.ps1 not found'
    exit 1
}
Import-Module Pester -MinimumVersion 5.5.0 -Force

function Write-Annotation([string]$Level, [string]$Title, [string]$Message) {
    $t = ($Title -replace '[\r\n]+', ' ' -replace ':', '%3A' -replace ',', '%2C')
    $m = ($Message -replace '%', '%25' -replace '\r?\n', '%0A')
    Write-Host ('::{0} title={1}::{2}' -f $Level, $t, $m)
}

$prevStrictMode = $env:IPU_TEST_STRICT_MODE
$prevStrictLog = $env:IPU_TEST_STRICT_LOG
$strictLogFile = $null
if ($StrictModeFinder) {
    $env:IPU_TEST_STRICT_MODE = '2.0'
    # Errors raised inside a check body, recorded by the fake server's check
    # invoker (the check runner itself turns them into MANUAL rows).
    $strictLogFile = Join-Path ([IO.Path]::GetTempPath()) ('ipu-strict-' + [guid]::NewGuid().ToString('N') + '.log')
    $env:IPU_TEST_STRICT_LOG = $strictLogFile
}
$exitCode = 0
try {
$config = New-PesterConfiguration
$config.Run.Path = $Path
$config.Run.PassThru = $true
$config.Output.Verbosity = 'Detailed'
if ($Coverage) {
    $config.CodeCoverage.Enabled = $true
    $config.CodeCoverage.Path = @('src/*.ps1')
    $config.CodeCoverage.OutputPath = 'coverage.xml'
}
$result = Invoke-Pester -Configuration $config

$level = 'error'; if ($StrictModeFinder) { $level = 'warning' }
# The finder groups its failures instead (below): GitHub keeps only ten
# warning annotations per step.
foreach ($t in @($result.Failed | Where-Object { -not $StrictModeFinder })) {
    $msg = (@($t.ErrorRecord) | ForEach-Object { $_.Exception.Message }) -join ' | '
    Write-Annotation $level ($t.ExpandedPath) $msg
}
foreach ($b in @($result.FailedBlocks | Where-Object { -not $StrictModeFinder })) {
    $msg = (@($b.ErrorRecord) | ForEach-Object { $_.Exception.Message }) -join ' | '
    Write-Annotation $level ('Block ' + $b.ExpandedPath) $msg
}
foreach ($c in @($result.FailedContainers | Where-Object { -not $StrictModeFinder })) {
    $msg = (@($c.ErrorRecord) | ForEach-Object { $_.Exception.Message }) -join ' | '
    Write-Annotation $level ('Container ' + $c.Item) $msg
}
Write-Annotation 'notice' ('Pester on PowerShell ' + $PSVersionTable.PSVersion) ('Passed {0}, Failed {1}, Skipped {2}, NotRun {3}' -f $result.PassedCount, $result.FailedCount, $result.SkippedCount, $result.NotRunCount)
$lines = @('### Pester on PowerShell ' + $PSVersionTable.PSVersion, '', ('Passed {0}, failed {1}, skipped {2}.' -f $result.PassedCount, $result.FailedCount, $result.SkippedCount))
$gateFailed = $false
if ($Coverage -and -not $result.CodeCoverage) {
    Write-Annotation 'error' 'Code coverage' 'Coverage was requested but Pester returned no coverage data.'
    $gateFailed = $true
}
if ($Coverage -and $result.CodeCoverage) {
    $pct = [math]::Round($result.CodeCoverage.CoveragePercent, 1)
    $lines += ('Code coverage of src/*.ps1: **{0}%** ({1} of {2} commands).' -f $pct, $result.CodeCoverage.CommandsExecutedCount, $result.CodeCoverage.CommandsAnalyzedCount)
    Write-Annotation 'notice' 'Code coverage' ('{0}% of src/*.ps1 commands executed' -f $pct)
    # Functions of which not a single command ran (#33): the list should stay
    # empty. Code outside functions (the main block) is not counted.
    $ran = @($result.CodeCoverage.CommandsExecuted | Where-Object { $_.Function } | ForEach-Object { (Split-Path $_.File -Leaf) + ': ' + $_.Function } | Sort-Object -Unique)
    $untested = @($result.CodeCoverage.CommandsMissed | Where-Object { $_.Function } | ForEach-Object { (Split-Path $_.File -Leaf) + ': ' + $_.Function } | Sort-Object -Unique | Where-Object { $ran -notcontains $_ })
    $untestedText = 'none'
    if ($untested.Count -gt 0) { $untestedText = $untested -join ', ' }
    Write-Annotation 'notice' 'Functions without any executed command' ('{0} of {1} functions: {2}' -f $untested.Count, ($ran.Count + $untested.Count), $untestedText)
    $lines += ('Functions without any executed command: {0} of {1} ({2}).' -f $untested.Count, ($ran.Count + $untested.Count), $untestedText)
    # The floor (#127). Raise MinimumCoverage in ci.yml as coverage grows.
    if ($MinimumCoverage -gt 0 -and $result.CodeCoverage.CoveragePercent -lt $MinimumCoverage) {
        Write-Annotation 'error' 'Coverage below the floor' ('{0}% of src/*.ps1 commands executed; the floor is {1}%. Add tests for the new code.' -f $pct, $MinimumCoverage)
        $lines += ('**Coverage {0}% is below the floor of {1}%.**' -f $pct, $MinimumCoverage)
        $gateFailed = $true
    }
    if ($MinimumCoverage -gt 0 -and $untested.Count -gt 0) {
        Write-Annotation 'error' 'Functions without tests' ('No command ran in: {0}. Every function in src/ needs at least one test that runs it.' -f $untestedText)
        $gateFailed = $true
    }
}
if ($env:GITHUB_STEP_SUMMARY) { $lines -join "`n" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8 }
if ($StrictModeFinder) {
    # Findings only (#256). Failures are grouped by error and by where it
    # was raised, so one root cause is one lead: the nine largest groups as
    # annotations, every group in the job summary.
    $items = @(@($result.Failed) | ForEach-Object {
        $er = @($_.ErrorRecord)[0]
        $where = ''
        if ($er -and $er.ScriptStackTrace) { $where = ((([string]$er.ScriptStackTrace) -split '\r?\n')[0]).Trim() -replace '^at ', '' -replace '.*[\\/]', '' }
        $what = ''; if ($er) { $what = [string]$er.Exception.Message }
        [pscustomobject]@{ Key = ($what + ' [' + $where + ']'); Test = [string]$_.ExpandedPath }
    })
    if ($env:IPU_TEST_STRICT_LOG -and (Test-Path -LiteralPath $env:IPU_TEST_STRICT_LOG)) {
        foreach ($line in @(Get-Content -LiteralPath $env:IPU_TEST_STRICT_LOG)) {
            $parts = ([string]$line) -split "`t", 2
            $items += [pscustomobject]@{ Key = ('Inside a check: ' + $parts[1]); Test = $parts[0] }
        }
    }
    $groups = @($items | Group-Object Key | Sort-Object Count -Descending)
    foreach ($g in @($groups | Select-Object -First 9)) {
        Write-Annotation 'warning' ('Strict mode: ' + $g.Count + ' test(s)') ($g.Name + "`n" + 'For example: ' + $g.Group[0].Test)
    }
    Write-Annotation 'notice' 'Strict-mode finder' ('{0} tests and {1} blocks fail under Set-StrictMode -Version 2, in {2} groups by error and place; the job summary lists every group. Real defects become their own issue.' -f $result.FailedCount, @($result.FailedBlocks).Count, $groups.Count)
    # Every group, also readable through the checks API: a few notices of
    # about 3,500 characters each (the summary is not in the API).
    $chunk = ''; $part = 0
    foreach ($g in $groups) {
        $line = ('{0} x {1}' -f $g.Count, $g.Name)
        if ($chunk.Length + $line.Length -gt 3500 -and $chunk) { $part++; Write-Annotation 'notice' ('Strict-mode groups ' + $part) $chunk; $chunk = '' }
        $chunk += $line + "`n"
    }
    if ($chunk -and $part -lt 8) { $part++; Write-Annotation 'notice' ('Strict-mode groups ' + $part) $chunk }
    if ($env:GITHUB_STEP_SUMMARY) {
        $sum = @('### Strict-mode finder (#256)', '', '| Tests | Error [raised at] | Example test |', '|---:|---|---|')
        foreach ($g in $groups) { $sum += ('| {0} | {1} | {2} |' -f $g.Count, ($g.Name -replace '\|', '/'), ($g.Group[0].Test -replace '\|', '/')) }
        $sum -join "`n" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
    }
    $exitCode = 0
} elseif ($result.Result -ne 'Passed' -or $gateFailed) {
    $exitCode = 1
}
} finally {
    if ($StrictModeFinder) {
        if ($null -eq $prevStrictMode) {
            if (Test-Path Env:IPU_TEST_STRICT_MODE) { Remove-Item Env:IPU_TEST_STRICT_MODE }
        } else { $env:IPU_TEST_STRICT_MODE = $prevStrictMode }
        if ($null -eq $prevStrictLog) {
            if (Test-Path Env:IPU_TEST_STRICT_LOG) { Remove-Item Env:IPU_TEST_STRICT_LOG }
        } else { $env:IPU_TEST_STRICT_LOG = $prevStrictLog }
        if ($strictLogFile -and (Test-Path -LiteralPath $strictLogFile)) {
            Remove-Item -LiteralPath $strictLogFile -Force -ErrorAction SilentlyContinue
        }
    }
}
if ($exitCode -ne 0) { exit $exitCode }
