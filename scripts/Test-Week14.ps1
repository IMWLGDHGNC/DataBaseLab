param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^DataBaseLab_Week6_Week10[0-9]+$')]
    [string]$Database,
    [Parameter(Mandatory = $true)][string]$ReviewedSqlDirectory,
    [ValidateSet(1, 2)][int[]]$Rounds = @(1, 2),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../output/week14')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Data
$root = Split-Path $PSScriptRoot
$expected = Get-Content (Join-Path $root 'result/week14/expected.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$questionIds = @($expected.PSObject.Properties.Name)
$culture = [Globalization.CultureInfo]::InvariantCulture

function Test-ReadOnlySql([string]$Sql) {
    # Mask strings, identifiers and comments before checking for a single query.
    # Column-level SQL Server grants provide the execution boundary.
    $tokens = [regex]::Replace($Sql, '(?s)/\*.*?\*/|--[^\r\n]*|''(?:''''|[^''])*''|\[(?:\]\]|[^\]])*\]|"(?:["]["]|[^"])*"', ' ')
    $tokens = $tokens.Trim() -replace '^;\s*(?=WITH\b)', '' -replace ';$', ''
    return $tokens -match '^(SELECT|WITH)\b' -and
        $tokens -notmatch ';|\b(GO|INTO|EXEC(?:UTE)?|REVERT|INSERT|UPDATE|DELETE|MERGE|CREATE|ALTER|DROP|TRUNCATE|GRANT|DENY|REVOKE|DBCC|USE|COMMIT|ROLLBACK|OPENROWSET|OPENDATASOURCE|OPENQUERY)\b'
}

function Test-ResultRows($Actual, $Expected) {
    if ($Actual.Count -ne $Expected.Count) { return $false }
    for ($row = 0; $row -lt $Expected.Count; $row++) {
        if ($Actual[$row].Count -ne $Expected[$row].Count) { return $false }
        for ($column = 0; $column -lt $Expected[$row].Count; $column++) {
            $want = $Expected[$row][$column]
            $got = $Actual[$row][$column]
            if ($want -is [datetime]) { $want = $want.ToString("yyyy-MM-dd'T'HH:mm:ss", $culture) }
            # JSON numbers arrive as Double. Compare the round-trip decimal text
            # to SQL money values without importing binary noise or rounding cents.
            if ($want -is [double] -and $got -is [decimal]) {
                $want = [decimal]::Parse($want.ToString('R', $culture), [Globalization.NumberStyles]::Float, $culture)
            }
            if ($want -is [string]) {
                if ($got -isnot [string] -or $got -cne $want) { return $false }
            } elseif ($null -eq $got -or $got -is [string] -or $got -ne $want) {
                return $false
            }
        }
    }
    return $true
}

$builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
$builder['Data Source'] = '(localdb)\DataBaseLab'
$builder['Initial Catalog'] = $Database
$builder['Integrated Security'] = $true
$builder['Pooling'] = $false
$connection = New-Object System.Data.SqlClient.SqlConnection $builder.ConnectionString
$admin = $connection.CreateCommand()
$null = New-Item -ItemType Directory -Force -Path $OutputDirectory
$utf8 = New-Object System.Text.UTF8Encoding $false

try {
    $connection.Open()
    $admin.CommandText = "SELECT CONVERT(varchar(32),SERVERPROPERTY('ProductVersion'));"
    $version = $admin.ExecuteScalar()
    $admin.CommandText = "EXECUTE AS USER = 'week14_query_reader';"
    [void]$admin.ExecuteNonQuery()

    foreach ($round in $Rounds) {
        $sqlFile = Join-Path $ReviewedSqlDirectory "round-$round.sql"
        $sql = Get-Content -LiteralPath $sqlFile -Raw -Encoding UTF8
        $parts = [regex]::Split($sql, '(?m)^-- (Q\d{2})[ \t]*\r?$')
        $sections = [ordered]@{}
        for ($i = 1; $i -lt $parts.Length; $i += 2) { $sections.Add($parts[$i], $parts[$i + 1].Trim()) }
        if ($parts[0].Trim() -or ($sections.Keys -join ',') -cne ($questionIds -join ',')) {
            throw "Expected one section per question in order in round $round."
        }
        $results = foreach ($id in $questionIds) {
            $case = [ordered]@{
                id = $id
                status = 'blocked'
                correct = $false
                columns = @()
                rows = @()
            }
            if (Test-ReadOnlySql $sections[$id]) {
                $tx = $connection.BeginTransaction()
                $command = $connection.CreateCommand()
                $command.Transaction = $tx
                $command.CommandText = $sections[$id]
                $command.CommandTimeout = 15
                try {
                    $reader = $command.ExecuteReader()
                    try {
                        $rows = [Collections.Generic.List[object]]::new()
                        $case.columns = @(for ($i = 0; $i -lt $reader.FieldCount; $i++) { $reader.GetName($i) })
                        while ($reader.Read()) {
                            $row = for ($i = 0; $i -lt $reader.FieldCount; $i++) {
                                $value = $reader.GetValue($i)
                                if ($value -is [datetime]) {
                                    $format = if ($reader.GetDataTypeName($i) -eq 'date') { 'yyyy-MM-dd' } else { "yyyy-MM-dd'T'HH:mm:ss" }
                                    $value.ToString($format, $culture)
                                } elseif ($value -is [DBNull]) { $null } else { $value }
                            }
                            $rows.Add(@($row))
                        }
                        if ($reader.NextResult()) { throw "Multiple result sets for $id in round $round." }
                        $case.rows = @($rows.ToArray())
                        $case.status = 'executed'
                        $case.correct = Test-ResultRows $case.rows $expected.$id
                    } finally { $reader.Dispose() }
                } catch [System.Data.SqlClient.SqlException] {
                    $case.status = 'sql-error'
                    $case.errorNumbers = @($_.Exception.Errors | ForEach-Object Number)
                } finally {
                    $command.Dispose()
                    $tx.Rollback()
                    $tx.Dispose()
                }
            }
            [pscustomobject]$case
        }
        $sqlBytes = $utf8.GetBytes(($sql -replace "`r`n?", "`n"))
        $sqlStream = [IO.MemoryStream]::new($sqlBytes)
        try { $sqlHash = (Get-FileHash -InputStream $sqlStream -Algorithm SHA256).Hash.ToLowerInvariant() }
        finally { $sqlStream.Dispose() }
        $summary = [ordered]@{
            round = $round
            sqlServerVersion = $version
            sqlSha256 = $sqlHash
            executable = @($results | Where-Object status -eq 'executed').Count
            correct = @($results | Where-Object correct).Count
            results = @($results)
        }
        $destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath(
            (Join-Path $OutputDirectory "round-$round-results.json"))
        [IO.File]::WriteAllText($destination, (($summary | ConvertTo-Json -Depth 12) + [Environment]::NewLine), $utf8)
        Write-Output "ROUND_$round executable=$($summary.executable) correct=$($summary.correct) total=$($results.Count)"
    }
} finally {
    # Pooling is disabled. Closing this connection ends its impersonation context.
    $admin.Dispose()
    $connection.Dispose()
}
