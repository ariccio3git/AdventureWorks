<#
  run_g5c_format_checks.ps1   (G5C: FMT-01..FMT-04)
  READ ONLY. Reads values and formatted text through MDX cell properties (what a visual displays) and
  re-derives every expected string here, independently of the model, from the raw numeric values:
    values       whole numbers with thousands separators; Gross Margin % as a percentage with 1 decimal
    variance     explicit + or -, no sign when it displays as zero; Gross Margin % in percentage points: "+3.1 pp"
    relative     signed percentage, 1 decimal
    display      N/A when CY or PY is missing; N/M when PY <= 0; blank for Gross Margin % relative variance
    status       Not available / Not meaningful / Comparable;  direction 1 / -1 / 0
    trend        the same rules per axis month; no variance presentation after the As Of Date
  Also checks that Var equals CY - PY at full precision, and that no currency symbol appears.
  Grid: 5 scenarios x 6 KPIs x (6 reporting periods x 8 items + 3 trend types x months x 9 items).

  Usage: powershell -ExecutionPolicy Bypass -File dax\validation\run_g5c_format_checks.ps1 -Port <port> -OutFile <file>
#>
param([Parameter(Mandatory = $true)][int]$Port, [string]$OutFile)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
$c = $conn.CreateCommand(); $c.CommandText = 'SELECT [CUBE_NAME] FROM $SYSTEM.MDSCHEMA_CUBES WHERE CUBE_SOURCE = 1'
$rd = $c.ExecuteReader(); [void]$rd.Read(); $cube = $rd.GetString(0); $rd.Close()

# ---- Independent formatting rules -----------------------------------------------------------------
# Amounts and counts take thousands separators; percentages do not. A value that rounds to zero at the
# displayed precision is shown without a sign (neutral).
function Format-Number([double]$x, [int]$decimals, [string]$style, [string]$plus) {
    $r = [math]::Round([decimal]$x, $decimals, [MidpointRounding]::AwayFromZero)
    $sign = if ($r -gt 0) { $plus } elseif ($r -lt 0) { '-' } else { '' }
    $sign + [math]::Abs($r).ToString("$style$decimals", $inv)
}
function Format-Base([string]$kpi, [double]$x) {
    if ($kpi -eq 'Gross Margin %') { "$(Format-Number ($x * 100) 1 'F' '')%" } else { Format-Number $x 0 'N' '' }
}
function Format-Var([string]$kpi, [double]$x) {
    if ($kpi -eq 'Gross Margin %') { "$(Format-Number ($x * 100) 1 'N' '+') pp" } else { Format-Number $x 0 'N' '+' }
}
function Format-Pct([double]$x) { "$(Format-Number ($x * 100) 1 'F' '+')%" }

$kpis = 'Net Sales', 'Gross Profit', 'Gross Margin %', 'Orders', 'Units Sold', 'Active Customers'
$matrixItems = 'CY', 'PY', 'Var', 'Var %', 'Var Display', 'Var % Display', 'Variance Direction', 'Comparison Status'
$trendItems = 'Trend CY', 'Trend PY', 'Trend PY Comparable', 'Trend Var', 'Trend Var %', 'Trend Var Display', 'Trend Var % Display', 'Trend Variance Direction', 'Trend Comparison Status'
$trendTypes = 'Monthly CY vs PY', 'Trailing 12 Months', 'Cumulative YTD'
$scenarios = @(
    @{ Name = 'DEFAULT';      AsOf = '2013-11-30'; Calendar = 'Fiscal';   Filter = '' },
    @{ Name = 'CALENDAR';     AsOf = '2013-11-30'; Calendar = 'Calendar'; Filter = '' },
    @{ Name = 'RESELLER_NM';  AsOf = '2013-01-31'; Calendar = 'Fiscal';   Filter = ', [Dim_SalesChannel].[Sales Channel].&[Reseller]' },
    @{ Name = 'HISTORY_NA';   AsOf = '2011-06-30'; Calendar = 'Fiscal';   Filter = '' },
    @{ Name = 'ZERO_FRANCE';  AsOf = '2013-06-30'; Calendar = 'Fiscal';   Filter = ', [Dim_SalesChannel].[Sales Channel].&[Reseller], [Dim_SalesTerritory].[Sales Territory Country].&[France]' }
)
$checked = 0; $failures = New-Object System.Collections.Generic.List[string]
$cover = [ordered]@{ 'positive variance' = 0; 'negative variance' = 0; 'zero variance' = 0; 'N/A' = 0; 'N/M' = 0; 'pp variance' = 0; 'future trend points' = 0 }
$samples = New-Object System.Collections.Generic.List[string]

