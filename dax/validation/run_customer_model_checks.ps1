<#
  run_customer_model_checks.ps1   (Step 28.2: Customer Analytics model)
  READ ONLY. Compares the Customer Analytics measures in the open model with the independent oracle
  sql/validation/101_customer_model_oracle.sql (original warehouse tables only), and runs literal checks:
    WIN    CY and PY window dates (calendar MTD, YTD, R12M; fiscal YTD) at 2012-12-31, 2013-01-31, 2013-06-30, 2013-11-30
    FLOW   Active Consumers, New, Returning, Returning Share %, Orders and Net Sales per Active Customer, CY and PY,
           all territories and (cutoff YTD) Australia and United States
    ADD    New + Returning = Active Consumers, CY and PY, every case
    EXPL   explicit CY / PY measures equal the calculation items
    STAT   Comparison Status of Returning Customers and Returning Share (Not available when PY or CY is blank)
    WARN   the three customer warnings fire exactly where the literal rules say, for the six customer KPIs
    SAME   same-day multiple orders: a customer with two orders on the first observed date is one New customer
    SNAP   Observed Customers, Inactive, Net Sales and Gross Profit to Date at four month-ends, three scopes
    BAND   recency and frequency band counts, and their totals equal Observed Customers
    DEC    Net Sales Value Decile counts and values, all customers and Australia (fixed global membership)
    SHARE  value shares by decile sum to 100% and equal the oracle ratios
    ISO    snapshot measures ignore Reporting Period, Calendar Type, Dim_Date and calculation items; no summing across months
    UNSUP  unsupported or invalid dates return blank and the explanatory context text
    PARAM  field parameters resolve to the intended measures
  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_customer_model_checks.ps1 -Port <port> -OutFile <file>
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
& sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo 'sql\validation\101_customer_model_oracle.sql') -o $oracleFile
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
function Get-Exp([string]$k) { if (-not $exp.ContainsKey($k)) { throw "Oracle has no key $k" }; return $exp[$k] }

$sw = [Diagnostics.Stopwatch]::StartNew()
$kpis = 'Active Consumers', 'New Customers', 'Returning Customers', 'Returning Customer Share %', 'Orders per Active Customer', 'Net Sales per Active Customer'
$explicit = 'Active Consumers', 'New Customers', 'Returning Customer Share %', 'Net Sales per Active Customer'
$codeByText = [ordered]@{ 'No repeat Internet purchases' = 'REPEAT'; 'Recorded first purchases rose' = 'ACQ'; 'first recorded purchase' = 'FIRST' }
$scopeFilter = @{ 'All' = ''; 'Australia' = ", TREATAS ( { `"Australia`" }, 'Dim_SalesTerritory'[Sales Territory Country] )"; 'United States' = ", TREATAS ( { `"United States`" }, 'Dim_SalesTerritory'[Sales Territory Country] )" }

