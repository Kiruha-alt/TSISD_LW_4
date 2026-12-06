param(
    [double]$CoverageThreshold = 60,
    [string]$ReportPath = "pr-quality-summary.md"
)

$ErrorActionPreference = "Stop"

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
            $result.Time += [double]::Parse(
                [string]$suite.time,
                [System.Globalization.CultureInfo]::InvariantCulture
            )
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

$testsOk = ($testsTotal -gt 0 -and $testsFailed -eq 0)
$coverageOk = ($null -ne $linePct -and $linePct -ge $CoverageThreshold)
$overallOk = ($testsOk -and $coverageOk)

$testIcon = if ($testsOk) { "✅" } else { "❌" }
$coverageIcon = if ($coverageOk) { "✅" } else { "❌" }
$overallText = if ($overallOk) { "✅ PASSED" } else { "❌ FAILED" }

$testValue = if ($testsTotal -eq 0) {
    "отчёты не найдены"
} else {
    "$testsPassed passed, $testsFailed failed, $testsSkipped skipped (всего $testsTotal, $testsDuration s)"
}

$lineValue = if ($null -eq $linePct) {
    "нет данных"
} else {
    "$linePct% (порог $CoverageThreshold%)"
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
    "| Тесты | $testValue | $testIcon |",
    "| Покрытие строк | $lineValue | $coverageIcon |",
    "| Покрытие ветвей | $branchValue | ℹ️ |",
    "",
    "- Commit: ``$sha``",
    "- Run: $runUrl",
    "- Порог качества: **$CoverageThreshold%** строк"
)

$content = $lines -join "`n"

if ($env:GITHUB_STEP_SUMMARY) {
    $content | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}

$content | Out-File -FilePath $ReportPath -Encoding utf8
Write-Host $content
