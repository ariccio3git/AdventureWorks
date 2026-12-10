<#
  run_dax_files.ps1   (regression runner)
  READ ONLY. Runs whole .dax files (all EVALUATE result sets) against the open Power BI Desktop model and
  writes every value, so two runs can be compared line by line (timing lines are the only expected difference).

  Usage (PowerShell 5.1):
    powershell -ExecutionPolicy Bypass -File dax\validation\run_dax_files.ps1 -Port <port> -OutFile <file>
    Default files: 01, 02, 03 (G2 regression) and 10, 12 (G3 self-checking tests).
#>
param(
    [Parameter(Mandatory = $true)][int]$Port,
    [Parameter(Mandatory = $true)][string]$OutFile,
    [string[]]$Files = @('01_model_integrity.dax', '02_base_measures.dax', '03_non_additive_counts.dax',
                         '10_reporting_date_parameters.dax', '12_comparison_context.dax')
)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$pbi = Get-Process PBIDesktop -ErrorAction Stop | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $pbi.Path) 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$Port")
$conn.Open()
$log = New-Object System.Collections.Generic.List[string]
$log.Add("DAX file run $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | localhost:$Port")
$pass = 0; $fail = 0
foreach ($f in $Files) {
    $log.Add("=== $f")
    $cmd = $conn.CreateCommand(); $cmd.CommandText = Get-Content (Join-Path $PSScriptRoot $f) -Raw; $cmd.CommandTimeout = 0
    $sw = [Diagnostics.Stopwatch]::StartNew(); $rd = $cmd.ExecuteReader(); $set = 0
    do {
        $set++; $log.Add("--- result set $set")
        $names = for ($i = 0; $i -lt $rd.FieldCount; $i++) { $rd.GetName($i) }
        $log.Add('  ' + ($names -join ' | '))
        while ($rd.Read()) {
            $vals = for ($i = 0; $i -lt $rd.FieldCount; $i++) {
                $v = $rd.GetValue($i)
                if ($null -eq $v -or $v -is [DBNull]) { '' }
                elseif ($v -is [datetime]) { $v.ToString('yyyy-MM-dd', $inv) }
                else { [Convert]::ToString($v, $inv) }
            }
            $log.Add('  ' + ($vals -join ' | '))
            if ($vals -ccontains 'PASS') { $pass++ } elseif ($vals -ccontains 'FAIL') { $fail++ }
        }
    } while ($rd.NextResult())
    $rd.Close(); $sw.Stop()
    $log.Add("  ($($sw.ElapsedMilliseconds) ms)")
}
$conn.Close()
$log.Add("SELF-CHECKS: PASS $pass  FAIL $fail")
$log | Set-Content -Path $OutFile -Encoding UTF8
Write-Host "SELF-CHECKS: PASS $pass  FAIL $fail"
