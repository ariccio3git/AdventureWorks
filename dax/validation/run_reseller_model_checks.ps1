<#
  run_reseller_model_checks.ps1   (Step 29.3: Reseller & Sales Force model)
  READ ONLY. Compares the Reseller & Sales Force measures in the open model with the independent oracle
  sql/validation/112_reseller_model_oracle.sql (original warehouse tables only), and runs literal checks:
    WIN    CY and PY window dates of the eight cases
    QUOTA  Sales Quota, Quota-Eligible Sales, Attainment %, Variance (CY and PY), Complete Quota Quarters and Quarters
           Meeting Quota: all employees, each Sales Group, each employee (default and 2012-03-31 R12M cases)
    COMP   comparison items on Quota Attainment %: Var = CY - PY or blank, Comparison Status, coverage note text
    QTR    quarter axis: full quota and sales to date per quarter, in-progress status, no attainment % in progress,
           zero-sales in-progress quarter (As Of 2013-10-15)
    GUARD  quota measures blank under Product, Territory, Business Type, reseller, order and Internet channel filters
           (Net Sales kept); valid under Reseller channel and Sales Group filters
    FLOW   Active, New, Returning, Reactivated accounts, CY and PY, five scopes; ADD New + Returning = Active
    ACC    Accounts Served (Active Resellers) and Net Sales per Account CY by employee and group; non-additivity
    BRIDGE classes (accounts, value), Prior Year, total, exact reconciliation to the scope's Net Sales variance
    MOVE   representative-move counts in Account Bridge Notes (Emp 283, European group)
    SNAP   observed, at-risk (and year earlier), declining, T12M sales and profit, status / trend / tier counts, tier
           sales and shares; owner scopes; ISO snapshot independent of period, calendar, Dim_Date and calc items
    WARN   unconfirmed quota basis on quota metrics only; CORE regression anchors
  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_reseller_model_checks.ps1 -Port <port> -OutFile <file>
  Targeted runs: -Sections QUOTA,QTR,GUARD,FLOW,ACC,BRIDGE,SNAP,WARN (default all) and -Cases '2013-11-30|Fiscal|YTD',...
  Progress: one line per query start/end and per mismatch is appended to -ProgressFile (default <OutFile>.progress.txt)
  as it happens, so a long or stopped run still leaves evidence.
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$SqlServer = 'localhost',
    [string]$OutFile,
    [int]$QueryTimeout = 180,
    [string[]]$Sections = @('QUOTA', 'QTR', 'GUARD', 'FLOW', 'ACC', 'BRIDGE', 'SNAP', 'WARN'),
    [string[]]$Cases,
    [string]$ProgressFile
)
$ErrorActionPreference = 'Stop'
$Sections = @($Sections | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })   # -File passes "A,B" as one string
if ($Cases) { $Cases = @($Cases | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
if (-not $ProgressFile) { $ProgressFile = if ($OutFile) { "$OutFile.progress.txt" } else { Join-Path $env:TEMP 'reseller_checks.progress.txt' } }
function Write-RunProgress([string]$line) { Add-Content -Path $ProgressFile -Value "$((Get-Date).ToString('HH:mm:ss')) $line" -Encoding UTF8 }
$script:section = 'INIT'; $script:qn = 0
function Use-Section([string]$name) { $on = $Sections -contains $name; if ($on) { $script:section = $name; Write-RunProgress "SECTION $name" }; return $on }
trap { Write-Host "ERROR at line $($_.InvocationInfo.ScriptLineNumber): $_"; Write-RunProgress "SCRIPT ERROR line $($_.InvocationInfo.ScriptLineNumber): $_"; break }
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

$oracleFile = [IO.Path]::GetTempFileName()
& sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo 'sql\validation\112_reseller_model_oracle.sql') -o $oracleFile
if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $oracleFile" }
$exp = [ordered]@{}
foreach ($line in Get-Content $oracleFile -Encoding UTF8) { $i = $line.LastIndexOf('|'); if ($i -gt 0) { $exp[$line.Substring(0, $i)] = $line.Substring($i + 1) } }

$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port;Timeout=$QueryTimeout")
$conn.Open()
$slow = New-Object System.Collections.Generic.List[string]; $queryErrors = New-Object System.Collections.Generic.List[string]
function Invoke-Dax([string]$q) {
    $rows = New-Object System.Collections.Generic.List[object]
    $script:qn++; $qid = $script:qn
    Write-RunProgress ("Q{0} {1} START {2}" -f $qid, $script:section, $q.Substring(0, [math]::Min(160, $q.Length)))
    $t = [Diagnostics.Stopwatch]::StartNew()
    try {
        $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = $QueryTimeout; $cmd.CommandText = $q
        $rd = $cmd.ExecuteReader()
        while ($rd.Read()) { $r = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $x = $rd.GetValue($i); $r[$rd.GetName($i)] = if ($x -is [DBNull]) { $null } else { $x } }; $rows.Add($r) }
        $rd.Close()
    } catch {
        $queryErrors.Add("$($_.Exception.Message.Split([char]10)[0]) | $($q.Substring(0, [math]::Min(400, $q.Length)))")
        Write-Host "QUERY ERROR after $([int]$t.Elapsed.TotalSeconds) s: $($q.Substring(0, [math]::Min(300, $q.Length)))"
        $rows.Add(@{})
        Write-RunProgress ("Q{0} {1} ERROR {2:N1} s: {3}" -f $qid, $script:section, $t.Elapsed.TotalSeconds, $_.Exception.Message.Split([char]10)[0])
    }
    Write-RunProgress ("Q{0} {1} END {2:N1} s, {3} row(s)" -f $qid, $script:section, $t.Elapsed.TotalSeconds, $rows.Count)
    if ($t.Elapsed.TotalSeconds -gt 20) { $slow.Add("$([int]$t.Elapsed.TotalSeconds) s | $($q.Substring(0, [math]::Min(300, $q.Length)))") }
    return , $rows
}
function Format-Value($v) { if ($null -eq $v) { return '' }; if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', $inv) }; return [Convert]::ToString($v, $inv) }
function DaxDate([string]$d) { $x = [datetime]::ParseExact($d, 'yyyy-MM-dd', $inv); "DATE ( $($x.Year), $($x.Month), $($x.Day) )" }
function DaxText([string]$s) { '"' + $s.Replace('"', '""') + '"' }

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
    if ($ok) { $res[$group].ok++ } else { $res[$group].bad++; $fails.Add("$group $key expected [$e] actual [$a]"); Write-RunProgress "MISMATCH $group $key expected [$e] actual [$a]" }
}
function Get-Exp([string]$k) { if (-not $exp.Contains($k)) { throw "Oracle has no key $k" }; return $exp[$k] }
function CaseContext([string]$case) {
    $d, $cal, $per = $case.Split('|')
    "TREATAS ( { $(DaxDate $d) }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"$cal`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"$per`" }, 'Param_ReportingPeriod'[Reporting Period] )"
}
function ScopeFilter([string]$scope) {
    $kind, $val = $scope.Split(':', 2)
    switch ($kind) {
        'All'     { '' }
        'Group'   { ", TREATAS ( { $(DaxText $val) }, 'Dim_Employee'[Sales Group] )" }
        'Emp'     { ", TREATAS ( { $val }, 'Dim_Employee'[Employee Key] )" }
        'Owner'   { ", TREATAS ( { $val }, 'Dim_Employee'[Employee Key] )" }
        'Country' { ", TREATAS ( { $(DaxText $val) }, 'Dim_SalesTerritory'[Sales Territory Country] )" }
        'Bt'      { ", TREATAS ( { $(DaxText $val) }, 'Dim_Customer'[Business Type] )" }
    }
}
function Get-Col($row, [string]$name) { foreach ($k in $row.Keys) { if ($k -like "*$name]") { return $row[$k] } }; return $null }
function Ci([string]$item) { "'Calc_Comparison'[Comparison] = `"$item`"" }
$sw = [Diagnostics.Stopwatch]::StartNew()
$cases = $exp.Keys | Where-Object { $_ -like 'WIN|*|CY|Start' } | ForEach-Object { $p = $_.Split('|'); "$($p[1])|$($p[2])|$($p[3])" } | Sort-Object -Unique | Where-Object { -not $Cases -or $Cases -contains $_ }
Write-RunProgress "RUN START port $Port | sections $($Sections -join ',') | cases $($cases -join '; ') | timeout $QueryTimeout s"

# ---- Windows, quota and comparison items ---------------------------------------------------------------------
if (Use-Section 'QUOTA') {
$quotaKpis = 'Sales Quota', 'Quota-Eligible Sales', 'Quota Attainment %', 'Quota Variance'
foreach ($case in $cases) {
    $ctx = CaseContext $case
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"a`", [CY Window Start], `"b`", [CY Window End], `"c`", [PY Window Start], `"d`", [PY Window End] ), $ctx )")[0]
    Test-Equal 'WIN' "$case CY start" (Get-Exp "WIN|$case|CY|Start") $r['[a]']; Test-Equal 'WIN' "$case CY end" (Get-Exp "WIN|$case|CY|End") $r['[b]']
    Test-Equal 'WIN' "$case PY start" (Get-Exp "WIN|$case|PY|Start") $r['[c]']; Test-Equal 'WIN' "$case PY end" (Get-Exp "WIN|$case|PY|End") $r['[d]']
    $scopes = $exp.Keys | Where-Object { $_ -like "QUOTA|$case|*|CY|Sales Quota" } | ForEach-Object { $_.Split('|')[4] }
    foreach ($scope in $scopes) {
        $cols = @(); $n = 0
        foreach ($k in $quotaKpis) { foreach ($side in 'CY', 'PY') { $cols += "`"q$n`", CALCULATE ( [$k], $(Ci $side) )"; $n++ } }
        $cols += "`"cq`", [Complete Quota Quarters]", "`"mq`", [Quarters Meeting Quota]", "`"v`", CALCULATE ( [Quota Attainment %], $(Ci 'Var') )",
                 "`"st`", CALCULATE ( [Quota Attainment %], $(Ci 'Comparison Status') )", "`"nt`", [Quota Notes]",
                 "`"qv`", CALCULATE ( [Sales Quota], $(Ci 'Var') )"
        $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $ctx$(ScopeFilter $scope) )")[0]
        $n = 0; $v = @{}
        foreach ($k in $quotaKpis) { foreach ($side in 'CY', 'PY') { $v["$side|$k"] = $r["[q$n]"]; Test-Equal 'QUOTA' "$case|$scope|$side|$k" (Get-Exp "QUOTA|$case|$scope|$side|$k") $r["[q$n]"]; $n++ } }
        Test-Equal 'QUOTA' "$case|$scope|Complete Quota Quarters" (Get-Exp "QUOTA|$case|$scope|CY|Complete Quota Quarters") $r['[cq]']
        Test-Equal 'QUOTA' "$case|$scope|Quarters Meeting Quota" (Get-Exp "QUOTA|$case|$scope|CY|Quarters Meeting Quota") $r['[mq]']
        $cy = $v['CY|Quota Attainment %']; $py = $v['PY|Quota Attainment %']
        Test-Equal 'COMP' "$case|$scope Var" $(if ($null -ne $cy -and $null -ne $py) { [double]$cy - [double]$py } else { $null }) $r['[v]']
        Test-Equal 'COMP' "$case|$scope Status" $(if ($null -eq $cy -or $null -eq $py) { 'Not available' } else { 'Comparable' }) $r['[st]']
        $cyQ = $v['CY|Sales Quota']; $pyQ = $v['PY|Sales Quota']
        Test-Equal 'COMP' "$case|$scope Sales Quota Var" $(if ($null -ne $cyQ -and $null -ne $pyQ) { [double]$cyQ - [double]$pyQ } else { $null }) $r['[qv]']
        $suppressed = ($null -ne $cy -and $null -eq $py -and [string](Get-Exp "QUOTA|$case|$scope|CY|Complete Quota Quarters") -ne '0' -and [datetime]::ParseExact((Get-Exp "WIN|$case|PY|Start"), 'yyyy-MM-dd', $inv) -ge [datetime]'2010-01-01')
        $noteHasCoverage = ([string]$r['[nt]']).Contains('No prior-year comparison')
        $pyQuarters = @($exp.Keys | Where-Object { $_ -eq "QUOTA|$case|$scope|PY|Sales Quota" } | ForEach-Object { $exp[$_] })[0]
        if ($null -ne $cy) { Test-Equal 'COMP' "$case|$scope coverage note present when PY suppressed" $(if ($null -eq $py) { 'True' } else { 'False' }) ([string]$noteHasCoverage) }
        if ($null -eq $cy -and $scope -eq 'All') { Test-Equal 'COMP' "$case|$scope no-complete-quarter note" 'True' ([string]([string]$r['[nt]']).StartsWith('No complete quota quarter')) }
    }
}
}

# ---- Quarter axis -------------------------------------------------------------------------------------------
if (Use-Section 'QTR') {
foreach ($key in ($exp.Keys | Where-Object { $_ -like 'QTR|*|Quarterly Quota' })) {
    $p = $key.Split('|'); $asOf = $p[1]; $qs = [datetime]::ParseExact($p[2], 'yyyy-MM-dd', $inv); $qe = $qs.AddMonths(3).AddDays(-1)
    $q = "EVALUATE CALCULATETABLE ( ROW ( `"q`", [Quarterly Quota], `"s`", [Quarterly Quota-Eligible Sales], `"t`", [Quota Quarter Status], `"a`", [Quota Attainment %], `"n`", [Quota Quarter Notes] ), " +
         "TREATAS ( { $(DaxDate $asOf) }, 'Param_AsOfDate'[As Of Date] ), DATESBETWEEN ( 'Dim_Date'[Date], $(DaxDate $qs.ToString('yyyy-MM-dd')), $(DaxDate $qe.ToString('yyyy-MM-dd')) ) )"
    $r = (Invoke-Dax $q)[0]
    Test-Equal 'QTR' "$asOf|$($p[2]) quota" (Get-Exp "QTR|$asOf|$($p[2])|Quarterly Quota") $r['[q]']
    Test-Equal 'QTR' "$asOf|$($p[2]) sales" (Get-Exp "QTR|$asOf|$($p[2])|Quarterly Quota-Eligible Sales") $r['[s]']
    Test-Equal 'QTR' "$asOf|$($p[2]) status" (Get-Exp "QTR|$asOf|$($p[2])|Quota Quarter Status") $r['[t]']
    $complete = (Get-Exp "QTR|$asOf|$($p[2])|Quota Quarter Status") -eq 'Complete'
    Test-Equal 'QTR' "$asOf|$($p[2]) attainment" $(if ($complete) { [double](Get-Exp "QTR|$asOf|$($p[2])|Quarterly Quota-Eligible Sales") / [double](Get-Exp "QTR|$asOf|$($p[2])|Quarterly Quota") } else { $null }) $r['[a]']
    $displaced = $p[2] -in '2011-04-01', '2011-07-01'
    Test-Equal 'QTR' "$asOf|$($p[2]) basis note" 'True' ([string]([string]$r['[n]']).Contains('currency or revenue basis'))
}
foreach ($qs in '2011-04-01', '2011-07-01', '2011-10-01') {
    $x = [datetime]::ParseExact($qs, 'yyyy-MM-dd', $inv)
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"n`", [Quota Quarter Notes] ), DATESBETWEEN ( 'Dim_Date'[Date], $(DaxDate $qs), $(DaxDate $x.AddMonths(3).AddDays(-1).ToString('yyyy-MM-dd')) ) )")[0]
    Test-Equal 'QTR' "$qs displaced-posting note" $(if ($qs -ne '2011-10-01') { 'True' } else { 'False' }) ([string]([string]$r['[n]']).Contains('recorded in a different month'))
}
}