# ---- Flow ------------------------------------------------------------------------------------------
$cases = $exp.Keys | Where-Object { $_ -like 'WIN|*|CY|Start' } | ForEach-Object { $p = $_.Split('|'); "$($p[1])|$($p[2])|$($p[3])" } | Sort-Object -Unique
foreach ($case in $cases) {
    $d, $cal, $per = $case.Split('|')
    $ctx = "TREATAS ( { $(DaxDate $d) }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"$cal`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"$per`" }, 'Param_ReportingPeriod'[Reporting Period] )"
    foreach ($scope in 'All', 'Australia', 'United States') {
        if (-not $exp.ContainsKey("FLOW|$case|$scope|CY|Active Consumers")) { continue }
        $cols = @("`"w0`", [CY Window Start]", "`"w1`", [CY Window End]", "`"w2`", [PY Window Start]", "`"w3`", [PY Window End]")
        $n = 0
        foreach ($k in $kpis) {
            foreach ($side in 'CY', 'PY') { $cols += "`"f$n`", CALCULATE ( [$k], 'Calc_Comparison'[Comparison] = `"$side`" )"; $n++ }
            $cols += "`"m$($kpis.IndexOf($k))`", CALCULATE ( [$k], 'Calc_Comparison'[Comparison] = `"Comparison Message`" )"
            $cols += "`"s$($kpis.IndexOf($k))`", CALCULATE ( [$k], 'Calc_Comparison'[Comparison] = `"Comparison Status`" )"
        }
        $e = 0; foreach ($k in $explicit) { foreach ($side in 'CY', 'PY') { $cols += "`"e$e`", [$k $side]"; $e++ } }
        $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $ctx$($scopeFilter[$scope]) )")[0]
        if ($scope -eq 'All') {
            Test-Equal 'WIN' "$case CY start" (Get-Exp "WIN|$case|CY|Start") $r['[w0]']
            Test-Equal 'WIN' "$case CY end" (Get-Exp "WIN|$case|CY|End") $r['[w1]']
            Test-Equal 'WIN' "$case PY start" (Get-Exp "WIN|$case|PY|Start") $r['[w2]']
            Test-Equal 'WIN' "$case PY end" (Get-Exp "WIN|$case|PY|End") $r['[w3]']
        }
        $n = 0; $vals = @{}
        foreach ($k in $kpis) { foreach ($side in 'CY', 'PY') { $vals["$side|$k"] = $r["[f$n]"]; Test-Equal 'FLOW' "$case|$scope|$side|$k" (Get-Exp "FLOW|$case|$scope|$side|$k") $r["[f$n]"] $(if ($k -eq 'Net Sales per Active Customer') { 0.00005 } else { 1e-6 }); $n++ } }
        foreach ($side in 'CY', 'PY') {
            $sum = [double](0 + $vals["$side|New Customers"]) + [double](0 + $vals["$side|Returning Customers"])
            Test-Equal 'ADD' "$case|$scope|$side New + Returning = Active" $vals["$side|Active Consumers"] $sum
        }
        $e = 0; foreach ($k in $explicit) { foreach ($side in 'CY', 'PY') { Test-Equal 'EXPL' "$case|$scope|$k $side" $vals["$side|$k"] $r["[e$e]"]; $e++ } }
        foreach ($k in 'Returning Customers', 'Returning Customer Share %') {
            $cy = $vals["CY|$k"]; $py = $vals["PY|$k"]
            $st = if ($null -eq $cy -or $null -eq $py) { 'Not available' } elseif ($k -eq 'Returning Customers' -and [double]$py -le 0) { 'Not meaningful' } else { 'Comparable' }
            Test-Equal 'STAT' "$case|$scope|$k" $st $r["[s$($kpis.IndexOf($k))]"]
        }
        if ($scope -eq 'All') {
            foreach ($k in $kpis) {
                $msg = [string]$r["[m$($kpis.IndexOf($k))]"]
                foreach ($t in $codeByText.Keys) {
                    $code = $codeByText[$t]
                    Test-Equal 'WARN' "$case|$k|$code" (Get-Exp "WARN|$case|$k|$code") $(if ($msg.Contains($t)) { '1' } else { '0' })
                }
            }
        }
    }
}

# ---- Same-day multiple orders --------------------------------------------------------------------------
$sk = Get-Exp 'SAME|key'; $sd = Get-Exp 'SAME|date'
$r = (Invoke-Dax ("EVALUATE CALCULATETABLE ( ROW ( `"a`", CALCULATE ( [Active Consumers], 'Calc_Comparison'[Comparison] = `"CY`" ), " +
    "`"n`", CALCULATE ( [New Customers], 'Calc_Comparison'[Comparison] = `"CY`" ), `"r`", CALCULATE ( [Returning Customers], 'Calc_Comparison'[Comparison] = `"CY`" ), " +
    "`"o`", CALCULATE ( [Orders], 'Calc_Comparison'[Comparison] = `"CY`" ), `"f`", CALCULATE ( [Orders], 'Dim_Order'[Is First Observed Order] = TRUE (), 'Calc_Comparison'[Comparison] = `"CY`" ) ), " +
    "TREATAS ( { $(DaxDate $sd) }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"Daily`" }, 'Param_ReportingPeriod'[Reporting Period] ), TREATAS ( { $sk }, 'Dim_Customer'[Customer Key] ) )"))[0]
Test-Equal 'SAME' "customer $sk on $sd Active" 1 $r['[a]']
Test-Equal 'SAME' "customer $sk on $sd New" 1 $r['[n]']
Test-Equal 'SAME' "customer $sk on $sd Returning" $null $r['[r]']
Test-Equal 'SAME' "customer $sk on $sd Orders" (Get-Exp 'SAME|orders') $r['[o]']
Test-Equal 'SAME' "customer $sk on $sd first observed orders" 1 $r['[f]']
$r = (Invoke-Dax "EVALUATE ROW ( `"c`", COUNTROWS ( FILTER ( 'Dim_Order', 'Dim_Order'[Is First Observed Order] && MOD ( 'Dim_Order'[Order Key], 2 ) = 0 && 'Dim_Order'[First Observed Order Date] <= DATE ( 2013, 11, 30 ) ) ) )")[0]
Test-Equal 'SAME' 'one first observed Internet order per customer' (Get-Exp 'SAME|internet customers') $r['[c]']

