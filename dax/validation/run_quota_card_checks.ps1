<#
  run_quota_card_checks.ps1   (Step 36.3.3: Quota Attainment % KPI card versus the base quota measures)
  READ ONLY. The KPI card uses its own single-pass measures ('Quota Attainment % Card ...') because the calculation
  group version exceeded the Power BI Service query memory limit. The quota rules therefore exist twice. Run this after
  any change to Sales Quota, Quota-Eligible Sales, Quota Attainment %, the reporting windows or the card measures.

  Every value is checked twice:
    BASE   card measure = the same Calc_Comparison evaluation of the base measure (CY, PY, Var Display, Variance Direction)
    SQL    card CY, PY and variance = sql/validation/112_reseller_model_oracle.sql (original warehouse tables only)
  Cases are the oracle's 8 as-of / calendar / period cases: all representatives and each sales group; each quota
  representative for the 2 cases that carry employee detail. Guard contexts (unsupported filters) compare card with base,
  and the report's default filter set is checked against the approved values.
  An oracle key that does not exist is reported as untested, not as blank.

  Smoke test first:  ... run_quota_card_checks.ps1 -Port <port> -Smoke
  Full run:          powershell -ExecutionPolicy Bypass -File dax\validation\run_quota_card_checks.ps1 -Port <port> -OutFile <file>
  (PowerShell 5.1, Desktop open on Executive Overview.pbip. Queries run one at a time against an idle engine.)
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [string]$SqlServer = 'localhost',
    [string]$OutFile,
    [string]$ProgressFile,
    [int]$QueryTimeout = 60,
    [switch]$Smoke,
    [switch]$GuardsOnly    # only the guard contexts and default values, to isolate or resume them
)
$ErrorActionPreference = 'Stop'
if (-not $ProgressFile) { $ProgressFile = if ($OutFile) { "$OutFile.progress.txt" } else { Join-Path $env:TEMP 'quota_card_checks.progress.txt' } }
function Write-RunProgress([string]$line) { Add-Content -Path $ProgressFile -Value "$((Get-Date).ToString('HH:mm:ss')) $line" -Encoding UTF8 }
$inv = [Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }

# ---- SQL oracle -------------------------------------------------------------------------------------------------
$tmp = [IO.Path]::GetTempFileName()
& sqlcmd -S $SqlServer -E -C -W -h -1 -b -d master -i (Join-Path $repo 'sql\validation\112_reseller_model_oracle.sql') -o $tmp
if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed ($LASTEXITCODE); see $tmp" }
$oracle = @{}
foreach ($line in Get-Content $tmp -Encoding UTF8) { $i = $line.LastIndexOf('|'); if ($i -gt 0 -and $line.StartsWith('QUOTA|')) { $oracle[$line.Substring(0, $i)] = $line.Substring($i + 1) } }
Remove-Item $tmp
Write-RunProgress "RUN START port $Port | oracle quota values $($oracle.Count)"

# ---- Engine -----------------------------------------------------------------------------------------------------
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
$adomd = Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'
[void][Reflection.Assembly]::LoadFrom($adomd)
# Watchdog: cancels the running command from a timer thread when the server ignores CommandTimeout
Add-Type -ReferencedAssemblies $adomd, 'System.Data' -TypeDefinition @"
public static class DaxCardWatchdog {
    public static System.Threading.Timer Arm(Microsoft.AnalysisServices.AdomdClient.AdomdCommand c, int ms) {
        return new System.Threading.Timer(delegate(object s) { try { c.Cancel(); } catch { } }, null, ms, System.Threading.Timeout.Infinite);
    }
}
"@
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port;Timeout=$QueryTimeout")
$conn.Open()
$script:qn = 0; $script:checks = 0; $script:untested = 0; $script:maxMs = 0
$fail = New-Object System.Collections.Generic.List[string]
function Invoke-Dax([string]$q, [string]$label) {
    $script:qn++
    Write-RunProgress "Q$($script:qn) START $label"
    $t = [Diagnostics.Stopwatch]::StartNew(); $rows = New-Object System.Collections.Generic.List[object]
    $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = $QueryTimeout; $cmd.CommandText = $q
    $dog = [DaxCardWatchdog]::Arm($cmd, $QueryTimeout * 1000)
    try {
        $rd = $cmd.ExecuteReader()
        while ($rd.Read()) { $r = @{}; for ($i = 0; $i -lt $rd.FieldCount; $i++) { $x = $rd.GetValue($i); $r[($rd.GetName($i) -replace '^\[(.*)\]$', '$1')] = if ($x -is [DBNull]) { $null } else { $x } }; $rows.Add($r) }
        $rd.Close()
    } catch {
        Write-RunProgress "Q$($script:qn) ERROR after $([int]$t.Elapsed.TotalMilliseconds) ms: $($_.Exception.Message.Split([char]10)[0])"
        throw
    } finally { $dog.Dispose() }
    $ms = [int]$t.Elapsed.TotalMilliseconds; if ($ms -gt $script:maxMs) { $script:maxMs = $ms }
    Write-RunProgress "Q$($script:qn) END $ms ms, $($rows.Count) rows"
    return , $rows
}
function Test-Value([string]$label, $expected, $actual) {
    $script:checks++
    $same = if ($null -eq $expected -or $null -eq $actual) { $null -eq $expected -and $null -eq $actual }
            elseif ($expected -is [string]) { $expected -ceq [string]$actual }
            else { [Math]::Abs([double]$expected - [double]$actual) -lt 1e-9 }
    if (-not $same) { $m = "MISMATCH $label | expected '$expected' | actual '$actual'"; $fail.Add($m); Write-Log $m; Write-RunProgress $m }
}
function Get-Oracle([string]$key) {
    if (-not $oracle.ContainsKey($key)) { $script:untested++; Write-RunProgress "UNTESTED no oracle key $key"; return @{ found = $false; value = $null } }
    $v = $oracle[$key]
    return @{ found = $true; value = $(if ($v -eq '') { $null } else { [double]::Parse($v, $inv) }) }
}

