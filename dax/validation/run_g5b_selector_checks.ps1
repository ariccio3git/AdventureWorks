<#
  run_g5b_selector_checks.ps1   (G5B: PARAM-02, both KPI selectors)
  READ ONLY. For each selector (Param_MatrixKPI, Param_TrendKPI) and each of its six options, resolves the
  measure reference stored in the model (as a field parameter visual does), runs the visual-shaped query
  with that selection applied, and checks:
    VALUES   against the independent SQL on the original warehouse tables
             matrix: 50_time_intelligence_reconciliation.sql   (CY, PY, Var, Var %; 2 calendars x 6 periods)
             trend:  90_trend_reconciliation.sql               (5 trend items; 2 calendars x 3 types x 12 months)
    WARN     Comparison Message / Trend Comparison Message against the oracles (80_..., 91_...)
    FORMAT   the format string returned with each numeric result (MDX cell property)
  Default As Of Date (2013-11-30), all channels.
  This tests the model side only: a report visual switching fields from a slicer is thin-report testing.

  Usage: powershell -ExecutionPolicy Bypass -File dax\validation\run_g5b_selector_checks.ps1 -Port <port> -OutFile <file>
    -MatrixSqlFile / -TrendSqlFile reuse earlier SQL output instead of re-running the scripts.
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$SqlServer = 'localhost',
    [string]$MatrixSqlFile,
    [string]$TrendSqlFile,
    [string]$OutFile
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }
function Invoke-Sql([string]$script) {
    $o = [IO.Path]::GetTempFileName()
    & sqlcmd -S $SqlServer -E -C -W -h -1 -s '|' -b -i (Join-Path $repo "sql\validation\$script") -o $o
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE) on $script; see $o" }
    $o
}
if (-not $MatrixSqlFile) { $MatrixSqlFile = Invoke-Sql '50_time_intelligence_reconciliation.sql' }
if (-not $TrendSqlFile) { $TrendSqlFile = Invoke-Sql '90_trend_reconciliation.sql' }

# Expected values, keyed Calendar|Group|Point|Item|KPI (Group = Period, or Trend Type; Point = '' or YYYYMM)
$expValue = @{ Matrix = @{}; Trend = @{} }
foreach ($line in [IO.File]::ReadLines((Resolve-Path $MatrixSqlFile).Path)) {
    $p = $line.Split('|')
    if ($p.Count -eq 8 -and $p[0] -eq 'ALL' -and $p[1] -eq '2013-11-30' -and $p[4] -eq 'All Channels') { $expValue.Matrix["$($p[2])|$($p[3])||$($p[5])|$($p[6])"] = $p[7] }
}
foreach ($line in [IO.File]::ReadLines((Resolve-Path $TrendSqlFile).Path)) {
    $p = $line.Split('|')
    if ($p.Count -eq 9 -and $p[0] -eq 'ALL' -and $p[1] -eq '2013-11-30' -and $p[5] -eq 'All Channels') { $expValue.Trend["$($p[2])|$($p[3])|$($p[4])|$($p[6])|$($p[7])"] = $p[8] }
}
# Expected warning codes, keyed Calendar|Group|Point|KPI
$expWarn = @{ Matrix = @{}; Trend = @{} }
foreach ($line in Get-Content (Invoke-Sql '80_expected_warnings.sql')) {
    $p = $line.Split('|')
    if ($p.Count -eq 7 -and $p[0] -eq '2013-11-30' -and $p[3] -eq 'Unfiltered') { $expWarn.Matrix["$($p[1])|$($p[2])||$($p[4])"] = $p[5] }
}
foreach ($line in Get-Content (Invoke-Sql '91_expected_trend_warnings.sql')) {
    $p = $line.Split('|')
    if ($p.Count -eq 8 -and $p[0] -eq '2013-11-30' -and $p[4] -eq 'Unfiltered') { $expWarn.Trend["$($p[1])|$($p[2])|$($p[3])|$($p[5])"] = $p[6] }
}
$codeByText = [ordered]@{
    'only one or two dates a month'         = 'DW'
    'suspected to be recorded'              = 'DP'
    'accepted Reseller historical coverage' = 'COVR'
    'accepted Internet historical coverage' = 'COVI'
    'order composition changed'             = 'COMP'
    'small number of dates each month'      = 'CONC'
}

