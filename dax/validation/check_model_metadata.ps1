<#
  check_model_metadata.ps1   (G2 metadata: engine dependencies of isAvailableInMdx)
  READ ONLY. Static check of the TMDL on disk; needs neither Desktop nor a database.
  The Analysis Services engine (Power BI Desktop) rejects a model when a column that another object
  depends on has isAvailableInMdx = false, because that column then has no attribute hierarchy.
  Offline TMDL parsing (TOM deserialization, MCP ConnectFolder) does NOT detect this: it resolves
  names only. This script closes that gap. It fails (exit 1) when any of these has MDX disabled:
    SORT-TARGET   the column named by a sortByColumn
    SORT-SOURCE   a column that has a sortByColumn
    GROUP-BY      a column named by groupByColumn (field parameters), or the column that declares it
    HIER-LEVEL    a column used as a level of a user hierarchy
  It also fails when a sortByColumn or groupByColumn names a column the table does not have.
  Data checks the engine also enforces (one sort value per sorted value) need data: see
  docs/validation.md section 8.
  Usage (PowerShell 5.1):
    powershell -ExecutionPolicy Bypass -File dax\validation\check_model_metadata.ps1 [-OutFile <file>]
#>
param(
    [string]$ModelFolder,
    [string]$OutFile
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $ModelFolder) { $ModelFolder = Join-Path $repo 'powerbi\AdventureWorks Sales.SemanticModel\definition' }
$log = New-Object System.Collections.Generic.List[string]
function Write-Log([string]$line) { $log.Add($line); Write-Host $line }
function Get-Name([string]$raw) { $n = $raw.Trim(); if ($n.StartsWith("'") -and $n.EndsWith("'")) { $n = $n.Substring(1, $n.Length - 2).Replace("''", "'") }; return $n }

$columns = @{}      # "Table|Column" -> @{ Mdx = $true/$false }
$deps = New-Object System.Collections.Generic.List[object]

foreach ($file in Get-ChildItem (Join-Path $ModelFolder 'tables') -Filter *.tmdl) {
    $table = $null; $column = $null; $hierarchy = $null
    foreach ($line in [IO.File]::ReadAllLines($file.FullName)) {
        if ($line -match '^table (.+)$') { $table = Get-Name $Matches[1]; continue }
        if ($line -match '^\t(column|measure|hierarchy|partition|calculationGroup|annotation) (.+?)(\s*=.*)?$') {
            $column = $null; $hierarchy = $null
            if ($Matches[1] -eq 'column') { $column = Get-Name $Matches[2]; $columns["$table|$column"] = @{ Mdx = $true } }
            elseif ($Matches[1] -eq 'hierarchy') { $hierarchy = Get-Name $Matches[2] }
            continue
        }
        if ($column -and $line -match '^\t\tisAvailableInMdx: false\s*$') { $columns["$table|$column"].Mdx = $false; continue }
        if ($column -and $line -match '^\t\tsortByColumn: (.+)$') {
            $deps.Add([pscustomobject]@{ Rule = 'SORT-SOURCE'; Table = $table; Column = $column; By = "sorted by $(Get-Name $Matches[1])" })
            $deps.Add([pscustomobject]@{ Rule = 'SORT-TARGET'; Table = $table; Column = (Get-Name $Matches[1]); By = "sort column of $column" })
            continue
        }
        if ($column -and $line -match '^\t\t\tgroupByColumn: (.+)$') {
            $deps.Add([pscustomobject]@{ Rule = 'GROUP-BY'; Table = $table; Column = $column; By = "declares groupByColumn $(Get-Name $Matches[1])" })
            $deps.Add([pscustomobject]@{ Rule = 'GROUP-BY'; Table = $table; Column = (Get-Name $Matches[1]); By = "groupByColumn of $column" })
            continue
        }
        if ($hierarchy -and $line -match '^\t\t\tcolumn: (.+)$') {
            $deps.Add([pscustomobject]@{ Rule = 'HIER-LEVEL'; Table = $table; Column = (Get-Name $Matches[1]); By = "level of hierarchy $hierarchy" })
        }
    }
}

$fail = 0
# Log the model folder without exposing local paths: repository-relative, or the folder name only if outside.
$modelPath = (Resolve-Path -LiteralPath $ModelFolder).ProviderPath.TrimEnd('\')
$repoPrefix = (Resolve-Path -LiteralPath $repo).ProviderPath.TrimEnd('\') + '\'
$shownFolder = if ($modelPath.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase)) { $modelPath.Substring($repoPrefix.Length) }
               else { '<outside repository>\' + (Split-Path -Leaf $modelPath) }
Write-Log ("Model folder: {0}" -f $shownFolder)
Write-Log ("Columns: {0}; MDX disabled: {1}; dependencies checked: {2}" -f $columns.Count, @($columns.Values | Where-Object { -not $_.Mdx }).Count, $deps.Count)
foreach ($d in $deps | Sort-Object Rule, Table, Column -Unique) {
    $key = "$($d.Table)|$($d.Column)"
    if (-not $columns.ContainsKey($key)) { $fail++; Write-Log ("FAIL {0,-11} {1}[{2}] does not exist ({3})" -f $d.Rule, $d.Table, $d.Column, $d.By); continue }
    if (-not $columns[$key].Mdx) { $fail++; Write-Log ("FAIL {0,-11} {1}[{2}] has isAvailableInMdx: false ({3})" -f $d.Rule, $d.Table, $d.Column, $d.By) }
}
Write-Log ("Result: {0}" -f $(if ($fail -eq 0) { 'PASS (no MDX dependency violations)' } else { "FAIL ($fail violations)" }))
if ($OutFile) { [IO.File]::WriteAllLines($OutFile, $log) }
if ($fail -gt 0) { exit 1 }
