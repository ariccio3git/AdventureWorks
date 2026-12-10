<#
  run_g4_warning_checks.ps1   (G4: CMP, NULL, FMT)
  READ ONLY. For 18 As Of Dates x 2 calendar types x 6 periods x 4 channel selections x 9 metrics:
    WARN   the warnings in Calc_Comparison[Comparison Message] equal the independent SQL oracle
           (sql/validation/80_expected_warnings.sql).
    SAFE   mathematical safeguards, whatever the warnings: Var = CY - PY when both exist, else blank;
           Var % only when PY > 0 (never for Gross Margin %); N/A and N/M display text; status; direction.
  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_g4_warning_checks.ps1 -Port <port> -OutFile <file>
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$SqlServer = 'localhost',
    [string]$OutFile
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

# ---- Oracle ---------------------------------------------------------------------------------------
$oracleFile = [IO.Path]::GetTempFileName()
& sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo 'sql\validation\80_expected_warnings.sql') -o $oracleFile
if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $oracleFile" }
$expected = @{}
foreach ($line in Get-Content $oracleFile) {
    $p = $line.Split('|'); if ($p.Count -ne 7) { continue }
    $expected[($p[0..4] -join '|')] = @($p[5], $p[6])
}

# Message text -> rule code
$codeByText = [ordered]@{
    'only one or two dates a month'          = 'DW'
    'suspected to be recorded'               = 'DP'
    'accepted Reseller historical coverage'  = 'COVR'
    'accepted Internet historical coverage'  = 'COVI'
    'order composition changed'              = 'COMP'
    'small number of dates each month'       = 'CONC'
}

# ---- Model ----------------------------------------------------------------------------------------
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()

