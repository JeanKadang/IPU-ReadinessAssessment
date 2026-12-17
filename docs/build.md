# How the build works

The assessment that operators run through OpenText Server Automation (SA) is one file,
`src/Windows-IPU-Readiness-Assessment.ps1`. Since 4.5.0 its source is kept in **parts**, and a small build
script joins them into that one file ([ADR 0002](adr/0002-source-in-parts-built-into-one-file.md)).

**For operators nothing changes:** download `Windows-IPU-Readiness-Assessment.ps1` from the Release page and run it
through SA, as before.

## The parts

`src/assessment/` holds the parts, one per numbered section of the script:

| Part | Contents |
|---|---|
| `00-header.ps1` | Comment header, synopsis, parameters help, version history |
| `10-parameters.ps1` | The `param()` block (the defaults SA uses) |
| `20-detection-patterns.ps1` | Built-in detection patterns |
| `25-eol-core.ps1` | End-of-life rules and product tables, **shared** with `Get-IPUEolStatus.ps1` and `Merge-IPUAssessments.ps1` (see below) |
| `30-core.ps1` | Shared helpers: results, logging, CIM/registry access, redaction |
| `35-check-data.ps1` | The owner of each key of `$script:Data` and each list of its `Snapshot` (see *Check data* below) |
| `40-decision-rules.ps1` | Pure decision functions (unit-tested) |
| `41-cu-table.ps1` | Cumulative update table lookup and age checks (reads `src/cu-table.json`) |
| `50-checks.ps1` | `Register-AssessmentCheck`: the list of checks in run order (id, name, phase, the function that runs it) |
| `51-checks-health.ps1` ... `56-checks-backup-services.ps1` | One function per check (`Invoke-<Name>Check`), one part for each chapter of [checks.md](checks.md): health (with the slow DISM, SFC and compatibility checks), workloads, hardware, storage and network, access and security, backup and services |
| `60-report.ps1` | HTML and JSON report |
| `70-main.ps1` | Main flow |

`src/assessment/manifest.txt` lists the parts in build order. Parts can be split further later; add the new file to
the manifest.

## Making a change

1. Edit the part (never the built file).
2. Build: `pwsh ./build/Build-Script.ps1`
3. Run the tests: `Invoke-Pester ./tests`. A new test goes in the `tests/` folder of the part you changed (see [CONTRIBUTING](../CONTRIBUTING.md#where-a-new-test-goes)).
4. Commit the changed part **and** the rebuilt `src/Windows-IPU-Readiness-Assessment.ps1`.

## What the build does and checks

- Joins the parts in manifest order, byte for byte. The same parts always give the same file.
- Refuses a part with LF line endings, non-ASCII text or a byte-order mark, a part listed twice, a missing part, and a
  `.ps1` in `src/assessment/` that the manifest does not list.
- `-Check` builds in memory and compares with the committed file. CI runs it in the `lint` job, so a hand edit of the
  built file or a forgotten rebuild fails the pull request.

The built file stays committed at its old path, so the tests, the smoke test, the release workflow, the checksums and
every link in the documentation keep working unchanged. Tests and CI test exactly the file operators run.

## Two more built scripts (ADR 0003, #275)

`Get-IPUEolStatus.ps1` and `Merge-IPUAssessments.ps1` are built the same way, from `src/eol/` and `src/merge/` (each
with its own `manifest.txt`):

```powershell
pwsh ./build/Build-Script.ps1 -Manifest src/eol/manifest.txt   -OutputPath src/Get-IPUEolStatus.ps1
pwsh ./build/Build-Script.ps1 -Manifest src/merge/manifest.txt -OutputPath src/Merge-IPUAssessments.ps1
```

The end-of-life functions (the verdict rules and the product tables) are one shared part,
`src/assessment/25-eol-core.ps1`, listed in all three manifests as `../assessment/25-eol-core.ps1`, so the
assessment, the EOL script and the merge step give the same verdict and cannot drift apart. Edit it once, then rebuild
all three. CI checks each built file against its parts.

## Check data (#360)

The checks share `$script:Data` and its `Snapshot` as one bus: `baseline` fills the inventory, later checks read it,
and the Post run compares the snapshot lists. `35-check-data.ps1` says who owns each key (the one check that may write
it) and each snapshot list, and which lists the Post run compares. A check that needs to write a new key declares the
owner there first; `tests/core/check-data.Tests.ps1` fails otherwise. Readers are not listed: about 25 checks read
`baseline`'s keys. Every read of a key or snapshot list in any part must be declared too, so a misspelled key fails the test instead
of reading as `$null`.

`$script:CheckNeeds` says which check a check cannot run without (#360). `Invoke-Check` does not run a check whose
source stopped with an error or ran out of time; it records it as skipped with a `MANUAL` result naming the source. A
test derives the checks that read `baseline`'s data from the check bodies (also through the helper functions they call),
so a new check that reads the inventory must be added to the table.

A new check is a function `Invoke-<Name>Check` in the part of its chapter, one `Register-Check` line in `Register-AssessmentCheck` (the order of the lines is the run order), and a row in `docs/checks.md`. The tests find a check body through that line.

## Data files that ship with the scripts

`src/eol-snapshot.json` (end-of-life dates, ADR 0003) and `src/cu-table.json` (cumulative updates by build and UBR, #267)
are data, not parts: the release copies them next to the scripts, and each has a workflow that refreshes it through a pull
request and a check that stops the release when it is too old.

- `build/Update-CuTable.ps1` reads Microsoft's Windows Server release information page and rewrites `src/cu-table.json`
  (one row per line, sorted, so a diff shows only new rows). `-InputFile` reads a saved copy of the page. It refuses to
  replace the table with fewer rows than it has, which is what a changed page layout looks like.
- `build/Test-CuTable.ps1 -CheckAge` validates the file with the same `Test-CuTableContent` the assessment uses.
- The pure functions are in `src/assessment/41-cu-table.ps1`; the tests are `tests/decision-rules/cumulative-update-table.Tests.ps1`
  and `tests/CuTable.Tests.ps1`.

## Later: another script

A dedicated cluster assessment (#153) can get its own manifest that lists the shared parts (report, redaction, JSON,
logging, prerequisites) plus its own checks, built into a single file of its own.
