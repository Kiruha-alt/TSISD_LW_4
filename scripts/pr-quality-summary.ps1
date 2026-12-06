param(
    [double]$CoverageThreshold = -1,
    [string]$PomPath = "pom.xml",
    [string]$ReportPath = "pr-quality-summary.md"
)

$ErrorActionPreference = "Stop"
$invariant = [System.Globalization.CultureInfo]::InvariantCulture

# Порог берём из pom.xml PR-ветки, чтобы summary не расходился
# с реальной проверкой Maven.
$threshold = $CoverageThreshold
if ($threshold -le 0 -and (Test-Path -LiteralPath $PomPath)) {
    try {
        [xml]$pom = Get-Content -LiteralPath $PomPath -Raw
        $rawThreshold = $pom.project.properties.'jacoco.line.minimum'
        if ($rawThreshold) {
            $parsed = [double]::Parse([string]$rawThreshold, $invariant)
            if ($parsed -le 1.0) {
                $threshold = $parsed * 100
            } else {
                $threshold = $parsed
            }
        }
    } catch {
        Write-Warning "Не удалось прочитать порог из ${PomPath}: $($_.Exception.Message)"
    }
}
if ($threshold -le 0) {
    $threshold = 60
}

function Read-TestSuite {
    param([string]$Pattern)

    $result = [pscustomobject]@{
        Files    = 0
        Tests    = 0
        Failures = 0
        Errors   = 0
        Skipped  = 0
        Time     = 0.0
    }

    $files = @(Get-ChildItem -Path $Pattern -ErrorAction SilentlyContinue)
    foreach ($file in $files) {
        try {
            [xml]$xml = Get-Content -LiteralPath $file.FullName -Raw

            $suite = $xml.testsuite
            if ($null -eq $suite) {
                $suite = $xml.testsuites.testsuite
            }
            if ($null -eq $suite) {
                continue
            }

            $result.Files++
            $result.Tests += [int]$suite.tests
            $result.Failures += [int]$suite.failures
            $result.Errors += [int]$suite.errors
            $result.Skipped += [int]$suite.skipped
            $result.Time += [double]::Parse([string]$suite.time, $invariant)
        } catch {
            Write-Warning "Не удалось прочитать отчёт $($file.FullName): $($_.Exception.Message)"
        }
    }

    return $result
}

$surefire = Read-TestSuite -Pattern "target/surefire-reports/TEST-*.xml"
$failsafe = Read-TestSuite -Pattern "target/failsafe-reports/TEST-*.xml"

$testsTotal = $surefire.Tests + $failsafe.Tests
$testsFailed = $surefire.Failures + $surefire.Errors + $failsafe.Failures + $failsafe.Errors
$testsSkipped = $surefire.Skipped + $failsafe.Skipped
$testsPassed = [Math]::Max(0, $testsTotal - $testsFailed - $testsSkipped)
$testsDuration = [Math]::Round($surefire.Time + $failsafe.Time, 2)

$lineCovered = 0
$lineMissed = 0
$branchCovered = 0
$branchMissed = 0

$jacocoCsv = "target/site/jacoco/jacoco.csv"
if (Test-Path -LiteralPath $jacocoCsv) {
    $coverageRows = Import-Csv -LiteralPath $jacocoCsv
    $lineCovered = ($coverageRows | Measure-Object -Property LINE_COVERED -Sum).Sum
    $lineMissed = ($coverageRows | Measure-Object -Property LINE_MISSED -Sum).Sum
    $branchCovered = ($coverageRows | Measure-Object -Property BRANCH_COVERED -Sum).Sum
    $branchMissed = ($coverageRows | Measure-Object -Property BRANCH_MISSED -Sum).Sum
}

$linePct = $null
if (($lineCovered + $lineMissed) -gt 0) {
    $linePct = [Math]::Round(100.0 * $lineCovered / ($lineCovered + $lineMissed), 2)
}

$branchPct = $null
if (($branchCovered + $branchMissed) -gt 0) {
    $branchPct = [Math]::Round(100.0 * $branchCovered / ($branchCovered + $branchMissed), 2)
}

$buildOutcome = if ($env:BUILD_OUTCOME) { $env:BUILD_OUTCOME } else { "unknown" }
$buildFailed = ($buildOutcome -in @("failure", "cancelled", "timed_out"))

$testsOk = ($testsTotal -gt 0 -and $testsFailed -eq 0)
$coverageOk = ($null -ne $linePct -and $linePct -ge $threshold)
$overallOk = ($testsOk -and $coverageOk -and -not $buildFailed)

$buildIcon = if ($buildFailed) { "FAIL" } else { "OK" }
$testIcon = if ($testsOk) { "OK" } else { "FAIL" }
$coverageIcon = if ($coverageOk) { "OK" } else { "FAIL" }
$overallText = if ($overallOk) { "PASSED" } else { "FAILED" }

$testValue = if ($testsTotal -eq 0) {
    "отчёты не найдены"
} else {
    "$testsPassed passed, $testsFailed failed, $testsSkipped skipped (всего $testsTotal, $testsDuration s)"
}

$lineValue = if ($null -eq $linePct) {
    "нет данных"
} else {
    "$linePct% (порог $threshold%)"
}

$branchValue = if ($null -eq $branchPct) {
    "нет данных"
} else {
    "$branchPct%"
}

$sha = if ($env:PR_HEAD_SHA) { $env:PR_HEAD_SHA } else { $env:GITHUB_SHA }
if (-not $sha) { $sha = "local" }

$runUrl = if ($env:GITHUB_SERVER_URL -and $env:GITHUB_REPOSITORY -and $env:GITHUB_RUN_ID) {
    "$env:GITHUB_SERVER_URL/$env:GITHUB_REPOSITORY/actions/runs/$env:GITHUB_RUN_ID"
} else {
    "local run"
}

$lines = @(
    "## PR Quality Gate: $overallText",
    "",
    "| Метрика | Значение | Статус |",
    "|---|---|---|",
    "| Сборка Maven | $buildOutcome | $buildIcon |",
    "| Тесты | $testValue | $testIcon |",
    "| Покрытие строк | $lineValue | $coverageIcon |",
    "| Покрытие ветвей | $branchValue | INFO |",
    "",
    "- Commit: ``$sha``",
    "- Run: $runUrl",
    "- Порог качества: **$threshold%** строк"
)

$content = $lines -join "`n"

if ($env:GITHUB_STEP_SUMMARY) {
    $content | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}

$content | Out-File -FilePath $ReportPath -Encoding utf8
Write-Host $content
