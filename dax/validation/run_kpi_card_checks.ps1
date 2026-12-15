<#
  run_kpi_card_checks.ps1   (Step 36.3.4: native KPI cards versus the card + comparison-table compositions they replaced)
  READ ONLY. The replaced composition filtered the base measure to 'Calc_Comparison'[Comparison] = "CY" for the value and
  showed the PY, Variance and Variance % calculation items in a table. The native cards use named measures instead.
  This runner evaluates both sides in the same filter context and compares, for each of the 18 card metrics:
    value, PY, variance as displayed (numeric variance formatted with the card measure's format string), variance %,
    the variance font color, numeric variance = CY - PY, and the CY and PY format strings.
  Quota Attainment % has its own runner (run_quota_card_checks.ps1).
  Scopes: time      month ends x calendar type x reporting period, no business filter
          territory sales territory region x sales channel
          product   product category x sales channel
  One query per metric and scope, run one at a time against an idle engine and cancelled after -QueryTimeout seconds.

  Smoke test first:  ... run_kpi_card_checks.ps1 -Port <port> -Smoke
  Full run:          powershell -File dax\validation\run_kpi_card_checks.ps1 -Port <port> -OutFile <file>
  (PowerShell 5.1, Desktop open on Executive Overview.pbip.)
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$OutFile,
    [string]$ProgressFile,
    [int]$QueryTimeout = 60,
    [switch]$Smoke,
    [string[]]$Metric    # only these metrics, to isolate or resume
)
$ErrorActionPreference = 'Stop'
if (-not $ProgressFile) { $ProgressFile = if ($OutFile) { "$OutFile.progress.txt" } else { Join-Path $env:TEMP 'kpi_card_checks.progress.txt' } }
function Write-RunProgress([string]$line) { Add-Content -Path $ProgressFile -Value "$((Get-Date).ToString('HH:mm:ss')) $line" -Encoding UTF8 }
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

# ---- Card definitions: value measure, PY, variance, variance % and color bound on each card ------------------------
function New-Card($name, $value, $py, $variance, $pct, $color) { [pscustomobject]@{ name = $name; value = $value; py = $py; variance = $variance; pct = $pct; color = $color } }
function New-Standard($name) { New-Card $name "$name CY" "$name PY" "$name Variance" "$name Variance %" "$name Variance Color" }
$cards = @(
    (New-Card 'Net Sales' 'Net Sales CY' 'Net Sales PY' 'Net Sales Card Variance' 'Net Sales Variance %' 'Net Sales Variance Color'),
    (New-Standard 'Gross Profit'),
    (New-Card 'Gross Margin %' 'Gross Margin % CY' 'Gross Margin % PY' 'Gross Margin % Change' $null 'Gross Margin % Card Variance Color'),
    (New-Standard 'Orders'), (New-Standard 'Units Sold'), (New-Standard 'Active Customers'), (New-Standard 'Average Selling Price'),
    (New-Standard 'Gross Profit per Unit'), (New-Standard 'Average Order Value'), (New-Standard 'Active Consumers'),
    (New-Standard 'New Customers'), (New-Standard 'Returning Customers'),
    (New-Card 'Returning Customer Share %' 'Returning Customer Share % CY' 'Returning Customer Share % PY' 'Returning Customer Share % Variance' $null 'Returning Customer Share % Variance Color'),
    (New-Standard 'Orders per Active Customer'), (New-Standard 'Net Sales per Active Customer'),
    (New-Standard 'Active Resellers'), (New-Standard 'New Accounts'),
    (New-Card 'At-Risk Accounts' 'At-Risk Accounts' 'At-Risk Accounts Year Earlier' 'At-Risk Accounts Change' $null 'At-Risk Accounts Change Color')
)