$card = '"cCY", [Quota Attainment % Card CY], "cPY", [Quota Attainment % Card PY], "cVar", [Quota Attainment % Card Variance Value], "cTxt", [Quota Attainment % Card Variance], "cCol", [Quota Attainment % Card Variance Color]'
$define = @"
DEFINE
    MEASURE '*Measures'[bCY] = CALCULATE ( [Quota Attainment %], 'Calc_Comparison'[Comparison] = "CY" )
    MEASURE '*Measures'[bPY] = CALCULATE ( [Quota Attainment %], 'Calc_Comparison'[Comparison] = "PY" )
    MEASURE '*Measures'[bTxt] = CALCULATE ( [Quota Attainment %], 'Calc_Comparison'[Comparison] = "Var Display" )
    MEASURE '*Measures'[bDir] = CALCULATE ( [Quota Attainment %], 'Calc_Comparison'[Comparison] = "Variance Direction" )
"@
function Get-Color($direction) { if ($null -eq $direction) { $null } elseif ($direction -gt 0) { '#1E7B45' } elseif ($direction -lt 0) { '#C0392B' } else { '#5B6573' } }

# Two queries per context keep the base variance evaluations (about 250 MB each) apart from the values
function Test-Context([string]$label, [string]$group, [string]$filters, [scriptblock]$scopeOf, [string]$case) {
    $by = if ($group) { "$group, " } else { '' }
    $v = Invoke-Dax "$define`nEVALUATE SUMMARIZECOLUMNS ( $by$filters, $card, `"bCY`", [bCY], `"bPY`", [bPY] )" "$label values"
    $w = Invoke-Dax "$define`nEVALUATE SUMMARIZECOLUMNS ( $by$filters, `"bTxt`", [bTxt], `"bDir`", [bDir] )" "$label variance"
    $col = if ($group) { $group.Replace("'", '') } else { $null }
    $base = @{}; foreach ($r in $w) { $base[$(if ($col) { [string]$r[$col] } else { '' })] = $r }
    if ($v.Count -eq 0) { $fail.Add("MISMATCH $label | no rows returned"); Write-Log "MISMATCH $label | no rows returned" }
    foreach ($r in $v) {
        $key = if ($col) { [string]$r[$col] } else { '' }
        $at = "$label $key"; $b = $base[$key]
        Test-Value "$at CY card=base" $r.bCY $r.cCY
        Test-Value "$at PY card=base" $r.bPY $r.cPY
        Test-Value "$at variance text card=base" $b.bTxt $r.cTxt
        Test-Value "$at color card=base direction" (Get-Color $b.bDir) $r.cCol
        if (-not $case) { continue }
        $scope = & $scopeOf $key
        if (-not $scope) { continue }
        $cy = Get-Oracle "QUOTA|$case|$scope|CY|Quota Attainment %"; $py = Get-Oracle "QUOTA|$case|$scope|PY|Quota Attainment %"
        if ($cy.found) { Test-Value "$at CY card=SQL" $cy.value $r.cCY }
        if ($py.found) { Test-Value "$at PY card=SQL" $py.value $r.cPY }
        if ($cy.found -and $py.found) {
            $d = if ($null -eq $cy.value -or $null -eq $py.value) { $null } else { $cy.value - $py.value }
            Test-Value "$at variance card=SQL" $d $r.cVar
        }
    }
}

