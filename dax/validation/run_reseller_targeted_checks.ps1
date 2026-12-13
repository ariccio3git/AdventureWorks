<#
  run_reseller_targeted_checks.ps1   (Step 29.3: targeted validation of the Reseller & Sales Force model)
  READ ONLY. About 40 grouped DAX queries against the open model, compared with the independent oracles
  sql/validation/112_reseller_model_oracle.sql (reseller) and 101_customer_model_oracle.sql (customer smoke), which read
  only the original warehouse tables. Replaces the full run_reseller_model_checks.ps1 sweep (381 queries) for Step 29.3.
    T0 SMOKE   engine responds; the client-side watchdog cancels a deliberately long query near -QueryTimeout
    T1 QUOTA   quota KPIs CY/PY, complete quarters, quarters meeting quota: all scope (8 cases), each sales group
               (8 cases), each employee (2 cases)
    T2 FLOW    active, new, returning, reactivated accounts CY/PY by employee and sales group (2 cases); Accounts Served
               and Net Sales per Account by employee and group; distinct total in a matrix
    T3 GUARD   one context per unsupported dimension blanks quota (Net Sales kept); supported contexts keep quota;
               product x business type visual axis
    T4 BRIDGE  classes, Prior Year, total, reconciliation to Net Sales variance and representative-move notes:
               employee 283, United States, Warehouse (default case) and employee 283 at 2012-12-31 Fiscal YTD
    T5 SNAP    totals, status and tier counts, tier sales and shares at 2013-11-30 and 2012-11-30; observed owners;
               fixed tier membership under business type, country and owner filters
    T6 ISO     snapshot results identical for every reporting period and calendar type, calculation items, Dim_Date
    T7 CORE    core sales (Net Sales, Gross Profit, Orders, Units Sold) CY/PY by channel; Customer Analytics flows,
               snapshot and decile smoke tests
  Progress: one line per query start/end/error and per mismatch, appended to -ProgressFile as it happens.
  Usage (PowerShell 5.1, Desktop open on Executive Overview.pbip):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_reseller_targeted_checks.ps1 -Port <port> -OutFile <file>
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$SqlServer = 'localhost',
    [string]$OutFile,
    [int]$QueryTimeout = 60,
    [string[]]$Sections = @('T0', 'T1', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'),
    [string]$ProgressFile
)
$ErrorActionPreference = 'Stop'
$Sections = @($Sections | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })   # -File passes "T1,T2" as one string
if (-not $ProgressFile) { $ProgressFile = if ($OutFile) { "$OutFile.progress.txt" } else { Join-Path $env:TEMP 'reseller_targeted.progress.txt' } }
function Write-RunProgress([string]$line) { Add-Content -Path $ProgressFile -Value "$((Get-Date).ToString('HH:mm:ss')) $line" -Encoding UTF8 }
trap { Write-Host "ERROR at line $($_.InvocationInfo.ScriptLineNumber): $_"; Write-RunProgress "SCRIPT ERROR line $($_.InvocationInfo.ScriptLineNumber): $_"; break }
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

function Read-Oracle([string]$file) {
    $tmp = [IO.Path]::GetTempFileName()
    & sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo $file) -o $tmp
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE) for $file; see $tmp" }
    $d = @{}; foreach ($line in Get-Content $tmp -Encoding UTF8) { $i = $line.LastIndexOf('|'); if ($i -gt 0) { $d[$line.Substring(0, $i)] = $line.Substring($i + 1) } }
    return $d
}
Write-RunProgress "RUN START port $Port | sections $($Sections -join ',') | timeout $QueryTimeout s"
$exp = Read-Oracle 'sql\validation\112_reseller_model_oracle.sql'
$cexp = Read-Oracle 'sql\validation\101_customer_model_oracle.sql'
Write-RunProgress "ORACLES loaded: reseller $($exp.Count), customer $($cexp.Count) values"

