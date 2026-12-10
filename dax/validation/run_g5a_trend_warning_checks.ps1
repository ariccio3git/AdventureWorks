<#
  run_g5a_trend_warning_checks.ps1   (G5A: warnings on trend points)
  READ ONLY. For 17 As Of Dates x 2 calendar types x 3 trend types x 12 months x 3 channel selections x
  6 primary KPIs:
    WARN   Calc_Comparison[Trend Comparison Message] equals the independent SQL oracle
           (sql/validation/91_expected_trend_warnings.sql).
    SAFE   warnings never blank a value: Trend Var is non-blank exactly when Trend CY and Trend PY Comparable
           are, and equals their difference.
  Usage: powershell -ExecutionPolicy Bypass -File dax\validation\run_g5a_trend_warning_checks.ps1 -Port <port> -OutFile <file>
#>
param([Parameter(Mandatory = $true)][int]$Port, [string]$SqlServer = 'localhost', [string]$OutFile)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

$oracleFile = [IO.Path]::GetTempFileName()
& sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo 'sql\validation\91_expected_trend_warnings.sql') -o $oracleFile
if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $oracleFile" }
$expected = @{}
foreach ($line in Get-Content $oracleFile) {
    $p = $line.Split('|'); if ($p.Count -ne 8) { continue }
    $expected[($p[0..5] -join '|')] = @($p[6], $p[7])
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
$metrics = 'Net Sales', 'Gross Profit', 'Gross Margin %', 'Orders', 'Units Sold', 'Active Customers'
$items = 'Trend CY', 'Trend PY Comparable', 'Trend Var', 'Trend Comparison Message'
$selections = [ordered]@{
    'Unfiltered' = ''
    'Internet'   = "TREATAS ( { `"Internet`" }, 'Dim_SalesChannel'[Sales Channel] ),"
    'Reseller'   = "TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] ),"
}
$dates = ($expected.Keys | ForEach-Object { $_.Split('|')[0] } | Sort-Object -Unique | ForEach-Object {
    $d = [datetime]::ParseExact($_, 'yyyy-MM-dd', $inv); "DATE ( $($d.Year), $($d.Month), $($d.Day) )" }) -join ', '
$warn = @{ ok = 0; bad = 0 }; $safe = @{ ok = 0; bad = 0 }; $seen = @{}; $fired = @{}; $contextWarned = 0; $varWithWarning = 0
$samples = New-Object System.Collections.Generic.List[string]
$sw = [Diagnostics.Stopwatch]::StartNew()
foreach ($sel in $selections.Keys) {
    foreach ($metric in $metrics) {
        $cols = for ($i = 0; $i -lt $items.Count; $i++) { "`"v$i`", CALCULATE ( [$metric], 'Calc_Comparison'[Comparison] = `"$($items[$i])`" )" }
        $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 0
        $cmd.CommandText = "EVALUATE SUMMARIZECOLUMNS ( 'Param_AsOfDate'[As Of Date], 'Param_CalendarType'[Calendar Type], 'Param_TrendType'[Trend Type], 'Dim_Date'[Month Year Sort], " +
            "TREATAS ( { $dates }, 'Param_AsOfDate'[As Of Date] ), $($selections[$sel]) $($cols -join ', ') )"
        $rd = $cmd.ExecuteReader()
        while ($rd.Read()) {
            $key = "{0}|{1}|{2}|{3}|{4}|{5}" -f $rd.GetDateTime(0).ToString('yyyy-MM-dd', $inv), $rd.GetValue(1), $rd.GetValue(2), $rd.GetValue(3), $sel, $metric
            $seen[$key] = $true
            $v = @{}; for ($i = 0; $i -lt $items.Count; $i++) { $x = $rd.GetValue(4 + $i); $v[$items[$i]] = if ($x -is [DBNull]) { $null } else { $x } }
            if (-not $expected.ContainsKey($key)) { $warn.bad++; $samples.Add("UNEXPECTED ROW $key"); continue }
            $codes = @()
            if ($v['Trend Comparison Message']) {
                $codes = foreach ($m in ([string]$v['Trend Comparison Message']).Split("`n")) {
                    $c = $codeByText.Keys | Where-Object { $m.Contains($_) } | ForEach-Object { $codeByText[$_] }
                    if ($c) { $c } else { 'UNKNOWN' }
                }
            }
            $actual = @($codes) -join ','
            foreach ($c in @($codes)) { $fired[$c] = 1 + $fired[$c] }
            if ($actual -ceq $expected[$key][0]) { $warn.ok++ } else { $warn.bad++; $samples.Add("WARN $key expected [$($expected[$key][0])] actual [$actual]") }
            if ($expected[$key][1] -eq '0' -and $actual) { $contextWarned++ }
            $cy = $v['Trend CY']; $py = $v['Trend PY Comparable']; $var = $v['Trend Var']
            $err = $null
            if ($expected[$key][1] -eq '0' -and ($null -ne $cy -or $null -ne $var)) { $err = 'current-year value after the As Of Date' }
            elseif ($null -eq $cy -or $null -eq $py) { if ($null -ne $var) { $err = 'Var without CY and PY' } }
            elseif ($null -eq $var -or [math]::Abs([double]$var - ([double]$cy - [double]$py)) -gt 1e-6) { $err = 'Var blank or <> CY - PY' }
            elseif ($actual) { $varWithWarning++ }
            if ($err) { $safe.bad++; $samples.Add("SAFE $key : $err") } else { $safe.ok++ }
        }
        $rd.Close()
    }
}
$conn.Close(); $sw.Stop()
# Cells the model did not return must be cells with no warning expected.
$missing = @($expected.Keys | Where-Object { -not $seen.ContainsKey($_) -and $expected[$_][0] })
Write-Log "G5A trend warning checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | $([int]$sw.Elapsed.TotalSeconds) s"
Write-Log "Oracle cells: $($expected.Count) | returned by model: $($seen.Count) | cells with an expected warning missing: $($missing.Count)"
Write-Log "WARN  match $($warn.ok)  mismatch $($warn.bad)"
Write-Log "SAFE  match $($safe.ok)  mismatch $($safe.bad)"
Write-Log ("Warnings fired (cells): " + (($fired.Keys | Sort-Object | ForEach-Object { "$_ $($fired[$_])" }) -join ', '))
Write-Log "Prior-year-context points (after As Of) carrying a warning: $contextWarned"
Write-Log "Points showing a numeric variance together with a warning: $varWithWarning"
$missing | Select-Object -First 10 | ForEach-Object { Write-Log "  MISSING $_" }
$samples | Select-Object -First 30 | ForEach-Object { Write-Log "  $_" }
$pass = ($warn.bad -eq 0) -and ($safe.bad -eq 0) -and ($missing.Count -eq 0) -and ($warn.ok -gt 0)
Write-Log ("OVERALL: " + $(if ($pass) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
