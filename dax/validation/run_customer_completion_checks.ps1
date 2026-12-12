<#
  run_customer_completion_checks.ps1   (Step 28.5: Customer Analytics completion)
  READ ONLY. Checks the Customer Analytics page measures that run_customer_model_checks.ps1 does not cover, against
  the independent oracle sql/validation/102_customer_completion_oracle.sql (original warehouse tables only):
    TREND   New / Returning / Active Consumers Trend CY per month, trailing 12 months, and blank outside the window
    ADD     New + Returning = Active per month
    COHORT  Active Consumers Trend CY by Dim_Order[First Observed Year] per month; Customer Mix Month Total = month
            Active; Customer Mix Share % = cohort / month total; shares sum to 100% for every populated month
    DEC     Net Sales Value Decile: identical customers and shares under both Value Metric selections; shares sum to
            100%; Net Sales To Date ranges do not overlap between adjacent deciles (fixed Net Sales membership)
    CELL    Observed Customers, Net Sales and Gross Profit to Date per recency x frequency cell, row, column and grand
            total equal the oracle; Lifecycle Net Sales / Gross Profit equal the Observed measures in every context;
            Lifecycle Selected Value follows each Lifecycle Metric selection
    NOTE    Customer Value Group Notes and Lifecycle Cell Notes are populated in detail and total contexts (text logged)
  Cases: as-of 2013-11-30 and 2013-06-30; all territories and Australia.
  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_customer_completion_checks.ps1 -Port <port> -OutFile <file>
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
& sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo 'sql\validation\102_customer_completion_oracle.sql') -o $oracleFile
if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $oracleFile" }
$exp = @{}
foreach ($line in Get-Content $oracleFile) { $i = $line.LastIndexOf('|'); if ($i -gt 0) { $exp[$line.Substring(0, $i)] = $line.Substring($i + 1) } }

