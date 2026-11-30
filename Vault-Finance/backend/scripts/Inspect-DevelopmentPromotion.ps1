[CmdletBinding()]
param(
    [ValidateSet('Before', 'After')][string]$Phase = 'Before',
    [switch]$ComparePreparationBaseline
)

# Read-only SQL inspection. Local metadata/count evidence is written only under .local.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$taskRoot = if ([string]::IsNullOrWhiteSpace($PSScriptRoot)) { (Resolve-Path '.').Path }
    else { (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path }
if (-not (Test-Path -LiteralPath (Join-Path $taskRoot 'VaultFinance.slnx'))) {
    throw 'Run from Vault-Finance when invoking the read-only script as a script block.'
}
$taskMigrations = @(Get-ChildItem (Join-Path $taskRoot 'backend/src/VaultFinance.Infrastructure/Persistence/Migrations') -File |
    Where-Object Name -Match '^\d{14}_[^.]+\.cs$' | Sort-Object Name | ForEach-Object BaseName)
if ($taskMigrations.Count -ne 8 -or $taskMigrations[0] -cne '20261123172009_InitialPersistence' -or
    $taskMigrations[-1] -cne '20261124181610_FinancialJournalInspection') {
    throw 'Migration inventory changed. Review this promotion procedure again.'
}

$taskConnectionValue = [Environment]::GetEnvironmentVariable('ConnectionStrings__DefaultConnection')
if ([string]::IsNullOrWhiteSpace($taskConnectionValue)) {
    try {
        [xml]$taskProject = Get-Content (Join-Path $taskRoot 'backend/src/VaultFinance.Api/VaultFinance.Api.csproj')
        $taskSecretId = $taskProject.SelectSingleNode('//UserSecretsId').InnerText
        $taskSecrets = Get-Content (Join-Path $env:APPDATA ('Microsoft/UserSecrets/' + $taskSecretId + '/secrets.json')) -Raw | ConvertFrom-Json
        $taskFlat = $taskSecrets.PSObject.Properties['ConnectionStrings:DefaultConnection']
        if ($null -ne $taskFlat) { $taskConnectionValue = [string]$taskFlat.Value }
        else {
            $taskNested = $taskSecrets.PSObject.Properties['ConnectionStrings']
            if ($null -ne $taskNested) {
                $taskEntry = $taskNested.Value.PSObject.Properties['DefaultConnection']
                if ($null -ne $taskEntry) { $taskConnectionValue = [string]$taskEntry.Value }
            }
        }
    } catch { throw 'Could not read the API DefaultConnection securely; no configuration value is printed.' }
}
try {
    $taskBuilder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $taskBuilder.set_ConnectionString($taskConnectionValue)
} catch { throw 'DefaultConnection is missing/invalid; no configuration value is printed.' }
if ($taskBuilder.InitialCatalog -cne 'VaultFinanceDb' -or -not $taskBuilder.IntegratedSecurity -or
    $taskBuilder.DataSource -notin @('localhost\SQLEXPRESS', 'DRAGON\SQLEXPRESS', '.\SQLEXPRESS') -or
    -not [string]::IsNullOrWhiteSpace($taskBuilder.AttachDBFilename) -or
    -not [string]::IsNullOrWhiteSpace($taskBuilder.FailoverPartner) -or $taskBuilder.UserInstance) {
    throw 'Refused: expected existing local VaultFinanceDb, Windows authentication, no attach/failover/user-instance.'
}
Write-Output ('Configured target: {0}; VaultFinanceDb; Development workflow. TLS flags preserved: Encrypt={1}, TrustServerCertificate={2}.' -f
    $taskBuilder.DataSource, $taskBuilder.Encrypt, $taskBuilder.TrustServerCertificate)
if ($env:ASPNETCORE_ENVIRONMENT -and $env:ASPNETCORE_ENVIRONMENT -cne 'Development') { throw 'Unexpected ASPNETCORE_ENVIRONMENT.' }
if ($env:DOTNET_ENVIRONMENT -and $env:DOTNET_ENVIRONMENT -cne 'Development') { throw 'Unexpected DOTNET_ENVIRONMENT.' }

foreach ($taskCatalog in @('VaultFinanceDb', 'VaultFinanceJournalTests')) {
    # The second catalog is an explicit read-only comparison, never an EF/default-connection target.
    $taskBuilder.set_InitialCatalog($taskCatalog)
    $taskConnection = New-Object System.Data.SqlClient.SqlConnection($taskBuilder.ConnectionString)
    try {
        $taskConnection.Open()
        $taskCommand = $taskConnection.CreateCommand()
        $taskCommand.CommandTimeout = 15
        $taskCommand.CommandText = @'
SELECT CONVERT(nvarchar(128),SERVERPROPERTY('MachineName')) AS machine,
       CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')) AS instance,
       CONVERT(nvarchar(128),SERVERPROPERTY('ServerName')) AS server,
       DB_NAME() AS catalog, CONVERT(varchar(32),SERVERPROPERTY('ProductVersion')) AS version,
       IS_SRVROLEMEMBER('sysadmin') AS sysadmin, IS_MEMBER('db_owner') AS dbOwner,
       HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','CONTROL') AS databaseControl,
       recovery_model_desc AS recoveryModel, state_desc AS databaseState,
       compatibility_level AS compatibilityLevel, CONVERT(nvarchar(260),SERVERPROPERTY('InstanceDefaultBackupPath')) AS backupDirectory,
       (SELECT CONVERT(nvarchar(128),value) FROM sys.extended_properties
          WHERE class=0 AND name=N'VaultFinance.TestDatabaseOwner') AS testOwnershipMarker
FROM sys.databases WHERE database_id=DB_ID()
FOR JSON PATH,WITHOUT_ARRAY_WRAPPER;
'@
        $taskIdentity = ([string]$taskCommand.ExecuteScalar()) | ConvertFrom-Json
        if ($taskIdentity.machine -cne 'DRAGON' -or $taskIdentity.instance -cne 'SQLEXPRESS' -or
            $taskIdentity.catalog -cne $taskCatalog -or $taskIdentity.databaseState -cne 'ONLINE' -or
            $taskIdentity.compatibilityLevel -ne 150) { throw 'Live SQL identity/state differs from the reviewed local target.' }
        if ($taskCatalog -eq 'VaultFinanceJournalTests' -and
            $taskIdentity.testOwnershipMarker -cne 'VaultFinance.JournalPersistenceTests.v1') { throw 'Test catalog ownership marker differs.' }
        Write-Output ($taskIdentity | ConvertTo-Json -Compress)

        $taskCommand.CommandText = 'SELECT MigrationId FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;'
        $taskReader = $taskCommand.ExecuteReader()
        $taskHistory = @()
        try { while ($taskReader.Read()) { $taskHistory += $taskReader.GetString(0) } } finally { $taskReader.Dispose() }
        $taskExpected = if ($taskCatalog -eq 'VaultFinanceDb' -and $Phase -eq 'Before') { @($taskMigrations[0]) } else { $taskMigrations }
        if (($taskHistory -join '|') -cne ($taskExpected -join '|')) { throw 'Unexpected/non-prefix migration history; stop for investigation.' }
        Write-Output ($taskCatalog + ' history: ' + ($taskHistory -join ', '))
        if ($taskCatalog -eq 'VaultFinanceDb') {
            Write-Output ('Pending: ' + (($taskMigrations | Where-Object { $_ -cnotin $taskHistory }) -join ', '))
            # No personal row values or financial payloads are exported.
            $taskCommand.CommandText = @'
SELECT (SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId FOR JSON PATH) AS migrations,
       (SELECT s.name AS [schema],o.name,o.type,CONVERT(varchar(33),o.modify_date,126) AS modified,
               (SELECT SUM(row_count) FROM sys.dm_db_partition_stats p WHERE p.object_id=o.object_id AND p.index_id IN(0,1)) AS rows
        FROM sys.objects o JOIN sys.schemas s ON s.schema_id=o.schema_id WHERE o.is_ms_shipped=0
        ORDER BY s.name,o.name,o.type FOR JSON PATH) AS objects
FOR JSON PATH,WITHOUT_ARRAY_WRAPPER;
'@
            $taskReader = $taskCommand.ExecuteReader()
            $taskPayload = New-Object Text.StringBuilder
            try { while ($taskReader.Read()) { [void]$taskPayload.Append($taskReader.GetString(0)) } } finally { $taskReader.Dispose() }
            $taskBaseline = Join-Path $taskRoot '.local/development-promotion-preparation-baseline.json'
            if ($ComparePreparationBaseline) {
                if ($Phase -ne 'Before' -or -not (Test-Path -LiteralPath $taskBaseline)) { throw 'Preparation comparison needs a Before baseline.' }
                if ($taskPayload.ToString() -cne ([IO.File]::ReadAllText($taskBaseline)).Trim()) { throw 'Development metadata/counts/history changed during preparation.' }
                Write-Output 'Preparation baseline unchanged: metadata, table counts and history (not a full row-content checksum).'
            } elseif ($Phase -eq 'Before') {
                # Fail rather than overwrite earlier evidence. An operator can archive it under an explicitly new name.
                $taskDirectory = [IO.Directory]::CreateDirectory((Join-Path $taskRoot '.local'))
                $taskStream = [IO.File]::Open($taskBaseline,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                try {
                    $taskBytes = [Text.Encoding]::UTF8.GetBytes($taskPayload.ToString())
                    $taskStream.Write($taskBytes,0,$taskBytes.Length)
                } finally { $taskStream.Dispose() }
                Write-Output 'Captured a new local preparation baseline without overwriting prior evidence.'
            }
        }
    } catch [System.Data.SqlClient.SqlException] {
        # Provider messages can contain configuration; expose the native code without the message.
        throw ('Read-only SQL inspection failed for ' + $taskCatalog + ' (SQL error ' + $_.Exception.Number + '). No migration was executed.')
    } finally { $taskConnection.Dispose() }
}
