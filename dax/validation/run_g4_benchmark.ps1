<#
  run_g4_benchmark.ps1   (G4: warning-logic timing baseline; recorded, not optimized)
  READ ONLY (clears the engine cache of the open Desktop model before each run). Median of N cold runs.
  Usage: powershell -ExecutionPolicy Bypass -File dax\validation\run_g4_benchmark.ps1 -Port <port> -OutFile <file>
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

function New-Items([string[]]$items) { "TREATAS ( { " + (($items | ForEach-Object { "`"$_`"" }) -join ', ') + " }, 'Calc_Comparison'[Comparison] )" }
$numeric = 'CY', 'PY', 'Var', 'Var %'
$added = 'Var Display', 'Var % Display', 'Variance Direction', 'Comparison Status', 'Comparison Message'
$matrix = { param($items) "EVALUATE SUMMARIZECOLUMNS ( 'Param_ReportingPeriod'[Reporting Period], 'Calc_Comparison'[Comparison], $(New-Items $items), `"v`", [Net Sales] )" }
$cards = { param($items) "EVALUATE SUMMARIZECOLUMNS ( 'Calc_Comparison'[Comparison], $(New-Items $items), `"a`", [Net Sales], `"b`", [Gross Profit], `"c`", [Gross Margin %], `"d`", [Orders], `"e`", [Units Sold], `"f`", [Active Customers] )" }
$scenarios = [ordered]@{
    'Matrix 6 periods, 1 KPI: CY PY Var Var% (G3 shape)'  = & $matrix $numeric
    'Matrix 6 periods, 1 KPI: Comparison Message only'    = & $matrix @('Comparison Message')
    'Matrix 6 periods, 1 KPI: 4 numeric + Message'        = & $matrix ($numeric + 'Comparison Message')
    'Cards 6 KPIs: CY PY Var Var% (G3 shape)'             = & $cards $numeric
    'Cards 6 KPIs: Comparison Message only'               = & $cards @('Comparison Message')
    'Cards 6 KPIs: 4 numeric + Message'                   = & $cards ($numeric + 'Comparison Message')
    'Cards 6 KPIs: all 9 items'                           = & $cards ($numeric + $added)
}
$log = @("G4 benchmark $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | default selections | cold cache, $Runs runs", 'Scenario | median ms | min | max | rows')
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