# ---- Guards ---------------------------------------------------------------------------------------------------
if (Use-Section 'GUARD') {
$guardCols = "`"q`", CALCULATE ( [Sales Quota], $(Ci 'CY') ), `"e`", CALCULATE ( [Quota-Eligible Sales], $(Ci 'CY') ), `"a`", CALCULATE ( [Quota Attainment %], $(Ci 'CY') ), " +
             "`"v`", CALCULATE ( [Quota Variance], $(Ci 'CY') ), `"c`", [Complete Quota Quarters], `"m`", [Quarters Meeting Quota], `"qq`", [Quarterly Quota], " +
             "`"ns`", CALCULATE ( [Net Sales], $(Ci 'CY') ), `"nt`", [Quota Notes]"
$guards = [ordered]@{
    'Product category Bikes'             = @("TREATAS ( { `"Bikes`" }, 'Dim_Product'[Category] )", $true)
    'Territory United States'            = @("TREATAS ( { `"United States`" }, 'Dim_SalesTerritory'[Sales Territory Country] )", $true)
    'Business Type Warehouse'            = @("TREATAS ( { `"Warehouse`" }, 'Dim_Customer'[Business Type] )", $true)
    'Customer Type Reseller'             = @("TREATAS ( { `"Reseller`" }, 'Dim_Customer'[Customer Type] )", $true)
    'Order Type first observed'          = @("TREATAS ( { `"First observed order`" }, 'Dim_Order'[Order Type] )", $true)
    'Snapshot status Current'            = @("TREATAS ( { `"Current`" }, 'Fact_ResellerSnapshot'[Account Status] )", $true)
    'Channel Internet'                   = @("TREATAS ( { `"Internet`" }, 'Dim_SalesChannel'[Sales Channel] )", $true)
    'Channel Reseller'                   = @("TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] )", $false)
    'Sales Group North American'         = @("TREATAS ( { `"North American`" }, 'Dim_Employee'[Sales Group] )", $false)
    'Employee role Sales Representative' = @("TREATAS ( { `"Sales Representative`" }, 'Dim_Employee'[Employee Role] )", $false)
    'Calendar year 2013 on Dim_Date'     = @("TREATAS ( { 2013 }, 'Dim_Date'[Calendar Year] )", $false)
}
foreach ($g in $guards.Keys) {
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $guardCols ), $($guards[$g][0]) )")[0]
    $blocked = $guards[$g][1]
    foreach ($c in 'q', 'e', 'a', 'v', 'c', 'm', 'qq') { Test-Equal 'GUARD' "$g [$c] blank=$blocked" ([string]$blocked) ([string]($null -eq $r["[$c]"])) }
    if ($g -ne 'Channel Internet') { Test-Equal 'GUARD' "$g Net Sales kept" 'True' ([string]($null -ne $r['[ns]'])) }
    if ($blocked) { Test-Equal 'GUARD' "$g note" 'True' ([string]([string]$r['[nt]']).StartsWith('Quota results are blank')) }
}
# a visual cross-highlight on a product is the same filter as a slicer; a filter on a Fact_Sales-related dimension column through a visual
$r = (Invoke-Dax "EVALUATE SUMMARIZECOLUMNS ( 'Dim_Product'[Category], `"q`", CALCULATE ( [Sales Quota], $(Ci 'CY') ), `"n`", CALCULATE ( [Net Sales], $(Ci 'CY') ) )")
Test-Equal 'GUARD' 'product axis rows: quota blank on every row' '0' (@($r | Where-Object { $null -ne $_['[q]'] }).Count)
$r = (Invoke-Dax "EVALUATE SUMMARIZECOLUMNS ( 'Dim_Employee'[Sales Group], 'Dim_Employee'[Employee Name], `"q`", CALCULATE ( [Sales Quota], $(Ci 'CY') ) )")
Test-Equal 'GUARD' 'employee axis rows: quota present for the quota holders of Q3 2013' (@($exp.Keys | Where-Object { $_ -like 'QUOTA|2013-11-30|Fiscal|YTD|Emp:*|CY|Sales Quota' -and $exp[$_] -ne '' }).Count) (@($r | Where-Object { $null -ne $_['[q]'] }).Count)
}

# ---- Flows ---------------------------------------------------------------------------------------------------
if (Use-Section 'FLOW') {
$flowKpis = 'Active Resellers', 'New Accounts', 'Returning Accounts', 'Reactivated Accounts'
foreach ($case in $cases) {
    $ctx = CaseContext $case
    $scopes = $exp.Keys | Where-Object { $_ -like "FLOW|$case|*|CY|Active Resellers" } | ForEach-Object { $_.Split('|')[4] }
    foreach ($scope in $scopes) {
        $cols = @(); $n = 0
        foreach ($k in $flowKpis) { foreach ($side in 'CY', 'PY') { $cols += "`"f$n`", CALCULATE ( [$k], $(Ci $side) )"; $n++ } }
        $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $ctx$(ScopeFilter $scope) )")[0]
        $n = 0; $v = @{}
        foreach ($k in $flowKpis) { foreach ($side in 'CY', 'PY') { $v["$side|$k"] = $r["[f$n]"]; Test-Equal 'FLOW' "$case|$scope|$side|$k" (Get-Exp "FLOW|$case|$scope|$side|$k") $r["[f$n]"]; $n++ } }
        foreach ($side in 'CY', 'PY') {
            if ($null -ne $v["$side|Active Resellers"]) { Test-Equal 'ADD' "$case|$scope|$side New + Returning = Active" $v["$side|Active Resellers"] ([double]$v["$side|New Accounts"] + [double]$v["$side|Returning Accounts"]) }
        }
    }
}
}

