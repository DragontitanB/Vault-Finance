-- Explicit database-scoped provisioning only. Creates no login/user/credential and changes no instance option.
-- Set SESSION_CONTEXT(N'VaultFinance.ProvisioningTarget') on this session to the reviewed exact catalog first.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF CONVERT(nvarchar(128),SESSION_CONTEXT(N'VaultFinance.ProvisioningTarget')) IS NULL
   OR DB_NAME() COLLATE Latin1_General_100_BIN2 <> CONVERT(nvarchar(128),SESSION_CONTEXT(N'VaultFinance.ProvisioningTarget')) COLLATE Latin1_General_100_BIN2
   OR DB_NAME() NOT IN (N'VaultFinanceJournalTests',N'VaultFinanceDb')
    THROW 51090,'Provisioning target was not explicitly selected; no permissions changed.',1;
IF DB_NAME()=N'VaultFinanceJournalTests' AND NOT EXISTS (
    SELECT 1 FROM sys.extended_properties WHERE class=0 AND name=N'VaultFinance.TestDatabaseOwner'
      AND CONVERT(nvarchar(128),value)=N'VaultFinance.JournalPersistenceTests.v1')
    THROW 51090,'Test database ownership marker missing.',1;
IF NOT EXISTS (SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId=N'20261124181610_FinancialJournalInspection')
   OR DATABASE_PRINCIPAL_ID(N'VaultFinanceFinancialRuntime') IS NULL
   OR DATABASE_PRINCIPAL_ID(N'VaultFinanceJournalDiagnostics') IS NULL
    THROW 51090,'The reviewed financial schema/roles must already exist. Provisioning does not migrate.',1;
IF EXISTS(SELECT 1 FROM sys.database_principals WHERE name=N'VaultFinanceApplicationRuntime'
          AND (type<>'R' OR owning_principal_id<>DATABASE_PRINCIPAL_ID(N'dbo')))
    THROW 51090,'Unexpected application role ownership; investigate before provisioning.',1;
IF EXISTS(SELECT 1 FROM sys.database_role_members
          WHERE member_principal_id=DATABASE_PRINCIPAL_ID(N'VaultFinanceApplicationRuntime')
            AND role_principal_id<>DATABASE_PRINCIPAL_ID(N'VaultFinanceFinancialRuntime'))
    THROW 51090,'Unexpected application role inheritance; provisioning will not mask permission drift.',1;
IF EXISTS(SELECT 1 FROM sys.database_permissions p
          WHERE p.grantee_principal_id=DATABASE_PRINCIPAL_ID(N'VaultFinanceApplicationRuntime') AND p.state IN ('G','W')
            AND NOT (p.state='G' AND p.class=1 AND p.minor_id=0 AND OBJECT_SCHEMA_NAME(p.major_id)=N'dbo'
              AND ((p.permission_name=N'SELECT' AND OBJECT_NAME(p.major_id) IN (N'Accounts',N'AspNetUsers',N'AspNetRoles',N'AspNetRoleClaims',N'AspNetUserClaims',N'AspNetUserRoles',N'AspNetUserLogins',N'AspNetUserTokens'))
                OR (p.permission_name IN (N'INSERT',N'UPDATE') AND OBJECT_NAME(p.major_id) IN (N'Accounts',N'AspNetUsers')))))
    THROW 51090,'Unexpected application role grants; investigate instead of silently retaining broad privileges.',1;
BEGIN TRY
    BEGIN TRANSACTION;
    IF DATABASE_PRINCIPAL_ID(N'VaultFinanceApplicationRuntime') IS NULL
        CREATE ROLE [VaultFinanceApplicationRuntime] AUTHORIZATION [dbo];
    IF NOT EXISTS(SELECT 1 FROM sys.database_role_members
        WHERE role_principal_id=DATABASE_PRINCIPAL_ID(N'VaultFinanceFinancialRuntime')
          AND member_principal_id=DATABASE_PRINCIPAL_ID(N'VaultFinanceApplicationRuntime'))
        ALTER ROLE [VaultFinanceFinancialRuntime] ADD MEMBER [VaultFinanceApplicationRuntime];

    -- Identity's EF store updates the full user row (including hash upgrades/security/concurrency stamps).
    GRANT SELECT,INSERT,UPDATE ON OBJECT::dbo.AspNetUsers TO [VaultFinanceApplicationRuntime];
    DENY DELETE ON OBJECT::dbo.AspNetUsers TO [VaultFinanceApplicationRuntime];
    GRANT SELECT ON OBJECT::dbo.AspNetRoles TO [VaultFinanceApplicationRuntime];
    GRANT SELECT ON OBJECT::dbo.AspNetRoleClaims TO [VaultFinanceApplicationRuntime];
    GRANT SELECT ON OBJECT::dbo.AspNetUserClaims TO [VaultFinanceApplicationRuntime];
    GRANT SELECT ON OBJECT::dbo.AspNetUserRoles TO [VaultFinanceApplicationRuntime];
    GRANT SELECT ON OBJECT::dbo.AspNetUserLogins TO [VaultFinanceApplicationRuntime];
    GRANT SELECT ON OBJECT::dbo.AspNetUserTokens TO [VaultFinanceApplicationRuntime];

    GRANT SELECT,INSERT,UPDATE ON OBJECT::dbo.Accounts TO [VaultFinanceApplicationRuntime];
    DENY UPDATE ON OBJECT::dbo.Accounts ([Id],[UserId],[Currency]) TO [VaultFinanceApplicationRuntime];
    DENY DELETE ON OBJECT::dbo.Accounts TO [VaultFinanceApplicationRuntime];
    -- Deliberately use table UPDATE plus immutable-column DENYs. A column GRANT could override
    -- the diagnostic role's table DENY in SQL Server's legacy column-permission precedence.
    -- Every future Accounts column therefore requires a permission review.
    -- Diagnostics remains read-only even if roles are accidentally combined.
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetUsers TO [VaultFinanceJournalDiagnostics];
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetRoles TO [VaultFinanceJournalDiagnostics];
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetRoleClaims TO [VaultFinanceJournalDiagnostics];
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetUserClaims TO [VaultFinanceJournalDiagnostics];
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetUserRoles TO [VaultFinanceJournalDiagnostics];
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetUserLogins TO [VaultFinanceJournalDiagnostics];
    DENY SELECT,INSERT,UPDATE,DELETE ON OBJECT::dbo.AspNetUserTokens TO [VaultFinanceJournalDiagnostics];
    DENY CREATE TABLE,CREATE PROCEDURE,CREATE VIEW,CREATE FUNCTION,ALTER ANY SCHEMA,ALTER ANY ROLE
        TO [VaultFinanceApplicationRuntime];
    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
END CATCH;
