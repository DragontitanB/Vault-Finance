-- PREPARATION ARTIFACT ONLY. No backup/restore is executed by this task.
-- Run only after explicit developer authorization in a reviewed SQL session.
-- This session flag is an accident guard, NOT proof of authorization or a security boundary.
SET NOCOUNT ON;
IF DB_NAME() COLLATE Latin1_General_100_BIN2 <> N'VaultFinanceDb'
    OR CONVERT(nvarchar(128),SERVERPROPERTY('MachineName')) <> N'DRAGON'
    OR CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')) <> N'SQLEXPRESS'
    OR COALESCE(CONVERT(nvarchar(128),SESSION_CONTEXT(N'VaultFinance.BackupAuthorized')),N'') <> N'VaultFinanceDb'
    THROW 51090,'Backup target/authorization gate not explicitly selected. Stop.',1;

DECLARE @directory nvarchar(260)=CONVERT(nvarchar(260),SERVERPROPERTY('InstanceDefaultBackupPath'));
IF @directory IS NULL OR LEN(@directory)=0 THROW 51090,'No default backup directory; operator review required.',1;
IF RIGHT(@directory,1) NOT IN (N'\',N'/') SET @directory+=N'\';
DECLARE @file nvarchar(4000)=@directory+N'VaultFinanceDb_pre_financial_'+
    CONVERT(char(8),SYSUTCDATETIME(),112)+N'_'+REPLACE(CONVERT(nvarchar(36),NEWID()),N'-',N'')+N'.bak';
IF LEN(@file)>259 THROW 51090,'Backup path exceeds the reviewed length limit.',1;
DECLARE @existing TABLE (FileExists int,IsDirectory int,ParentDirectoryExists int);
INSERT INTO @existing EXEC master.dbo.xp_fileexist @file;
IF EXISTS(SELECT 1 FROM @existing WHERE FileExists<>0 OR IsDirectory<>0 OR ParentDirectoryExists<>1)
    THROW 51090,'Backup path exists or directory unavailable. Nothing overwritten.',1;

-- NOINIT/NOFORMAT preserve existing media even if a path race occurs. Never add INIT, FORMAT or REPLACE.
-- Compression/encryption are not assumed available/configured on this Express instance.
BACKUP DATABASE [VaultFinanceDb] TO DISK=@file
WITH COPY_ONLY,CHECKSUM,NOINIT,NOFORMAT,STOP_ON_ERROR,
    NAME=N'VaultFinanceDb pre-financial development promotion',STATS=10;
RESTORE HEADERONLY FROM DISK=@file;
RESTORE VERIFYONLY FROM DISK=@file WITH FILE=1,CHECKSUM,STOP_ON_ERROR;
SELECT @file AS NewBackupPath,N'Verify header DatabaseName=VaultFinanceDb; File=1; checksums present. A separate restore rehearsal is still required.' AS NextStep;
