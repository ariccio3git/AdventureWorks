<#
  run_heatmap_checks.ps1   (Step 28.4d: Customer Analytics matrix heatmap)
  READ ONLY. Needs Desktop open on Executive Overview.pbip (live engine). Checks [Lifecycle Heatmap Color] in the
  matrix cell context for each lifecycle metric (Customers, Net Sales, Gross Profit), all territories and Australia:
    - every populated Recency x Frequency cell has a #RRGGBB colour; different values get different colours
    - the highest cell is #5B9BE0 and the lowest cell is #EEF4FC (approved endpoints)
    - the grand total (no Recency / Frequency in scope) has no colour
    - Customers, all territories, default cutoff: highest cell 3,946 and lowest cell 106
  Usage: powershell -ExecutionPolicy Bypass -File dax\validation\run_heatmap_checks.ps1 -Port <port>
#>
param([Parameter(Mandatory = $true)][int]$Port)
$ErrorActionPreference = 'Stop'
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port"); $conn.Open()
function Invoke-Dax([string]$q) {
    $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 0; $cmd.CommandText = $q
    $rd = $cmd.ExecuteReader(); $rows = New-Object System.Collections.Generic.List[object]
    while ($rd.Read()) { $r = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $x = $rd.GetValue($i); $r[$rd.GetName($i)] = if ($x -is [DBNull]) { $null } else { $x } }; $rows.Add($r) }
    $rd.Close(); return , $rows
}
$fails = New-Object System.Collections.Generic.List[string]; $n = 0
function Check([bool]$ok, [string]$msg) { $script:n++; if (-not $ok) { $fails.Add($msg); Write-Host "FAIL $msg" } else { Write-Host "ok   $msg" } }
$names = @('Customers', 'Net Sales', 'Gross Profit')
foreach ($scope in @('all', 'Australia')) {
    $terr = if ($scope -eq 'all') { '' } else { ", TREATAS ( { `"Australia`" }, 'Dim_SalesTerritory'[Sales Territory Country] )" }
    for ($k = 0; $k -lt 3; $k++) {
        $tag = "$($names[$k]) / $scope"
        $filters = "TREATAS ( { $k }, 'Param_CustomerLifecycleMetric'[Lifecycle Metric Order] )$terr"
        $cells = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Fact_CustomerSnapshot'[Recency Band], 'Fact_CustomerSnapshot'[Frequency Band], `"v`", [Lifecycle Selected Value], `"c`", [Lifecycle Heatmap Color] ), $filters )"
        $pop = @($cells | Where-Object { $null -ne $_['[v]'] })
        Check ($pop.Count -gt 1) "$tag populated cells: $($pop.Count)"
        Check (@($pop | Where-Object { $_['[c]'] -notmatch '^#[0-9A-F]{6}$' }).Count -eq 0) "$tag every populated cell has a colour"
        $vals = @($pop | ForEach-Object { [double]$_['[v]'] }); $max = ($vals | Measure-Object -Maximum).Maximum; $min = ($vals | Measure-Object -Minimum).Minimum
        $dv = @($vals | Select-Object -Unique).Count; $dc = @($pop | ForEach-Object { $_['[c]'] } | Select-Object -Unique).Count
        Check ($dc -eq $dv) "$tag distinct colours ($dc) = distinct values ($dv)"
        Check ((@($pop | Where-Object { [double]$_['[v]'] -eq $max })[0]['[c]']) -ceq '#5B9BE0') "$tag highest cell ($max) is #5B9BE0"
        Check ((@($pop | Where-Object { [double]$_['[v]'] -eq $min })[0]['[c]']) -ceq '#EEF4FC') "$tag lowest cell ($min) is #EEF4FC"
        if ($k -eq 0 -and $scope -eq 'all') { Check (($max -eq 3946) -and ($min -eq 106)) "Customers all territories: max $max (expect 3946), min $min (expect 106)" }
        $tot = Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"c`", [Lifecycle Heatmap Color] ), $filters )"
        Check ($null -eq $tot[0]['[c]']) "$tag grand total has no colour"
    }
}
$conn.Close()
Write-Host "`n$n checks, $($fails.Count) failed"; if ($fails.Count) { exit 1 }