# ---- Accounts served and Net Sales per Account ---------------------------------------------------------------
if (Use-Section 'ACC') {
$case = '2013-11-30|Fiscal|YTD'; $ctx = CaseContext $case; $sumEmp = 0
foreach ($key in ($exp.Keys | Where-Object { $_ -like "ACC|$case|*|Active Resellers" })) {
    $scope = $key.Split('|')[4]
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"a`", CALCULATE ( [Active Resellers], $(Ci 'CY') ), `"p`", [Net Sales per Account CY], `"x`", CALCULATE ( [Net Sales per Account], $(Ci 'CY') ) ), $ctx$(ScopeFilter $scope) )")[0]
    Test-Equal 'ACC' "$scope Accounts Served" (Get-Exp $key) $r['[a]']
    Test-Equal 'ACC' "$scope Net Sales per Account CY" (Get-Exp "ACC|$case|$scope|Net Sales per Account CY") $r['[p]'] 0.00005
    Test-Equal 'ACC' "$scope Net Sales per Account under CY item = explicit CY" $r['[p]'] $r['[x]'] 0.00005
    if ($scope -like 'Emp:*' -and $null -ne $r['[a]']) { $sumEmp += [int]$r['[a]'] }
}
Test-Equal 'ACC' 'total Accounts Served is a distinct count (sum of employees is larger)' 'True' ([string]($sumEmp -gt [int](Get-Exp "ACC|$case|All|Active Resellers")))
$r = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( ROLLUPADDISSUBTOTAL ( 'Dim_Employee'[Employee Name], `"t`" ), `"a`", CALCULATE ( [Active Resellers], $(Ci 'CY') ) ), $ctx )"
Test-Equal 'ACC' 'matrix total row = distinct total' (Get-Exp "ACC|$case|All|Active Resellers") (@($r | Where-Object { $null -eq (Get-Col $_ 'Employee Name') })[0]['[a]'])
}