$dates = '2011-01-31', '2011-12-31', '2012-03-31', '2012-12-31', '2013-06-30', '2013-09-30', '2013-11-30'
function ConvertTo-DaxDate([string]$s) { $p = $s.Split('-'); "DATE ( $([int]$p[0]), $([int]$p[1]), $([int]$p[2]) )" }
$time = "'Param_AsOfDate'[As Of Date], 'Param_CalendarType'[Calendar Type], 'Param_ReportingPeriod'[Reporting Period]"
$someTimes = "TREATAS ( { $(ConvertTo-DaxDate '2013-11-30'), $(ConvertTo-DaxDate '2012-03-31') }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"Fiscal`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"MTD`", `"YTD`" }, 'Param_ReportingPeriod'[Reporting Period] )"
$scopes = [ordered]@{
    'time'      = "$time, TREATAS ( { $(($dates | ForEach-Object { ConvertTo-DaxDate $_ }) -join ', ') }, 'Param_AsOfDate'[As Of Date] )"
    'territory' = "'Param_AsOfDate'[As Of Date], 'Param_ReportingPeriod'[Reporting Period], 'Dim_SalesTerritory'[Sales Territory Region], 'Dim_SalesChannel'[Sales Channel], $someTimes"
    'product'   = "'Param_AsOfDate'[As Of Date], 'Param_ReportingPeriod'[Reporting Period], 'Dim_Product'[Category], 'Dim_SalesChannel'[Sales Channel], $someTimes"
}
if ($Metric) { $cards = @($cards | Where-Object { $Metric -contains $_.name }) }
if ($Smoke) { $cards = @($cards[0]) }

# ---- Engine -------------------------------------------------------------------------------------------------------
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
$adomd = Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'
[void][Reflection.Assembly]::LoadFrom($adomd)
# Watchdog: cancels the running command from a timer thread when the server ignores CommandTimeout
Add-Type -ReferencedAssemblies $adomd, 'System.Data' -TypeDefinition @"
public static class DaxKpiWatchdog {
    public static System.Threading.Timer Arm(Microsoft.AnalysisServices.AdomdClient.AdomdCommand c, int ms) {
        return new System.Threading.Timer(delegate(object s) { try { c.Cancel(); } catch { } }, null, ms, System.Threading.Timeout.Infinite);
    }
}
"@
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port;Timeout=$QueryTimeout")
$conn.Open()
$script:qn = 0; $script:checks = 0; $script:maxMs = 0
$fail = New-Object System.Collections.Generic.List[string]
function Invoke-Dax([string]$q, [string]$label) {
    $script:qn++
    Write-RunProgress "Q$($script:qn) START $label"
    $t = [Diagnostics.Stopwatch]::StartNew(); $rows = New-Object System.Collections.Generic.List[object]
    $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = $QueryTimeout; $cmd.CommandText = $q
    $dog = [DaxKpiWatchdog]::Arm($cmd, $QueryTimeout * 1000)
    try {
        $rd = $cmd.ExecuteReader()
        while ($rd.Read()) { $r = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $x = $rd.GetValue($i); $r[($rd.GetName($i) -replace '^.*\[(.*)\]$', '$1')] = if ($x -is [DBNull]) { $null } else { $x } }; $rows.Add($r) }
        $rd.Close()
    } catch {
        Write-RunProgress "Q$($script:qn) ERROR after $([int]$t.Elapsed.TotalMilliseconds) ms: $($_.Exception.Message.Split([char]10)[0])"
        throw
    } finally { $dog.Dispose() }
    $ms = [int]$t.Elapsed.TotalMilliseconds; if ($ms -gt $script:maxMs) { $script:maxMs = $ms }
    Write-RunProgress "Q$($script:qn) END $ms ms, $($rows.Count) rows"
    return , $rows
}
function Test-Value([string]$label, $expected, $actual) {
    $script:checks++
    $same = if ($null -eq $expected -or $null -eq $actual) { $null -eq $expected -and $null -eq $actual }
            elseif ($expected -is [string] -or $actual -is [string]) { [string]$expected -ceq [string]$actual }
            else { [Math]::Abs([double]$expected - [double]$actual) -le 1e-9 * [Math]::Max(1.0, [Math]::Abs([double]$expected)) }
    if (-not $same) { $m = "MISMATCH $label | expected '$expected' | actual '$actual'"; $fail.Add($m); if ($fail.Count -le 40) { Write-Log $m }; Write-RunProgress $m }
}

# ---- Format strings: the card CY and PY measures must format like the base measure ---------------------------------
$formats = @{}
foreach ($r in (Invoke-Dax "EVALUATE SELECTCOLUMNS ( INFO.VIEW.MEASURES (), `"n`", [Name], `"f`", [FormatStringDefinition] )" 'measure formats')) { $formats[[string]$r.n] = [string]$r.f }

