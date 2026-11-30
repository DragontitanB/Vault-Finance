-- READ ONLY. Use only AFTER a separately authorized migration, BEFORE Postman writes.
SET NOCOUNT ON;
IF DB_NAME() COLLATE Latin1_General_100_BIN2 <> N'VaultFinanceDb'
    OR CONVERT(nvarchar(128),SERVERPROPERTY('MachineName')) <> N'DRAGON'
    OR CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')) <> N'SQLEXPRESS'
    THROW 51090,'Unexpected postflight target.',1;
IF (SELECT COUNT(*) FROM dbo.__EFMigrationsHistory) <> 8
    OR EXISTS(SELECT MigrationId FROM (VALUES
      (N'20261123172009_InitialPersistence'),(N'20261123215517_FinancialJournalPersistence'),
      (N'20261123224234_InitialFinancialWriter'),(N'20261124145702_FinancialIncomeExpenseWriter'),
      (N'20261124152847_FinancialTransferWriter'),(N'20261124160033_FinancialReversalWriter'),
      (N'20261124162754_FinancialOpeningCorrectionWriter'),(N'20261124181610_FinancialJournalInspection')
    ) expected(MigrationId) EXCEPT SELECT MigrationId FROM dbo.__EFMigrationsHistory)
    THROW 51090,'Incomplete/unexpected migration history; keep API stopped.',1;
IF (SELECT COUNT(*) FROM sys.tables WHERE schema_id=SCHEMA_ID(N'dbo') AND name IN
    (N'FinancialPostingBatches',N'FinancialOperations',N'FinancialOpeningVersions',N'FinancialRequestOutcomes',N'FinancialAuditEntries')) <> 5
    OR OBJECT_ID(N'dbo.FinancialAccountMovements',N'V') IS NULL
    THROW 51090,'Journal tables/view are incomplete.',1;
IF (SELECT COUNT(*) FROM sys.procedures WHERE schema_id=SCHEMA_ID(N'dbo') AND name IN
    (N'AcquireFinancialAccountLocks',N'ReadLockedFinancialBalance',N'InitializeFinancialOpening',N'GetDerivedFinancialBalance',
     N'ExecuteFinancialWrite',N'RecordFinancialIncome',N'RecordFinancialExpense',N'RecordFinancialTransfer',
     N'RecordFinancialReversal',N'CorrectFinancialOpening',N'ReadLockedFinancialOpening',N'CaptureFinancialJournalInspection')) <> 12
    THROW 51090,'Expected twelve journal procedures.',1;
IF (SELECT COUNT(*) FROM sys.triggers WHERE name IN
    (N'TR_FinancialPostingBatches_AppendOnly',N'TR_FinancialOperations_AppendOnly',N'TR_FinancialOpeningVersions_AppendOnly',
     N'TR_FinancialRequestOutcomes_AppendOnly',N'TR_FinancialAuditEntries_AppendOnly') AND is_disabled=0) <> 5
    OR EXISTS(SELECT 1 FROM sys.check_constraints WHERE is_disabled=1 OR is_not_trusted=1)
    OR EXISTS(SELECT 1 FROM sys.foreign_keys WHERE is_disabled=1 OR is_not_trusted=1)
    OR EXISTS(SELECT 1 FROM sys.foreign_keys WHERE parent_object_id IN
       (OBJECT_ID(N'dbo.FinancialPostingBatches'),OBJECT_ID(N'dbo.FinancialOperations'),OBJECT_ID(N'dbo.FinancialOpeningVersions'),
        OBJECT_ID(N'dbo.FinancialRequestOutcomes'),OBJECT_ID(N'dbo.FinancialAuditEntries')) AND delete_referential_action<>0)
    THROW 51090,'Journal protections are absent/disabled/untrusted or permit history cascades.',1;
IF NOT EXISTS(SELECT 1 FROM sys.key_constraints WHERE parent_object_id=OBJECT_ID(N'dbo.Accounts') AND name=N'AK_Accounts_UserId_Currency_Id')
    OR NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FinancialOperations') AND name=N'IX_FinancialOperations_UserId_OriginalOperationId' AND is_unique=1 AND has_filter=1)
    OR NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.FinancialRequestOutcomes') AND name=N'IX_FinancialRequestOutcomes_UserId_CommandType_IdempotencyKey' AND is_unique=1)
    THROW 51090,'Ownership/idempotency/reversal structural safeguards missing.',1;
IF DATABASE_PRINCIPAL_ID(N'VaultFinanceFinancialRuntime') IS NULL OR DATABASE_PRINCIPAL_ID(N'VaultFinanceJournalDiagnostics') IS NULL
    THROW 51090,'Expected database roles absent.',1;
-- Migration creates no financial data. Any nonzero count before manual validation needs investigation.
IF EXISTS(SELECT 1 FROM dbo.FinancialPostingBatches) OR EXISTS(SELECT 1 FROM dbo.FinancialOperations)
    OR EXISTS(SELECT 1 FROM dbo.FinancialOpeningVersions) OR EXISTS(SELECT 1 FROM dbo.FinancialRequestOutcomes)
    OR EXISTS(SELECT 1 FROM dbo.FinancialAuditEntries)
    THROW 51090,'Unexpected journal data before the authorized manual session. Stop.',1;
SELECT MigrationId,ProductVersion FROM dbo.__EFMigrationsHistory ORDER BY MigrationId;
SELECT N'Accounts' AS TableName,COUNT_BIG(*) AS ExactRows FROM dbo.Accounts
UNION ALL SELECT N'AspNetUsers',COUNT_BIG(*) FROM dbo.AspNetUsers
UNION ALL SELECT N'AspNetRoles',COUNT_BIG(*) FROM dbo.AspNetRoles
UNION ALL SELECT N'AspNetRoleClaims',COUNT_BIG(*) FROM dbo.AspNetRoleClaims
UNION ALL SELECT N'AspNetUserClaims',COUNT_BIG(*) FROM dbo.AspNetUserClaims
UNION ALL SELECT N'AspNetUserLogins',COUNT_BIG(*) FROM dbo.AspNetUserLogins
UNION ALL SELECT N'AspNetUserRoles',COUNT_BIG(*) FROM dbo.AspNetUserRoles
UNION ALL SELECT N'AspNetUserTokens',COUNT_BIG(*) FROM dbo.AspNetUserTokens;
SELECT r.name AS RoleName,p.state_desc,p.permission_name,OBJECT_SCHEMA_NAME(p.major_id) AS ObjectSchema,
       OBJECT_NAME(p.major_id) AS ObjectName
FROM sys.database_permissions p JOIN sys.database_principals r ON r.principal_id=p.grantee_principal_id
WHERE r.name IN(N'VaultFinanceFinancialRuntime',N'VaultFinanceJournalDiagnostics',N'VaultFinanceApplicationRuntime')
ORDER BY r.name,ObjectName,p.permission_name;
