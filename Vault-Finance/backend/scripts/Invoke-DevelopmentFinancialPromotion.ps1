[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RecoveryEvidencePath,
    [switch]$ExecuteAuthorizedPromotion
)

# Default is READ-ONLY preflight. Explicit execution invokes the reviewed SQLCMD wrapper ONCE.
# No API start, credential/provisioning command, financial command, restore or cleanup is performed.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$taskRoot=if([string]::IsNullOrWhiteSpace($PSScriptRoot)){(Resolve-Path '.').Path}else{(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path}
if(-not(Test-Path -LiteralPath (Join-Path $taskRoot 'VaultFinance.slnx'))){throw 'Unexpected repository root.'}
$taskEvidenceFile=(Resolve-Path -LiteralPath $RecoveryEvidencePath).Path
if(-not $taskEvidenceFile.StartsWith([IO.Path]::GetFullPath((Join-Path $taskRoot '.local'))+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Recovery evidence must be a reviewed local file.'}
$taskRecovery=Get-Content -LiteralPath $taskEvidenceFile -Raw | ConvertFrom-Json
if($taskRecovery.Status -cne 'Succeeded' -or $taskRecovery.Phases.CheckDb.Status -cne 'Succeeded' -or $taskRecovery.Phases.Restore.Status -cne 'Succeeded'){throw 'A successful real recovery rehearsal is required.'}
if($taskRecovery.RestoredDatabase -cnotmatch '^VaultFinanceRecovery_\d{8}T\d{9}Z_[a-f0-9]{32}$'){throw 'Unreviewed recovery database.'}

# Import only three pure command/capture function definitions; never execute the recovery driver.
$taskRecoverySource=Get-Content (Join-Path $taskRoot 'backend/scripts/Invoke-DevelopmentRecoveryRehearsal.ps1') -Raw
$taskAst=[Management.Automation.Language.Parser]::ParseInput($taskRecoverySource,[ref]$null,[ref]$null)
$taskFunctions=@($taskAst.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst]},$false) |
    Where-Object {$_.Name -in @('Invoke-RecoveryRows','Invoke-RecoveryNonQuery','Get-RecoverySchema')})