function Test-Row([string]$where, [string]$kpi, $cells, [string]$prefix, [bool]$hasPoint) {
    # $cells: item name -> @{ V = raw value or $null; T = formatted text }
    $isTrend = $prefix -ne ''
    $cyName = "${prefix}CY"; $pyName = if ($isTrend) { 'Trend PY Comparable' } else { 'PY' }
    $cy = $cells[$cyName].V; $py = $cells[$pyName].V
    $var = $cells["${prefix}Var"].V; $pct = $cells["${prefix}Var %"].V
    $relative = $kpi -ne 'Gross Margin %'
    $expect = @{}
    foreach ($n in @($cyName, $pyName, $(if ($isTrend) { 'Trend PY' }))) {
        if ($n) { $expect[$n] = if ($null -eq $cells[$n].V) { '' } else { Format-Base $kpi $cells[$n].V } }
    }
    $expect["${prefix}Var"] = if ($null -eq $var) { '' } else { Format-Var $kpi $var }
    $expect["${prefix}Var %"] = if ($null -eq $pct) { '' } else { Format-Pct $pct }
    $d = "${prefix}Var Display"; $p = "${prefix}Var % Display"; $dir = "${prefix}Variance Direction"; $st = "${prefix}Comparison Status"
    if (-not $hasPoint) {
        foreach ($n in @($cyName, $pyName, "${prefix}Var", "${prefix}Var %", $d, $p, $dir, $st)) { $expect[$n] = '' }
        $script:cover['future trend points']++
    } else {
        $missing = ($null -eq $cy) -or ($null -eq $py)
        $expect[$d] = if ($null -eq $var) { 'N/A' } else { Format-Var $kpi $var }
        $expect[$p] = if (-not $relative) { '' } elseif ($missing) { 'N/A' } elseif ($py -le 0) { 'N/M' } else { Format-Pct (($cy - $py) / $py) }
        $expect[$dir] = if ($null -eq $var) { '' } else { [string][math]::Sign($var) }
        $expect[$st] = if ($missing) { 'Not available' } elseif ($relative -and $py -le 0) { 'Not meaningful' } else { 'Comparable' }
        # Full numeric precision
        $script:checked++
        if ($missing) { if ($null -ne $var) { $script:failures.Add("PRECISION $where Var without CY and PY") } }
        elseif ($null -eq $var -or [math]::Abs($var - ($cy - $py)) -gt 1e-6) { $script:failures.Add("PRECISION $where Var <> CY - PY") }
    }
    foreach ($n in $expect.Keys) {
        $actual = [string]$cells[$n].T
        $script:checked++
        if ($actual -cne $expect[$n]) { $script:failures.Add("TEXT $where [$n] expected [$($expect[$n])] actual [$actual] raw [$($cells[$n].V)]") }
        if ($actual.IndexOfAny([char[]](36, 163, 165, 8364)) -ge 0) { $script:failures.Add("CURRENCY $where [$n] $actual") }
    }
    if ($hasPoint) {
        if ($null -ne $var) {
            if ($var -gt 0) { $script:cover['positive variance']++ } elseif ($var -lt 0) { $script:cover['negative variance']++ } else { $script:cover['zero variance']++ }
            if (-not $relative) { $script:cover['pp variance']++ }
        }
        if ($expect[$d] -eq 'N/A' -or $expect[$p] -eq 'N/A') { $script:cover['N/A']++ }
        if ($expect[$p] -eq 'N/M') { $script:cover['N/M']++ }
    }
}

