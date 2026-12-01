# Development Financial Migration Execution — 2026-12-01

**Development schema promotion: succeeded. API/manual financial validation: NO-GO until restricted runtime provisioning and verification. Production: not approved.** The developer explicitly authorized exactly the seven pending migrations on DRAGON\SQLEXPRESS / VaultFinanceDb, using the existing administrative identity only for promotion and verification. No API host or manual financial request was started.

## Target, maintenance and authorization

The current secure API configuration was parsed without printing its value, then independently checked against SQL Server metadata. The target was localhost\SQLEXPRESS, SQL-reported DRAGON\SQLEXPRESS / VaultFinanceDb, ONLINE, compatibility 150, SIMPLE recovery. The MDF/LDF mappings were inspected before and after and remained unchanged. SQL Server currently accepts Windows authentication only. The operator connection is sysadmin; this was used solely for the authorized DBA operation, never presented as a restricted runtime identity.

Preflight confirmed InitialPersistence alone, the exact seven pending IDs, trusted/enabled existing constraints and no premature financial objects. No pending EF model change was found. A current build succeeded with zero warnings/errors. A freshly generated EF idempotent script matched the reviewed script byte-for-byte.

The local maintenance window was approximately **2026-12-01 12:16:28–12:16:32 America/Santo_Domingo**, or 16:16:28–16:16:32 UTC. Checks found no VaultFinance API process, no listener on its configured ports 7143/5102 and no conflicting development SQL session/request/transaction. The final independent inspection again found zero other development sessions and zero API processes. No connection was terminated, service stopped, SINGLE_USER enforced or global option changed. Keep the API stopped until the runtime gate below passes.

These observations and the cooperative maintenance window exclude known concurrent writers during this execution; they do not establish a permanent admission barrier against another administrator starting a new writer. The complete record comparisons detect net changes to the inspected original records. They cannot prove that a transient write was never made and later undone.

## Backup adequacy revalidated before DDL

The retained verified backup and actual recovery from the [earlier recovery validation](development-recovery-validation-2026-12-01.md) were reused:

- Directory: `C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\DATA`.
- Backup: `VaultFinanceDb_COPYONLY_20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7.bak`.
- Retained isolated recovery database: `VaultFinanceRecovery_20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7`.
- The earlier real restore used distinct MDF/LDF paths and no WITH REPLACE; CHECKDB was clean. It was not repeated unnecessarily, and the recovery database was not migrated or deleted.

Before promotion, the backup still existed, its source/type/COPY_ONLY/checksum metadata and BackupSetGUID matched the recovery evidence, and **RESTORE VERIFYONLY WITH CHECKSUM succeeded again**. Free space on C: was 230,038,392,832 bytes (about 214.2 GiB).

Backup suitability was not inferred from equal counts alone. Full ordered row serialization of each of the eight original application tables and the migration history was hashed in memory and compared with the retained recovered copy. Schema metadata also matched both the recovery capture and the live recovered database; Identity counters matched. All eight application tables were empty at backup and immediately before promotion; the one migration row matched exactly. A short read-only SERIALIZABLE transaction held shared table locks during the source capture. It was released before SQLCMD to avoid blocking DDL schema-modification locks and preserve the seven migration transaction boundaries.

This establishes an adequate pre-promotion recovery reference for the observed unchanged state. No refreshed backup was necessary. It is not forensic evidence of all historical activity, nor proof of recovery for a populated future financial journal. The retained backup is on the same local volume, not an off-device disaster-recovery copy. All backups and recovery files/databases were preserved; no ACL, TLS or storage permission was changed.

## Reviewed artifacts and single execution strategy

SHA-256 values checked immediately before execution:

| Artifact under backend/scripts/sql | SHA-256 |
| --- | --- |
| DevelopmentFinancialPromotion.generated.sql | `8874729202548DAB1536E3BEDC68303CAA77E88E0A02E38CB5E95F0A4E4D7B9D` |
| DevelopmentFinancialPromotion.sql | `799E1847104B19E20EF7E5F4CF6A05494AAF0765A5C4339445D80FB310B9666C` |
| DevelopmentFinancialPromotion.Preflight.sql | `FFBAE5BC69972A0E7944026409DA18FB78B1786150591B07C5F45DB707E11E43` |
| DevelopmentFinancialPromotion.Postflight.sql | `EAFA3BA348B3A61BF0CB9ABB86132F2DC06E8A229F02EC62AA1756FD10E67270` |