$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
$adomd = Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'
[void][Reflection.Assembly]::LoadFrom($adomd)
# Watchdog: cancels the running command from a timer thread when the server ignores CommandTimeout
Add-Type -ReferencedAssemblies $adomd, 'System.Data' -TypeDefinition @"
public static class DaxWatchdog {
    public static System.Threading.Timer Arm(Microsoft.AnalysisServices.AdomdClient.AdomdCommand c, int ms) {
        return new System.Threading.Timer(delegate(object s) { try { c.Cancel(); } catch { } }, null, ms, System.Threading.Timeout.Infinite);
    }
}
"@
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port;Timeout=$QueryTimeout")
$conn.Open()
$script:section = 'INIT'; $script:qn = 0
$perf = New-Object System.Collections.Generic.List[string]; $queryErrors = New-Object System.Collections.Generic.List[string]
function Invoke-Dax([string]$q, [string]$label, [int]$Timeout = $QueryTimeout, [switch]$ExpectCancel) {
    $script:qn++; $qid = $script:qn
    $rows = New-Object System.Collections.Generic.List[object]
    Write-RunProgress ("Q{0} {1} START {2}" -f $qid, $script:section, $label)
    $t = [Diagnostics.Stopwatch]::StartNew(); $dog = $null; $err = $null
    try {
        $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = $Timeout; $cmd.CommandText = $q
        $dog = [DaxWatchdog]::Arm($cmd, $Timeout * 1000)
        $rd = $cmd.ExecuteReader()
        while ($rd.Read()) { $r = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $x = $rd.GetValue($i); $r[$rd.GetName($i)] = if ($x -is [DBNull]) { $null } else { $x } }; $rows.Add($r) }
        $rd.Close()
    } catch { $err = $_.Exception.Message.Split([char]10)[0] }
    finally { if ($dog) { $dog.Dispose() } }
    $s = $t.Elapsed.TotalSeconds
    $perf.Add(("{0,6:N1} s  Q{1} {2} {3}" -f $s, $qid, $script:section, $label))
    if ($err) {
        Write-RunProgress ("Q{0} {1} ERROR {2:N1} s: {3}" -f $qid, $script:section, $s, $err)
        if (-not $ExpectCancel) { $queryErrors.Add("Q$qid $label after $([int]$s) s: $err") }
        $rows.Add(@{ '__error' = $err; '__seconds' = $s })
    } else { Write-RunProgress ("Q{0} {1} END {2:N1} s, {3} row(s)" -f $qid, $script:section, $s, $rows.Count) }
    return , $rows
}
function Format-Value($v) { if ($null -eq $v) { return '' }; if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd', $inv) }; return [Convert]::ToString($v, $inv) }
function DaxText([string]$s) { '"' + $s.Replace('"', '""') + '"' }

$res = [ordered]@{}; $fails = New-Object System.Collections.Generic.List[string]
function Test-Equal([string]$group, [string]$key, $expected, $actual, [double]$Tolerance = 1e-6) {
    if (-not $res.Contains($group)) { $res[$group] = @{ ok = 0; bad = 0 } }
    $e = Format-Value $expected; $a = Format-Value $actual; $ok = $false
    if ($e -eq '' -or $a -eq '') { $ok = ($e -eq $a) }
    else {
        $de = 0.0; $da = 0.0
        if ([double]::TryParse($e, [Globalization.NumberStyles]::Float, $inv, [ref]$de) -and [double]::TryParse($a, [Globalization.NumberStyles]::Float, $inv, [ref]$da)) {
            $ok = [math]::Abs($de - $da) -le [math]::Max($Tolerance, 1e-9 * [math]::Abs($de))
        } else { $ok = ($e -ceq $a) }
    }
    if ($ok) { $res[$group].ok++ } else { $res[$group].bad++; $fails.Add("$group $key expected [$e] actual [$a]"); Write-RunProgress "MISMATCH $group $key expected [$e] actual [$a]" }
}
function Get-Exp([string]$k) { if (-not $exp.Contains($k)) { throw "Oracle has no key $k" }; return $exp[$k] }
function Get-ExpOrBlank([string]$k) { if ($exp.Contains($k)) { return $exp[$k] }; return '' }
function Get-Col($row, [string]$name) { foreach ($k in $row.Keys) { if ($k -like "*$name]") { return $row[$k] } }; return $null }
function Ci([string]$item) { "'Calc_Comparison'[Comparison] = `"$item`"" }
function CaseTable([string[]]$keys) {
    $rows = foreach ($k in $keys) { $d, $c, $p = $k.Split('|'); "{ `"$k`", `"$d`", `"$c`", `"$p`" }" }
    "DATATABLE ( `"CaseKey`", STRING, `"AsOf`", DATETIME, `"Cal`", STRING, `"Per`", STRING, { $($rows -join ', ') } )"
}
$caseFilter = "TREATAS ( { [AsOf] }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { [Cal] }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { [Per] }, 'Param_ReportingPeriod'[Reporting Period] )"
function CaseContext([string]$case) {
    $d, $cal, $per = $case.Split('|'); $x = [datetime]::ParseExact($d, 'yyyy-MM-dd', $inv)
    "TREATAS ( { DATE ( $($x.Year), $($x.Month), $($x.Day) ) }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"$cal`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"$per`" }, 'Param_ReportingPeriod'[Reporting Period] )"
}
function Use-Section([string]$name) { $on = $Sections -contains $name; if ($on) { $script:section = $name; Write-RunProgress "SECTION $name" }; return $on }
$sw = [Diagnostics.Stopwatch]::StartNew()
$allCases = $exp.Keys | Where-Object { $_ -like 'WIN|*|CY|Start' } | ForEach-Object { $p = $_.Split('|'); "$($p[1])|$($p[2])|$($p[3])" } | Sort-Object -Unique
$empCases = '2013-11-30|Fiscal|YTD', '2012-03-31|Calendar|R12M'
$default = '2013-11-30|Fiscal|YTD'