function Invoke-Grid([string]$kpi, [string[]]$items, [string]$rows, [string]$slicer) {
    $cols = ($items | ForEach-Object { "[Calc_Comparison].[Comparison].&[$_]" }) -join ', '
    $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 0
    $cmd.CommandText = "SELECT { $cols } ON COLUMNS, NON EMPTY $rows ON ROWS FROM [$cube] WHERE ( [Measures].[$kpi], $slicer ) CELL PROPERTIES VALUE, FORMATTED_VALUE"
    $cs = $cmd.ExecuteCellSet()
    $out = [ordered]@{}
    for ($r = 0; $r -lt $cs.Axes[1].Positions.Count; $r++) {
        $cells = @{}
        for ($i = 0; $i -lt $items.Count; $i++) {
            $cell = $cs.Cells[$r * $items.Count + $i]
            $v = $cell.Value
            $text = if ($null -eq $v) { '' } else { [string]$cell.FormattedValue }
            if ($v -is [string]) { $raw = $v } elseif ($null -eq $v) { $raw = $null } else { $raw = [double]$v }
            $cells[$items[$i]] = @{ V = $raw; T = $text }
        }
        $out[[string]$cs.Axes[1].Positions[$r].Members[0].Caption] = $cells
    }
    $out
}

Write-Log "G5C format checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port"
foreach ($s in $scenarios) {
    $before = $failures.Count; $beforeChecked = $checked
    $asOf = [datetime]::ParseExact($s.AsOf, 'yyyy-MM-dd', $inv)
    $slicer = "[Param_AsOfDate].[As Of Date].&[$($s.AsOf)T00:00:00], [Param_CalendarType].[Calendar Type].&[$($s.Calendar)]$($s.Filter)"
    foreach ($kpi in $kpis) {
        $grid = Invoke-Grid $kpi $matrixItems '[Param_ReportingPeriod].[Reporting Period].[Reporting Period].MEMBERS' $slicer
        if ($grid.Count -ne 6) { $failures.Add("ROWS $($s.Name) $kpi matrix $($grid.Count)") }
        foreach ($period in $grid.Keys) {
            Test-Row "$($s.Name)|$kpi|$period" $kpi $grid[$period] '' $true
            if ($s.Name -in 'DEFAULT', 'ZERO_FRANCE' -and $period -in 'MTD', 'YTD') {
                $x = $grid[$period]
                $samples.Add("$($s.Name)|$kpi|$period|" + (($matrixItems | ForEach-Object { $x[$_].T }) -join ' | '))
            }
        }
        foreach ($type in $trendTypes) {
            $grid = Invoke-Grid $kpi $trendItems '[Dim_Date].[Month Year].[Month Year].MEMBERS' "$slicer, [Param_TrendType].[Trend Type].&[$type]"
            if ($grid.Count -eq 0 -or $grid.Count -gt 12) { $failures.Add("ROWS $($s.Name) $kpi $type $($grid.Count)") }
            foreach ($month in $grid.Keys) {
                $start = [datetime]::ParseExact($month, 'MMM yyyy', $inv)
                Test-Row "$($s.Name)|$kpi|$type|$month" $kpi $grid[$month] 'Trend ' ($start -le $asOf)
                if ($s.Name -eq 'DEFAULT' -and $type -eq 'Monthly CY vs PY' -and $month -in 'Nov 2013', 'Dec 2013') {
                    $x = $grid[$month]
                    $samples.Add("$($s.Name)|$kpi|$month|" + (($trendItems | ForEach-Object { $x[$_].T }) -join ' | '))
                }
            }
        }
    }
    Write-Log ("{0,-12} cells checked {1,6}  failures {2}" -f $s.Name, ($checked - $beforeChecked), ($failures.Count - $before))
}
$conn.Close()
Write-Log ''
Write-Log "Total checks: $checked | failures: $($failures.Count)"
Write-Log ("Cases covered (rows): " + (($cover.Keys | ForEach-Object { "$_ $($cover[$_])" }) -join ', '))
foreach ($k in $cover.Keys) { if ($cover[$k] -eq 0) { $failures.Add("COVERAGE no case: $k") } }
$failures | Select-Object -First 40 | ForEach-Object { Write-Log "  $_" }
Write-Log ''
Write-Log "Samples. Matrix columns: $($matrixItems -join ' | ')"
Write-Log "Trend columns: $($trendItems -join ' | ')"
$samples | ForEach-Object { Write-Log $_ }
Write-Log ''
Write-Log ("OVERALL: " + $(if ($failures.Count -eq 0) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
