<#
    Checks the age of the dated fact tables (#132, #510): $script:FactSources in
    src/assessment/40-decision-rules.ps1 names the source of each table and the
    day it was last checked against that source. A check older than six months
    is due for a recheck (CONTRIBUTING, "Dated facts").

    The age is not checked by the unit tests: a test on today's date would fail
    every pull request on one day, also an urgent fix that has nothing to do
    with the facts. It is checked here instead, in two places:
      - the monthly "Fact tables" workflow keeps ONE issue up to date. With
        -LeadDays 30 it opens a month before the first table is due.
      - the release workflow runs it with -Fail, so a release does not ship
        facts nobody has looked at for more than six months.

    -Today sets the day to judge by (tests). Exit code 1 only with -Fail.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'GitHub workflow commands must be written to the host stream.')]
[CmdletBinding()]
param(
    [datetime]$Today = (Get-Date),
    # Report a table this many days before it is due.
    [int]$LeadDays = 0,
    # Where to write the text of the tracking issue. Not named ReportPath: the assessment script, loaded below, has a setting of that name.
    [string]$IssueBodyPath,
    [switch]$Fail
)

$ErrorActionPreference = 'Stop'
$env:IPU_ASSESSMENT_LIBRARY_ONLY = '1'
. (Join-Path $PSScriptRoot '..\src\Windows-IPU-Readiness-Assessment.ps1')

$due = @(Get-StaleFactSource $script:FactSources $Today.AddDays($LeadDays))
$overdue = @(Get-StaleFactSource $script:FactSources $Today)

if ($IssueBodyPath) {
    $lines = @(
        'The fact tables below were last checked against their source more than six months ago, or will be within ' + $LeadDays + ' days.'
        ''
        'For each: open the source, update the table if the facts changed (with a test for new behaviour), and set `Verified` in `$script:FactSources` (`src/assessment/40-decision-rules.ps1`) to the day you checked. See CONTRIBUTING, "Dated facts". A release is refused while a table is overdue.'
        ''
    )
    foreach ($d in $due) {
        $mark = 'due soon'; if ($overdue -contains $d) { $mark = 'OVERDUE' }
        $lines += ('- [ ] ' + $d + ' (' + $mark + ')')
    }
    $lines += @('', ('Checked on ' + $Today.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + ' by the "Fact tables" workflow. This issue closes itself when every table is current.'))
    [IO.File]::WriteAllText($IssueBodyPath, ($lines -join "`n") + "`n", (New-Object Text.UTF8Encoding($false)))
}
if ($env:GITHUB_OUTPUT) { Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value @(('count=' + $due.Count), ('overdue=' + $overdue.Count)) }

if ($due.Count -eq 0) {
    Write-Output ('Fact tables are current: ' + @($script:FactSources.Keys).Count + ' checked.')
    exit 0
}
foreach ($d in $due) {
    if ($overdue -contains $d) { Write-Host ('::error title=Fact table overdue::' + $d) }
    else { Write-Host ('::warning title=Fact table due soon::' + $d) }
}
Write-Output ('Fact tables to recheck: ' + $due.Count + ' (overdue: ' + $overdue.Count + ').')
if ($Fail -and $overdue.Count -gt 0) { exit 1 }
exit 0