# ---- Bridge --------------------------------------------------------------------------------------------------
if (Use-Section 'BRIDGE') {
$classes = 'New', 'Lost Activity', 'Reactivated', 'Growing', 'Declining', 'Unchanged'
foreach ($case in $cases) {
    $ctx = CaseContext $case
    $scopes = $exp.Keys | Where-Object { $_ -like "BRIDGE|$case|*|Total|Value" } | ForEach-Object { $_.Split('|')[4] }
    foreach ($scope in $scopes) {
        $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Param_AccountBridge'[Bridge Step] ), `"v`", [Account Bridge Value], `"n`", [Account Bridge Accounts] ), $ctx$(ScopeFilter $scope) )"
        $tot = (Invoke-Dax ("EVALUATE CALCULATETABLE ( ROW ( `"v`", [Account Bridge Value], `"n`", [Account Bridge Accounts], `"var`", CALCULATE ( [Net Sales], $(Ci 'Var'), 'Dim_Customer'[Customer Type] = `"Reseller`" ), " +
                 "`"cls`", CALCULATE ( [Account Bridge Value], 'Param_AccountBridge'[Class Code] <> 0 ), `"nt`", [Account Bridge Notes] ), $ctx$(ScopeFilter $scope) )"))[0]
        $sum = 0.0
        foreach ($cl in $classes) {
            $row = $rows | Where-Object { (Get-Col $_ 'Bridge Step') -eq $cl } | Select-Object -First 1
            Test-Equal 'BRIDGE' "$case|$scope|$cl accounts" (Get-Exp "BRIDGE|$case|$scope|$cl|Accounts") $row['[n]']
            Test-Equal 'BRIDGE' "$case|$scope|$cl value" (Get-Exp "BRIDGE|$case|$scope|$cl|Value") $row['[v]']
            if ($null -ne $row['[v]']) { $sum += [double]$row['[v]'] }
        }
        $py = ($rows | Where-Object { (Get-Col $_ 'Bridge Step') -eq 'Prior Year' })[0]
        Test-Equal 'BRIDGE' "$case|$scope Prior Year" (Get-Exp "BRIDGE|$case|$scope|Prior Year|Value") $py['[v]']
        Test-Equal 'BRIDGE' "$case|$scope total = CY" (Get-Exp "BRIDGE|$case|$scope|Total|Value") $tot['[v]']
        Test-Equal 'BRIDGE' "$case|$scope total accounts" (Get-Exp "BRIDGE|$case|$scope|Total|Accounts") $tot['[n]']
        Test-Equal 'RECON' "$case|$scope classes = oracle Net Sales variance" (Get-Exp "BRIDGE|$case|$scope|NetSalesVariance") $sum
        Test-Equal 'RECON' "$case|$scope classes (no step filter) = model Net Sales Var" $tot['[var]'] $tot['[cls]']
        if ($exp.Contains("MOVE|$case|$scope|LostElsewhere")) {
            $nt = [string]$tot['[nt]']
            $lost = if ($nt -match '(\d+) Lost Activity account') { $Matches[1] } else { '0' }
            $moved = if ($nt -match '(\d+) account\(s\) ordered only through another') { $Matches[1] } else { '0' }
            Test-Equal 'MOVE' "$case|$scope lost elsewhere" (Get-Exp "MOVE|$case|$scope|LostElsewhere") $lost
            Test-Equal 'MOVE' "$case|$scope moved in" (Get-Exp "MOVE|$case|$scope|MovedIn") $moved
            Test-Equal 'MOVE' "$case|$scope representative note shown" 'True' ([string]$nt.Contains('Representative filter'))
        }
    }
}
$r = (Invoke-Dax "EVALUATE ROW ( `"nt`", [Account Bridge Notes] )")[0]
Test-Equal 'MOVE' 'no representative note without an employee filter' 'False' ([string]([string]$r['[nt]']).Contains('Representative filter'))
}

# ---- Snapshot -----------------------------------------------------------------------------------------------
if (Use-Section 'SNAP') {
$snapKpis = 'Observed Accounts', 'At-Risk Accounts', 'Declining Accounts', 'Account Net Sales T12M', 'Account Gross Profit T12M'
foreach ($key in ($exp.Keys | Where-Object { $_ -like 'SNAP|*|Observed Accounts' })) {
    $p = $key.Split('|'); $d = $p[1]; $scope = $p[2]
    $cols = @(); $i = 0; foreach ($k in $snapKpis) { $cols += "`"s$i`", [$k]"; $i++ }
    $cols += "`"ye`", [At-Risk Accounts Year Earlier]"
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), TREATAS ( { $(DaxDate $d) }, 'Param_AsOfDate'[As Of Date] )$(ScopeFilter $scope) )")[0]
    $i = 0; foreach ($k in $snapKpis) { Test-Equal 'SNAP' "$d|$scope|$k" (Get-Exp "SNAP|$d|$scope|$k") $r["[s$i]"]; $i++ }
    if ($exp.Contains("SNAP|$d|$scope|At-Risk Accounts Year Earlier")) { Test-Equal 'SNAP' "$d|$scope|At-Risk Year Earlier" (Get-Exp "SNAP|$d|$scope|At-Risk Accounts Year Earlier") $r['[ye]'] }
    foreach ($col in 'Account Status', 'Account Trend', 'Value Tier') {
        $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Fact_ResellerSnapshot'[$col] ), `"n`", [Observed Accounts], `"s`", [Account Net Sales T12M], `"sh`", [Account Net Sales T12M Share %] ), TREATAS ( { $(DaxDate $d) }, 'Param_AsOfDate'[As Of Date] )$(ScopeFilter $scope) )"
        $expected = @($exp.Keys | Where-Object { $_ -like "SNAPCAT|$d|$scope|$col|*" })
        if ($expected.Count -eq 0) { continue }
        foreach ($ek in $expected) {
            $label = $ek.Split('|')[4]
            $row = $rows | Where-Object { (Get-Col $_ $col) -eq $label } | Select-Object -First 1
            Test-Equal 'SNAPCAT' "$d|$scope|$col|$label" $exp[$ek] $(if ($row) { $row['[n]'] } else { $null })
            if ($col -eq 'Value Tier') { Test-Equal 'SNAPCAT' "$d|$scope|tier sales $label" (Get-Exp "SNAPTIER|$d|$scope|$label") $(if ($row) { $row['[s]'] } else { $null }) }
        }
        Test-Equal 'SNAPCAT' "$d|$scope|$col categories with accounts" $expected.Count (@($rows | Where-Object { $null -ne $_['[n]'] }).Count)
        if ($col -eq 'Value Tier') { Test-Equal 'SNAPCAT' "$d|$scope tier shares sum to 1" 1 (($rows | ForEach-Object { [double](0 + $_['[sh]']) } | Measure-Object -Sum).Sum) }
    }
}
# Snapshot isolation: reporting period, calendar, Dim_Date, calculation items and employee-owner sum
$base = "TREATAS ( { DATE ( 2013, 11, 30 ) }, 'Param_AsOfDate'[As Of Date] )"
$iso = [ordered]@{ 'MTD' = ", TREATAS ( { `"MTD`" }, 'Param_ReportingPeriod'[Reporting Period] )"; 'Calendar' = ", TREATAS ( { `"Calendar`" }, 'Param_CalendarType'[Calendar Type] )";
    'Dim_Date 2011' = ", TREATAS ( { 2011 }, 'Dim_Date'[Calendar Year] )"; 'CY item' = ", $(Ci 'CY')"; 'PY item' = ", $(Ci 'PY')"; 'Var item' = ", $(Ci 'Var')" }
foreach ($k in $iso.Keys) {
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"o`", [Observed Accounts], `"r`", [At-Risk Accounts], `"s`", [Account Net Sales T12M] ), $base$($iso[$k]) )")[0]
    Test-Equal 'ISO' "$k Observed" (Get-Exp 'SNAP|2013-11-30|All|Observed Accounts') $r['[o]']
    Test-Equal 'ISO' "$k At-Risk" (Get-Exp 'SNAP|2013-11-30|All|At-Risk Accounts') $r['[r]']
    Test-Equal 'ISO' "$k T12M" (Get-Exp 'SNAP|2013-11-30|All|Account Net Sales T12M') $r['[s]']
}
$rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Dim_Employee'[Employee Key], `"o`", [Observed Accounts] ), $base )"
Test-Equal 'ISO' 'observed owners sum to all observed accounts (one owner per account)' (Get-Exp 'SNAP|2013-11-30|All|Observed Accounts') (($rows | ForEach-Object { [double]$_['[o]'] } | Measure-Object -Sum).Sum)
$r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"d`", [Reseller Snapshot Date], `"o`", [Observed Accounts], `"c`", [Reseller Snapshot Context] ), TREATAS ( { DATE ( 2013, 11, 15 ) }, 'Param_AsOfDate'[As Of Date] ) )")[0]
Test-Equal 'ISO' 'non-month-end As Of: no snapshot' $null $r['[o]']
Test-Equal 'ISO' 'non-month-end As Of: context text' 'True' ([string]([string]$r['[c]']).StartsWith('No reseller snapshot for 2013-11-15'))
}

# ---- Warnings and core regression ----------------------------------------------------------------------------
if (Use-Section 'WARN') {
$r = (Invoke-Dax ("EVALUATE CALCULATETABLE ( ROW ( " +
    (( 'Sales Quota', 'Quota-Eligible Sales', 'Quota Attainment %', 'Quota Variance', 'New Accounts', 'Net Sales' | ForEach-Object -Begin { $j = 0 } -Process { "`"w$j`", CALCULATE ( [$_], $(Ci 'Comparison Message') )"; $j++ }) -join ', ') +
    " ), TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] ) )"))[0]
