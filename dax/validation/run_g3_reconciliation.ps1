<#
  run_g3_reconciliation.ps1   (G3: TI, CTX automated sweep)
  READ ONLY. Runs every "// QUERY:" block of 11_time_intelligence_sweep.dax against the open Power BI Desktop
  model (ADOMD client shipped with Desktop) and sql/validation/50_time_intelligence_reconciliation.sql against
  SQL Server (original AdventureWorksDW2025 tables only), then compares every cell.

  Checks:
    RECON    every Context|AsOf|Calendar|Period|Channel|Item|KPI value and every window boundary, DAX vs SQL.
             Tolerance: 0.00005 for amounts and counts (exact at 4 decimals); 1e-9 for Gross Margin % and Var %.
             Blank must match blank (no qualifying transactions).
    ASOF     [Effective As Of Date] equals the As Of Date on every row (single-selection override path).
    PASS     window measures identical under CY, PY, Var, Var % and every channel (calculation items pass through).
    WEEKDAY  Daily and WTD: PY start and end fall on the same weekday as CY; WTD CY starts on a Monday.
    TI10     CY Window End equals the As Of Date (CY never extends past the effective date).
    R12M     month-end As Of: CY and PY are 12 whole months (start = 1st of month, end = month-end);
             non-month-end As Of: no R12M window (partial-month R12M deferred).

  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_g3_reconciliation.ps1 -Port <desktop port> -OutFile <results file>
    -SqlResultFile <file> reuses an earlier SQL output instead of re-running the SQL script.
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
$daxFile = Join-Path $PSScriptRoot '11_time_intelligence_sweep.dax'
$sqlFile = Join-Path $repo 'sql\validation\50_time_intelligence_reconciliation.sql'
$kpis = 'Net Sales', 'Gross Profit', 'Gross Margin %', 'Orders', 'Units Sold', 'Active Customers'
$windows = 'CY Window Start', 'CY Window End', 'PY Window Start', 'PY Window End'
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }
function Format-Value($v) {
    if ($null -eq $v -or $v -is [DBNull]) { return '' }
    if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', $inv) }
    return ([double]$v).ToString('R', $inv)
}

# ---- DAX ------------------------------------------------------------------------------------------
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
Write-Log "G3 reconciliation run $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | Power BI Desktop instance localhost:$Port | SQL $SqlServer"

$dax = @{}; $winByKey = @{}; $issues = @{ ASOF = 0; PASS = 0 }; $issueSamples = New-Object System.Collections.Generic.List[string]
$blocks = [regex]::Split((Get-Content $daxFile -Raw), '(?m)^// QUERY: ') | Select-Object -Skip 1
foreach ($block in $blocks) {
    $ctx = ($block -split "`r?`n", 2)[0].Trim()
    $cmd = $conn.CreateCommand(); $cmd.CommandText = ($block -split "`r?`n", 2)[1]; $cmd.CommandTimeout = 0
    $sw = [Diagnostics.Stopwatch]::StartNew(); $rd = $cmd.ExecuteReader(); $rows = 0
    $ord = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $ord[$rd.GetName($i)] = $i }
    while ($rd.Read()) {
        $rows++
        $asof = Format-Value $rd.GetValue($ord['Param_AsOfDate[As Of Date]'])
        $cal = $rd.GetValue($ord['Param_CalendarType[Calendar Type]'])
        $per = $rd.GetValue($ord['Param_ReportingPeriod[Reporting Period]'])
        $ch = if ($rd.GetValue($ord['[Is All Channels]'])) { 'All Channels' } else { $rd.GetValue($ord['Dim_SalesChannel[Sales Channel]']) }
        $item = $rd.GetValue($ord['Calc_Comparison[Comparison]'])
        $wk = "$ctx|$asof|$cal|$per"
        if ((Format-Value $rd.GetValue($ord['[Effective As Of Date]'])) -ne $asof) { $issues.ASOF++; $issueSamples.Add("ASOF $wk|$ch|$item") }
        $wv = ($windows | ForEach-Object { Format-Value $rd.GetValue($ord["[$_]"]) }) -join ','
        if (-not $winByKey.ContainsKey($wk)) { $winByKey[$wk] = $wv } elseif ($winByKey[$wk] -ne $wv) { $issues.PASS++; $issueSamples.Add("PASS $wk|$ch|$item") }
        foreach ($k in $kpis) { $dax["$wk|$ch|$item|$k"] = Format-Value $rd.GetValue($ord["[$k]"]) }
    }
    $rd.Close(); $sw.Stop()
    Write-Log ("DAX {0,-14} rows {1,5}  {2,7:N1} s" -f $ctx, $rows, $sw.Elapsed.TotalSeconds)
}
$conn.Close()
foreach ($wk in $winByKey.Keys) {
    $wv = $winByKey[$wk] -split ','
    for ($i = 0; $i -lt 4; $i++) { $dax["$wk|*|WINDOW|$($windows[$i])"] = $wv[$i] }
}