if($taskFunctions.Count -ne 3){throw 'Reviewed helper function inventory changed.'}
foreach($taskFunction in $taskFunctions){. ([scriptblock]::Create($taskFunction.Extent.Text))}
$taskLoader=Get-Content (Join-Path $taskRoot 'backend/scripts/Inspect-DevelopmentPromotion.ps1') -Raw
$taskBoundary=$taskLoader.IndexOf('foreach ($taskCatalog in @(')
if($taskBoundary -lt 1){throw 'Reviewed secure loader boundary changed.'}
. ([scriptblock]::Create($taskLoader.Substring(0,$taskBoundary)))
if(-not $taskBuilder.Encrypt -or -not $taskBuilder.TrustServerCertificate){throw 'SQLCMD transport flags must match the reviewed local configuration; no fallback is permitted.'}
$taskBuilder.set_Pooling($false)
$taskBuilder.set_ApplicationName('VaultFinance.PromotionVerification.'+[Guid]::NewGuid().ToString('N'))
$taskConnectionValue=$taskBuilder.ConnectionString
$taskKeys=[ordered]@{
    Accounts=@('Id');AspNetRoleClaims=@('Id');AspNetRoles=@('Id');AspNetUserClaims=@('Id')
    AspNetUserLogins=@('LoginProvider','ProviderKey');AspNetUserRoles=@('UserId','RoleId')
    AspNetUserTokens=@('UserId','LoginProvider','Name');AspNetUsers=@('Id');__EFMigrationsHistory=@('MigrationId')
}
$taskRun=[DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')+'_'+[Guid]::NewGuid().ToString('N')
$taskReportPath=Join-Path $taskRoot ('.local/promotion-'+$taskRun+'.json')
$taskSqlLogRelative='.local/promotion-'+$taskRun+'.sqlcmd.log'
$taskErrorLogRelative='.local/promotion-'+$taskRun+'.stderr.log'
$taskReport=[ordered]@{Run=$taskRun;StartedAtUtc=[DateTime]::UtcNow.ToString('O');Status='Running';ExecuteRequested=[bool]$ExecuteAuthorizedPromotion;
    RecoveryEvidence=(Split-Path -Leaf $taskEvidenceFile);BackupPath=$taskRecovery.BackupPath;RecoveryDatabase=$taskRecovery.RestoredDatabase;
    Strategy='Reviewed SQLCMD wrapper, once; no EF database update';Phases=[ordered]@{};ApiStarted=$false;RuntimeProvisioned=$false}

function Get-PromotionHash([string]$Text){
    $taskSha=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($taskSha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','')}finally{$taskSha.Dispose()}
}
function Get-PromotionJson {
    param([Data.SqlClient.SqlConnection]$Connection,[string]$Sql)
    $taskCommand=$Connection.CreateCommand();$taskCommand.CommandText=$Sql;$taskCommand.CommandTimeout=60
    try{$taskReader=$taskCommand.ExecuteReader();$taskText=New-Object Text.StringBuilder
        try{while($taskReader.Read()){[void]$taskText.Append($taskReader.GetString(0))}}finally{$taskReader.Dispose()}
        return $taskText.ToString()
    }finally{$taskCommand.Dispose()}
}
function Get-PromotionRowsDigest([Data.SqlClient.SqlConnection]$Connection){
    $taskRows=@(foreach($taskTable in $taskKeys.Keys){
        $taskOrder=(@($taskKeys[$taskTable]) | ForEach-Object {'['+$_+']'}) -join ','
        # Complete ordered row serialization stays in memory. Only hashes/counts are recorded.
        $taskJson=Get-PromotionJson $Connection ('SELECT * FROM dbo.['+$taskTable+'] ORDER BY '+$taskOrder+' FOR JSON PATH,INCLUDE_NULL_VALUES;')
        $taskCount=@(Invoke-RecoveryRows $Connection ('SELECT COUNT_BIG(*) AS ExactRows FROM dbo.['+$taskTable+'];'))
        [pscustomobject]@{Table=$taskTable;Rows=$taskCount[0].ExactRows;OrderedRowsSha256=(Get-PromotionHash $taskJson)}
        $taskJson=$null
    })
    return $taskRows
}
function Get-PromotionIdentityCounters([Data.SqlClient.SqlConnection]$Connection){
    return @(Invoke-RecoveryRows $Connection "SELECT OBJECT_SCHEMA_NAME(c.object_id) AS [schema],OBJECT_NAME(c.object_id) AS [table],c.name,CONVERT(nvarchar(100),c.last_value) AS lastValue FROM sys.identity_columns c JOIN sys.tables t ON t.object_id=c.object_id WHERE t.is_ms_shipped=0 ORDER BY [schema],[table],c.name;")
}
function Assert-PromotionQuiet([Data.SqlClient.SqlConnection]$Connection){
    $taskOther=@(Invoke-RecoveryRows $Connection @'
SELECT COUNT(*) AS Others FROM sys.dm_exec_sessions s WHERE s.is_user_process=1 AND s.session_id NOT IN(@@SPID,@guard)
 AND (s.database_id=DB_ID(N'VaultFinanceDb') OR EXISTS(SELECT 1 FROM sys.dm_exec_requests r WHERE r.session_id=s.session_id AND r.database_id=DB_ID(N'VaultFinanceDb'))
 OR EXISTS(SELECT 1 FROM sys.dm_tran_session_transactions st JOIN sys.dm_tran_database_transactions dt ON dt.transaction_id=st.transaction_id
           WHERE st.session_id=s.session_id AND dt.database_id=DB_ID(N'VaultFinanceDb')));
'@ @{'@guard'=$taskGuardId})
    $taskApi=@(Get-CimInstance Win32_Process | Where-Object {$_.Name -eq 'VaultFinance.Api.exe' -or ($_.Name -eq 'dotnet.exe' -and $_.CommandLine -match 'VaultFinance[.]Api')})
    $taskPorts=@(Get-NetTCPConnection -State Listen -LocalPort 7143,5102 -ErrorAction SilentlyContinue)
    if($taskOther[0].Others -ne 0 -or $taskApi.Count -ne 0 -or $taskPorts.Count -ne 0){throw 'Maintenance gate failed: another development session/API exists. No session is terminated.'}
}
function Get-PromotionTestCapture([Data.SqlClient.SqlConnection]$Connection){
    $taskMarker=@(Invoke-RecoveryRows $Connection "SELECT CONVERT(nvarchar(128),value) AS Marker FROM sys.extended_properties WHERE class=0 AND name=N'VaultFinance.TestDatabaseOwner';")
    if($taskMarker.Count -ne 1 -or $taskMarker[0].Marker -cne 'VaultFinance.JournalPersistenceTests.v1'){throw 'Test catalog marker differs.'}
    $taskNames=@(Invoke-RecoveryRows $Connection "SELECT name FROM sys.tables WHERE is_ms_shipped=0 AND schema_id=SCHEMA_ID(N'dbo') ORDER BY name;")
    $taskCounts=@(foreach($taskName in $taskNames){
        if($taskName.name -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*$'){throw 'Unreviewed table identifier.'}
        $taskCount=@(Invoke-RecoveryRows $Connection ('SELECT COUNT_BIG(*) AS ExactRows FROM dbo.['+$taskName.name+'];'))
        [pscustomobject]@{Table=$taskName.name;Rows=$taskCount[0].ExactRows}
    })
    return [pscustomobject]@{Schema=(Get-RecoverySchema $Connection);Counts=$taskCounts;History=@(Invoke-RecoveryRows $Connection 'SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;')}
}
function Convert-PromotionSqlTokens([string]$Text){
    if($null -eq $Text){return $null}
    # Preserve quoted values/identifiers and token boundaries; ignore only comments/formatting.
    $taskPattern='--[^\n]*(?:\n|$)|/\*.*?\*/|N?''(?:''''|[^''])*''|\[(?:\]\]|[^\]])*\]|"(?:""|[^"])*"|[A-Za-z_#@][A-Za-z0-9_#$@]*|\d+(?:\.\d+)?|[^\s]'
    $taskTokens=@([regex]::Matches($Text.Replace("`r`n","`n"),$taskPattern,[Text.RegularExpressions.RegexOptions]::Singleline) |
        ForEach-Object {$_.Value} | Where-Object {-not $_.StartsWith('--') -and -not $_.StartsWith('/*')})
    return ($taskTokens -join ' ')
}
function Convert-PromotionDefinitions($Value){
    if($null -eq $Value){return}
    if($Value -is [Array]){foreach($taskElement in $Value){Convert-PromotionDefinitions $taskElement};return}
    if($Value -is [pscustomobject]){
        foreach($taskProperty in $Value.PSObject.Properties){
            if($taskProperty.Name -in @('definition','filter_definition','default') -and $taskProperty.Value -is [string]){
                $taskProperty.Value=Convert-PromotionSqlTokens $taskProperty.Value
            }else{Convert-PromotionDefinitions $taskProperty.Value}
        }
    }
}
function Assert-PromotionModules([Data.SqlClient.SqlConnection]$Connection){
    $taskExpected=@{}
    foreach($taskName in @('InitialFinancialWriter','FinancialIncomeExpenseWriter','FinancialTransferWriter','FinancialReversalWriter','FinancialOpeningCorrectionWriter','FinancialJournalInspection')){
        $taskText=Get-Content (Join-Path $taskRoot ('backend/src/VaultFinance.Infrastructure/Persistence/Migrations/Sql/'+$taskName+'.sql')) -Raw
        foreach($taskBatch in [regex]::Split($taskText,'(?m)^\s*GO\s*$')){
            $taskMatch=[regex]::Match($taskBatch,'(?im)^CREATE(?: OR ALTER)? PROCEDURE\s+\[?dbo\]?\.\[?([A-Za-z0-9_]+)\]?')
            if($taskMatch.Success){$taskExpected[$taskMatch.Groups[1].Value]=$taskBatch.Substring($taskMatch.Index)}
        }
    }
    $taskLive=@(Invoke-RecoveryRows $Connection "SELECT p.name,m.definition,m.uses_ansi_nulls,m.uses_quoted_identifier FROM sys.procedures p JOIN sys.sql_modules m ON m.object_id=p.object_id WHERE p.schema_id=SCHEMA_ID(N'dbo') ORDER BY p.name;")
    if($taskLive.Count -ne 12 -or $taskExpected.Count -ne 12){throw 'Expected exactly twelve financial modules.'}
    foreach($taskModule in $taskLive){
        if(-not $taskExpected.ContainsKey($taskModule.name)){throw 'Unexpected financial module.'}
        $taskActual=[regex]::Replace((Convert-PromotionSqlTokens $taskModule.definition),'\ACREATE OR ALTER PROCEDURE ','CREATE PROCEDURE ')
        $taskFrozen=[regex]::Replace((Convert-PromotionSqlTokens $taskExpected[$taskModule.name]),'\ACREATE OR ALTER PROCEDURE ','CREATE PROCEDURE ')
        if($taskActual -cne $taskFrozen -or -not $taskModule.uses_ansi_nulls -or -not $taskModule.uses_quoted_identifier){throw ('Module body/session metadata differs: '+$taskModule.name)}
    }
    return $taskLive.Count
}
function Write-PromotionEvidence([string]$Path,[string]$Text){
    $taskStream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$taskBytes=[Text.Encoding]::UTF8.GetBytes($Text);$taskStream.Write($taskBytes,0,$taskBytes.Length)}finally{$taskStream.Dispose()}
}

$taskSource=New-Object Data.SqlClient.SqlConnection($taskConnectionValue)
$taskRestoredBuilder=New-Object Data.SqlClient.SqlConnectionStringBuilder($taskConnectionValue);$taskRestoredBuilder.set_InitialCatalog($taskRecovery.RestoredDatabase)
$taskRestored=New-Object Data.SqlClient.SqlConnection($taskRestoredBuilder.ConnectionString)
$taskTestBuilder=New-Object Data.SqlClient.SqlConnectionStringBuilder($taskConnectionValue);$taskTestBuilder.set_InitialCatalog('VaultFinanceJournalTests')
$taskTest=New-Object Data.SqlClient.SqlConnection($taskTestBuilder.ConnectionString)
$taskFreeze=$null;$taskFreezeTransaction=$null;$taskGuardId=0
try{
    $taskSource.Open();$taskRestored.Open();$taskTest.Open()
    $taskSourceIdentity=@(Invoke-RecoveryRows $taskSource @'
SELECT CONVERT(nvarchar(128),SERVERPROPERTY('ServerName')) AS ServerName,CONVERT(nvarchar(128),SERVERPROPERTY('MachineName')) AS MachineName,
 CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')) AS InstanceName,DB_NAME() AS DatabaseName,state_desc,recovery_model_desc,compatibility_level,
 CONVERT(int,SERVERPROPERTY('IsIntegratedSecurityOnly')) AS WindowsAuthenticationOnly,IS_SRVROLEMEMBER('sysadmin') AS OperatorSysadmin
FROM sys.databases WHERE database_id=DB_ID();
'@)
    if($taskSourceIdentity[0].MachineName -cne 'DRAGON' -or $taskSourceIdentity[0].InstanceName -cne 'SQLEXPRESS' -or
       $taskSourceIdentity[0].DatabaseName -cne 'VaultFinanceDb' -or $taskSourceIdentity[0].state_desc -cne 'ONLINE'){throw 'Live target differs.'}
    $taskReport['Source']=$taskSourceIdentity[0]
    Assert-PromotionQuiet $taskSource
    [void]@(Invoke-RecoveryRows $taskSource (Get-Content (Join-Path $taskRoot 'backend/scripts/sql/DevelopmentFinancialPromotion.Preflight.sql') -Raw))
    $taskReport['SourceFilesBefore']=@(Invoke-RecoveryRows $taskSource 'SELECT name,type_desc,physical_name FROM sys.database_files ORDER BY file_id;')
    $taskVolume=@(Invoke-RecoveryRows $taskSource 'SELECT DISTINCT v.volume_mount_point,v.available_bytes FROM sys.database_files f CROSS APPLY sys.dm_os_volume_stats(DB_ID(),f.file_id) v;')
    if($taskVolume.Count -ne 1 -or $taskVolume[0].available_bytes -lt 1GB){throw 'Available capacity is insufficient.'}
    $taskReport['Volume']=$taskVolume[0]
    $taskHashes=[ordered]@{}
    foreach($taskFile in @('DevelopmentFinancialPromotion.generated.sql','DevelopmentFinancialPromotion.sql','DevelopmentFinancialPromotion.Preflight.sql','DevelopmentFinancialPromotion.Postflight.sql')){
        $taskHashes[$taskFile]=(Get-FileHash (Join-Path $taskRoot ('backend/scripts/sql/'+$taskFile)) -Algorithm SHA256).Hash
    }
    $taskApprovedHashes=@{
        'DevelopmentFinancialPromotion.generated.sql'='8874729202548DAB1536E3BEDC68303CAA77E88E0A02E38CB5E95F0A4E4D7B9D'
        'DevelopmentFinancialPromotion.sql'='799E1847104B19E20EF7E5F4CF6A05494AAF0765A5C4339445D80FB310B9666C'
        'DevelopmentFinancialPromotion.Preflight.sql'='FFBAE5BC69972A0E7944026409DA18FB78B1786150591B07C5F45DB707E11E43'
        'DevelopmentFinancialPromotion.Postflight.sql'='EAFA3BA348B3A61BF0CB9ABB86132F2DC06E8A229F02EC62AA1756FD10E67270'
    }
    foreach($taskFile in $taskHashes.Keys){if($taskHashes[$taskFile] -cne $taskApprovedHashes[$taskFile]){throw ('Reviewed artifact hash differs: '+$taskFile)}}
    $taskReport['ArtifactHashes']=$taskHashes
    $taskFreeze=New-Object Data.SqlClient.SqlConnection($taskConnectionValue);$taskFreeze.Open()
    $taskGuardId=@(Invoke-RecoveryRows $taskFreeze 'SELECT @@SPID AS Id;')[0].Id
    $taskFreezeTransaction=$taskFreeze.BeginTransaction([Data.IsolationLevel]::Serializable)
    foreach($taskTable in $taskKeys.Keys){[void]@(Invoke-RecoveryRows $taskFreeze ('SELECT COUNT_BIG(*) AS ExactRows FROM dbo.['+$taskTable+'] WITH(TABLOCK,HOLDLOCK);') @{} $taskFreezeTransaction)}
    $taskSourceSchema=Get-RecoverySchema $taskSource
    if($taskSourceSchema -cne $taskRecovery.SourceBefore.Schema -or $taskSourceSchema -cne (Get-RecoverySchema $taskRestored)){throw 'Backup schema baseline no longer matches; a new verified recovery is required.'}
    $taskRowsBefore=Get-PromotionRowsDigest $taskSource
    $taskRowsRestored=Get-PromotionRowsDigest $taskRestored
    if((ConvertTo-Json -InputObject $taskRowsBefore -Depth 6 -Compress) -cne (ConvertTo-Json -InputObject $taskRowsRestored -Depth 6 -Compress)){throw 'Complete record hashes differ from the recovered backup; refresh the backup/recovery gate.'}
    $taskCounters=Get-PromotionIdentityCounters $taskSource
    if((ConvertTo-Json -InputObject $taskCounters -Depth 6 -Compress) -cne (ConvertTo-Json -InputObject (Get-PromotionIdentityCounters $taskRestored) -Depth 6 -Compress)){throw 'Identity counters differ from the recovered backup.'}
    # Historical evidence states all application tables were empty; assert that fact, not just a new pair of equal counts.
    foreach($taskRow in $taskRowsBefore | Where-Object {$_.Table -ne '__EFMigrationsHistory'}){
        $taskOld=@($taskRecovery.SourceBefore.Counts | Where-Object {$_.Table -ceq $taskRow.Table})
        if($taskOld.Count -ne 1 -or $taskOld[0].Rows -ne 0 -or $taskRow.Rows -ne 0){throw 'Backup adequacy needs a fresh verified capture for nonempty/drifted historical data.'}
    }
    $taskReport['OriginalRowsBefore']=$taskRowsBefore;$taskReport['IdentityCountersBefore']=$taskCounters
    $taskReport['SourceSchemaBefore']=$taskSourceSchema
    $taskHeader=@(Invoke-RecoveryRows $taskSource 'RESTORE HEADERONLY FROM DISK=@file;' @{'@file'=$taskRecovery.BackupPath})
    if($taskHeader.Count -ne 1 -or $taskHeader[0].DatabaseName -cne 'VaultFinanceDb' -or -not $taskHeader[0].IsCopyOnly -or
       -not $taskHeader[0].HasBackupChecksums -or $taskHeader[0].IsDamaged -or
       [string]$taskHeader[0].BackupSetGUID -cne [string]$taskRecovery.BackupHeader.BackupSetGUID){throw 'Backup identity/header verification failed.'}
    Invoke-RecoveryNonQuery $taskSource 'RESTORE VERIFYONLY FROM DISK=@file WITH FILE=1,CHECKSUM,STOP_ON_ERROR;' @{'@file'=$taskRecovery.BackupPath}
    $taskReport.Phases['BackupAdequacy']=[ordered]@{Status='Verified';FullRecordHashesEqual=$true;IdentityCountersEqual=$true;SchemaEqual=$true;HeaderGuidMatched=$true;VerifyOnlySucceeded=$true}
    $taskTestBefore=Get-PromotionTestCapture $taskTest
    $taskReport['TestBefore']=$taskTestBefore
    $taskReport['HistoryBefore']=@(Invoke-RecoveryRows $taskSource 'SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;')
    # Release only this read-only capture transaction BEFORE DDL; retaining it would block migration Sch-M locks.
    $taskFreezeTransaction.Rollback();$taskFreezeTransaction.Dispose();$taskFreezeTransaction=$null
    $taskFreeze.Dispose();$taskFreeze=$null;$taskGuardId=0
    Write-Output 'Preflight passed: exact live target, maintenance, original-record hashes, identity counters, backup header/checksum and recovered schema match.'
    if(-not $ExecuteAuthorizedPromotion){$taskReport['Status']='PreflightPassed';return}
    Assert-PromotionQuiet $taskSource
    $taskReport['MaintenanceStartedAtUtc']=[DateTime]::UtcNow.ToString('O')
    $taskSqlcmd=(Get-Command sqlcmd -ErrorAction Stop).Source
    $taskProcessInfo=New-Object Diagnostics.ProcessStartInfo
    $taskProcessInfo.FileName=$taskSqlcmd;$taskProcessInfo.WorkingDirectory=$taskRoot
    $taskProcessInfo.UseShellExecute=$false;$taskProcessInfo.CreateNoWindow=$true
    $taskProcessInfo.RedirectStandardOutput=$true;$taskProcessInfo.RedirectStandardError=$true
    $taskProcessInfo.Arguments='-S "'+$taskBuilder.DataSource+'" -d VaultFinanceDb -E -N -C -b -r 1 -l 15 -t 60 -i backend/scripts/sql/DevelopmentFinancialPromotion.sql -o '+$taskSqlLogRelative
    foreach($taskPath in @($taskSqlLogRelative,$taskErrorLogRelative)){if(Test-Path -LiteralPath (Join-Path $taskRoot $taskPath)){throw 'Execution log already exists.'}}
    $taskNative=New-Object Diagnostics.Process;$taskNative.StartInfo=$taskProcessInfo
    $taskTimer=[Diagnostics.Stopwatch]::StartNew()
    try{
        if(-not $taskNative.Start()){throw 'Could not start SQLCMD.'}
        $taskStdout=$taskNative.StandardOutput.ReadToEndAsync();$taskStderr=$taskNative.StandardError.ReadToEndAsync()
        $taskNative.WaitForExit();$taskExit=$taskNative.ExitCode
        $taskReport.Phases['Promotion']=[ordered]@{SqlcmdExitCode=$taskExit;Seconds=$taskTimer.Elapsed.TotalSeconds;CompletedAtUtc=[DateTime]::UtcNow.ToString('O');Invocations=1}
        Write-PromotionEvidence (Join-Path $taskRoot $taskErrorLogRelative) $taskStderr.Result
        $taskReport['SqlcmdLog']=$taskSqlLogRelative;$taskReport['SqlcmdErrorLog']=$taskErrorLogRelative
        if($taskExit -ne 0){throw 'SQLCMD failed. Stop; preserve the actual history/logs. No automatic retry/restore is performed.'}
    }finally{$taskNative.Dispose()}
    Write-Output ('SQLCMD promotion completed once, exit=0, elapsed='+$taskReport.Phases.Promotion.Seconds+' seconds.')
    Assert-PromotionQuiet $taskSource
    $taskHistoryAfter=@(Invoke-RecoveryRows $taskSource 'SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;')
    if(($taskHistoryAfter.MigrationId -join '|') -cne ($taskMigrations -join '|')){throw 'Final history differs from the exact eight versioned migrations.'}
    $taskReport['HistoryAfter']=$taskHistoryAfter
    if((ConvertTo-Json -InputObject @($taskHistoryAfter | Where-Object {$_.MigrationId -eq '20261123172009_InitialPersistence'}) -Compress) -cne
       (ConvertTo-Json -InputObject @($taskReport.HistoryBefore) -Compress)){throw 'The preexisting migration row changed.'}
    $taskRowsAfter=@(Get-PromotionRowsDigest $taskSource | Where-Object {$_.Table -ne '__EFMigrationsHistory'})
    $taskRowsBeforeOriginal=@($taskRowsBefore | Where-Object {$_.Table -ne '__EFMigrationsHistory'})
    if((ConvertTo-Json -InputObject $taskRowsAfter -Depth 6 -Compress) -cne (ConvertTo-Json -InputObject $taskRowsBeforeOriginal -Depth 6 -Compress)){throw 'Original application records changed.'}
    $taskReport['OriginalRowsAfter']=$taskRowsAfter
    $taskCountersAfter=@(Get-PromotionIdentityCounters $taskSource | Where-Object {$_.table -like 'AspNet*'})
    if((ConvertTo-Json -InputObject @($taskCounters) -Depth 6 -Compress) -cne (ConvertTo-Json -InputObject $taskCountersAfter -Depth 6 -Compress)){throw 'Original Identity counters changed.'}
    $taskReport['IdentityCountersAfter']=$taskCountersAfter
    $taskFinancialCounts=@(foreach($taskTable in @('FinancialPostingBatches','FinancialOperations','FinancialOpeningVersions','FinancialRequestOutcomes','FinancialAuditEntries')){
        $taskCount=@(Invoke-RecoveryRows $taskSource ('SELECT COUNT_BIG(*) AS ExactRows FROM dbo.['+$taskTable+'];'))
        if($taskCount[0].ExactRows -ne 0){throw 'Unexpected journal data.'};[pscustomobject]@{Table=$taskTable;Rows=$taskCount[0].ExactRows}
    });$taskReport['FinancialRows']=$taskFinancialCounts
    $taskReport['MatchedFrozenProcedures']=Assert-PromotionModules $taskSource
    $taskSchemaAfter=Get-RecoverySchema $taskSource;$taskSourceShape=$taskSchemaAfter|ConvertFrom-Json;$taskTestShape=$taskTestBefore.Schema|ConvertFrom-Json
    foreach($taskSection in @('columns','indexes','indexColumns','foreignKeys','checks')){
        Convert-PromotionDefinitions $taskSourceShape.$taskSection;Convert-PromotionDefinitions $taskTestShape.$taskSection
        if((ConvertTo-Json -InputObject $taskSourceShape.$taskSection -Depth 16 -Compress) -cne (ConvertTo-Json -InputObject $taskTestShape.$taskSection -Depth 16 -Compress)){throw ('Mapped database structure differs from the validated test schema: '+$taskSection)}
    }
    $taskCollationSql='SELECT t.name AS [table],c.name,c.collation_name FROM sys.tables t JOIN sys.columns c ON c.object_id=t.object_id WHERE t.is_ms_shipped=0 ORDER BY t.name,c.column_id;'
    $taskSourceCollations=@(Invoke-RecoveryRows $taskSource $taskCollationSql);$taskTestCollations=@(Invoke-RecoveryRows $taskTest $taskCollationSql)
    if((ConvertTo-Json -InputObject $taskSourceCollations -Compress) -cne (ConvertTo-Json -InputObject $taskTestCollations -Compress)){throw 'Column collations differ from the validated SQL model.'}
    $taskReport['ColumnCollations']=$taskSourceCollations
    $taskRolePermissions=@(Invoke-RecoveryRows $taskSource @'
SELECT r.name AS RoleName,p.state_desc,p.permission_name,p.class_desc,OBJECT_SCHEMA_NAME(p.major_id) AS ObjectSchema,OBJECT_NAME(p.major_id) AS ObjectName
FROM sys.database_permissions p JOIN sys.database_principals r ON r.principal_id=p.grantee_principal_id
WHERE r.name IN(N'VaultFinanceFinancialRuntime',N'VaultFinanceJournalDiagnostics') ORDER BY r.name,ObjectName,p.permission_name;
'@)
    $taskPublicWriters=@('InitializeFinancialOpening','RecordFinancialIncome','RecordFinancialExpense','RecordFinancialTransfer','RecordFinancialReversal','CorrectFinancialOpening')
    foreach($taskProcedure in ($taskPublicWriters+@('GetDerivedFinancialBalance'))){
        if(@($taskRolePermissions | Where-Object {$_.RoleName -ceq 'VaultFinanceFinancialRuntime' -and $_.ObjectName -ceq $taskProcedure -and $_.permission_name -ceq 'EXECUTE' -and $_.state_desc -ceq 'GRANT'}).Count -ne 1){throw 'A public financial EXECUTE grant is missing.'}
    }
    foreach($taskTable in @('FinancialPostingBatches','FinancialOperations','FinancialOpeningVersions','FinancialRequestOutcomes','FinancialAuditEntries')){
        foreach($taskPermission in @('SELECT','INSERT','UPDATE','DELETE')){
            if(@($taskRolePermissions | Where-Object {$_.RoleName -ceq 'VaultFinanceFinancialRuntime' -and $_.ObjectName -ceq $taskTable -and $_.permission_name -ceq $taskPermission -and $_.state_desc -ceq 'DENY'}).Count -ne 1){throw 'Direct journal access denial is missing.'}
        }
    }
    if(@($taskRolePermissions | Where-Object {$_.RoleName -ceq 'VaultFinanceFinancialRuntime' -and $_.state_desc -eq 'GRANT' -and $_.ObjectName -notin ($taskPublicWriters+@('GetDerivedFinancialBalance'))}).Count -gt 0){throw 'Unexpected financial runtime grant.'}
    if(@($taskRolePermissions | Where-Object {$_.RoleName -ceq 'VaultFinanceJournalDiagnostics' -and $_.state_desc -eq 'GRANT' -and $_.ObjectName -ne 'CaptureFinancialJournalInspection'}).Count -gt 0){throw 'Unexpected diagnostic grant.'}
    foreach($taskProcedure in $taskPublicWriters){
        if(@($taskRolePermissions | Where-Object {$_.RoleName -ceq 'VaultFinanceJournalDiagnostics' -and $_.ObjectName -ceq $taskProcedure -and $_.permission_name -ceq 'EXECUTE' -and $_.state_desc -ceq 'DENY'}).Count -ne 1){throw 'Diagnostic mutation denial missing.'}
    }
    $taskReport['RolePermissions']=$taskRolePermissions
    $taskBeforeShape=$taskSourceSchema|ConvertFrom-Json
    foreach($taskSection in @('columns','indexes','indexColumns','foreignKeys','checks')){
        $taskIdentityBefore=@($taskBeforeShape.$taskSection | Where-Object {$_.table -like 'AspNet*'})
        $taskIdentityAfter=@($taskSourceShape.$taskSection | Where-Object {$_.table -like 'AspNet*'})
        Convert-PromotionDefinitions $taskIdentityBefore
        if((ConvertTo-Json -InputObject $taskIdentityBefore -Depth 16 -Compress) -cne (ConvertTo-Json -InputObject $taskIdentityAfter -Depth 16 -Compress)){throw ('Identity structure changed: '+$taskSection)}
    }
    $taskReport['SourceSchemaAfter']=$taskSchemaAfter
    $taskReport.Phases['Structure']=[ordered]@{ModelShapeMatchesValidatedTestDatabase=$true;IdentitySchemaUnchanged=$true;OriginalRecordsUnchanged=$true;FrozenModulesMatched=12}
    $taskTimer.Restart();$taskCheck=@(Invoke-RecoveryRows $taskSource 'DBCC CHECKDB ([VaultFinanceDb]) WITH NO_INFOMSGS,ALL_ERRORMSGS,TABLERESULTS;' @{} $null 120)
    if($taskCheck.Count -ne 0){throw 'CHECKDB found inconsistencies; no repair is attempted.'}
    $taskReport.Phases['CheckDb']=[ordered]@{Status='Succeeded';FindingRows=0;Seconds=$taskTimer.Elapsed.TotalSeconds}
    $taskTestAfter=Get-PromotionTestCapture $taskTest
    if((ConvertTo-Json -InputObject $taskTestBefore -Depth 16 -Compress) -cne (ConvertTo-Json -InputObject $taskTestAfter -Depth 16 -Compress)){throw 'Dedicated test schema/history/counts changed.'}
    $taskReport['TestAfter']=$taskTestAfter
    $taskReport['SourceFilesAfter']=@(Invoke-RecoveryRows $taskSource 'SELECT name,type_desc,physical_name FROM sys.database_files ORDER BY file_id;')
    if((ConvertTo-Json -InputObject $taskReport.SourceFilesBefore -Compress) -cne (ConvertTo-Json -InputObject $taskReport.SourceFilesAfter -Compress)){throw 'Source physical file mapping changed.'}
    $taskReport.Phases['Postflight']=[ordered]@{Status='Succeeded';TestDatabaseIndependent=$true;NoFinancialData=$true;CheckDbClean=$true}
    $taskReport['Status']='Succeeded';Write-Output 'Postflight passed: eight migrations, 12 matching procedures, original records/Identity schema preserved, empty journal, CHECKDB clean, tests independent.'
}catch{
    $taskReport['Status']='Failed';$taskReport['FailureType']=$_.Exception.GetType().FullName
    if($_.Exception -is [Data.SqlClient.SqlException]){$taskReport['SqlErrorNumber']=$_.Exception.Number}else{$taskReport['Failure']=$_.Exception.Message}
    try{if($taskSource.State -eq 'Open'){$taskReport['ObservedHistoryOnFailure']=@(Invoke-RecoveryRows $taskSource 'SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;')}}catch{}
    throw
}finally{
    if($null -ne $taskFreezeTransaction){try{$taskFreezeTransaction.Rollback()}finally{$taskFreezeTransaction.Dispose()}}
    if($null -ne $taskFreeze){$taskFreeze.Dispose()}
    $taskTest.Dispose();$taskRestored.Dispose();$taskSource.Dispose()
    $taskReport['FinishedAtUtc']=[DateTime]::UtcNow.ToString('O')
    Write-PromotionEvidence $taskReportPath ($taskReport|ConvertTo-Json -Depth 20)
    Write-Output ('Promotion evidence retained: '+$taskReportPath)
}