$cases = @('2013-11-30|Fiscal|YTD', '2013-11-30|Calendar|R12M', '2013-11-30|Calendar|QTD', '2013-11-30|Calendar|MTD',
    '2013-09-30|Calendar|QTD', '2012-12-31|Fiscal|YTD', '2012-03-31|Calendar|R12M', '2011-12-31|Calendar|YTD')
$employeeCases = @('2013-11-30|Fiscal|YTD', '2012-03-31|Calendar|R12M')
if ($Smoke) { $cases = $cases[0..0] }
if ($GuardsOnly) { $cases = @() }
$quotaEmployees = "FILTER ( ALL ( 'Dim_Employee'[Employee Key] ), NOT ISEMPTY ( CALCULATETABLE ( 'Fact_SalesQuota' ) ) )"

foreach ($case in $cases) {
    $asOf, $calendar, $period = $case.Split('|'); $d = [datetime]::ParseExact($asOf, 'yyyy-MM-dd', $inv)
    $f = "TREATAS ( { DATE ( $($d.Year), $($d.Month), $($d.Day) ) }, 'Param_AsOfDate'[As Of Date] ), TREATAS ( { `"$calendar`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"$period`" }, 'Param_ReportingPeriod'[Reporting Period] ), TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] )"
    Test-Context "$case all" '' $f { 'All' } $case
    Test-Context "$case group" "'Dim_Employee'[Sales Group]" $f { param($k) if ($k) { "Group:$k" } } $case
    if ($employeeCases -contains $case) { Test-Context "$case employee" "'Dim_Employee'[Employee Key]" "$quotaEmployees, $f" { param($k) "Emp:$k" } $case }
}

# Unsupported filters must blank the card exactly as they blank the base measures
$default = "TREATAS ( { `"Latest`" }, 'Param_AsOfDate'[As Of Label] ), TREATAS ( { TRUE }, 'Param_AsOfDate'[Executive Overview Selectable] ), TREATAS ( { `"Fiscal`" }, 'Param_CalendarType'[Calendar Type] ), TREATAS ( { `"YTD`" }, 'Param_ReportingPeriod'[Reporting Period] )"
if (-not $Smoke) {
    $guards = [ordered]@{
        'territory'     = "TREATAS ( { `"Northwest`" }, 'Dim_SalesTerritory'[Sales Territory Region] ), TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] )"
        'product'       = "TREATAS ( { `"Bikes`" }, 'Dim_Product'[Category] ), TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] )"
        'business type' = "TREATAS ( { `"Warehouse`" }, 'Dim_Customer'[Business Type] ), TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] )"
        'internet only' = "TREATAS ( { `"Internet`" }, 'Dim_SalesChannel'[Sales Channel] )"
    }
    foreach ($g in $guards.Keys) { Test-Context "guard $g" '' "$default, $($guards[$g])" { $null } '' }
}

# Approved values at the report's default filters
$r = (Invoke-Dax "EVALUATE SUMMARIZECOLUMNS ( $default, TREATAS ( { `"Reseller`" }, 'Dim_SalesChannel'[Sales Channel] ), $card, `"label`", [Quota Coverage Label] )" 'default filters')[0]
Test-Value 'default Quota Attainment %' '95.0' ([Math]::Round(100 * [double]$r.cCY, 1).ToString('0.0', $inv))
Test-Value 'default PY' '98.3' ([Math]::Round(100 * [double]$r.cPY, 1).ToString('0.0', $inv))
Test-Value 'default variance' '-3.4 pp' $r.cTxt
Test-Value 'default status' 'Complete quarter: Q3 2013' $r.label
$conn.Close()

Write-Log "Queries $($script:qn) | checks $($script:checks) | mismatches $($fail.Count) | untested oracle keys $($script:untested) | slowest query $($script:maxMs) ms"
Write-Log $(if ($fail.Count) { 'RESULT: FAIL' } else { 'RESULT: PASS' })
Write-RunProgress "RUN END mismatches $($fail.Count)"
if ($OutFile) { Set-Content -Path $OutFile -Value $log -Encoding UTF8 }
if ($fail.Count) { exit 1 }
