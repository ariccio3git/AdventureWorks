<#
  run_g5a_benchmark.ps1   (G5A: preliminary trend timing baseline; recorded, not optimized)
  READ ONLY (clears the engine cache of the open Desktop model before each run). Median of N cold runs.
  Query shapes: one trend visual, 12 months on the axis, default selections unless stated.
  Usage: powershell -ExecutionPolicy Bypass -File dax\validation\run_g5a_benchmark.ps1 -Port <port> -OutFile <file>
#>
param([Parameter(Mandatory = $true)][int]$Port, [int]$Runs = 5, [string]$OutFile)
$ErrorActionPreference = 'Stop'
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
$cmd = $conn.CreateCommand(); $cmd.CommandText = 'SELECT [CATALOG_NAME] FROM $SYSTEM.DBSCHEMA_CATALOGS'
$rd = $cmd.ExecuteReader(); [void]$rd.Read(); $db = $rd.GetString(0); $rd.Close()
$clear = "<ClearCache xmlns=`"http://schemas.microsoft.com/analysisservices/2003/engine`"><Object><DatabaseID>$db</DatabaseID></Object></ClearCache>"

function New-Query([string]$type, [string[]]$items, [string]$metric) {
    $list = ($items | ForEach-Object { "`"$_`"" }) -join ', '
    "EVALUATE SUMMARIZECOLUMNS ( 'Dim_Date'[Month Year], 'Dim_Date'[Month Year Sort], 'Calc_Comparison'[Comparison], " +
    "TREATAS ( { $list }, 'Calc_Comparison'[Comparison] ), TREATAS ( { `"$type`" }, 'Param_TrendType'[Trend Type] ), `"v`", [$metric] )"
}
$chart = 'Trend CY', 'Trend PY'
$tooltip = $chart + @('Trend PY Comparable', 'Trend Var', 'Trend Var %')
$scenarios = [ordered]@{}
foreach ($type in 'Monthly CY vs PY', 'Trailing 12 Months', 'Cumulative YTD') {
    foreach ($metric in 'Net Sales', 'Active Customers') {
        $scenarios["$type, $metric`: chart (CY, PY)"] = New-Query $type $chart $metric
    }
    $scenarios["$type, Net Sales: chart + tooltip (5 items)"] = New-Query $type $tooltip 'Net Sales'
    $scenarios["$type, Net Sales: Trend Comparison Message"] = New-Query $type @('Trend Comparison Message') 'Net Sales'
}
$scenarios['Monthly CY vs PY, Gross Margin %: chart (CY, PY)'] = New-Query 'Monthly CY vs PY' $chart 'Gross Margin %'
$scenarios['Cumulative YTD, Orders: chart (CY, PY)'] = New-Query 'Cumulative YTD' $chart 'Orders'
$log = @("G5A trend benchmark $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | cold cache, $Runs runs", 'Scenario | median ms | min | max | rows')
foreach ($name in $scenarios.Keys) {
    $times = @(); $rows = 0
    foreach ($i in 1..$Runs) {
        $c = $conn.CreateCommand(); $c.CommandText = $clear; [void]$c.ExecuteNonQuery()
        $q = $conn.CreateCommand(); $q.CommandText = $scenarios[$name]
        $sw = [Diagnostics.Stopwatch]::StartNew(); $r = $q.ExecuteReader(); $rows = 0; while ($r.Read()) { $rows++ }; $r.Close(); $sw.Stop()
        $times += [int]$sw.ElapsedMilliseconds
    }
    $s = @($times | Sort-Object)
    $log += "$name | $($s[[int][math]::Floor($Runs / 2)]) | $($s[0]) | $($s[-1]) | $rows"
}
$conn.Close()
$log | ForEach-Object { Write-Host $_ }
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