# ---- Snapshot state ---------------------------------------------------------------------------------------
$snapMeasures = 'Observed Customers', 'Inactive Customers', 'Observed Net Sales to Date', 'Observed Gross Profit to Date'
$snapDates = $exp.Keys | Where-Object { $_ -like 'SNAP|*|All|Observed Customers' } | ForEach-Object { $_.Split('|')[1] } | Sort-Object
foreach ($s in $snapDates) {
    $ctx = "TREATAS ( { $(DaxDate $s) }, 'Param_AsOfDate'[As Of Date] )"
    foreach ($scope in 'All', 'Australia', 'United States') {
        $cols = for ($i = 0; $i -lt $snapMeasures.Count; $i++) { "`"v$i`", [$($snapMeasures[$i])]" }
        $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $ctx$($scopeFilter[$scope]) )")[0]
        for ($i = 0; $i -lt $snapMeasures.Count; $i++) { Test-Equal 'SNAP' "$s|$scope|$($snapMeasures[$i])" (Get-Exp "SNAP|$s|$scope|$($snapMeasures[$i])") $r["[v$i]"] }
    }
    foreach ($band in 'Recency', 'Frequency') {
        $rows = Invoke-Dax "EVALUATE SUMMARIZECOLUMNS ( 'Fact_CustomerSnapshot'[$band Band], $ctx, `"v`", [Observed Customers] )"
        $total = 0
        foreach ($row in $rows) { $label = $row["Fact_CustomerSnapshot[$band Band]"]; $total += $row['[v]']; Test-Equal 'BAND' "$s|$band|$label" (Get-Exp "BAND|$s|All|$band|$label") $row['[v]'] }
        $expectedBands = @($exp.Keys | Where-Object { $_ -like "BAND|$s|All|$band|*" }).Count
        Test-Equal 'BAND' "$s|$band band count" $expectedBands $rows.Count
        Test-Equal 'BAND' "$s|$band total = Observed" (Get-Exp "SNAP|$s|All|Observed Customers") $total
    }
}
foreach ($scope in 'All', 'Australia') {
    $rows = Invoke-Dax ("EVALUATE SUMMARIZECOLUMNS ( 'Fact_CustomerSnapshot'[Net Sales Value Decile], TREATAS ( { DATE ( 2013, 11, 30 ) }, 'Param_AsOfDate'[As Of Date] )$($scopeFilter[$scope]), " +
        "`"n`", [Observed Customers], `"ns`", [Observed Net Sales to Date], `"gp`", [Observed Gross Profit to Date], `"nss`", [Observed Net Sales Share %], `"gps`", [Observed Gross Profit Share %] )")
    $totNs = (Get-Exp "SNAP|2013-11-30|$scope|Observed Net Sales to Date"); $totGp = (Get-Exp "SNAP|2013-11-30|$scope|Observed Gross Profit to Date")
    $sumNss = 0.0; $sumGps = 0.0
    foreach ($row in $rows) {
        $dcl = $row['Fact_CustomerSnapshot[Net Sales Value Decile]']
        Test-Equal 'DEC' "$scope|decile $dcl|customers" (Get-Exp "DEC|2013-11-30|$scope|$dcl|Observed Customers") $row['[n]']
        Test-Equal 'DEC' "$scope|decile $dcl|net sales" (Get-Exp "DEC|2013-11-30|$scope|$dcl|Observed Net Sales to Date") $row['[ns]']
        Test-Equal 'DEC' "$scope|decile $dcl|gross profit" (Get-Exp "DEC|2013-11-30|$scope|$dcl|Observed Gross Profit to Date") $row['[gp]']
        Test-Equal 'SHARE' "$scope|decile $dcl|net sales share" ([double](Get-Exp "DEC|2013-11-30|$scope|$dcl|Observed Net Sales to Date") / [double]$totNs) $row['[nss]']
        Test-Equal 'SHARE' "$scope|decile $dcl|gross profit share" ([double](Get-Exp "DEC|2013-11-30|$scope|$dcl|Observed Gross Profit to Date") / [double]$totGp) $row['[gps]']
        $sumNss += [double]$row['[nss]']; $sumGps += [double]$row['[gps]']
    }
    Test-Equal 'DEC' "$scope|decile rows" @($exp.Keys | Where-Object { $_ -like "DEC|2013-11-30|$scope|*|Observed Customers" }).Count $rows.Count
    Test-Equal 'SHARE' "$scope|net sales shares sum" 1 $sumNss
    Test-Equal 'SHARE' "$scope|gross profit shares sum" 1 $sumGps
}

