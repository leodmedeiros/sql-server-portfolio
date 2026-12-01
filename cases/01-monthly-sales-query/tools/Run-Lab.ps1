$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Data
$caseRoot = Split-Path -Parent $PSScriptRoot
$evidenceRoot = Join-Path $caseRoot 'results/raw'
New-Item -ItemType Directory -Path $evidenceRoot -Force | Out-Null
$connection = New-Object System.Data.SqlClient.SqlConnection
$connection.ConnectionString = 'Server=(localdb)\TrabalhoUSD;Database=master;Integrated Security=true;Connect Timeout=30;Application Name=TrabalhoUSD-PersonalCase'
$script:sqlMessages = New-Object 'System.Collections.Generic.List[string]'
$connection.add_InfoMessage({ param($sender,$eventArgs) $script:sqlMessages.Add($eventArgs.Message) })
function Invoke-LabBatch([string]$Sql) {
    $command = $connection.CreateCommand()
    $command.CommandTimeout = 300
    $command.CommandText = $Sql
    $reader = $command.ExecuteReader()
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $plans = New-Object 'System.Collections.Generic.List[string]'
    try {
        do {
            while ($reader.Read()) {
                $values = @()
                for ($col=0; $col -lt $reader.FieldCount; $col++) {
                    $value = [string]$reader.GetValue($col)
                    if ($value -like '*<ShowPlanXML*') { $plans.Add($value) }
                    else { $values += ($reader.GetName($col) + '=' + $value) }
                }
                if ($values.Count) { $lines.Add(($values -join '; ')) }
            }
        } while ($reader.NextResult())
    } finally { $reader.Close(); $command.Dispose() }
    return [pscustomobject]@{ Lines=$lines.ToArray(); Plans=$plans.ToArray() }
}
function Invoke-LabFile([string]$Name) {
    if ($Name -notin @('00-create-database.sql','01-seed.sql','04-add-index.sql','05-verify.sql')) { throw 'Arquivo não autorizado.' }
    $text = [IO.File]::ReadAllText((Join-Path $caseRoot "sql/$Name"))
    $text = [regex]::Replace($text, '(?m)^:ON ERROR EXIT\s*$', '')
    if ($text -match '(?m)^:') { throw 'Diretiva SQLCMD não suportada.' }
    $script:sqlMessages.Clear()
    $outputs = @()
    foreach ($batch in [regex]::Split($text, '(?im)^GO\s*$')) {
        if ($batch.Trim()) { $outputs += (Invoke-LabBatch $batch).Lines }
    }
    [IO.File]::WriteAllLines((Join-Path $evidenceRoot ($Name+'.txt')), [string[]]($outputs + $script:sqlMessages.ToArray()))
    Write-Output ($Name + ': ' + ($outputs -join ' | ') + ' ' + ($script:sqlMessages.ToArray() -join ' '))
}
function Get-ReportQuery([string]$Name) {
    $text = [IO.File]::ReadAllText((Join-Path $caseRoot "sql/$Name"))
    # Use only the report batch, after its guard. Instrumentation is managed separately.
    $text = $text.Substring($text.IndexOf('SET STATISTICS IO ON;') + 'SET STATISTICS IO ON;'.Length)
    $text = $text.Substring(0, $text.IndexOf('SET STATISTICS TIME OFF;'))
    return $text.Replace('SET STATISTICS TIME ON;', '')
}
$measurements = New-Object 'System.Collections.Generic.List[object]'
function Measure-Stage([string]$Stage) {
    $queries = @(
        @{ Key="baseline_$Stage"; Sql=(Get-ReportQuery '02-baseline.sql') },
        @{ Key="range_$Stage"; Sql=(Get-ReportQuery '03-range-query.sql') }
    )
    foreach ($query in $queries) { $null = Invoke-LabBatch $query.Sql }
    $null = Invoke-LabBatch 'SET STATISTICS IO ON; SET STATISTICS TIME ON;'
    for ($run=1; $run -le 5; $run++) {
        foreach ($query in $queries) {
            $script:sqlMessages.Clear()
            $result = Invoke-LabBatch $query.Sql
            $messages = $script:sqlMessages.ToArray() -join [Environment]::NewLine
            $ioMatches = [regex]::Matches($messages, "Table 'SalesOrder'\. Scan count \d+, logical reads (\d+)")
            $timeMatches = [regex]::Matches($messages, 'SQL Server Execution Times:[\s\r\n]*CPU time = (\d+) ms,\s*elapsed time = (\d+) ms')
            if ($ioMatches.Count -eq 0 -or $timeMatches.Count -eq 0) { throw 'Métricas não reconhecidas. Inspecione as mensagens antes de continuar.' }
            $reads=0L; $cpu=0L; $elapsed=0L
            foreach ($match in $ioMatches) { $reads += [long]$match.Groups[1].Value }
            foreach ($match in $timeMatches) { $cpu += [long]$match.Groups[1].Value; $elapsed += [long]$match.Groups[2].Value }
            $measurements.Add([pscustomobject]@{variant=$query.Key;run=$run;logical_reads=$reads;cpu_ms=$cpu;elapsed_ms=$elapsed;access_operator='';rows_read='';rows_returned=3;plan_file=("plans/"+$query.Key+".sqlplan")})
            [IO.File]::WriteAllText((Join-Path $evidenceRoot ($query.Key+"-$run.txt")), (($result.Lines -join [Environment]::NewLine)+[Environment]::NewLine+$messages))
        }
    }
    $null = Invoke-LabBatch 'SET STATISTICS TIME OFF; SET STATISTICS IO OFF;'
    $planRoot = Join-Path $caseRoot 'results/plans'
    New-Item -ItemType Directory -Path $planRoot -Force | Out-Null
    foreach ($query in $queries) {
        $null = Invoke-LabBatch 'SET STATISTICS XML ON;'
        try { $result = Invoke-LabBatch $query.Sql }
        finally { $null = Invoke-LabBatch 'SET STATISTICS XML OFF;' }
        if ($result.Plans.Count -ne 1) { throw 'Plano de execução não capturado.' }
        [IO.File]::WriteAllText((Join-Path $planRoot ($query.Key+'.sqlplan')), $result.Plans[0])
        [xml]$planXml = $result.Plans[0]
        $namespaces = [System.Xml.XmlNamespaceManager]::new($planXml.NameTable)
        $namespaces.AddNamespace('s','http://schemas.microsoft.com/sqlserver/2004/07/showplan')
        $accessNodes = @($planXml.SelectNodes("//s:RelOp[@PhysicalOp='Index Seek' or @PhysicalOp='Index Scan' or @PhysicalOp='Clustered Index Scan']", $namespaces))
        if ($accessNodes.Count -ne 1) { throw 'Formato do plano mudou; revisar antes de extrair métricas.' }
        $actualRead = 0L
        foreach ($counter in $accessNodes[0].SelectNodes('./s:RunTimeInformation/s:RunTimeCountersPerThread', $namespaces)) {
            $actualRead += [long]$counter.GetAttribute('ActualRowsRead')
        }
        foreach ($record in $measurements) {
            if ($record.variant -eq $query.Key) {
                $record.access_operator = $accessNodes[0].GetAttribute('PhysicalOp')
                $record.rows_read = $actualRead
            }
        }
    }
    Write-Output "Medições concluídas: $Stage"
}
try {
    $connection.Open()
    $check = $connection.CreateCommand()
    $check.CommandText = "SELECT CONVERT(int, SERVERPROPERTY('IsLocalDB'))"
    if ([int]$check.ExecuteScalar() -ne 1) { throw 'A conexão não é LocalDB.' }
    $check.CommandText = "SELECT COUNT(*) FROM sys.databases WHERE name=N'PortfolioSalesLab'"
    if ([int]$check.ExecuteScalar() -ne 0) { throw 'O banco já existe. Não substituir nem repetir a preparação automaticamente.' }
    $check.Dispose()
    Invoke-LabFile '00-create-database.sql'
    Invoke-LabFile '01-seed.sql'
    Invoke-LabFile '05-verify.sql'
    Measure-Stage 'no_index'
    Invoke-LabFile '04-add-index.sql'
    Invoke-LabFile '05-verify.sql'
    Measure-Stage 'with_index'
    $measurements | Export-Csv -LiteralPath (Join-Path $caseRoot 'results/measurements.csv') -NoTypeInformation -Encoding UTF8
    $environment = Invoke-LabBatch "SELECT CONVERT(nvarchar(100),SERVERPROPERTY('ProductVersion')) AS EngineVersion, CONVERT(nvarchar(100),SERVERPROPERTY('Edition')) AS Edition, compatibility_level AS CompatibilityLevel FROM sys.databases WHERE name=N'PortfolioSalesLab';"
    [IO.File]::WriteAllLines((Join-Path $evidenceRoot 'environment.txt'), $environment.Lines)
    $environment.Lines | Write-Output
    Write-Output 'Testes e medições concluídos. Nenhum push executado.'
} finally { $connection.Dispose() }
