-- READ ONLY. Run in VaultFinanceDb with the API/writers stopped. No migration is applied here.
SET NOCOUNT ON;
IF DB_NAME() COLLATE Latin1_General_100_BIN2 <> N'VaultFinanceDb'
    OR CONVERT(nvarchar(128),SERVERPROPERTY('MachineName')) <> N'DRAGON'
    OR CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')) <> N'SQLEXPRESS'
    THROW 51090,'Unexpected development promotion target. Stop.',1;
IF COALESCE((SELECT default_schema_name FROM sys.database_principals WHERE principal_id=DATABASE_PRINCIPAL_ID()),N'dbo') <> N'dbo'
    THROW 51090,'Migration operator requires the reviewed dbo default schema for unqualified EF DDL.',1;
IF (SELECT state_desc FROM sys.databases WHERE database_id=DB_ID()) <> N'ONLINE'
    OR (SELECT compatibility_level FROM sys.databases WHERE database_id=DB_ID()) <> 150
    THROW 51090,'Unexpected database state/compatibility. Stop.',1;
IF OBJECT_ID(N'dbo.__EFMigrationsHistory',N'U') IS NULL
    THROW 51090,'Initial migration history is missing. Stop.',1;
IF (SELECT COUNT(*) FROM dbo.__EFMigrationsHistory) <> 1
    OR NOT EXISTS(SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId=N'20261123172009_InitialPersistence')
    THROW 51090,'Expected exactly InitialPersistence; investigate a partial/different deployment.',1;
IF (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0) <> 9
    OR EXISTS(SELECT 1 FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id
       WHERE t.is_ms_shipped=0 AND (s.name<>N'dbo' OR t.name NOT IN
       (N'Accounts',N'AspNetUsers',N'AspNetRoles',N'AspNetRoleClaims',N'AspNetUserClaims',
        N'AspNetUserLogins',N'AspNetUserRoles',N'AspNetUserTokens',N'__EFMigrationsHistory')))
    THROW 51090,'Foreign or partially promoted tables exist. Stop.',1;
IF EXISTS(SELECT 1 FROM sys.objects WHERE is_ms_shipped=0 AND
    (name LIKE N'Financial%' OR name IN(N'AcquireFinancialAccountLocks',N'ReadLockedFinancialBalance',
     N'InitializeFinancialOpening',N'GetDerivedFinancialBalance',N'ExecuteFinancialWrite',N'RecordFinancialIncome',
     N'RecordFinancialExpense',N'RecordFinancialTransfer',N'RecordFinancialReversal',N'CorrectFinancialOpening',
     N'ReadLockedFinancialOpening',N'CaptureFinancialJournalInspection',N'AK_Accounts_UserId_Currency_Id')))
    OR DATABASE_PRINCIPAL_ID(N'VaultFinanceFinancialRuntime') IS NOT NULL
    OR DATABASE_PRINCIPAL_ID(N'VaultFinanceJournalDiagnostics') IS NOT NULL
    OR DATABASE_PRINCIPAL_ID(N'VaultFinanceApplicationRuntime') IS NOT NULL
    THROW 51090,'Financial objects/roles already exist without expected history. Investigate; do not drop/recreate.',1;
IF EXISTS(SELECT 1 FROM sys.foreign_keys WHERE is_disabled=1 OR is_not_trusted=1)
    OR EXISTS(SELECT 1 FROM sys.check_constraints WHERE is_disabled=1 OR is_not_trusted=1)
    THROW 51090,'Disabled or untrusted constraints require investigation.',1;

SELECT CONVERT(nvarchar(128),SERVERPROPERTY('ServerName')) AS VerifiedServer,
       DB_NAME() AS VerifiedDatabase, d.state_desc,d.recovery_model_desc,d.compatibility_level,
       IS_SRVROLEMEMBER('sysadmin') AS CurrentSessionSysadmin,
       HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','CONTROL') AS CurrentSessionDatabaseControl
FROM sys.databases d WHERE d.database_id=DB_ID();
SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;
-- Save these aggregates for immediate postflight comparison; never export user/password rows.
SELECT N'Accounts' AS TableName,COUNT_BIG(*) AS ExactRows FROM dbo.Accounts
UNION ALL SELECT N'AspNetUsers',COUNT_BIG(*) FROM dbo.AspNetUsers
UNION ALL SELECT N'AspNetRoles',COUNT_BIG(*) FROM dbo.AspNetRoles
UNION ALL SELECT N'AspNetRoleClaims',COUNT_BIG(*) FROM dbo.AspNetRoleClaims
UNION ALL SELECT N'AspNetUserClaims',COUNT_BIG(*) FROM dbo.AspNetUserClaims
UNION ALL SELECT N'AspNetUserLogins',COUNT_BIG(*) FROM dbo.AspNetUserLogins
UNION ALL SELECT N'AspNetUserRoles',COUNT_BIG(*) FROM dbo.AspNetUserRoles
UNION ALL SELECT N'AspNetUserTokens',COUNT_BIG(*) FROM dbo.AspNetUserTokens;
-- Space/capacity is a review input, not a measured promotion capacity guarantee.
SELECT name,type_desc,size*8.0/1024 AS AllocatedMB,max_size,growth,is_percent_growth
FROM sys.database_files;