$expectBasis = @{ 0 = 'True'; 1 = 'False'; 2 = 'True'; 3 = 'True'; 4 = 'False'; 5 = 'False' }
foreach ($j in 0..5) { Test-Equal 'WARN' "quota basis warning on metric $j" $expectBasis[$j] ([string]([string]$r["[w$j]"]).Contains('currency or revenue basis')) }
Test-Equal 'WARN' 'first observed warning on New Accounts' 'True' ([string]([string]$r['[w4]']).Contains('first recorded order'))
$r = (Invoke-Dax ("EVALUATE ROW ( `"ns`", CALCULATE ( [Net Sales], 'Dim_Customer'[Customer Type] = `"Reseller`" ), `"lines`", CALCULATE ( COUNTROWS ( 'Fact_Sales' ), 'Dim_SalesChannel'[Sales Channel] = `"Reseller`" ), " +
    "`"noemp`", COUNTROWS ( FILTER ( 'Fact_Sales', ISBLANK ( RELATED ( 'Dim_Employee'[Employee Name] ) ) ) ), `"internet`", CALCULATE ( COUNTROWS ( 'Fact_Sales' ), 'Dim_Employee'[Employee Key] = -1 ), " +
    "`"il`", CALCULATE ( COUNTROWS ( 'Fact_Sales' ), 'Dim_SalesChannel'[Sales Channel] = `"Internet`" ), `"qr`", COUNTROWS ( 'Fact_SalesQuota' ), `"qs`", SUM ( 'Fact_SalesQuota'[Sales Amount Quota] ), `"sr`", COUNTROWS ( 'Fact_ResellerSnapshot' ) )"))[0]