$metrics = 'Net Sales', 'Gross Profit', 'Gross Margin %', 'Orders', 'Units Sold', 'Active Customers', 'Standard Product Cost', 'Active Resellers', 'Active Consumers'
$items = 'CY', 'PY', 'Var', 'Var %', 'Var Display', 'Var % Display', 'Variance Direction', 'Comparison Status', 'Comparison Message'
$selections = [ordered]@{
    'Unfiltered' = ''
    'Internet'   = "TREATAS ( { `"Internet`" }, 'Dim_SalesChannel'[Sales Channel] ),"
    'Reseller'   = "TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] ),"
    'Both'       = "TREATAS ( { `"Internet`", `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] ),"
}
$dates = ($expected.Keys | ForEach-Object { $_.Split('|')[0] } | Sort-Object -Unique | ForEach-Object {
    $d = [datetime]::ParseExact($_, 'yyyy-MM-dd', $inv); "DATE ( $($d.Year), $($d.Month), $($d.Day) )" }) -join ', '

$warn = @{ ok = 0; bad = 0 }; $safe = @{ ok = 0; bad = 0 }; $seen = @{}; $fired = @{}; $status = @{}
$samples = New-Object System.Collections.Generic.List[string]
$sw = [Diagnostics.Stopwatch]::StartNew()
foreach ($sel in $selections.Keys) {
    foreach ($metric in $metrics) {
        $cols = for ($i = 0; $i -lt $items.Count; $i++) { "`"v$i`", CALCULATE ( [$metric], 'Calc_Comparison'[Comparison] = `"$($items[$i])`" )" }
        $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 0
        $cmd.CommandText = "EVALUATE SUMMARIZECOLUMNS ( 'Param_AsOfDate'[As Of Date], 'Param_CalendarType'[Calendar Type], 'Param_ReportingPeriod'[Reporting Period], " +
            "TREATAS ( { $dates }, 'Param_AsOfDate'[As Of Date] ), $($selections[$sel]) $($cols -join ', ') )"
        $rd = $cmd.ExecuteReader()
        while ($rd.Read()) {
            $key = "{0}|{1}|{2}|{3}|{4}" -f $rd.GetDateTime(0).ToString('yyyy-MM-dd', $inv), $rd.GetValue(1), $rd.GetValue(2), $sel, $metric
            $seen[$key] = $true
            $v = @{}; for ($i = 0; $i -lt $items.Count; $i++) { $x = $rd.GetValue(3 + $i); $v[$items[$i]] = if ($x -is [DBNull]) { $null } else { $x } }
            if (-not $expected.ContainsKey($key)) { $warn.bad++; $samples.Add("UNEXPECTED ROW $key"); continue }
            $hasWindow = $expected[$key][1] -eq '1'

            # WARN
            $codes = @()
            if ($v['Comparison Message']) {
                $codes = foreach ($m in ([string]$v['Comparison Message']).Split("`n")) {
                    $c = $codeByText.Keys | Where-Object { $m.Contains($_) } | ForEach-Object { $codeByText[$_] }
                    if ($c) { $c } else { "UNKNOWN" }
                }
            }
            $actual = @($codes) -join ','
            foreach ($c in @($codes)) { $fired[$c] = 1 + $fired[$c] }
            if ($actual -ceq $expected[$key][0]) { $warn.ok++ } else { $warn.bad++; $samples.Add("WARN $key expected [$($expected[$key][0])] actual [$actual]") }

            # SAFE
            $cy = $v['CY']; $py = $v['PY']; $var = $v['Var']; $pct = $v['Var %']
            $relative = $metric -ne 'Gross Margin %'
            $errs = @()
            if (-not $hasWindow) {
                foreach ($i in $items) { if ($null -ne $v[$i]) { $errs += "$i not blank without a window" } }
                $st = '(no window)'
            } else {
                $missing = ($null -eq $cy) -or ($null -eq $py)
                if ($missing) {
                    if ($null -ne $var -or $null -ne $pct) { $errs += 'numeric variance not blank' }
                    if ($v['Var Display'] -cne 'N/A') { $errs += 'Var Display not N/A' }
                    if ($relative -and $v['Var % Display'] -cne 'N/A') { $errs += 'Var % Display not N/A' }
                    $st = 'Not available'
                } else {
                    if ($null -eq $var -or [math]::Abs([double]$var - ([double]$cy - [double]$py)) -gt 1e-6) { $errs += 'Var <> CY - PY' }
                    if ($v['Var Display'] -ceq 'N/A' -or -not $v['Var Display']) { $errs += 'Var Display missing' }
                    if ($relative -and [double]$py -le 0) {
                        if ($null -ne $pct) { $errs += 'Var % not blank for PY <= 0' }
                        if ($v['Var % Display'] -cne 'N/M') { $errs += 'Var % Display not N/M' }
                        $st = 'Not meaningful'
                    } else {
                        if ($relative) {
                            if ($null -eq $pct -or [math]::Abs([double]$pct - (([double]$cy - [double]$py) / [double]$py)) -gt 1e-9) { $errs += 'Var % wrong or blank' }
                            if ($v['Var % Display'] -notmatch '%$') { $errs += 'Var % Display not a percentage' }
                        }
                        $st = 'Comparable'
                    }
                }
                if (-not $relative -and ($null -ne $pct -or $null -ne $v['Var % Display'])) { $errs += 'Gross Margin % has a relative variance' }
                if ($metric -eq 'Gross Margin %' -and -not $missing -and $v['Var Display'] -notmatch ' pp$') { $errs += 'margin display not in pp' }
                if ($v['Comparison Status'] -cne $st) { $errs += "status $($v['Comparison Status']) expected $st" }
                $dir = if ($null -eq $var) { $null } elseif ($metric -eq 'Standard Product Cost') { 0 } else { [math]::Sign([double]$var) }
                if ("$($v['Variance Direction'])" -cne "$dir") { $errs += 'direction' }
            }
            $status[$st] = 1 + $status[$st]
            if ($errs.Count -eq 0) { $safe.ok++ } else { $safe.bad++; $samples.Add("SAFE $key : $($errs -join '; ')") }
        }
        $rd.Close()
    }
}
$conn.Close(); $sw.Stop()

# Cells the model did not return must be cells with nothing to show (no window).
$missingRows = @($expected.Keys | Where-Object { -not $seen.ContainsKey($_) -and $expected[$_][1] -eq '1' })
$omittedNoWindow = @($expected.Keys | Where-Object { -not $seen.ContainsKey($_) -and $expected[$_][1] -eq '0' }).Count

Write-Log "G4 warning checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | $([int]$sw.Elapsed.TotalSeconds) s"
Write-Log "Oracle cells: $($expected.Count) | returned by model: $($seen.Count) | no-window cells omitted: $omittedNoWindow | cells with a window missing: $($missingRows.Count)"
Write-Log "WARN  match $($warn.ok)  mismatch $($warn.bad)"
Write-Log "SAFE  match $($safe.ok)  mismatch $($safe.bad)"
Write-Log ("Warnings fired (cells): " + (($fired.Keys | Sort-Object | ForEach-Object { "$_ $($fired[$_])" }) -join ', '))
Write-Log ("Statuses covered (cells): " + (($status.Keys | Sort-Object | ForEach-Object { "$_ $($status[$_])" }) -join ', '))
$missingRows | Select-Object -First 10 | ForEach-Object { Write-Log "  MISSING $_" }
$samples | Select-Object -First 30 | ForEach-Object { Write-Log "  $_" }
$pass = ($warn.bad -eq 0) -and ($safe.bad -eq 0) -and ($missingRows.Count -eq 0) -and ($warn.ok -gt 0)
Write-Log ("OVERALL: " + $(if ($pass) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
