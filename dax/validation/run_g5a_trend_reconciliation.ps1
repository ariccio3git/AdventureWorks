<#
  run_g5a_trend_reconciliation.ps1   (G5A: TRD-01, TRD-02 automated sweep)
  READ ONLY. Runs every "// QUERY:" block of 14_trend_sweep.dax against the open Power BI Desktop model and
  sql/validation/90_trend_reconciliation.sql against SQL Server (original AdventureWorksDW2025 tables only),
  then compares every cell. Tolerance: 0.00005 for amounts and counts; 1e-9 for Gross Margin % and Var %.
  Blank must match blank. A row returned by the model for a month outside the trend axis is a mismatch.

  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_g5a_trend_reconciliation.ps1 -Port <port> -OutFile <file>
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$SqlServer = 'localhost',
    [string]$SqlResultFile,
    [string]$OutFile
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$kpis = 'Net Sales', 'Gross Profit', 'Gross Margin %', 'Orders', 'Units Sold', 'Active Customers'
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }
function Format-Value($v) {
    if ($null -eq $v -or $v -is [DBNull]) { return '' }
    if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', $inv) }
    return ([double]$v).ToString('R', $inv)
}
Write-Log "G5A trend reconciliation $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | SQL $SqlServer"

# ---- DAX ------------------------------------------------------------------------------------------
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
$dax = @{}
$blocks = [regex]::Split((Get-Content (Join-Path $PSScriptRoot '14_trend_sweep.dax') -Raw), '(?m)^// QUERY: ') | Select-Object -Skip 1
foreach ($block in $blocks) {
    $parts = $block -split "`r?`n", 2
    $ctx = $parts[0].Trim()
    $cmd = $conn.CreateCommand(); $cmd.CommandText = $parts[1]; $cmd.CommandTimeout = 0
    $sw = [Diagnostics.Stopwatch]::StartNew(); $rd = $cmd.ExecuteReader(); $rows = 0
    $ord = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $ord[$rd.GetName($i)] = $i }
    while ($rd.Read()) {
        $rows++
        $asof = Format-Value $rd.GetValue($ord['Param_AsOfDate[As Of Date]'])
        $cal = $rd.GetValue($ord['Param_CalendarType[Calendar Type]'])
        $tt = $rd.GetValue($ord['Param_TrendType[Trend Type]'])
        $ym = [int]$rd.GetValue($ord['Dim_Date[Month Year Sort]'])
        $ch = if ($rd.GetValue($ord['[Is All Channels]'])) { 'All Channels' } else { $rd.GetValue($ord['Dim_SalesChannel[Sales Channel]']) }
        $item = $rd.GetValue($ord['Calc_Comparison[Comparison]'])
        foreach ($k in $kpis) { $dax["$ctx|$asof|$cal|$tt|$ym|$ch|$item|$k"] = Format-Value $rd.GetValue($ord["[$k]"]) }
    }
    $rd.Close(); $sw.Stop()
    Write-Log ("DAX {0,-14} rows {1,6}  {2,7:N1} s" -f $ctx, $rows, $sw.Elapsed.TotalSeconds)
}
$conn.Close()

# ---- SQL ------------------------------------------------------------------------------------------
if (-not $SqlResultFile) {
    $SqlResultFile = [IO.Path]::GetTempFileName()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & sqlcmd -S $SqlServer -E -C -W -h -1 -s '|' -b -i (Join-Path $repo 'sql\validation\90_trend_reconciliation.sql') -o $SqlResultFile
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $SqlResultFile" }
    Write-Log ("SQL 90_trend_reconciliation.sql  {0:N1} s" -f $sw.Elapsed.TotalSeconds)
}
$sql = @{}
foreach ($line in [IO.File]::ReadLines((Resolve-Path $SqlResultFile).Path)) {
    if (-not $line.Contains('|')) { continue }
    $p = $line.Split('|'); if ($p.Count -ne 9) { throw "Unexpected SQL output line: $line" }
    $sql[($p[0..7] -join '|')] = $p[8]
}

# ---- Compare --------------------------------------------------------------------------------------
$stats = @{}; $byItem = @{}; $mism = New-Object System.Collections.Generic.List[string]; $nonBlank = 0
$allKeys = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($k in $dax.Keys) { [void]$allKeys.Add($k) }
foreach ($k in $sql.Keys) { [void]$allKeys.Add($k) }
foreach ($key in $allKeys) {
    $p = $key.Split('|')
    $d = if ($dax.ContainsKey($key)) { $dax[$key] } else { $null }
    $s = if ($sql.ContainsKey($key)) { $sql[$key] } else { $null }
    if ($null -eq $d -and $s -eq '') { $ok = $true }            # SUMMARIZECOLUMNS omits all-blank rows
    elseif ($null -eq $d -or $null -eq $s) { $ok = $false }
    elseif ($d -eq '' -or $s -eq '') { $ok = ($d -eq $s) }
    else {
        $tol = if ($p[7] -eq 'Gross Margin %' -or $p[6] -eq 'Trend Var %') { 1e-9 } else { 0.00005 }
        $ok = [math]::Abs([double]::Parse($d, $inv) - [double]::Parse($s, $inv)) -le $tol
    }
    if ($d) { $nonBlank++; $byItem[$p[6]] = 1 + $byItem[$p[6]] }
    if (-not $stats.ContainsKey($p[0])) { $stats[$p[0]] = @(0, 0) }
    if ($ok) { $stats[$p[0]][0]++ } else { $stats[$p[0]][1]++; $mism.Add("$key | DAX=$d | SQL=$s") }
}
Write-Log ''
Write-Log "Cells compared: $($allKeys.Count) (non-blank DAX values: $nonBlank)"
foreach ($g in ($stats.Keys | Sort-Object)) { Write-Log ("  {0,-14} match {1,6}  mismatch {2,4}" -f $g, $stats[$g][0], $stats[$g][1]) }
Write-Log ("Non-blank by item: " + (($byItem.Keys | Sort-Object | ForEach-Object { "$_ $($byItem[$_])" }) -join ', '))
$totalMism = ($stats.Values | ForEach-Object { $_[1] } | Measure-Object -Sum).Sum
Write-Log "Mismatches: $totalMism"
$mism | Select-Object -First 40 | ForEach-Object { Write-Log "  MISMATCH $_" }

Write-Log ''
Write-Log 'Representative cells (As Of 2013-11-30, Fiscal, All Channels; Active Customers and Net Sales):'
Write-Log 'Trend type|Month|Net Sales CY|Net Sales PY|Net Sales Var %|Active Customers CY|Active Customers PY'
foreach ($tt in 'Monthly CY vs PY', 'Cumulative YTD', 'Trailing 12 Months') {
    $months = if ($tt -eq 'Trailing 12 Months') { 201212, 201301, 201311 } else { 201307, 201311, 201312, 201406 }
    foreach ($m in $months) {
        $b = "ALL|2013-11-30|Fiscal|$tt|$m|All Channels"
        Write-Log ("$tt|$m|" + $dax["$b|Trend CY|Net Sales"] + '|' + $dax["$b|Trend PY|Net Sales"] + '|' + $dax["$b|Trend Var %|Net Sales"] + '|' + $dax["$b|Trend CY|Active Customers"] + '|' + $dax["$b|Trend PY|Active Customers"])
    }
}
Write-Log ''
Write-Log ("OVERALL: " + $(if ($totalMism -eq 0 -and $nonBlank -gt 0) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