# ---- T0 smoke and watchdog -------------------------------------------------------------------------
if (Use-Section 'T0') {
    $r = (Invoke-Dax "EVALUATE ROW ( `"x`", 1 )" 'engine responds')[0]
    Test-Equal 'SMOKE' 'engine responds' 1 $r['[x]']
    $heavy = "EVALUATE ROW ( `"x`", SUMX ( SELECTCOLUMNS ( GENERATESERIES ( 1, 20000 ), `"a`", [Value] ), SUMX ( GENERATESERIES ( 1, 20000 ), MOD ( [a] + [Value], 7 ) ) ) )"
    $r = (Invoke-Dax $heavy 'watchdog: 400M-step formula-engine loop, timeout 5 s' -Timeout 5 -ExpectCancel)[0]
    Test-Equal 'SMOKE' 'long query cancelled with an error' 'True' ([string]($r.ContainsKey('__error')))
    Test-Equal 'SMOKE' 'cancelled within 20 s of a 5 s limit' 'True' ([string]($r.ContainsKey('__seconds') -and $r['__seconds'] -lt 20))
    $r = (Invoke-Dax "EVALUATE ROW ( `"x`", 1 )" 'engine responds after cancel')[0]
    Test-Equal 'SMOKE' 'engine responds after cancel' 1 $r['[x]']
    $rows = Invoke-Dax "SELECT [COMMAND_TEXT], [COMMAND_ELAPSED_TIME_MS] FROM `$SYSTEM.DISCOVER_COMMANDS" 'no orphaned server command'
    Test-Equal 'SMOKE' 'cancelled loop no longer running on the server' 0 (@($rows | Where-Object { ([string]$_['COMMAND_TEXT']).Contains('GENERATESERIES ( 1, 20000 )') }).Count)
}

# ---- T1 quota ----------------------------------------------------------------------------------------
$quotaKpis = 'Sales Quota', 'Quota-Eligible Sales', 'Quota Attainment %', 'Quota Variance'
$quotaCols = @(); $n = 0
foreach ($k in $quotaKpis) { foreach ($side in 'CY', 'PY') { $quotaCols += "`"q$n`", CALCULATE ( [$k], $(Ci $side) )"; $n++ } }
$quotaCols += "`"cq`", [Complete Quota Quarters]", "`"mq`", [Quarters Meeting Quota]"
$quotaCols = $quotaCols -join ', '
function Test-QuotaRow($row, [string]$case, [string]$scope) {
    $n = 0
    foreach ($k in $quotaKpis) { foreach ($side in 'CY', 'PY') { Test-Equal 'QUOTA' "$case|$scope|$side|$k" (Get-ExpOrBlank "QUOTA|$case|$scope|$side|$k") $row["[q$n]"]; $n++ } }
    Test-Equal 'QUOTA' "$case|$scope|Complete Quota Quarters" (Get-ExpOrBlank "QUOTA|$case|$scope|CY|Complete Quota Quarters") $row['[cq]']
    Test-Equal 'QUOTA' "$case|$scope|Quarters Meeting Quota" (Get-ExpOrBlank "QUOTA|$case|$scope|CY|Quarters Meeting Quota") $row['[mq]']
}
if (Use-Section 'T1') {
    $rows = Invoke-Dax "EVALUATE GENERATE ( $(CaseTable $allCases), CALCULATETABLE ( ROW ( $quotaCols ), $caseFilter ) )" 'quota, all employees, 8 cases'
    foreach ($case in $allCases) { $row = $rows | Where-Object { $_['[CaseKey]'] -eq $case } | Select-Object -First 1; if (-not $row) { $row = @{} }; Test-QuotaRow $row $case 'All' }
    foreach ($half in @(@($allCases[0..3]), @($allCases[4..7]))) {
        $rows = Invoke-Dax "EVALUATE GENERATE ( $(CaseTable $half), CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Dim_Employee'[Sales Group] ), $quotaCols ), $caseFilter ) )" "quota by sales group, $($half.Count) cases"
        foreach ($case in $half) { foreach ($g in 'European', 'North American', 'Pacific') {
            $row = $rows | Where-Object { $_['[CaseKey]'] -eq $case -and (Get-Col $_ 'Sales Group') -eq $g } | Select-Object -First 1; if (-not $row) { $row = @{} }
            Test-QuotaRow $row $case "Group:$g" } }
    }
    foreach ($case in $empCases) {
        $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Dim_Employee'[Employee Key] ), $quotaCols ), $(CaseContext $case) )" "quota by employee, $case"
        $keys = @($exp.Keys | Where-Object { $_ -like "QUOTA|$case|Emp:*|CY|Sales Quota" } | ForEach-Object { $_.Split('|')[4] })
        foreach ($scope in $keys) { $ek = [int]$scope.Substring(4); $row = $rows | Where-Object { (Get-Col $_ 'Employee Key') -eq $ek } | Select-Object -First 1; if (-not $row) { $row = @{} }; Test-QuotaRow $row $case $scope }
        $extra = @($rows | Where-Object { "Emp:$(Get-Col $_ 'Employee Key')" -notin $keys -and ($null -ne $_['[q0]'] -or $null -ne $_['[q2]']) })
        Test-Equal 'QUOTA' "$case employees outside the quota population have no quota" 0 $extra.Count
    }
}

# ---- T2 flows and accounts served ------------------------------------------------------------------
$flowKpis = 'Active Resellers', 'New Accounts', 'Returning Accounts', 'Reactivated Accounts'
$flowCols = @(); $n = 0
foreach ($k in $flowKpis) { foreach ($side in 'CY', 'PY') { $flowCols += "`"f$n`", CALCULATE ( [$k], $(Ci $side) )"; $n++ } }
$flowCols = ($flowCols + "`"p`", [Net Sales per Account CY]") -join ', '
if (Use-Section 'T2') {
    foreach ($dim in @(@('Employee Key', 'Emp'), @('Sales Group', 'Group'))) {
        $rows = Invoke-Dax "EVALUATE GENERATE ( $(CaseTable $empCases), CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Dim_Employee'[$($dim[0])] ), $flowCols ), $caseFilter ) )" "flows by $($dim[0]), 2 cases"
        foreach ($case in $empCases) {
            $scopes = @($exp.Keys | Where-Object { $_ -like "QUOTA|$case|$($dim[1]):*|CY|Sales Quota" } | ForEach-Object { $_.Split('|')[4] })
            foreach ($scope in $scopes) {
                $val = $scope.Substring($scope.IndexOf(':') + 1)
                $row = $rows | Where-Object { $_['[CaseKey]'] -eq $case -and [string](Get-Col $_ $dim[0]) -eq $val } | Select-Object -First 1; if (-not $row) { $row = @{} }
                $n = 0; foreach ($k in $flowKpis) { foreach ($side in 'CY', 'PY') { Test-Equal 'FLOW' "$case|$scope|$side|$k" (Get-ExpOrBlank "FLOWX|$case|$scope|$side|$k") $row["[f$n]"]; $n++ } }
                foreach ($j in 0, 1) { if ($null -ne $row["[f$j]"]) { Test-Equal 'FLOW' "$case|$scope|side $j New + Returning = Active" $row["[f$j]"] ([double]$row["[f$(2 + $j)]"] + [double]$row["[f$(4 + $j)]"]) } }
                if ($case -eq $default) {
                    Test-Equal 'ACC' "$scope Accounts Served" (Get-Exp "ACC|$case|$scope|Active Resellers") $row['[f0]']
                    Test-Equal 'ACC' "$scope Net Sales per Account CY" (Get-Exp "ACC|$case|$scope|Net Sales per Account CY") $row['[p]'] 0.0001   # Currency result: 4 decimals
                }
            }
        }
    }
    $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( ROLLUPADDISSUBTOTAL ( 'Dim_Employee'[Employee Name], `"t`" ), `"a`", CALCULATE ( [Active Resellers], $(Ci 'CY') ) ), $(CaseContext $default) )" 'Accounts Served matrix with total'
    $total = @($rows | Where-Object { $_['[t]'] -eq $true })[0]
    $sumEmp = ($rows | Where-Object { $_['[t]'] -ne $true } | ForEach-Object { [double](0 + $_['[a]']) } | Measure-Object -Sum).Sum
    Test-Equal 'ACC' 'matrix total = distinct accounts' (Get-Exp "ACC|$default|All|Active Resellers") $(if ($total) { $total['[a]'] } else { $null })
    Test-Equal 'ACC' 'sum of employee rows exceeds the distinct total' 'True' ([string]($sumEmp -gt [double](Get-Exp "ACC|$default|All|Active Resellers")))
}

# ---- T3 guards -------------------------------------------------------------------------------------
if (Use-Section 'T3') {
    $guardCols = "`"q`", CALCULATE ( [Sales Quota], $(Ci 'CY') ), `"e`", CALCULATE ( [Quota-Eligible Sales], $(Ci 'CY') ), `"a`", CALCULATE ( [Quota Attainment %], $(Ci 'CY') ), " +
                 "`"v`", CALCULATE ( [Quota Variance], $(Ci 'CY') ), `"c`", [Complete Quota Quarters], `"m`", [Quarters Meeting Quota], `"qq`", [Quarterly Quota], " +
                 "`"ns`", CALCULATE ( [Net Sales], $(Ci 'CY') ), `"nt`", [Quota Notes]"
    $guards = [ordered]@{
        'Product: Category Bikes'           = @("TREATAS ( { `"Bikes`" }, 'Dim_Product'[Category] )", $true)
        'Territory: United States'          = @("TREATAS ( { `"United States`" }, 'Dim_SalesTerritory'[Sales Territory Country] )", $true)
        'Reseller: Business Type Warehouse' = @("TREATAS ( { `"Warehouse`" }, 'Dim_Customer'[Business Type] )", $true)
        'Order: first observed order'       = @("TREATAS ( { `"First observed order`" }, 'Dim_Order'[Order Type] )", $true)
        'Snapshot: Account Status Current'  = @("TREATAS ( { `"Current`" }, 'Fact_ResellerSnapshot'[Account Status] )", $true)
        'Channel: Internet'                 = @("TREATAS ( { `"Internet`" }, 'Dim_SalesChannel'[Sales Channel] )", $true)
        'Channel: Reseller (supported)'     = @("TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] )", $false)
        'Sales Group: North American (supported)' = @("TREATAS ( { `"North American`" }, 'Dim_Employee'[Sales Group] )", $false)
    }
    foreach ($g in $guards.Keys) {
        $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $guardCols ), $(CaseContext $default), $($guards[$g][0]) )" "guard $g")[0]
        $blocked = $guards[$g][1]
        foreach ($c in 'q', 'e', 'a', 'v', 'c', 'm', 'qq') { Test-Equal 'GUARD' "$g [$c] blank=$blocked" ([string]$blocked) ([string]($null -eq $r["[$c]"])) }
        if ($g -ne 'Channel: Internet') { Test-Equal 'GUARD' "$g Net Sales kept" 'True' ([string]($null -ne $r['[ns]'])) }
        if ($blocked) { Test-Equal 'GUARD' "$g note" 'True' ([string]([string]$r['[nt]']).StartsWith('Quota results are blank')) }
        if ($g -like 'Sales Group*') { Test-Equal 'GUARD' "$g quota = oracle" (Get-Exp "QUOTA|$default|Group:North American|CY|Sales Quota") $r['[q]'] }
        if ($g -like 'Channel: Reseller*') { Test-Equal 'GUARD' "$g quota = oracle" (Get-Exp "QUOTA|$default|All|CY|Sales Quota") $r['[q]'] }
    }
    $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Dim_Product'[Category], 'Dim_Customer'[Business Type], `"q`", CALCULATE ( [Sales Quota], $(Ci 'CY') ), `"n`", CALCULATE ( [Net Sales], $(Ci 'CY') ) ), $(CaseContext $default) )" 'visual axis product x business type'
    Test-Equal 'GUARD' 'visual axis rows returned' 'True' ([string]($rows.Count -gt 3))
    Test-Equal 'GUARD' 'visual axis: quota blank on every row' 0 (@($rows | Where-Object { $null -ne $_['[q]'] }).Count)
}

# ---- T4 bridge ---------------------------------------------------------------------------------------
$classes = 'New', 'Lost Activity', 'Reactivated', 'Growing', 'Declining', 'Unchanged'
if (Use-Section 'T4') {
    $bridgeRuns = @(
        @($default, 'Emp:283', "TREATAS ( { 283 }, 'Dim_Employee'[Employee Key] )"),
        @($default, 'Country:United States', "TREATAS ( { `"United States`" }, 'Dim_SalesTerritory'[Sales Territory Country] )"),
        @($default, 'Bt:Warehouse', "TREATAS ( { `"Warehouse`" }, 'Dim_Customer'[Business Type] )"),
        @('2012-12-31|Fiscal|YTD', 'Emp:283', "TREATAS ( { 283 }, 'Dim_Employee'[Employee Key] )"))
    foreach ($b in $bridgeRuns) {
        $case, $scope, $flt = $b
        $q = "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Param_AccountBridge'[Bridge Step] ), `"v`", [Account Bridge Value], `"n`", [Account Bridge Accounts], " +
             "`"tv`", CALCULATE ( [Account Bridge Value], REMOVEFILTERS ( 'Param_AccountBridge' ) ), `"tn`", CALCULATE ( [Account Bridge Accounts], REMOVEFILTERS ( 'Param_AccountBridge' ) ), " +
             "`"cls`", CALCULATE ( [Account Bridge Value], REMOVEFILTERS ( 'Param_AccountBridge' ), 'Param_AccountBridge'[Class Code] <> 0 ), " +
             "`"var`", CALCULATE ( [Net Sales], $(Ci 'Var'), 'Dim_Customer'[Customer Type] = `"Reseller`" ), `"nt`", CALCULATE ( [Account Bridge Notes], REMOVEFILTERS ( 'Param_AccountBridge' ) ) ), " +
             "$(CaseContext $case), $flt )"
        $rows = Invoke-Dax $q "bridge $case $scope"
        $sum = 0.0
        foreach ($cl in $classes) {
            $row = $rows | Where-Object { (Get-Col $_ 'Bridge Step') -eq $cl } | Select-Object -First 1; if (-not $row) { $row = @{} }
            Test-Equal 'BRIDGE' "$case|$scope|$cl accounts" (Get-Exp "BRIDGE|$case|$scope|$cl|Accounts") $row['[n]']
            Test-Equal 'BRIDGE' "$case|$scope|$cl value" (Get-Exp "BRIDGE|$case|$scope|$cl|Value") $row['[v]']
            if ($null -ne $row['[v]']) { $sum += [double]$row['[v]'] }
        }
        $py = $rows | Where-Object { (Get-Col $_ 'Bridge Step') -eq 'Prior Year' } | Select-Object -First 1; if (-not $py) { $py = @{} }
        $any = $rows | Select-Object -First 1
        Test-Equal 'BRIDGE' "$case|$scope Prior Year" (Get-Exp "BRIDGE|$case|$scope|Prior Year|Value") $py['[v]']
        Test-Equal 'BRIDGE' "$case|$scope total = CY" (Get-Exp "BRIDGE|$case|$scope|Total|Value") $any['[tv]']
        Test-Equal 'BRIDGE' "$case|$scope total accounts" (Get-Exp "BRIDGE|$case|$scope|Total|Accounts") $any['[tn]']
        Test-Equal 'RECON' "$case|$scope classes = oracle Net Sales variance" (Get-Exp "BRIDGE|$case|$scope|NetSalesVariance") $sum
        Test-Equal 'RECON' "$case|$scope classes = model Net Sales Var (Reseller)" $any['[var]'] $any['[cls]']
        if ($exp.Contains("MOVE|$case|$scope|LostElsewhere")) {
            $nt = [string]$any['[nt]']
            $lost = if ($nt -match '(\d+) Lost Activity account') { $Matches[1] } else { '0' }
            $moved = if ($nt -match '(\d+) account\(s\) ordered only through another') { $Matches[1] } else { '0' }
            Test-Equal 'MOVE' "$case|$scope lost elsewhere" (Get-Exp "MOVE|$case|$scope|LostElsewhere") $lost
            Test-Equal 'MOVE' "$case|$scope moved in" (Get-Exp "MOVE|$case|$scope|MovedIn") $moved
            Test-Equal 'MOVE' "$case|$scope representative note shown" 'True' ([string]$nt.Contains('Representative filter'))
        } else {
            Test-Equal 'MOVE' "$case|$scope no representative note without an employee filter" 'False' ([string]([string]$any['[nt]']).Contains('Representative filter'))
        }
    }
}

# ---- T5 snapshot ---------------------------------------------------------------------------------------
$snapDates = '2013-11-30', '2012-11-30'
$dateRows = foreach ($sd in $snapDates) { '{ "' + $sd + '" }' }
$dateTable = 'DATATABLE ( "D", DATETIME, { ' + ($dateRows -join ', ') + ' } )'
$asOfRow = "TREATAS ( { [D] }, 'Param_AsOfDate'[As Of Date] )"
$asOfDefault = "TREATAS ( { DATE ( 2013, 11, 30 ) }, 'Param_AsOfDate'[As Of Date] )"
function Test-Categories([string]$group, $rows, [string]$d, [string]$scope, [string]$col, [string]$colName, [switch]$Tier) {
    $expected = @($exp.Keys | Where-Object { $_ -like "SNAPCAT|$d|$scope|$col|*" })
    foreach ($ek in $expected) {
        $label = $ek.Split('|')[4]
        $row = $rows | Where-Object { (Get-Col $_ $colName) -eq $label } | Select-Object -First 1
        Test-Equal $group "$d|$scope|$col|$label" $exp[$ek] $(if ($row) { $row['[n]'] } else { $null })
        if ($Tier) { Test-Equal $group "$d|$scope|tier sales $label" (Get-Exp "SNAPTIER|$d|$scope|$label") $(if ($row) { $row['[s]'] } else { $null }) 0.0001 }
    }
    Test-Equal $group "$d|$scope|$col categories with accounts" $expected.Count (@($rows | Where-Object { $null -ne $_['[n]'] }).Count)
}
if (Use-Section 'T5') {
    $rows = Invoke-Dax ("EVALUATE GENERATE ( $dateTable, CALCULATETABLE ( ROW ( `"o`", [Observed Accounts], `"r`", [At-Risk Accounts], `"dc`", [Declining Accounts], " +
        "`"s`", [Account Net Sales T12M], `"g`", [Account Gross Profit T12M], `"ye`", [At-Risk Accounts Year Earlier] ), $asOfRow ) )") 'snapshot totals, 2 dates'
    foreach ($d in $snapDates) {
        $r = $rows | Where-Object { ([datetime]$_['[D]']).ToString('yyyy-MM-dd') -eq $d } | Select-Object -First 1; if (-not $r) { $r = @{} }
        Test-Equal 'SNAP' "$d Observed" (Get-Exp "SNAP|$d|All|Observed Accounts") $r['[o]']
        Test-Equal 'SNAP' "$d At-Risk" (Get-Exp "SNAP|$d|All|At-Risk Accounts") $r['[r]']
        Test-Equal 'SNAP' "$d Declining" (Get-Exp "SNAP|$d|All|Declining Accounts") $r['[dc]']
        Test-Equal 'SNAP' "$d T12M Net Sales" (Get-Exp "SNAP|$d|All|Account Net Sales T12M") $r['[s]'] 0.0001
        Test-Equal 'SNAP' "$d T12M Gross Profit" (Get-Exp "SNAP|$d|All|Account Gross Profit T12M") $r['[g]'] 0.0001
        # the oracle emits Year Earlier only when the year-earlier month is one of its snapshot months; 2012-11-30 needs
        # 2011-11-30 (11 at-risk accounts, independent SQL on FactResellerSales, Step 29.3)
        $yeExp = if ($exp.Contains("SNAP|$d|All|At-Risk Accounts Year Earlier")) { $exp["SNAP|$d|All|At-Risk Accounts Year Earlier"] } elseif ($d -eq '2012-11-30') { 11 } else { $null }
        if ($null -ne $yeExp) { Test-Equal 'SNAP' "$d At-Risk Year Earlier" $yeExp $r['[ye]'] }
    }
    foreach ($col in 'Account Status', 'Value Tier') {
        $rows = Invoke-Dax "EVALUATE GENERATE ( $dateTable, CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Fact_ResellerSnapshot'[$col] ), `"n`", [Observed Accounts], `"s`", [Account Net Sales T12M], `"sh`", [Account Net Sales T12M Share %] ), $asOfRow ) )" "snapshot $col, 2 dates"
        foreach ($d in $snapDates) {
            $dr = @($rows | Where-Object { ([datetime]$_['[D]']).ToString('yyyy-MM-dd') -eq $d })
            Test-Categories 'SNAPCAT' $dr $d 'All' $col $col -Tier:($col -eq 'Value Tier')
            if ($col -eq 'Value Tier') { Test-Equal 'SNAPCAT' "$d tier shares sum to 1" 1 (($dr | ForEach-Object { [double](0 + $_['[sh]']) } | Measure-Object -Sum).Sum) }
        }
    }
    # observed owners: totals per owner, status per owner, and tier membership under the owner filter
    $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Dim_Employee'[Employee Key] ), `"o`", [Observed Accounts], `"r`", [At-Risk Accounts], `"s`", [Account Net Sales T12M] ), $asOfDefault )" 'observed owner totals'
    foreach ($k in @($exp.Keys | Where-Object { $_ -like 'SNAP|2013-11-30|Owner:*|Observed Accounts' })) {
        $scope = $k.Split('|')[2]; $ek = [int]$scope.Substring(6)
        $row = $rows | Where-Object { (Get-Col $_ 'Employee Key') -eq $ek } | Select-Object -First 1; if (-not $row) { $row = @{} }
        Test-Equal 'OWNER' "$scope Observed" $exp[$k] $row['[o]']
        Test-Equal 'OWNER' "$scope At-Risk" (Get-Exp "SNAP|2013-11-30|$scope|At-Risk Accounts") $row['[r]']
        Test-Equal 'OWNER' "$scope T12M" (Get-Exp "SNAP|2013-11-30|$scope|Account Net Sales T12M") $row['[s]'] 0.0001
    }
    Test-Equal 'OWNER' 'owners sum to all observed accounts (one owner each)' (Get-Exp 'SNAP|2013-11-30|All|Observed Accounts') (($rows | ForEach-Object { [double](0 + $_['[o]']) } | Measure-Object -Sum).Sum)
    $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( SUMMARIZECOLUMNS ( 'Dim_Employee'[Employee Key], 'Fact_ResellerSnapshot'[Account Status], 'Fact_ResellerSnapshot'[Value Tier], `"n`", [Observed Accounts] ), $asOfDefault )" 'owner x status x tier'
    foreach ($k in @($exp.Keys | Where-Object { $_ -like 'SNAPCAT|2013-11-30|Owner:*|Account Status|*' })) {
        $p = $k.Split('|'); $ek = [int]$p[2].Substring(6)
        $n = ($rows | Where-Object { (Get-Col $_ 'Employee Key') -eq $ek -and (Get-Col $_ 'Account Status') -eq $p[4] } | ForEach-Object { [double]$_['[n]'] } | Measure-Object -Sum).Sum
        Test-Equal 'OWNER' "$($p[2]) status $($p[4])" $exp[$k] $n
    }
    foreach ($t in @($exp.Keys | Where-Object { $_ -like 'SNAPCAT|2013-11-30|All|Value Tier|*' })) {
        $tier = $t.Split('|')[4]
        $n = ($rows | Where-Object { (Get-Col $_ 'Value Tier') -eq $tier } | ForEach-Object { [double]$_['[n]'] } | Measure-Object -Sum).Sum
        Test-Equal 'FIXED' "owner-filtered tier $tier sums to the global tier" $exp[$t] $n
    }
    foreach ($fx in @(@('Bt:Warehouse', 'Dim_Customer', 'Business Type', 'Warehouse'), @('Country:United States', 'Dim_SalesTerritory', 'Sales Territory Country', 'United States'))) {
        $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Fact_ResellerSnapshot'[Value Tier] ), `"n`", [Observed Accounts], `"s`", [Account Net Sales T12M] ), $asOfDefault, TREATAS ( { `"$($fx[3])`" }, '$($fx[1])'[$($fx[2])] ) )" "fixed tiers under $($fx[0])"
        Test-Categories 'FIXED' $rows '2013-11-30' $fx[0] 'Value Tier' 'Value Tier' -Tier
    }
}

# ---- T6 snapshot isolation -------------------------------------------------------------------------------
if (Use-Section 'T6') {
    $isoCols = "`"o`", [Observed Accounts], `"r`", [At-Risk Accounts], `"s`", [Account Net Sales T12M], `"c`", CALCULATE ( [Observed Accounts], 'Fact_ResellerSnapshot'[Account Status] = `"Current`" )"
    $rows = Invoke-Dax ("EVALUATE GENERATE ( CROSSJOIN ( VALUES ( 'Param_ReportingPeriod'[Reporting Period] ), VALUES ( 'Param_CalendarType'[Calendar Type] ) ), " +
        "CALCULATETABLE ( ROW ( $isoCols ), $asOfDefault, TREATAS ( { 'Param_ReportingPeriod'[Reporting Period] }, 'Param_ReportingPeriod'[Reporting Period] ), TREATAS ( { 'Param_CalendarType'[Calendar Type] }, 'Param_CalendarType'[Calendar Type] ) ) )") 'every reporting period x calendar type'
    Test-Equal 'ISO' 'period x calendar combinations returned' 'True' ([string]($rows.Count -ge 4))
    foreach ($r in $rows) {
        $lbl = "$(Get-Col $r 'Reporting Period') / $(Get-Col $r 'Calendar Type')"
        Test-Equal 'ISO' "$lbl Observed" (Get-Exp 'SNAP|2013-11-30|All|Observed Accounts') $r['[o]']
        Test-Equal 'ISO' "$lbl At-Risk" (Get-Exp 'SNAP|2013-11-30|All|At-Risk Accounts') $r['[r]']
        Test-Equal 'ISO' "$lbl T12M" (Get-Exp 'SNAP|2013-11-30|All|Account Net Sales T12M') $r['[s]'] 0.0001
        Test-Equal 'ISO' "$lbl Current" (Get-Exp 'SNAPCAT|2013-11-30|All|Account Status|Current') $r['[c]']
    }
    $ctx = [ordered]@{ 'CY item' = "$(Ci 'CY')"; 'PY item' = "$(Ci 'PY')"; 'Var item' = "$(Ci 'Var')"; 'Dim_Date 2011' = "'Dim_Date'[Calendar Year] = 2011" }
    $cols = @(); $i = 0; foreach ($k in $ctx.Keys) { $cols += "`"o$i`", CALCULATE ( [Observed Accounts], $($ctx[$k]) ), `"s$i`", CALCULATE ( [Account Net Sales T12M], $($ctx[$k]) )"; $i++ }
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $asOfDefault )" 'calculation items and Dim_Date')[0]
    $i = 0; foreach ($k in $ctx.Keys) {
        Test-Equal 'ISO' "$k Observed" (Get-Exp 'SNAP|2013-11-30|All|Observed Accounts') $r["[o$i]"]
        Test-Equal 'ISO' "$k T12M" (Get-Exp 'SNAP|2013-11-30|All|Account Net Sales T12M') $r["[s$i]"] 0.0001; $i++ }
}

# ---- T7 core and Customer Analytics smoke ------------------------------------------------------------------
if (Use-Section 'T7') {
    $chs = [ordered]@{ 'All' = ''; 'Internet' = ", 'Dim_SalesChannel'[Sales Channel] = `"Internet`""; 'Reseller' = ", 'Dim_SalesChannel'[Sales Channel] = `"Reseller`"" }
    $cols = @(); $map = @{}; $i = 0
    foreach ($ch in $chs.Keys) { foreach ($side in 'CY', 'PY') { foreach ($m in 'Net Sales', 'Gross Profit', 'Orders', 'Units Sold') { $cols += "`"c$i`", CALCULATE ( [$m], $(Ci $side)$($chs[$ch]) )"; $map["c$i"] = "CORE2|$side|$ch|$m"; $i++ } } }
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $(CaseContext $default) )" 'core sales by channel, CY/PY')[0]
    foreach ($c in $map.Keys | Sort-Object { [int]$_.Substring(1) }) { Test-Equal 'CORE' $map[$c] (Get-Exp $map[$c]) $r["[$c]"] 0.0001 }
    $cc = '2013-11-30|Calendar|YTD'; $fm = 'Active Consumers', 'New Customers', 'Returning Customers', 'Returning Customer Share %', 'Net Sales per Active Customer'
    $cols = @(); $i = 0; foreach ($side in 'CY', 'PY') { foreach ($m in $fm) { $cols += "`"f$i`", CALCULATE ( [$m], $(Ci $side) )"; $i++ } }
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( $($cols -join ', ') ), $(CaseContext $cc) )" 'customer flows 2013-11-30 Calendar YTD')[0]
    $i = 0; foreach ($side in 'CY', 'PY') { foreach ($m in $fm) { $k = "FLOW|$cc|All|$side|$m"; Test-Equal 'CUST' $k $(if ($cexp.Contains($k)) { $cexp[$k] } else { '' }) $r["[f$i]"] 0.0001; $i++ } }
    $r = (Invoke-Dax "EVALUATE CALCULATETABLE ( ROW ( `"o`", [Observed Customers], `"i`", [Inactive Customers], `"s`", [Observed Net Sales to Date] ), $asOfDefault )" 'customer snapshot 2013-11-30')[0]
    Test-Equal 'CUST' 'SNAP Observed Customers' $cexp['SNAP|2013-11-30|All|Observed Customers'] $r['[o]']
    Test-Equal 'CUST' 'SNAP Inactive Customers' $cexp['SNAP|2013-11-30|All|Inactive Customers'] $r['[i]']
    Test-Equal 'CUST' 'SNAP Observed Net Sales to Date' $cexp['SNAP|2013-11-30|All|Observed Net Sales to Date'] $r['[s]'] 0.0001
    $rows = Invoke-Dax "EVALUATE CALCULATETABLE ( ADDCOLUMNS ( VALUES ( 'Fact_CustomerSnapshot'[Net Sales Value Decile] ), `"n`", [Observed Customers] ), $asOfDefault )" 'customer deciles 2013-11-30'
    foreach ($dk in 1..10) {
        $row = $rows | Where-Object { [string](Get-Col $_ 'Net Sales Value Decile') -eq [string]$dk } | Select-Object -First 1
        Test-Equal 'CUST' "DEC $dk Observed Customers" $cexp["DEC|2013-11-30|All|$dk|Observed Customers"] $(if ($row) { $row['[n]'] } else { $null })
    }
}

$conn.Close(); $sw.Stop()

# ---- Report ------------------------------------------------------------------------------------------------
Write-Log "Reseller targeted checks $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port | $([int]$sw.Elapsed.TotalSeconds) s | queries $($script:qn) | oracle values $($exp.Count) + $($cexp.Count)"
$okAll = 0; $badAll = 0
foreach ($g in $res.Keys) { Write-Log ("{0,-7} match {1,4}  mismatch {2}" -f $g, $res[$g].ok, $res[$g].bad); $okAll += $res[$g].ok; $badAll += $res[$g].bad }
$fails | Select-Object -First 80 | ForEach-Object { Write-Log "  $_" }
foreach ($s in $queryErrors) { Write-Log "  QUERY ERROR $s" }
$badAll += $queryErrors.Count
Write-Log 'Query durations:'
foreach ($p in $perf) { Write-Log "  $p" }
Write-Log ("TOTAL   match $okAll  mismatch $badAll")
Write-Log ("OVERALL: " + $(if ($badAll -eq 0 -and $okAll -gt 0) { 'PASS' } else { 'FAIL' }))
if ($OutFile) { $log | Set-Content -Path $OutFile -Encoding UTF8 }
Write-RunProgress "RUN END match $okAll mismatch $badAll | $([int]$sw.Elapsed.TotalSeconds) s"