The generated SQL was reviewed against the ordered migration sources and frozen SQL resources. There were no destructive structural DROP TABLE/DROP COLUMN changes to existing tables. Changes intentionally add journal objects/roles and replace financial procedure definitions in migration order. The seven original migration transactions/history INSERTs were retained. No migration source, generated SQL, wrapper, permission script or applied history row was edited.

The new [operations driver](../backend/scripts/Invoke-DevelopmentFinancialPromotion.ps1) defaults to read-only preflight and requires `-ExecuteAuthorizedPromotion` to execute. It checks the recovery evidence, target, maintenance, capacity, pinned artifact hashes and before/after preservation evidence. It does not start the API, provision credentials, restore, retry a failed promotion or delete anything. **The completed execution must not be rerun.** Its initial-state gate is intentionally incompatible with the now-promoted database.

The operations driver was invoked from the repository root with the retained recovery evidence and the explicit execution switch. The host's script-policy restriction was left unchanged; the reviewed script was evaluated in the existing PowerShell session:

```powershell
# Historical completed driver invocation; do NOT repeat.
& ([scriptblock]::Create((Get-Content backend/scripts/Invoke-DevelopmentFinancialPromotion.ps1 -Raw))) -RecoveryEvidencePath '.local/recovery-20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7.json' -ExecuteAuthorizedPromotion
```

The driver invoked this one SQL execution strategy once:

```powershell
# Historical successful invocation, not a command to repeat.
sqlcmd -S 'localhost\SQLEXPRESS' -d VaultFinanceDb -E -N -C -b -r 1 -l 15 -t 60 -i backend/scripts/sql/DevelopmentFinancialPromotion.sql -o .local/promotion-20261201T161628067Z_99054458a016477798926aa3d82d0815.sqlcmd.log
```

The reviewed wrapper executes preflight, the EF-generated script and postflight with SQLCMD stop-on-error and the existing session SET requirements. No EF database-update command was also run. The 15-second login/60-second statement timeouts are explicit bounded execution settings added to the previously documented invocation; the reviewed SQL and its transaction boundaries were unchanged. `-N -C` preserved the already configured local Encrypt=True / TrustServerCertificate=True behavior; no TLS setting or certificate was modified. This local certificate-trust exception is not production approval.

Native execution returned **exit code 0**, with no stderr content, in **0.3002983 seconds**. The complete driver/preflight/postflight run lasted approximately **3.884 seconds**. Per-migration timings were not captured and are not inferred from the total.

## Final ordered history

All rows report EF product version 10.0.15. InitialPersistence was retained; the remaining seven were newly applied in order:

| Migration ID | Result |
| --- | --- |
| 20261123172009_InitialPersistence | Existing row preserved |
| 20261123215517_FinancialJournalPersistence | Applied |
| 20261123224234_InitialFinancialWriter | Applied |
| 20261124145702_FinancialIncomeExpenseWriter | Applied |
| 20261124152847_FinancialTransferWriter | Applied |
| 20261124160033_FinancialReversalWriter | Applied |
| 20261124162754_FinancialOpeningCorrectionWriter | Applied |
| 20261124181610_FinancialJournalInspection | Applied |

There was no failed migration, partial prefix, manual history edit, automatic retry, downgrade or restore. Any future failure would require retaining evidence, inspecting the actual committed prefix and obtaining a reviewed recovery/forward-fix decision; this execution performed no such fallback.

## Postflight and independent verification

