param(
    [ValidatePattern('^DataBaseLab_Week6_Week1015[0-9]+$')]
    [string]$Database = ('DataBaseLab_Week6_Week1015' + (Get-Date -Format 'yyyyMMddHHmmssfff')),
    [string]$Python = 'python'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$sql = Join-Path $root 'sql/week15'
$out = Join-Path $root "output/week15/$Database"
New-Item -ItemType Directory -Path $out | Out-Null
$history = Join-Path $out 'history.json'
& $Python -X utf8 -B (Join-Path $PSScriptRoot 'Generate-Week15.py') $history
if ($LASTEXITCODE) { throw 'History generation failed.' }

# Keep all baseline logs, including the local Windows identity, outside result/.
foreach ($week in 10,11,12) {
    & (Join-Path $PSScriptRoot "Run-Week$week.ps1") -Database $Database *> (Join-Path $out "install-$week.log")
    Write-Output "WEEK${week}_INSTALL_PASS"
}

Add-Type -AssemblyName System.Data
$connection = [System.Data.SqlClient.SqlConnection]::new(
    "Server=(localdb)\DataBaseLab;Database=$Database;Integrated Security=true;Pooling=false")
try {
    $connection.Open()
    foreach ($file in 'history.sql','feature_dataset.sql','quality_check.sql') {
        $cmd = $connection.CreateCommand()
        $cmd.CommandTimeout = 120
        $cmd.CommandText = Get-Content -LiteralPath (Join-Path $sql $file) -Raw -Encoding UTF8
        try {
            if ($file -eq 'history.sql') {
                $param = $cmd.Parameters.Add('@history', [Data.SqlDbType]::NVarChar, -1)
                $param.Value = Get-Content -LiteralPath $history -Raw -Encoding UTF8
            }
            if ($file -eq 'quality_check.sql') {
                $report = $cmd.ExecuteScalar()
                [IO.File]::WriteAllText((Join-Path $out 'database.json'), $report, [Text.UTF8Encoding]::new($false))
            } else {
                [void]$cmd.ExecuteNonQuery()
            }
        } finally { $cmd.Dispose() }
    }
} finally { $connection.Dispose() }

& $Python -X utf8 -B (Join-Path $root 'tests/Test-Week15.py') --run $out
if ($LASTEXITCODE) { throw 'Week 15 validation failed.' }
Write-Output "Database: $Database"
Write-Output "Files: output/week15/$Database"