# ---- Snapshot isolation -------------------------------------------------------------------------------------
$obs = Get-Exp 'SNAP|2013-11-30|All|Observed Customers'; $ns = Get-Exp 'SNAP|2013-11-30|All|Observed Net Sales to Date'
$iso = [ordered]@{
    'Reporting Period MTD'          = "TREATAS ( { `"MTD`" }, 'Param_ReportingPeriod'[Reporting Period] )"
    'Reporting Period Daily'        = "TREATAS ( { `"Daily`" }, 'Param_ReportingPeriod'[Reporting Period] )"
    'Calendar Type Calendar'        = "TREATAS ( { `"Calendar`" }, 'Param_CalendarType'[Calendar Type] )"
    'Dim_Date year 2011'            = "TREATAS ( { 2011 }, 'Dim_Date'[Calendar Year] )"
    'Dim_Date one day'              = "TREATAS ( { DATE ( 2012, 5, 5 ) }, 'Dim_Date'[Date] )"
    'Calc item PY'                  = "'Calc_Comparison'[Comparison] = `"PY`""
    'Calc item Var'                 = "'Calc_Comparison'[Comparison] = `"Var`""
    'Calc item Trend CY'            = "'Calc_Comparison'[Comparison] = `"Trend CY`""
    'Calc item Comparison Message'  = "'Calc_Comparison'[Comparison] = `"Comparison Message`""
}
foreach ($k in $iso.Keys) {
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"o`", [Observed Customers], `"ns`", [Observed Net Sales to Date] ), TREATAS ( { DATE ( 2013, 11, 30 ) }, 'Param_AsOfDate'[As Of Date] ), $($iso[$k]) )")[0]
    Test-Equal 'ISO' "$k Observed Customers" $obs $r['[o]']
    Test-Equal 'ISO' "$k Observed Net Sales to Date" $ns $r['[ns]']
}
$rows = Invoke-Dax "EVALUATE SUMMARIZECOLUMNS ( ROLLUPADDISSUBTOTAL ( 'Dim_Date'[Calendar Year], `"t`" ), TREATAS ( { DATE ( 2013, 11, 30 ) }, 'Param_AsOfDate'[As Of Date] ), `"o`", [Observed Customers] )"
foreach ($row in $rows) { Test-Equal 'ISO' "by Dim_Date year $($row['Dim_Date[Calendar Year]']) (total=$($row['[t]'])) not summed" $obs $row['[o]'] }