# ---- SQL ------------------------------------------------------------------------------------------
if (-not $SqlResultFile) {
    $SqlResultFile = [IO.Path]::GetTempFileName()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & sqlcmd -S $SqlServer -E -C -W -h -1 -s '|' -b -i $sqlFile -o $SqlResultFile
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $SqlResultFile" }
    Write-Log ("SQL 50_time_intelligence_reconciliation.sql  {0:N1} s" -f $sw.Elapsed.TotalSeconds)
} else { Write-Log "SQL results reused from $(Split-Path $SqlResultFile -Leaf)" }
$sql = @{}
foreach ($line in Get-Content $SqlResultFile) {
    if (-not $line.Contains('|')) { continue }   # informational sqlcmd messages (database context, join-hint warning)
    $p = $line.Split('|'); if ($p.Count -ne 8) { throw "Unexpected SQL output line: $line" }
    $sql[($p[0..6] -join '|')] = $p[7]
}

# ---- Compare --------------------------------------------------------------------------------------
$stats = @{}; $mism = New-Object System.Collections.Generic.List[string]; $nonBlank = 0
$allKeys = New-Object 'System.Collections.Generic.HashSet[string]'
$dax.Keys | ForEach-Object { [void]$allKeys.Add($_) }; $sql.Keys | ForEach-Object { [void]$allKeys.Add($_) }
foreach ($key in $allKeys) {
    $p = $key.Split('|'); $grp = "$($p[0])"
    $d = if ($dax.ContainsKey($key)) { $dax[$key] } else { $null }
    $s = if ($sql.ContainsKey($key)) { $sql[$key] } else { $null }
    $ok = $false
    if ($null -eq $d -and $s -eq '') { $ok = $true }            # SUMMARIZECOLUMNS omits all-blank rows
    elseif ($null -eq $d -or $null -eq $s) { $ok = $false }
    elseif ($d -eq '' -or $s -eq '') { $ok = ($d -eq $s) }
    elseif ($p[5] -eq 'WINDOW') { $ok = ($d -eq $s) }
    else {
        $tol = if ($p[6] -eq 'Gross Margin %' -or $p[5] -eq 'Var %') { 1e-9 } else { 0.00005 }
        $ok = [math]::Abs([double]::Parse($d, $inv) - [double]::Parse($s, $inv)) -le $tol
    }
    if ($d) { $nonBlank++ }
    if (-not $stats.ContainsKey($grp)) { $stats[$grp] = @(0, 0) }
    if ($ok) { $stats[$grp][0]++ } else { $stats[$grp][1]++; $mism.Add("$key | DAX=$d | SQL=$s") }
}