Test-Equal 'CORE' 'reseller Net Sales to cutoff' (Get-Exp 'CORE|Reseller Net Sales to cutoff') $r['[ns]']
Test-Equal 'CORE' 'reseller lines' (Get-Exp 'CORE|Reseller order lines to cutoff') $r['[lines]']
Test-Equal 'CORE' 'Fact_Sales rows without an employee row' '' $r['[noemp]']
Test-Equal 'CORE' 'Internet lines on employee -1' $r['[il]'] $r['[internet]']
Test-Equal 'CORE' 'quota rows / total' '163/95714000' "$($r['[qr]'])/$([Convert]::ToString([decimal]$r['[qs]'], $inv).TrimEnd('0').TrimEnd('.'))"
Test-Equal 'CORE' 'reseller snapshot rows' 14083 $r['[sr]']
}

$conn.Close(); $sw.Stop()

# ---- Report ---------------------------------------------------------------------------------------------------
Write-Log "Reseller model checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | $([int]$sw.Elapsed.TotalSeconds) s | oracle values: $($exp.Count)"
$okAll = 0; $badAll = 0
foreach ($g in $res.Keys) { Write-Log ("{0,-7} match {1,4}  mismatch {2}" -f $g, $res[$g].ok, $res[$g].bad); $okAll += $res[$g].ok; $badAll += $res[$g].bad }
$fails | Select-Object -First 60 | ForEach-Object { Write-Log "  $_" }
foreach ($s in $slow) { Write-Log "  SLOW $s" }
foreach ($s in $queryErrors) { Write-Log "  QUERY ERROR $s" }
if ($queryErrors.Count -gt 0) { $badAll += $queryErrors.Count }
Write-Log ("TOTAL   match $okAll  mismatch $badAll")
Write-Log ("OVERALL: " + $(if ($badAll -eq 0 -and $okAll -gt 0) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
Write-RunProgress "RUN END match $okAll mismatch $badAll | $([int]$sw.Elapsed.TotalSeconds) s"