- The native postflight passed for eight exact migration IDs; five financial tables; the derived-effects view; twelve procedures; five enabled append-only triggers; expected alternate/foreign keys, CHECKs and indexes, including reversal/idempotency uniqueness; enabled/trusted constraints; absence of financial cascading deletes; and the two financial/diagnostic roles.
- The twelve live procedure bodies matched their latest frozen migration resources after ignoring formatting/comments and normalizing CREATE/ALTER headers while preserving tokens, literals and identifiers. ANSI_NULLS and QUOTED_IDENTIFIER metadata matched. Source table columns/collations, indexes/index columns, FKs and CHECK definitions matched the validated dedicated test schema. This is more than a history-row check, but not a certification of every possible server setting or effective future user permission.
- The financial role has the expected seven public EXECUTE grants and twenty SELECT/INSERT/UPDATE/DELETE denials across the five journal tables. Diagnostic grants/financial-writer denials were checked. No broad runtime membership was introduced. The separate ApplicationRuntimePermissions provisioning script was **not** executed.
- Complete ordered row hashes of all eight original application tables were unchanged; all eight still contain zero rows. Identity structure and identity counters were unchanged, as was the original InitialPersistence history row. Therefore no existing application record was lost or modified; there was no populated customer dataset to validate.
- FinancialPostingBatches, FinancialOperations, FinancialOpeningVersions, FinancialRequestOutcomes and FinancialAuditEntries each contain **zero rows**. No synthetic test data was copied into development.
- `DBCC CHECKDB (N'VaultFinanceDb') WITH NO_INFOMSGS, ALL_ERRORMSGS, TABLERESULTS` succeeded with **zero finding rows**, in approximately **0.0898 seconds**, without repair options.
- VaultFinanceJournalTests retained its ownership marker, schema metadata, exact table counts and eight migration rows. It remained a distinct database with its own files/data. No test suite or financial command was run against either catalog during this promotion. Test preservation evidence covers schema/history/counts, not a new full-content hash of every test record.
- A separate read-only connection confirmed DRAGON\SQLEXPRESS / VaultFinanceDb, eight migrations, Windows-only authentication, zero other development sessions, no application-runtime role and no financial-role members. The read-only `Inspect-DevelopmentPromotion.ps1 -Phase After` checks also passed.
- `dotnet ef migrations has-pending-model-changes --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --context VaultFinanceDbContext --no-build -- --environment Development` again reported no pending model changes. Offline Postman validation passed: 28 routes, 39 script syntax units, clean environment and guards. No Postman Desktop import/TLS/cookie demonstration was performed.

Local ignored evidence is retained under `.local`: `promotion-20261201T161628067Z_99054458a016477798926aa3d82d0815.json`, its `.sqlcmd.log` and `.stderr.log`, the earlier read-only preflight report `promotion-20261201T161426691Z_4cfcfa3e9a744193afe37ada798cdbcf.json`, `promotion-execution-build.log` and `DevelopmentFinancialPromotion.before-execution.sql`. Reports contain metadata and row hashes, not serialized user/password values or connection strings. Preserve them locally; they are not a substitute for retained recovery media.

## Runtime identity decision and next authorized increment

**Current gate: NO-GO for starting the API/manual financial requests.** The current Windows SQL principal is sysadmin. Database role DENYs cannot turn that connection into least-privilege runtime. VaultFinanceApplicationRuntime is absent and VaultFinanceFinancialRuntime has no members in development. Creating the financial roles through the approved migrations is not the same as configuring an application identity.

SQL Server is Windows-authentication-only. Prefer an explicitly selected non-administrative Windows identity, with a Windows SQL login and database user limited to VaultFinanceDb. An existing identity can be reused only after verifying its effective Windows-group/server/database privileges. A dedicated account provides clearer isolation if the developer authorizes its creation and access requirements. Do not reuse the SQL engine service identity, alter the developer's administrative login or enable mixed authentication to work around this gate. A SQL-authentication login is not usable under the current instance mode and is not proposed for this increment.

The next developer authorization must specify:

1. The exact existing or new non-administrative Windows account. Account creation, if needed, is a separate administrative action; no account or password was created here.
2. Its Windows SQL login/database user and database-scoped role provisioning, with no server-role membership, db_owner, db_ddladmin or generic db_datawriter.
3. Secure runtime configuration under that identity, readable application/build files and private writable Data Protection storage. Current-user User Secrets and HTTPS private-key access do not automatically transfer to a different Windows account. Any required filesystem/certificate provisioning needs its own reviewed authorization; do not change ACLs or TLS implicitly.
4. Effective-permission checks under a real connection from that Windows identity, followed by explicit permission to start the API and perform the synthetic manual session.