# ---- Unsupported dates --------------------------------------------------------------------------------------
$unsup = [ordered]@{
    'mid-month 2013-11-15'   = @("TREATAS ( { DATE ( 2013, 11, 15 ) }, 'Param_AsOfDate'[As Of Date] )", 'No customer snapshot for 2013-11-15: snapshots exist for month-ends 2011-01-31 to 2013-11-30')
    'before 2010-12-31'      = @("TREATAS ( { DATE ( 2010, 12, 31 ) }, 'Param_AsOfDate'[As Of Date] )", 'No customer snapshot for 2010-12-31: snapshots exist for month-ends 2011-01-31 to 2013-11-30')
    'two dates selected'     = @("TREATAS ( { DATE ( 2013, 10, 31 ), DATE ( 2013, 11, 30 ) }, 'Param_AsOfDate'[As Of Date] )", 'Select one Month Ending date')
}
foreach ($k in $unsup.Keys) {
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"d`", [Customer Snapshot Date], `"o`", [Observed Customers], `"i`", [Inactive Customers], `"s`", [Observed Net Sales Share %], `"c`", [Customer Snapshot Context] ), $($unsup[$k][0]) )")[0]
    Test-Equal 'UNSUP' "$k snapshot date" $null $r['[d]']
    Test-Equal 'UNSUP' "$k Observed Customers" $null $r['[o]']
    Test-Equal 'UNSUP' "$k Inactive Customers" $null $r['[i]']
    Test-Equal 'UNSUP' "$k share" $null $r['[s]']
    Test-Equal 'UNSUP' "$k context text" $unsup[$k][1] $r['[c]']
}
$r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"i`", [Inactive Customers], `"c`", [Customer Snapshot Context] ), TREATAS ( { DATE ( 2011, 1, 31 ) }, 'Param_AsOfDate'[As Of Date] ) )")[0]
Test-Equal 'UNSUP' 'first snapshot 2011-01-31: Inactive is a valid zero' 0 $r['[i]']
Test-Equal 'UNSUP' 'first snapshot context text' 'Customers observed as of January 31, 2011' $r['[c]']

# ---- Field parameters ---------------------------------------------------------------------------------------
$r = Invoke-Dax "EVALUATE SELECTCOLUMNS ( 'Param_CustomerLifecycleMetric', `"l`", 'Param_CustomerLifecycleMetric'[Lifecycle Metric], `"f`", 'Param_CustomerLifecycleMetric'[Lifecycle Metric Fields] )"
Test-Equal 'PARAM' 'lifecycle options' "Customers=[Observed Customers];Observed Gross Profit to Date=[Observed Gross Profit to Date];Observed Net Sales to Date=[Observed Net Sales to Date]" (($r | Sort-Object { $_['[l]'] } | ForEach-Object { "$($_['[l]'])=$($_['[f]'].Substring($_['[f]'].IndexOf('[')))" }) -join ';')
$r = Invoke-Dax "EVALUATE SELECTCOLUMNS ( 'Param_CustomerValueMetric', `"l`", 'Param_CustomerValueMetric'[Value Metric], `"f`", 'Param_CustomerValueMetric'[Value Metric Fields] )"
Test-Equal 'PARAM' 'value options' "Share of Observed Gross Profit=[Observed Gross Profit Share %];Share of Observed Net Sales=[Observed Net Sales Share %]" (($r | Sort-Object { $_['[l]'] } | ForEach-Object { "$($_['[l]'])=$($_['[f]'].Substring($_['[f]'].IndexOf('[')))" }) -join ';')

$conn.Close(); $sw.Stop()

# ---- Report ---------------------------------------------------------------------------------------------------
Write-Log "Customer model checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | $([int]$sw.Elapsed.TotalSeconds) s | oracle values: $($exp.Count)"
$okAll = 0; $badAll = 0
foreach ($g in $res.Keys) { Write-Log ("{0,-6} match {1,4}  mismatch {2}" -f $g, $res[$g].ok, $res[$g].bad); $okAll += $res[$g].ok; $badAll += $res[$g].bad }
$fails | Select-Object -First 40 | ForEach-Object { Write-Log "  $_" }
Write-Log ("TOTAL  match $okAll  mismatch $badAll")
Write-Log ("OVERALL: " + $(if ($badAll -eq 0 -and $okAll -gt 0) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
