[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$StorageAclEvidencePath,
    [switch]$ExecuteAuthorizedRecovery
)

# Explicitly authorized backup + NEW database restore only. No migration, deletion, ACL or TLS changes.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (-not $ExecuteAuthorizedRecovery) { throw 'Separate explicit backup/recovery authorization is required.' }
$taskRoot=if([string]::IsNullOrWhiteSpace($PSScriptRoot)){(Resolve-Path '.').Path}else{(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path}
if(-not (Test-Path -LiteralPath (Join-Path $taskRoot 'VaultFinance.slnx'))){throw 'Unexpected repository root.'}
$taskEvidenceFile=(Resolve-Path -LiteralPath $StorageAclEvidencePath).Path
$taskLocalRoot=[IO.Path]::GetFullPath((Join-Path $taskRoot '.local'))+[IO.Path]::DirectorySeparatorChar
if(-not $taskEvidenceFile.StartsWith($taskLocalRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'ACL evidence must be a reviewed local report.'}
$taskStorage='C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\DATA'
$taskServiceSid='S-1-5-80-3880006512-4290199581-1648723128-3569869737-3631323133'
$taskAcl=@((Get-Content -LiteralPath $taskEvidenceFile -Raw | ConvertFrom-Json) | Where-Object {$_.Path -ceq $taskStorage})
if($taskAcl.Count -ne 1 -or -not $taskAcl[0].Exists -or -not $taskAcl[0].AclProtected -or $taskAcl[0].IsReparsePoint){throw 'Storage path/ACL protection check failed.'}
$taskAclTime=[DateTimeOffset]::Parse($taskAcl[0].CapturedAtUtc)
if(([DateTimeOffset]::UtcNow-$taskAclTime).TotalMinutes -gt 30 -or $taskAclTime -gt [DateTimeOffset]::UtcNow.AddMinutes(1)){throw 'ACL evidence is stale or future-dated; repeat the read-only inspection.'}
if($taskAcl[0].ServiceSid -cne $taskServiceSid){throw 'SQL service SID differs.'}
$taskRules=@($taskAcl[0].Rules)
if(@($taskRules | Where-Object {$_.AccessType -eq 'Deny'}).Count -gt 0){throw 'A DENY requires an effective-permission review.'}
if(@($taskRules | Where-Object {$_.AccessType -eq 'Allow' -and $_.Sid -in @('S-1-1-0','S-1-5-11','S-1-5-32-545')}).Count -gt 0){throw 'Broad user access makes this backup location unsuitable.'}
if(@($taskRules | Where-Object {$_.Sid -ceq $taskServiceSid -and $_.AccessType -eq 'Allow' -and $_.Rights -eq 'FullControl' -and $_.Propagation -eq 'None' -and $_.Inheritance -match 'ObjectInherit'}).Count -ne 1){throw 'An applicable inheritable SQL-service FullControl grant is required by this reviewed local path.'}

# Reuse only the reviewed secure configuration loader, never its migration/history loop.
$taskLoader=Get-Content (Join-Path $taskRoot 'backend/scripts/Inspect-DevelopmentPromotion.ps1') -Raw
$taskLoaderEnd=$taskLoader.IndexOf('foreach ($taskCatalog in @(')
if($taskLoaderEnd -lt 1){throw 'Reviewed read-only configuration loader boundary changed.'}
. ([scriptblock]::Create($taskLoader.Substring(0,$taskLoaderEnd)))
$taskBuilder.set_Pooling($false)
$taskBuilder.set_ApplicationName('VaultFinance.RecoveryRehearsal.'+[Guid]::NewGuid().ToString('N'))
$taskSourceConnectionValue=$taskBuilder.ConnectionString
$taskUtc=[DateTime]::UtcNow
$taskRun=$taskUtc.ToString('yyyyMMddTHHmmssfffZ')+'_'+[Guid]::NewGuid().ToString('N')
$taskRecoveredName='VaultFinanceRecovery_'+$taskRun
if($taskRecoveredName -cnotmatch '^VaultFinanceRecovery_\d{8}T\d{9}Z_[a-f0-9]{32}$'){throw 'Unexpected new database name.'}
$taskBackupPath=Join-Path $taskStorage ('VaultFinanceDb_COPYONLY_'+$taskRun+'.bak')
$taskReportPath=Join-Path $taskRoot ('.local/recovery-'+$taskRun+'.json')
$taskTables=@('Accounts','AspNetRoleClaims','AspNetRoles','AspNetUserClaims','AspNetUserLogins','AspNetUserRoles','AspNetUserTokens','AspNetUsers','__EFMigrationsHistory')
$taskReport=[ordered]@{Run=$taskRun;StartedAtUtc=[DateTime]::UtcNow.ToString('O');Status='Running';Storage=$taskStorage;
    AclEvidence=(Split-Path -Leaf $taskEvidenceFile);BackupPath=$taskBackupPath;RestoredDatabase=$taskRecoveredName;
    Phases=[ordered]@{};Moves=@();NoExistingObjectDeletion=$true;NoDevelopmentMigration=$true}

function Invoke-RecoveryRows {
    param([Data.SqlClient.SqlConnection]$Connection,[string]$Sql,[hashtable]$Parameters=@{},[Data.SqlClient.SqlTransaction]$Transaction=$null,[int]$Timeout=30)
    $taskCommand=$Connection.CreateCommand();$taskCommand.CommandText=$Sql;$taskCommand.CommandTimeout=$Timeout
    if($null -ne $Transaction){$taskCommand.Transaction=$Transaction}
    foreach($taskKey in $Parameters.Keys){[void]$taskCommand.Parameters.AddWithValue($taskKey,$Parameters[$taskKey])}
    try{
        $taskReader=$taskCommand.ExecuteReader()
        try{
            while($taskReader.Read()){
                $taskRow=[ordered]@{}
                for($taskColumn=0;$taskColumn -lt $taskReader.FieldCount;$taskColumn++){
                    $taskValue=$taskReader.GetValue($taskColumn)
                    if($taskValue -is [DBNull]){$taskValue=$null}
                    elseif($taskValue -is [DateTime]){$taskValue=$taskValue.ToString('yyyy-MM-ddTHH:mm:ss.fffffff')}
                    $taskRow[$taskReader.GetName($taskColumn)]=$taskValue
                }
                [pscustomobject]$taskRow
            }
        }finally{$taskReader.Dispose()}
    }finally{$taskCommand.Dispose()}
}
function Invoke-RecoveryNonQuery {
    param([Data.SqlClient.SqlConnection]$Connection,[string]$Sql,[hashtable]$Parameters=@{},[Data.SqlClient.SqlTransaction]$Transaction=$null,[int]$Timeout=120)
    $taskCommand=$Connection.CreateCommand();$taskCommand.CommandText=$Sql;$taskCommand.CommandTimeout=$Timeout
    if($null -ne $Transaction){$taskCommand.Transaction=$Transaction}
    foreach($taskKey in $Parameters.Keys){[void]$taskCommand.Parameters.AddWithValue($taskKey,$Parameters[$taskKey])}
    try{[void]$taskCommand.ExecuteNonQuery()}finally{$taskCommand.Dispose()}
}
function Get-RecoverySchema {
    param([Data.SqlClient.SqlConnection]$Connection,[Data.SqlClient.SqlTransaction]$Transaction=$null)
    $taskCommand=$Connection.CreateCommand();$taskCommand.Transaction=$Transaction
    $taskCommand.CommandText=@'
SELECT
 (SELECT s.name AS [schema],o.name,o.type,CONVERT(varchar(33),o.modify_date,126) AS modified
  FROM sys.objects o JOIN sys.schemas s ON s.schema_id=o.schema_id WHERE o.is_ms_shipped=0 ORDER BY s.name,o.name,o.type FOR JSON PATH) AS objects,
 (SELECT s.name AS [schema],t.name AS [table],c.column_id,c.name,ty.name AS [type],c.max_length,c.precision,c.scale,c.is_nullable,c.is_identity,
         dc.definition AS [default],CONVERT(nvarchar(100),ic.seed_value) AS identitySeed,CONVERT(nvarchar(100),ic.increment_value) AS identityIncrement
  FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id JOIN sys.columns c ON c.object_id=t.object_id
  JOIN sys.types ty ON ty.user_type_id=c.user_type_id LEFT JOIN sys.default_constraints dc ON dc.object_id=c.default_object_id
  LEFT JOIN sys.identity_columns ic ON ic.object_id=c.object_id AND ic.column_id=c.column_id
  WHERE t.is_ms_shipped=0 ORDER BY s.name,t.name,c.column_id FOR JSON PATH) AS columns,
 (SELECT OBJECT_SCHEMA_NAME(i.object_id) AS [schema],OBJECT_NAME(i.object_id) AS [table],i.name,i.type_desc,i.is_unique,i.is_primary_key,
         i.is_unique_constraint,i.is_disabled,i.filter_definition
  FROM sys.indexes i JOIN sys.tables t ON t.object_id=i.object_id WHERE t.is_ms_shipped=0 AND i.index_id>0
  ORDER BY [schema],[table],i.name FOR JSON PATH) AS indexes,
 (SELECT OBJECT_SCHEMA_NAME(ic.object_id) AS [schema],OBJECT_NAME(ic.object_id) AS [table],i.name AS [index],ic.key_ordinal,ic.index_column_id,
         c.name AS [column],ic.is_descending_key,ic.is_included_column
  FROM sys.index_columns ic JOIN sys.indexes i ON i.object_id=ic.object_id AND i.index_id=ic.index_id
  JOIN sys.columns c ON c.object_id=ic.object_id AND c.column_id=ic.column_id JOIN sys.tables t ON t.object_id=ic.object_id
  WHERE t.is_ms_shipped=0 ORDER BY [schema],[table],[index],ic.index_column_id FOR JSON PATH) AS indexColumns,
 (SELECT OBJECT_SCHEMA_NAME(f.parent_object_id) AS [schema],OBJECT_NAME(f.parent_object_id) AS [table],f.name,
         OBJECT_SCHEMA_NAME(f.referenced_object_id) AS referencedSchema,OBJECT_NAME(f.referenced_object_id) AS referencedTable,
         f.delete_referential_action_desc,f.update_referential_action_desc,f.is_disabled,f.is_not_trusted,fc.constraint_column_id,
         COL_NAME(fc.parent_object_id,fc.parent_column_id) AS parentColumn,COL_NAME(fc.referenced_object_id,fc.referenced_column_id) AS referencedColumn
  FROM sys.foreign_keys f JOIN sys.foreign_key_columns fc ON fc.constraint_object_id=f.object_id
  ORDER BY [schema],[table],f.name,fc.constraint_column_id FOR JSON PATH) AS foreignKeys,
 (SELECT OBJECT_SCHEMA_NAME(parent_object_id) AS [schema],OBJECT_NAME(parent_object_id) AS [table],name,definition,is_disabled,is_not_trusted
  FROM sys.check_constraints ORDER BY [schema],[table],name FOR JSON PATH) AS checks,
 (SELECT s.name AS [schema],o.name,o.type,m.definition,m.uses_ansi_nulls,m.uses_quoted_identifier
  FROM sys.objects o JOIN sys.schemas s ON s.schema_id=o.schema_id JOIN sys.sql_modules m ON m.object_id=o.object_id
  WHERE o.is_ms_shipped=0 ORDER BY s.name,o.name,o.type FOR JSON PATH) AS modules
FOR JSON PATH,WITHOUT_ARRAY_WRAPPER;
'@
    try{
        $taskReader=$taskCommand.ExecuteReader();$taskText=New-Object Text.StringBuilder
        try{while($taskReader.Read()){[void]$taskText.Append($taskReader.GetString(0))}}finally{$taskReader.Dispose()}
        return $taskText.ToString()
    }finally{$taskCommand.Dispose()}
}
function Get-RecoveryCapture {
    param([Data.SqlClient.SqlConnection]$Connection,[Data.SqlClient.SqlTransaction]$Transaction=$null)
    $taskCounts=@(foreach($taskTable in $taskTables){
        $taskCount=@(Invoke-RecoveryRows $Connection ("SELECT COUNT_BIG(*) AS ExactRows FROM dbo.["+$taskTable+"];") @{} $Transaction)
        [pscustomobject]@{Table=$taskTable;Rows=$taskCount[0].ExactRows}
    })
    $taskHistory=@(Invoke-RecoveryRows $Connection 'SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;' @{} $Transaction)
    if($taskHistory.Count -ne 1 -or $taskHistory[0].MigrationId -cne '20261123172009_InitialPersistence'){throw 'Source/restored history is not InitialPersistence only.'}
    $taskSchema=Get-RecoverySchema $Connection $Transaction
    $taskSha=[Security.Cryptography.SHA256]::Create()
    try{$taskHash=([BitConverter]::ToString($taskSha.ComputeHash([Text.Encoding]::UTF8.GetBytes($taskSchema)))).Replace('-','')}finally{$taskSha.Dispose()}
    return [pscustomobject]@{Schema=$taskSchema;SchemaSha256=$taskHash;Counts=$taskCounts;History=$taskHistory}
}
function Assert-RecoveryNoConflict {
    param([Data.SqlClient.SqlConnection]$Connection,[string[]]$Paths,[string]$NewDatabase)
    $taskDatabase=@(Invoke-RecoveryRows $Connection 'SELECT COUNT(*) AS Existing FROM sys.databases WHERE name=@name;' @{'@name'=$NewDatabase})
    if($taskDatabase[0].Existing -ne 0){throw 'Recovery database already exists; refusing restoration.'}
    foreach($taskPath in $Paths){
        if([IO.Path]::GetDirectoryName($taskPath) -cne $taskStorage -or $taskPath.Length -gt 259){throw 'Unexpected storage path/length.'}
        $taskFile=@(Invoke-RecoveryRows $Connection 'SELECT file_exists,file_is_a_directory,parent_directory_exists FROM sys.dm_os_file_exists(@path);' @{'@path'=$taskPath})
        if($taskFile[0].file_exists -ne 0 -or $taskFile[0].file_is_a_directory -ne 0 -or $taskFile[0].parent_directory_exists -ne 1){throw 'A target path already exists or its parent is unavailable.'}
        $taskAttached=@(Invoke-RecoveryRows $Connection 'SELECT COUNT(*) AS Existing FROM sys.master_files WHERE physical_name=@path;' @{'@path'=$taskPath})
        if($taskAttached[0].Existing -ne 0){throw 'A path belongs to an existing database.'}
    }
}
function Assert-RecoveryQuiescence {
    param([Data.SqlClient.SqlConnection]$Connection,[int]$GuardSpid,[Data.SqlClient.SqlTransaction]$Transaction=$null)
    $taskSessions=@(Invoke-RecoveryRows $Connection @'
SELECT COUNT(*) AS Others FROM sys.dm_exec_sessions s WHERE s.is_user_process=1 AND s.session_id NOT IN(@@SPID,@guard)
 AND (s.database_id=DB_ID(N'VaultFinanceDb') OR EXISTS(SELECT 1 FROM sys.dm_exec_requests r WHERE r.session_id=s.session_id AND r.database_id=DB_ID(N'VaultFinanceDb'))
 OR EXISTS(SELECT 1 FROM sys.dm_tran_session_transactions st JOIN sys.dm_tran_database_transactions dt ON dt.transaction_id=st.transaction_id
           WHERE st.session_id=s.session_id AND dt.database_id=DB_ID(N'VaultFinanceDb')));
'@ @{'@guard'=$GuardSpid} $Transaction)
    if($taskSessions[0].Others -ne 0){throw 'Another development session exists; no connection is terminated.'}
    $taskProcesses=@(Get-CimInstance Win32_Process | Where-Object {$_.Name -eq 'VaultFinance.Api.exe' -or ($_.Name -eq 'dotnet.exe' -and $_.CommandLine -match 'VaultFinance[.]Api')})
    $taskListeners=@(Get-NetTCPConnection -State Listen -LocalPort 7143,5102 -ErrorAction SilentlyContinue)
    if($taskProcesses.Count -ne 0 -or $taskListeners.Count -ne 0){throw 'API process/listener exists; stop it explicitly before a later run.'}
}

$taskGuard=New-Object Data.SqlClient.SqlConnection($taskSourceConnectionValue)
$taskWork=New-Object Data.SqlClient.SqlConnection($taskSourceConnectionValue)
$taskRestored=$null;$taskReadTransaction=$null
try{
    $taskGuard.Open();$taskWork.Open()
    $taskGuardId=@(Invoke-RecoveryRows $taskGuard 'SELECT @@SPID AS Id;')[0].Id
    $taskIdentityRows=@(Invoke-RecoveryRows $taskWork @'
SELECT CONVERT(nvarchar(128),SERVERPROPERTY('ServerName')) AS ServerName,CONVERT(nvarchar(128),SERVERPROPERTY('MachineName')) AS MachineName,
 CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')) AS InstanceName,DB_NAME() AS DatabaseName,
 CONVERT(nvarchar(260),SERVERPROPERTY('InstanceDefaultBackupPath')) AS DefaultBackupPath,
 CONVERT(nvarchar(260),SERVERPROPERTY('InstanceDefaultDataPath')) AS DefaultDataPath,
 CONVERT(varchar(32),SERVERPROPERTY('ProductVersion')) AS Version,state_desc,recovery_model_desc,compatibility_level,
 IS_SRVROLEMEMBER('sysadmin') AS OperatorSysadmin FROM sys.databases WHERE database_id=DB_ID();
'@)
    $taskIdentityRow=$taskIdentityRows[0]
    if($taskIdentityRow.MachineName -cne 'DRAGON' -or $taskIdentityRow.InstanceName -cne 'SQLEXPRESS' -or $taskIdentityRow.DatabaseName -cne 'VaultFinanceDb' -or
       $taskIdentityRow.state_desc -cne 'ONLINE' -or $taskIdentityRow.compatibility_level -ne 150){throw 'Live source identity/state mismatch.'}
    $taskService=@(Invoke-RecoveryRows $taskWork "SELECT service_account,status_desc FROM sys.dm_server_services WHERE servicename=N'SQL Server (SQLEXPRESS)';")
    if($taskService.Count -ne 1 -or $taskService[0].service_account -ine 'NT Service\MSSQL$SQLEXPRESS' -or $taskService[0].status_desc -cne 'Running'){throw 'Live SQL service identity/state mismatch.'}
    $taskReport['Source']=$taskIdentityRow;$taskReport['Service']=$taskService[0]
    # Execute only the reviewed READ-ONLY preflight, never the promotion wrapper or generated SQL.
    [void]@(Invoke-RecoveryRows $taskWork (Get-Content (Join-Path $taskRoot 'backend/scripts/sql/DevelopmentFinancialPromotion.Preflight.sql') -Raw))
    Assert-RecoveryQuiescence $taskWork $taskGuardId
    $taskFiles=@(Invoke-RecoveryRows $taskWork 'SELECT file_id,name,type_desc,physical_name,CONVERT(bigint,size)*8192 AS AllocatedBytes FROM sys.database_files ORDER BY file_id;')
    if(@($taskFiles | Where-Object {$_.type_desc -notin @('ROWS','LOG') -or -not $_.physical_name.StartsWith($taskStorage+'\',[StringComparison]::OrdinalIgnoreCase)}).Count -ne 0){throw 'Unexpected source file type/location.'}
    $taskVolumes=@(Invoke-RecoveryRows $taskWork 'SELECT DISTINCT vs.volume_mount_point,vs.total_bytes,vs.available_bytes FROM sys.database_files f CROSS APPLY sys.dm_os_volume_stats(DB_ID(),f.file_id) vs;')
    $taskAllocation=[long](($taskFiles | Measure-Object AllocatedBytes -Sum).Sum)
    $taskReserve=[long](1GB+3*$taskAllocation)
    if($taskVolumes.Count -ne 1 -or $taskVolumes[0].volume_mount_point -cne 'C:\' -or $taskVolumes[0].available_bytes -lt $taskReserve){throw 'Storage volume/capacity gate failed.'}
    $taskReport['SourceFiles']=$taskFiles;$taskReport['VolumeBefore']=$taskVolumes[0];$taskReport['RequiredFreeBytes']=$taskReserve
    Assert-RecoveryNoConflict $taskWork @($taskBackupPath) $taskRecoveredName
    # Read-only table S locks retain the corresponding source capture through backup/validation.
    # No SINGLE_USER, KILL, service stop, DML or database isolation option is used.
    $taskReadTransaction=$taskGuard.BeginTransaction([Data.IsolationLevel]::Serializable)
    foreach($taskTable in $taskTables){[void]@(Invoke-RecoveryRows $taskGuard ("SELECT COUNT_BIG(*) AS ExactRows FROM dbo.["+$taskTable+"] WITH(TABLOCK,HOLDLOCK);") @{} $taskReadTransaction)}
    $taskBefore=Get-RecoveryCapture $taskGuard $taskReadTransaction
    $taskReport['SourceBefore']=$taskBefore;$taskReport['MaintenanceCaptureAtUtc']=[DateTime]::UtcNow.ToString('O')
    Assert-RecoveryQuiescence $taskWork $taskGuardId
    $taskTimer=[Diagnostics.Stopwatch]::StartNew()
    Invoke-RecoveryNonQuery $taskWork @'
BACKUP DATABASE [VaultFinanceDb] TO DISK=@file
WITH COPY_ONLY,CHECKSUM,NOINIT,NOFORMAT,STOP_ON_ERROR,NAME=@name;
'@ @{'@file'=$taskBackupPath;'@name'=('VaultFinance recovery '+$taskRun)}
    $taskReport.Phases['Backup']=[ordered]@{Status='Succeeded';Seconds=$taskTimer.Elapsed.TotalSeconds;CompletedAtUtc=[DateTime]::UtcNow.ToString('O')}
    Write-Output ('COPY_ONLY/CHECKSUM backup completed: '+$taskBackupPath)
    $taskHeader=@(Invoke-RecoveryRows $taskWork 'RESTORE HEADERONLY FROM DISK=@file;' @{'@file'=$taskBackupPath})
    if($taskHeader.Count -ne 1 -or $taskHeader[0].DatabaseName -cne 'VaultFinanceDb' -or $taskHeader[0].ServerName -cne $taskIdentityRow.ServerName -or
       $taskHeader[0].BackupType -ne 1 -or $taskHeader[0].Position -ne 1 -or -not $taskHeader[0].IsCopyOnly -or
       -not $taskHeader[0].HasBackupChecksums -or $taskHeader[0].IsDamaged){throw 'Backup header origin/type/checksum verification failed.'}
    $taskReport['BackupHeader']=$taskHeader[0]
    $taskTimer.Restart()
    Invoke-RecoveryNonQuery $taskWork 'RESTORE VERIFYONLY FROM DISK=@file WITH FILE=1,CHECKSUM,STOP_ON_ERROR;' @{'@file'=$taskBackupPath}
    $taskReport.Phases['VerifyOnly']=[ordered]@{Status='Succeeded';Seconds=$taskTimer.Elapsed.TotalSeconds}
    $taskFileList=@(Invoke-RecoveryRows $taskWork 'RESTORE FILELISTONLY FROM DISK=@file WITH FILE=1;' @{'@file'=$taskBackupPath})
    if($taskFileList.Count -ne $taskFiles.Count){throw 'Backup file list differs from the captured source file inventory.'}
    $taskMoves=@();$taskMoveSql=@();$taskRestoreParams=@{'@file'=$taskBackupPath};$taskNumber=0
    foreach($taskFile in $taskFileList){
        if($taskFile.Type -cnotin @('D','L') -or -not $taskFile.IsPresent -or @($taskFiles | Where-Object {$_.name -ceq $taskFile.LogicalName}).Count -ne 1){throw 'Unexpected logical backup file.'}
        $taskExtension=if($taskFile.Type -ceq 'L'){'.ldf'}elseif($taskNumber -eq 0){'.mdf'}else{'.ndf'}
        $taskDestination=Join-Path $taskStorage ($taskRecoveredName+'_'+$taskFile.FileId+$taskExtension)
        $taskMoves+=[pscustomobject]@{LogicalName=$taskFile.LogicalName;Type=$taskFile.Type;OriginalPath=$taskFile.PhysicalName;NewPath=$taskDestination;Bytes=$taskFile.Size}
        $taskMoveSql+=('MOVE @logical'+$taskNumber+' TO @destination'+$taskNumber)
        $taskRestoreParams['@logical'+$taskNumber]=$taskFile.LogicalName;$taskRestoreParams['@destination'+$taskNumber]=$taskDestination
        $taskNumber++
    }
    $taskReport['Moves']=$taskMoves
    Assert-RecoveryNoConflict $taskWork @($taskMoves | ForEach-Object NewPath) $taskRecoveredName
    $taskMasterBuilder=New-Object Data.SqlClient.SqlConnectionStringBuilder($taskSourceConnectionValue);$taskMasterBuilder.set_InitialCatalog('master')
    $taskMaster=New-Object Data.SqlClient.SqlConnection($taskMasterBuilder.ConnectionString)
    try{
        $taskMaster.Open();Assert-RecoveryNoConflict $taskMaster @($taskMoves | ForEach-Object NewPath) $taskRecoveredName
        # Database name is generated/strictly allowlisted; file/logical paths are parameters.
        $taskRestoreSql='RESTORE DATABASE ['+$taskRecoveredName+'] FROM DISK=@file WITH FILE=1,'+($taskMoveSql -join ',')+',RECOVERY,CHECKSUM,STOP_ON_ERROR;'
        $taskTimer.Restart();Invoke-RecoveryNonQuery $taskMaster $taskRestoreSql $taskRestoreParams
        $taskReport.Phases['Restore']=[ordered]@{Status='Succeeded';Seconds=$taskTimer.Elapsed.TotalSeconds;CompletedAtUtc=[DateTime]::UtcNow.ToString('O')}
    }finally{$taskMaster.Dispose()}
    Write-Output ('New database restored: '+$taskRecoveredName)
    $taskRestoredBuilder=New-Object Data.SqlClient.SqlConnectionStringBuilder($taskSourceConnectionValue);$taskRestoredBuilder.set_InitialCatalog($taskRecoveredName)
    $taskRestored=New-Object Data.SqlClient.SqlConnection($taskRestoredBuilder.ConnectionString);$taskRestored.Open()
    $taskActualFiles=@(Invoke-RecoveryRows $taskRestored 'SELECT name,physical_name FROM sys.database_files ORDER BY file_id;')
    if($taskActualFiles.Count -ne $taskMoves.Count){throw 'Restored physical-file count differs.'}
    foreach($taskActualFile in $taskActualFiles){if(@($taskMoves | Where-Object {$_.LogicalName -ceq $taskActualFile.name -and $_.NewPath -ceq $taskActualFile.physical_name}).Count -ne 1){throw 'Restored path differs from the verified MOVE map.'}}
    $taskReport['RestoredFiles']=$taskActualFiles
    $taskTimer.Restart()
    $taskCheckDb=@(Invoke-RecoveryRows $taskRestored ('DBCC CHECKDB (['+$taskRecoveredName+']) WITH NO_INFOMSGS,ALL_ERRORMSGS,TABLERESULTS;') @{} $null 120)
    if($taskCheckDb.Count -ne 0){throw 'CHECKDB returned findings; no repair is attempted.'}
    $taskReport.Phases['CheckDb']=[ordered]@{Status='Succeeded';FindingRows=$taskCheckDb.Count;Seconds=$taskTimer.Elapsed.TotalSeconds}
    $taskRestoredCapture=Get-RecoveryCapture $taskRestored
    $taskAfter=Get-RecoveryCapture $taskGuard $taskReadTransaction
    if($taskBefore.Schema -cne $taskRestoredCapture.Schema -or $taskBefore.Schema -cne $taskAfter.Schema){throw 'Schema/metadata differs between source/restore or source before/after.'}
    foreach($taskPart in @('Counts','History')){
        $taskOriginalJson=ConvertTo-Json -InputObject $taskBefore.$taskPart -Depth 6 -Compress
        if($taskOriginalJson -cne (ConvertTo-Json -InputObject $taskRestoredCapture.$taskPart -Depth 6 -Compress) -or
           $taskOriginalJson -cne (ConvertTo-Json -InputObject $taskAfter.$taskPart -Depth 6 -Compress)){throw ('Captured '+$taskPart+' differ.')}
    }
    $taskReport['RestoredCapture']=$taskRestoredCapture;$taskReport['SourceAfter']=$taskAfter
    $taskReport.Phases['Comparison']=[ordered]@{Status='Succeeded';SchemaSha256=$taskBefore.SchemaSha256;CountsEqual=$true;HistoryEqual=$true;SourceUnchanged=$true}
    Assert-RecoveryQuiescence $taskWork $taskGuardId
    $taskReport['Status']='Succeeded'
    Write-Output 'CHECKDB: zero finding rows. Source/restored schema, migration history and exact counts match.'
}catch{
    $taskReport['Status']='Failed';$taskReport['FailureType']=$_.Exception.GetType().FullName
    if($_.Exception -is [Data.SqlClient.SqlException]){$taskReport['SqlErrorNumber']=$_.Exception.Number}
    else{$taskReport['Failure']=$_.Exception.Message}
    throw
}finally{
    if($null -ne $taskReadTransaction){try{$taskReadTransaction.Rollback()}finally{$taskReadTransaction.Dispose()}}
    if($null -ne $taskRestored){$taskRestored.Dispose()};$taskWork.Dispose();$taskGuard.Dispose()
    $taskReport['FinishedAtUtc']=[DateTime]::UtcNow.ToString('O')
    $taskJson=$taskReport | ConvertTo-Json -Depth 16
    $taskOutput=[IO.File]::Open($taskReportPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$taskBytes=[Text.Encoding]::UTF8.GetBytes($taskJson);$taskOutput.Write($taskBytes,0,$taskBytes.Length)}finally{$taskOutput.Dispose()}
    Write-Output ('Recovery evidence retained: '+$taskReportPath)
}