$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
function Get-Rows([string]$query) {
    $cmd = $conn.CreateCommand(); $cmd.CommandText = $query; $cmd.CommandTimeout = 0
    $rd = $cmd.ExecuteReader(); $rows = New-Object System.Collections.Generic.List[object]
    while ($rd.Read()) { $v = New-Object object[] $rd.FieldCount; [void]$rd.GetValues($v); $rows.Add($v) }
    $rd.Close(); , $rows
}

$selectors = @(
    @{ Name = 'Matrix'; Table = 'Param_MatrixKPI'; Column = 'Matrix KPI'
       Groups = "'Param_CalendarType'[Calendar Type], 'Param_ReportingPeriod'[Reporting Period]"
       Numeric = 'CY', 'PY', 'Var', 'Var %'; Message = 'Comparison Message' },
    @{ Name = 'Trend'; Table = 'Param_TrendKPI'; Column = 'Trend KPI'
       Groups = "'Param_CalendarType'[Calendar Type], 'Param_TrendType'[Trend Type], 'Dim_Date'[Month Year Sort]"
       Numeric = 'Trend CY', 'Trend PY', 'Trend PY Comparable', 'Trend Var', 'Trend Var %'; Message = 'Trend Comparison Message' }
)
$failures = New-Object System.Collections.Generic.List[string]
Write-Log "G5B selector checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port"
Write-Log 'Selector|Selection|Resolved reference|Values match/total|Warnings match/total'
foreach ($s in $selectors) {
    $name = $s.Name; $t = $s.Table
    foreach ($i in 0..5) {
        $opt = (Get-Rows "EVALUATE SELECTCOLUMNS ( FILTER ( ALL ( '$t' ), '$t'[$($s.Column) Order] = $i ), `"label`", '$t'[$($s.Column)], `"ref`", '$t'[$($s.Column) Fields] )")[0]
        $kpi = [string]$opt[0]; $ref = [string]$opt[1]
        $items = (@($s.Numeric) + $s.Message | ForEach-Object { "`"$_`"" }) -join ', '
        $rows = Get-Rows ("EVALUATE SUMMARIZECOLUMNS ( $($s.Groups), 'Calc_Comparison'[Comparison], TREATAS ( { $items }, 'Calc_Comparison'[Comparison] ), " +
            "FILTER ( ALL ( '$t' ), '$t'[$($s.Column) Order] = $i ), `"v`", $ref )")
        $actual = @{}
        foreach ($r in $rows) {
            if ($name -eq 'Matrix') { $key = "$($r[0])|$($r[1])|"; $item = $r[2]; $v = $r[3] }
            else { $key = "$($r[0])|$($r[1])|$($r[2])"; $item = $r[3]; $v = $r[4] }
            if ($v -isnot [DBNull] -and $null -ne $v) { $actual["$key|$item"] = $v }
        }
        $vOk = 0; $vAll = 0
        foreach ($k in @($expValue[$name].Keys | Where-Object { $_.EndsWith("|$kpi") })) {
            $vAll++
            $base = $k.Substring(0, $k.Length - $kpi.Length - 1)   # Calendar|Group|Point|Item
            $e = $expValue[$name][$k]; $a = $actual[$base]; $item = $base.Split('|')[3]
            if ($e -eq '') { $ok = ($null -eq $a) }
            elseif ($null -eq $a) { $ok = $false }
            else {
                $tol = if ($kpi -eq 'Gross Margin %' -or $item -like '*Var %') { 1e-9 } else { 0.00005 }
                $ok = [math]::Abs([double]$a - [double]::Parse($e, $inv)) -le $tol
            }
            if ($ok) { $vOk++ } else { $failures.Add("VALUE $name $kpi $base expected [$e] actual [$a]") }
        }
        $wOk = 0; $wAll = 0
        foreach ($k in @($expWarn[$name].Keys | Where-Object { $_.EndsWith("|$kpi") })) {
            $wAll++
            $base = $k.Substring(0, $k.Length - $kpi.Length - 1)
            $msg = $actual["$base|$($s.Message)"]
            $codes = @()
            if ($msg) { $codes = foreach ($m in ([string]$msg).Split("`n")) { $c = $codeByText.Keys | Where-Object { $m.Contains($_) } | ForEach-Object { $codeByText[$_] }; if ($c) { $c } else { 'UNKNOWN' } } }
            if ((@($codes) -join ',') -ceq $expWarn[$name][$k]) { $wOk++ } else { $failures.Add("WARN $name $kpi $base expected [$($expWarn[$name][$k])] actual [$(@($codes) -join ',')]") }
        }
        $expectedV = if ($name -eq 'Matrix') { 48 } else { 360 }
        $expectedW = if ($name -eq 'Matrix') { 12 } else { 72 }
        if ($vAll -ne $expectedV -or $wAll -ne $expectedW) { $failures.Add("COVERAGE $name $kpi values $vAll warnings $wAll") }
        if (@($actual.Keys).Count -eq 0) { $failures.Add("EMPTY $name $kpi") }
        Write-Log "$name|$kpi|$ref|$vOk/$vAll|$wOk/$wAll"
    }
}

# ---- Format strings -------------------------------------------------------------------------------
# Approved G5C formats. Full displayed text is checked by run_g5c_format_checks.ps1.
$formats = [ordered]@{ 'Net Sales' = '#,0'; 'Gross Profit' = '#,0'; 'Gross Margin %' = '0.0%'; 'Orders' = '#,0'; 'Units Sold' = '#,0'; 'Active Customers' = '#,0' }
$cube = [string](Get-Rows 'SELECT [CUBE_NAME] FROM $SYSTEM.MDSCHEMA_CUBES WHERE CUBE_SOURCE = 1')[0][0]
$fmtOk = 0; $fmtAll = 0
Write-Log ''
Write-Log 'KPI|Item|Format string|Formatted value'
foreach ($kpi in $formats.Keys) {
    foreach ($item in 'CY', 'PY', 'Var', 'Var %', 'Trend CY', 'Trend PY', 'Trend PY Comparable', 'Trend Var', 'Trend Var %') {
        if ($kpi -eq 'Gross Margin %' -and $item -like '*Var %') { continue }   # no relative variance
        $month = if ($item -like 'Trend*') { ', [Dim_Date].[Month Year].&[Nov 2013]' } else { '' }
        $cmd = $conn.CreateCommand()
        $cmd.CommandText = "SELECT { [Measures].[$kpi] } ON COLUMNS FROM [$cube] WHERE ( [Calc_Comparison].[Comparison].&[$item]$month ) CELL PROPERTIES VALUE, FORMAT_STRING, FORMATTED_VALUE"
        $cell = $cmd.ExecuteCellSet().Cells[0]
        $fs = [string]$cell.CellProperties['FORMAT_STRING'].Value
        $base = $formats[$kpi]
        $want = if ($item -like '*Var %') { '+0.0%;-0.0%;0.0%' } elseif ($item -like '*Var') { "+$base;-$base;$base" } else { $base }
        $isPoints = $kpi -eq 'Gross Margin %' -and $item -like '*Var'   # literal percentage-point text
        $fmtAll++
        $match = if ($isPoints) { $want = '"<value> pp" x3'; $fs -cmatch '^"[+-]?[\d,]+\.\d pp";' } else { $fs -ceq $want }
        if ($match -and $null -ne $cell.Value) { $fmtOk++ } else { $failures.Add("FORMAT $kpi $item expected [$want] actual [$fs] value [$($cell.Value)]") }
        Write-Log "$kpi|$item|$fs|$($cell.FormattedValue)"
    }
}
$conn.Close()
Write-Log ''
Write-Log "FORMAT match $fmtOk of $fmtAll"
Write-Log "Failures: $($failures.Count)"
$failures | Select-Object -First 30 | ForEach-Object { Write-Log "  $_" }
Write-Log ("OVERALL: " + $(if ($failures.Count -eq 0) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