The existing [ApplicationRuntimePermissions.sql](../backend/scripts/sql/ApplicationRuntimePermissions.sql) is database-scoped provisioning, not a ninth migration. It creates/nests VaultFinanceApplicationRuntime into VaultFinanceFinancialRuntime; grants the current Identity store SELECT/INSERT/UPDATE on AspNetUsers and read access to related Identity tables; grants Account SELECT/INSERT/UPDATE while denying immutable-column updates and deletes; denies schema/role DDL and diagnostic Identity writes. Review every future Identity feature/Account column against these grants. SQL runtime is a trusted server-side principal, not a tenant-isolation boundary against arbitrary compromised application code; the owner context and resource authorization remain required.

The following is a **future separately authorized SQLCMD template**, not executed. Replace the illustrative account only after deciding/reviewing the real principal and checking absence of conflicting existing login/user/role memberships. If a principal already exists, inspect it rather than blindly recreating it. Run from the repository root in a separate administrative session and preserve error logs:

```sql
:On Error exit
USE [master];
GO
CREATE LOGIN [DRAGON\VaultFinanceRuntime] FROM WINDOWS WITH DEFAULT_DATABASE=[VaultFinanceDb];
GO
USE [VaultFinanceDb];
GO
CREATE USER [DRAGON\VaultFinanceRuntime] FOR LOGIN [DRAGON\VaultFinanceRuntime] WITH DEFAULT_SCHEMA=[dbo];
EXEC sys.sp_set_session_context @key=N'VaultFinance.ProvisioningTarget', @value=N'VaultFinanceDb';
GO
:r backend/scripts/sql/ApplicationRuntimePermissions.sql
GO
ALTER ROLE [VaultFinanceApplicationRuntime] ADD MEMBER [DRAGON\VaultFinanceRuntime];
GO
```

The illustrative DRAGON\VaultFinanceRuntime account has not been created or confirmed to exist. The provisioning template neither creates a Windows account nor authorizes one. No password belongs in this script. Role setup may safely refuse unexpected existing permission drift; do not bypass its guards.

Before startup, verify **using the real proposed runtime identity**, not a sysadmin connection masquerading as restricted: `IS_SRVROLEMEMBER('sysadmin') = 0`, `IS_MEMBER('db_owner') = 0`, no CONTROL database/DDL/server privileges or broad inherited grants, correct Identity/Account permissions, allowed public procedure EXECUTE and denied direct journal DML/SELECT, private helper access and diagnostic execution. Test dedicated isolated data only after the new authorization; do not perform a financial smoke write as an unapproved privilege probe. The prior temporary-identity hardening tests do not establish the future principal's effective permissions.

After those gates and the manual-session decision, launch from the approved Windows context with secure DefaultConnection targeting VaultFinanceDb and the existing trusted HTTPS configuration:

```powershell
# Future command under the approved restricted Windows identity; NOT executed here.
dotnet run --project backend/src/VaultFinance.Api --launch-profile https --no-build
```

Expected HTTPS URL from launchSettings.json is `https://localhost:7143`. Do not start the API in the current administrative SQL context, disable certificate verification or switch to the test database to bypass setup. Import the existing clean Postman environment/28-request collection; keep the execution guard false until the manual session is authorized. Then follow the [documented synthetic scenario](development-database-promotion.md) using cookies, renewed CSRF, exact string amounts and stable replay keys. No manual account, user, opening, income, expense, transfer, reversal or correction was created during promotion.

## Validation limits and final disposition

The current increment validated a real controlled DDL promotion, native postflight, source CHECKDB, full original-row preservation, model consistency and offline Postman artifacts. The previously completed **986 passing application tests (288 unit/698 integration)** remain prior evidence; they were not rerun here, and no new pass count is claimed. No test was disabled. There were no application/domain/business-rule, migration-source, TLS, UAC, ACL or global-permission changes; no permanent principal, deletion, overwrite, commit or push.

**Promotion completed successfully. NO-GO to start the API or run Postman financial writes until the runtime identity/configuration gate is authorized and verified.** No migration remains pending at the reviewed latest version. Production readiness, off-device recovery, populated-journal recovery, native deadlock and physical commit-connection-loss evidence remain outside this local promotion's guarantees.