# ---- Derived window checks (on the DAX windows) ---------------------------------------------------
$derived = @{ WEEKDAY = 0; TI10 = 0; R12M = 0 }; $derivedRuns = 0
foreach ($wk in $winByKey.Keys) {
    $p = $wk.Split('|'); $asof = [datetime]::ParseExact($p[1], 'yyyy-MM-dd', $inv); $per = $p[3]
    $w = $winByKey[$wk].Split(',') | ForEach-Object { if ($_) { [datetime]::ParseExact($_, 'yyyy-MM-dd', $inv) } else { $null } }
    $derivedRuns++
    $monthEnd = $asof.AddDays(1).Day -eq 1
    if ($per -eq 'R12M' -and -not $monthEnd) { if ($w[0] -or $w[1] -or $w[2] -or $w[3]) { $derived.R12M++; $issueSamples.Add("R12M partial $wk") }; continue }
    if ($w[1] -ne $asof) { $derived.TI10++; $issueSamples.Add("TI10 $wk") }
    if ($per -in 'Daily', 'WTD') {
        if ($w[0].DayOfWeek -ne $w[2].DayOfWeek -or $w[1].DayOfWeek -ne $w[3].DayOfWeek) { $derived.WEEKDAY++; $issueSamples.Add("WEEKDAY $wk") }
        if ($per -eq 'WTD' -and $w[0].DayOfWeek -ne 'Monday') { $derived.WEEKDAY++; $issueSamples.Add("WTD start $wk") }
    }
    if ($per -eq 'R12M') {
        $okR = ($w[0].Day -eq 1) -and ($w[2].Day -eq 1) -and ($w[1].AddDays(1).Day -eq 1) -and ($w[3].AddDays(1).Day -eq 1) -and
               ($w[0] -eq $w[1].AddDays(1).AddMonths(-12)) -and ($w[2] -eq $w[3].AddDays(1).AddMonths(-12)) -and ($w[2] -eq $w[0].AddMonths(-12))
        if (-not $okR) { $derived.R12M++; $issueSamples.Add("R12M $wk") }
    }
}

# ---- Report ---------------------------------------------------------------------------------------
Write-Log ''
Write-Log "RECON cells compared: $($allKeys.Count) (non-blank DAX values: $nonBlank)"
foreach ($g in ($stats.Keys | Sort-Object)) { Write-Log ("  {0,-14} match {1,6}  mismatch {2,4}" -f $g, $stats[$g][0], $stats[$g][1]) }
$totalMism = ($stats.Values | ForEach-Object { $_[1] } | Measure-Object -Sum).Sum
Write-Log "RECON mismatches: $totalMism"
Write-Log "ASOF  rows where Effective As Of Date <> As Of Date: $($issues.ASOF)"
Write-Log "PASS  rows where window measures differ across items/channels: $($issues.PASS)"
Write-Log "WINDOW checks on $derivedRuns windows: WEEKDAY failures $($derived.WEEKDAY); TI10 failures $($derived.TI10); R12M failures $($derived.R12M)"
$mism | Select-Object -First 50 | ForEach-Object { Write-Log "  MISMATCH $_" }
$issueSamples | Select-Object -First 20 | ForEach-Object { Write-Log "  ISSUE $_" }

Write-Log ''
Write-Log 'Representative cells (ALL, As Of 2013-11-30, All Channels; DAX value, identical to SQL unless listed above):'
Write-Log 'Calendar|Period|Item|Net Sales|Gross Profit|Gross Margin %|Orders|Units Sold|Active Customers'
foreach ($cal in 'Fiscal', 'Calendar') { foreach ($per in 'Daily', 'WTD', 'MTD', 'QTD', 'YTD', 'R12M') { foreach ($item in 'CY', 'PY', 'Var', 'Var %') {
    Write-Log ("$cal|$per|$item|" + (($kpis | ForEach-Object { $dax["ALL|2013-11-30|$cal|$per|All Channels|$item|$_"] }) -join '|'))
} } }
$pass = ($totalMism -eq 0) -and ($issues.ASOF -eq 0) -and ($issues.PASS -eq 0) -and ($derived.WEEKDAY + $derived.TI10 + $derived.R12M -eq 0)
Write-Log ''
Write-Log ("OVERALL: " + $(if ($pass) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