# ---- Model ----------------------------------------------------------------------------------------
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
function Invoke-Dax([string]$q) {
    $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 0; $cmd.CommandText = $q
    $rd = $cmd.ExecuteReader(); $rows = New-Object System.Collections.Generic.List[object]
    while ($rd.Read()) { $r = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $x = $rd.GetValue($i); $r[$rd.GetName($i)] = if ($x -is [DBNull]) { $null } else { $x } }; $rows.Add($r) }
    $rd.Close(); return , $rows
}
function Format-Value($v) { if ($null -eq $v) { return '' }; if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', $inv) }; return [Convert]::ToString($v, $inv) }
function DaxDate([string]$d) { $x = [datetime]::ParseExact($d, 'yyyy-MM-dd', $inv); "DATE ( $($x.Year), $($x.Month), $($x.Day) )" }

$res = [ordered]@{}; $fails = New-Object System.Collections.Generic.List[string]
function Test-Equal([string]$group, [string]$key, $expected, $actual, [double]$Tolerance = 1e-6) {
    if (-not $res.Contains($group)) { $res[$group] = @{ ok = 0; bad = 0 } }
    $e = Format-Value $expected; $a = Format-Value $actual; $ok = $false
    if ($e -eq '' -or $a -eq '') { $ok = ($e -eq $a) }
    else {
        $de = 0.0; $da = 0.0
        if ([double]::TryParse($e, [Globalization.NumberStyles]::Float, $inv, [ref]$de) -and [double]::TryParse($a, [Globalization.NumberStyles]::Float, $inv, [ref]$da)) {
            $ok = [math]::Abs($de - $da) -le [math]::Max($Tolerance, 1e-12 * [math]::Abs($de))
        } else { $ok = ($e -ceq $a) }
    }
    if ($ok) { $res[$group].ok++ } else { $res[$group].bad++; $fails.Add("$group $key expected [$e] actual [$a]") }
}
function Test-True([string]$group, [string]$key, [bool]$cond) { Test-Equal $group $key 'True' ([string]$cond) }
function Get-Exp([string]$k) { if (-not $exp.ContainsKey($k)) { throw "Oracle has no key $k" }; return $exp[$k] }
function Get-ExpOrNull([string]$k) { if ($exp.ContainsKey($k)) { return $exp[$k] }; return $null }
function Flat([string]$s) { if ($null -eq $s) { return '(blank)' }; return ($s -replace "`r?`n", ' / ') }

$sw = [Diagnostics.Stopwatch]::StartNew()
$scopeFilter = @{ 'All' = ''; 'Australia' = ", TREATAS ( { `"Australia`" }, 'Dim_SalesTerritory'[Sales Territory Country] )" }
$notes = New-Object System.Collections.Generic.List[string]

foreach ($d in '2013-06-30', '2013-11-30') {
    $base = "TREATAS ( { $(DaxDate $d) }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"Calendar`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"YTD`" }, 'Param_ReportingPeriod'[Reporting Period] )"
    foreach ($scope in 'All', 'Australia') {
        $ctx = "$base$($scopeFilter[$scope])"
        $tctx = "$ctx, TREATAS ( { `"Trailing 12 Months`" }, 'Param_TrendType'[Trend Type] )"

        # ---- Trend (visual: Dim_Date[Month Year] x New / Returning Trend CY) ----
        $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Dim_Date'[Month Year], `"ms`", MIN ( 'Dim_Date'[Date] ), `"a`", [Active Consumers Trend CY], `"n`", [New Customers Trend CY], `"r`", [Returning Customers Trend CY] ), $tctx )"
        $populated = @($rows | Where-Object { $null -ne $_['[a]'] -or $null -ne $_['[n]'] -or $null -ne $_['[r]'] })
        $expMonths = @($exp.Keys | Where-Object { $_ -like "TREND|$d|$scope|*|Active" } | ForEach-Object { $_.Split('|')[3] } | Sort-Object)
        $gotMonths = @($populated | ForEach-Object { ([datetime]$_['[ms]']).ToString('yyyy-MM', $inv) } | Sort-Object)
        Test-Equal 'TREND' "$d|$scope populated months" ($expMonths -join ',') ($gotMonths -join ',')
        foreach ($r in $populated) {
            $m = ([datetime]$r['[ms]']).ToString('yyyy-MM', $inv)
            Test-Equal 'TREND' "$d|$scope|$m|Active" (Get-ExpOrNull "TREND|$d|$scope|$m|Active") $r['[a]']
            Test-Equal 'TREND' "$d|$scope|$m|New" (Get-ExpOrNull "TREND|$d|$scope|$m|New") $r['[n]']
            Test-Equal 'TREND' "$d|$scope|$m|Returning" (Get-ExpOrNull "TREND|$d|$scope|$m|Returning") $r['[r]']
            Test-Equal 'ADD' "$d|$scope|$m New + Returning = Active" $r['[a]'] ([int64]$r['[n]'] + [int64]$r['[r]'])
        }

        # ---- Cohort (visual: Month Year x Dim_Order[First Observed Year], Active Trend CY, 100% stacked) ----
        $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Dim_Date'[Month Year], 'Dim_Order'[First Observed Year], `"ms`", MIN ( 'Dim_Date'[Date] ), `"a`", [Active Consumers Trend CY], `"s`", [Customer Mix Share %], `"t`", [Customer Mix Month Total] ), $tctx )"
        $byMonth = @{}
        foreach ($r in $rows) {
            if ($null -eq $r['[a]']) { continue }
            $m = ([datetime]$r['[ms]']).ToString('yyyy-MM', $inv); $y = $r['Dim_Order[First Observed Year]']
            Test-Equal 'COHORT' "$d|$scope|$m|$y count" (Get-ExpOrNull "COHORT|$d|$scope|$m|$y") $r['[a]']
            Test-Equal 'COHORT' "$d|$scope|$m|$y month total" (Get-ExpOrNull "TREND|$d|$scope|$m|Active") $r['[t]']
            Test-Equal 'COHORT' "$d|$scope|$m|$y share" ([double]$r['[a]'] / [double]$r['[t]']) $r['[s]'] 1e-9
            if (-not $byMonth.ContainsKey($m)) { $byMonth[$m] = @{ n = 0; s = 0.0; c = 0 } }
            $byMonth[$m].n += [int64]$r['[a]']; $byMonth[$m].s += [double]$r['[s]']; $byMonth[$m].c++
        }
        $expCohorts = @($exp.Keys | Where-Object { $_ -like "COHORT|$d|$scope|*" }).Count
        Test-Equal 'COHORT' "$d|$scope populated cohort cells" $expCohorts (($byMonth.Values | ForEach-Object { $_.c } | Measure-Object -Sum).Sum)
        foreach ($m in $byMonth.Keys) {
            Test-Equal 'COHORT' "$d|$scope|$m cohorts sum to month Active" (Get-Exp "TREND|$d|$scope|$m|Active") $byMonth[$m].n
            Test-Equal 'COHORT' "$d|$scope|$m shares sum to 100%" 1 $byMonth[$m].s 1e-9
        }

        # ---- Value deciles under both Value Metric selections ----
        $dec = @{}
        foreach ($sel in 'Net Sales %', 'Gross Profit %') {
            $ord = @{ 'Net Sales %' = 0; 'Gross Profit %' = 1 }[$sel]
            $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Fact_CustomerSnapshot'[Net Sales Value Decile], `"n`", [Observed Customers], `"ns`", [Observed Net Sales Share %], `"gp`", [Observed Gross Profit Share %], `"mn`", CALCULATE ( MIN ( 'Fact_CustomerSnapshot'[Net Sales To Date] ), 'Fact_CustomerSnapshot'[Snapshot Date] = $(DaxDate $d) ), `"mx`", CALCULATE ( MAX ( 'Fact_CustomerSnapshot'[Net Sales To Date] ), 'Fact_CustomerSnapshot'[Snapshot Date] = $(DaxDate $d) ), `"nt`", [Customer Value Group Notes] ), $ctx, TREATAS ( { $ord }, 'Param_CustomerValueMetric'[Value Metric Order] ) )"
            $dec[$sel] = @{}; foreach ($r in $rows) { if ($null -ne $r['[n]']) { $dec[$sel][[int]$r['Fact_CustomerSnapshot[Net Sales Value Decile]']] = $r } }
            Test-Equal 'DEC' "$d|$scope|$sel Net Sales shares sum to 100%" 1 (($dec[$sel].Values | ForEach-Object { [double]$_['[ns]'] } | Measure-Object -Sum).Sum) 1e-9
            Test-Equal 'DEC' "$d|$scope|$sel Gross Profit shares sum to 100%" 1 (($dec[$sel].Values | ForEach-Object { [double]$_['[gp]'] } | Measure-Object -Sum).Sum) 1e-9
            $keys = @($dec[$sel].Keys | Sort-Object)
            for ($i = 0; $i -lt $keys.Count - 1; $i++) {
                Test-True 'DEC' "$d|$scope|$sel decile $($keys[$i]) min >= decile $($keys[$i+1]) max" ([double]$dec[$sel][$keys[$i]]['[mn]'] -ge [double]$dec[$sel][$keys[$i + 1]]['[mx]'])
            }
            foreach ($k in 1, 5, 10) { if ($dec[$sel].ContainsKey($k)) { $notes.Add("VALUE NOTES $d|$scope|$sel|decile $k :: $(Flat $dec[$sel][$k]['[nt]'])") } }
            foreach ($k in $keys) { Test-True 'NOTE' "$d|$scope|$sel decile $k notes populated" (-not [string]::IsNullOrEmpty($dec[$sel][$k]['[nt]'])) }
        }
        Test-Equal 'DEC' "$d|$scope deciles present" (($dec['Net Sales %'].Keys | Sort-Object) -join ',') (($dec['Gross Profit %'].Keys | Sort-Object) -join ',')
        foreach ($k in $dec['Net Sales %'].Keys) {
            $a = $dec['Net Sales %'][$k]; $b = $dec['Gross Profit %'][$k]
            Test-Equal 'DEC' "$d|$scope|decile $k customers same under both selections" $a['[n]'] $b['[n]']
            Test-Equal 'DEC' "$d|$scope|decile $k NS share same" $a['[ns]'] $b['[ns]'] 1e-12
            Test-Equal 'DEC' "$d|$scope|decile $k GP share same" $a['[gp]'] $b['[gp]'] 1e-12
            Test-Equal 'DEC' "$d|$scope|decile $k NS range same" "$($a['[mn]'])-$($a['[mx]'])" "$($b['[mn]'])-$($b['[mx]'])"
        }

        # ---- Lifecycle cells, row / column / grand totals ----
        $sv = @{}
        foreach ($sel in 'Customers', 'Net Sales', 'Gross Profit') {
            $ord = @{ 'Customers' = 0; 'Net Sales' = 1; 'Gross Profit' = 2 }[$sel]
            $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( ROLLUPADDISSUBTOTAL ( 'Fact_CustomerSnapshot'[Recency Band], `"rt`" ), ROLLUPADDISSUBTOTAL ( 'Fact_CustomerSnapshot'[Frequency Band], `"ft`" ), `"c`", [Observed Customers], `"ns`", [Observed Net Sales to Date], `"gp`", [Observed Gross Profit to Date], `"lns`", [Lifecycle Net Sales], `"lgp`", [Lifecycle Gross Profit], `"sv`", [Lifecycle Selected Value], `"nt`", [Lifecycle Cell Notes] ), $ctx, TREATAS ( { $ord }, 'Param_CustomerLifecycleMetric'[Lifecycle Metric Order] ) )"
            $cells = 0
            foreach ($r in $rows) {
                if ($null -eq $r['[c]']) { continue }
                $cells++
                $rb = if ($r['[rt]']) { 'Total' } else { $r['Fact_CustomerSnapshot[Recency Band]'] }
                $fb = if ($r['[ft]']) { 'Total' } else { $r['Fact_CustomerSnapshot[Frequency Band]'] }
                $key = "$d|$scope|$rb|$fb"
                if ($sel -eq 'Customers') {
                    Test-Equal 'CELL' "$key Customers" (Get-ExpOrNull "CELL|$key|Customers") $r['[c]']
                    Test-Equal 'CELL' "$key Net Sales" (Get-ExpOrNull "CELL|$key|Net Sales") $r['[ns]'] 0.005
                    Test-Equal 'CELL' "$key Gross Profit" (Get-ExpOrNull "CELL|$key|Gross Profit") $r['[gp]'] 0.005
                    $repr = ($rb -eq '0-90 days' -and $fb -eq '3+ orders') -or ($rb -eq '0-90 days' -and $fb -eq 'Total') -or ($rb -eq 'Total' -and $fb -eq '1 order') -or ($rb -eq 'Total' -and $fb -eq 'Total')
                    if ($repr) { $notes.Add("CELL NOTES $key :: $(Flat $r['[nt]'])") }
                    Test-True 'NOTE' "$key cell notes populated" (-not [string]::IsNullOrEmpty($r['[nt]']))
                }
                Test-Equal 'LIFE' "$key|$sel Lifecycle Net Sales = Observed" $r['[ns]'] $r['[lns]'] 0
                Test-Equal 'LIFE' "$key|$sel Lifecycle Gross Profit = Observed" $r['[gp]'] $r['[lgp]'] 0
                $want = switch ($sel) { 'Customers' { $r['[c]'] } 'Net Sales' { $r['[lns]'] } 'Gross Profit' { $r['[lgp]'] } }
                Test-Equal 'LIFE' "$key|$sel Lifecycle Selected Value follows selection" $want $r['[sv]'] 0
            }
            Test-Equal 'CELL' "$d|$scope|$sel populated cells incl. totals" @($exp.Keys | Where-Object { $_ -like "CELL|$d|$scope|*|Customers" }).Count $cells
        }
    }
}
$conn.Close(); $sw.Stop()

# ---- Report ---------------------------------------------------------------------------------------------------
Write-Log "Customer completion checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | $([int]$sw.Elapsed.TotalSeconds) s | oracle values: $($exp.Count)"
$okAll = 0; $badAll = 0
foreach ($g in $res.Keys) { Write-Log ("{0,-6} match {1,4}  mismatch {2}" -f $g, $res[$g].ok, $res[$g].bad); $okAll += $res[$g].ok; $badAll += $res[$g].bad }
$fails | Select-Object -First 40 | ForEach-Object { Write-Log "  $_" }
Write-Log ("TOTAL  match $okAll  mismatch $badAll")
Write-Log ("OVERALL: " + $(if ($badAll -eq 0 -and $okAll -gt 0) { 'PASS' } else { 'FAIL' }))
Write-Log 'Representative tooltip notes:'
$notes | ForEach-Object { Write-Log "  $_" }
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