foreach ($c in $cards) {
    $base = $c.name; $f = $formats[$c.variance]    # a DAX string literal, quotes included
    $numeric = [bool]$f    # numeric variance measures carry a format string; percentage-point text measures do not
    if ($base -ne 'At-Risk Accounts') {
        Test-Value "$base CY format" $formats[$base] $formats[$c.value]
        Test-Value "$base PY format" $formats[$base] $formats[$c.py]
    }
    $item = { param($i) "CALCULATE ( [$base], 'Calc_Comparison'[Comparison] = `"$i`" )" }
    $define = New-Object System.Collections.Generic.List[string]
    $pairs = New-Object System.Collections.Generic.List[string]
    function Add-Pair($key, $old, $new) { $define.Add("MEASURE '*Measures'[o$key] = $old"); $define.Add("MEASURE '*Measures'[n$key] = $new"); $pairs.Add("`"o$key`", [o$key], `"n$key`", [n$key]") }
    if ($base -eq 'At-Risk Accounts') {
        # The replaced composition: card value filtered to CY, table of the same Year Earlier and Change measures
        Add-Pair 'CY' (& $item 'CY') "[$($c.value)]"
    } else {
        $newVar = if ($numeric) { "IF ( ISBLANK ( [$($c.variance)] ), `"N/A`", FORMAT ( [$($c.variance)], $f ) )" } else { "IF ( ISBLANK ( [$($c.variance)] ), `"N/A`", [$($c.variance)] )" }
        Add-Pair 'CY' (& $item 'CY') "[$($c.value)]"
        Add-Pair 'PY' (& $item 'PY') "[$($c.py)]"
        Add-Pair 'Var' (& $item 'Variance') $newVar
        Add-Pair 'Col' "CALCULATE ( [$base Variance Color], 'Calc_Comparison'[Comparison] = `"Variance`" )" "[$($c.color)]"
        if ($c.pct) {
            Add-Pair 'Pct' (& $item 'Variance %') "IF ( ISBLANK ( [$($c.pct)] ), `"N/A`", [$($c.pct)] )"    # the card shows N/A when blank
            Add-Pair 'PctCol' "CALCULATE ( [$base Variance Color], 'Calc_Comparison'[Comparison] = `"Variance %`" )" "[$($c.color)]"
        } elseif ($base -eq 'Returning Customer Share %') {
            # The replaced table also listed a Variance % column for this percentage-point metric; record what it returned
            $define.Add("MEASURE '*Measures'[xPct] = $(& $item 'Variance %')"); $pairs.Add('"xPct", [xPct]')
        }
        if ($numeric) { $define.Add("MEASURE '*Measures'[rCY] = [$($c.value)]"); $define.Add("MEASURE '*Measures'[rVar] = [$($c.variance)]"); $pairs.Add('"rCY", [rCY], "rVar", [rVar]') }
    }
    foreach ($s in $scopes.Keys) {
        $rows = Invoke-Dax "DEFINE`n    $($define -join "`n    ")`nEVALUATE SUMMARIZECOLUMNS ( $($scopes[$s]), $($pairs -join ', ') )" "$base | $s"
        if ($rows.Count -eq 0) { $fail.Add("MISMATCH $base | $s | no rows returned"); Write-Log "MISMATCH $base | $s | no rows returned" }
        $pos = 0; $neg = 0; $zero = 0; $blank = 0; $extra = @{}; $n = 0
        foreach ($r in $rows) {
            $n++; $at = "$base | $s | row $n ($(@($r['As Of Date'], $r['Calendar Type'], $r['Reporting Period'], $r['Sales Territory Region'], $r['Category'], $r['Sales Channel']) -ne $null -join ' '))"
            foreach ($k in 'CY', 'PY', 'Var', 'Col', 'Pct', 'PctCol') { if ($define -match "\[o$k\] ") { Test-Value "$at $k" $r["o$k"] $r["n$k"] } }
            if ($numeric -and $base -ne 'At-Risk Accounts') {
                $d = if ($null -eq $r.rCY -or $null -eq $r.nPY) { $r.rVar } else { [double]$r.rCY - [double]$r.nPY }
                if ($null -ne $r.rCY -and $null -ne $r.nPY) { Test-Value "$at variance = CY - PY" $d $r.rVar }
                if ($null -eq $r.rVar) { $blank++ } elseif ($r.rVar -gt 0) { $pos++ } elseif ($r.rVar -lt 0) { $neg++ } else { $zero++ }
            } elseif ($base -ne 'At-Risk Accounts') {
                if ($r.nVar -ceq 'N/A') { $blank++ } elseif ($r.nVar.StartsWith('+')) { $pos++ } elseif ($r.nVar.StartsWith('-')) { $neg++ } else { $zero++ }
            }
            if ($r.ContainsKey('xPct')) { $extra[[string]$r.xPct] = 1 + [int]$extra[[string]$r.xPct] }
        }
        $cover = if ($base -eq 'At-Risk Accounts') { '' } else { " | variance + $pos, - $neg, 0 $zero, N/A $blank" }
        Write-Log "$base | $s | rows $($rows.Count)$cover"
        if ($extra.Count) { Write-Log "$base | $s | replaced Variance % column returned: $(($extra.Keys | ForEach-Object { "'$_' x$($extra[$_])" }) -join ', ')" }
    }
}
$conn.Close()

Write-Log "Cards $($cards.Count) | queries $($script:qn) | checks $($script:checks) | mismatches $($fail.Count) | slowest query $($script:maxMs) ms"
Write-Log $(if ($fail.Count) { 'RESULT: FAIL' } else { 'RESULT: PASS' })
Write-RunProgress "RUN END mismatches $($fail.Count)"
if ($OutFile) { Set-Content -Path $OutFile -Value $log -Encoding UTF8 }
if ($fail.Count) { exit 1 }
