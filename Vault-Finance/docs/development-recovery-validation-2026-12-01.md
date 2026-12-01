# Development Recovery Validation — 2026-12-01

Historical recovery evidence: the separately authorized [later promotion execution](development-database-promotion-execution-2026-12-01.md) succeeded on the same day. InitialPersistence-only source observations below describe the backup/recovery phase, before that promotion. The retained recovery database still has that original schema; API runtime readiness remains a separate gate.

Status: **backup and real isolated recovery completed successfully**. The user authorized selecting an existing secure service-writable location without ACL changes. That resolves the earlier default-Backup-directory blocker. No development migration or financial movement was executed. Production remains unapproved.

**Verdict: GO technically for a separately authorized development schema promotion.** This does not authorize execution. Before promotion, obtain the explicit developer decision, rerun preflight and confirm the maintenance/configuration/baseline remain valid. Restricted API runtime provisioning and Postman writes remain separate gates before starting the financial API.

## Authorization and storage decision

The configured SQL default backup path remains:

```text
C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\Backup
```

It is still absent. Its MSSQL parent grants the SQL service inheritable ReadAndExecute/Synchronize only, so the earlier conditional folder-creation authorization was not used. No Backup directory or ACL was created/changed.

Under the user's subsequent authorization to use an existing suitable location, the selected path was:

```text
C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\DATA
```

This already exists outside the repository and OneDrive. A fresh consented UAC **read-only** inspection verified:

- Service: SQL Server (SQLEXPRESS), account `NT Service\MSSQL$SQLEXPRESS`.
- Exact service SID: `S-1-5-80-3880006512-4290199581-1648723128-3569869737-3631323133`.
- DATA has an explicit applicable FullControl service grant with ObjectInherit/ContainerInherit and no DENY.
- DATA's DACL is protected; it is not a reparse point.
- Remaining ACEs are SYSTEM, Administrators and inherit-only CREATOR OWNER. No Everyone, Authenticated Users or general Users grant is present in this directory's reviewed DACL.
- Native SQL backup creation, checksum verification and restore subsequently demonstrated actual service-context write/read access. No filesystem write probe, permission grant, UAC-policy change or xp_cmdshell/OLE Automation was needed.

The reviewed ACL helper SHA-256 for this run was `9C895489D4B0000B0645513CB2A2B35A54333B182D47F0CDA01B72DA1CF244D2`. The fresh evidence was captured at 2026-12-01 15:32:54 UTC. The earlier helper version/read failure and parent-directory rejection remain historical inspection evidence; they are not current recovery failures.

## Identified source and capacity

- Secure current DefaultConnection: localhost\SQLEXPRESS, SQL-reported DRAGON\SQLEXPRESS, machine DRAGON, instance SQLEXPRESS.
- Engine: SQL Server 2019 Express 15.0.2210.4. Source ONLINE, compatibility 150, SIMPLE recovery.
- Source history: only `20261123172009_InitialPersistence`, EF product version 10.0.15.
- Original files: DATA's `VaultFinanceDb.mdf` and `VaultFinanceDb_log.ldf`, each 8,388,608 bytes. They were not reused as restore destinations.
- Available space immediately before execution: **230,314,246,144 bytes**, about 214.5 GiB on C:.
- Driver minimum reserve: **1,124,073,472 bytes** (1 GiB plus three times the 16 MiB source allocation). This is a conservative small-local-rehearsal gate, not a measured large-database capacity model.
- The administrative SQL connection is sysadmin; existing privileges were used for authorized backup/new restore/DMV inspection. No login, user, role membership or server/database permission was provisioned. This identity is not safe application runtime.

## Actual execution and retained artifacts

Run identifier:

```text
20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7
```

The operation ran from **15:37:09.815 UTC to 15:37:12.440 UTC**, or **11:37:09.815 to 11:37:12.440 America/Santo_Domingo** (approximately 2.625 seconds including checks). This timing is for today's small database, not a restore-time SLA.

| Action | Actual result | Measured phase time |
| --- | --- | ---: |
| Backup COPY_ONLY, CHECKSUM, NOINIT, NOFORMAT, STOP_ON_ERROR | Succeeded; new unique .bak | 0.072 s |
| RESTORE HEADERONLY | Correct source/server, full type 1, position 1, IsCopyOnly=true, HasBackupChecksums=true, IsDamaged=false | Included in validation |
| RESTORE VERIFYONLY WITH CHECKSUM, STOP_ON_ERROR | Succeeded | 0.015 s |
| RESTORE FILELISTONLY | Two present files, matching the original logical file inventory | Included in validation |
| New database RESTORE WITH MOVE, RECOVERY, CHECKSUM, STOP_ON_ERROR | Succeeded; both physical paths independently verified | 0.155 s |
| DBCC CHECKDB WITH NO_INFOMSGS, ALL_ERRORMSGS, TABLERESULTS | Completed without SQL error and with zero finding rows; no repair option | 0.094 s |
| Schema/history/exact-count comparison | Source before = restored copy = source after | Passed |
| Independent SQL/msdb inspection | Both databases ONLINE; full/copy-only/checksummed backup recorded; restorehistory replace=false, recovery=true | Passed |

Header-reported backup data size: **3,694,592 bytes**, with the same compressed size (no compression assumed). This is header metadata, not a separate client-side physical-file hash. The backup filename contains UTC date/time and a fresh Guid.

Backup retained:

```text
C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\DATA\VaultFinanceDb_COPYONLY_20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7.bak
```

Restored database retained:

```text
VaultFinanceRecovery_20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7
```

| Actual logical name from FILELISTONLY | Original file, unchanged | New restored file in DATA |
| --- | --- | --- |
| VaultFinanceDb | VaultFinanceDb.mdf | VaultFinanceRecovery_20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7_1.mdf |
| VaultFinanceDb_log | VaultFinanceDb_log.ldf | VaultFinanceRecovery_20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7_2.ldf |

The driver checked DB_ID/sys.databases, SQL-service file/directory existence and sys.master_files before writing, and repeated conflict checks immediately before restore. All generated target files were absent and belonged to no existing database. No WITH REPLACE, overwrite, deletion, database reset or automatic cleanup occurred. Keep the new database, .bak and restored files; deletion needs separately identified authorization.

## Maintenance and consistency of comparison

No VaultFinance API process/listener or other development SQL session was present at the checks. No service/process/session was stopped or killed; SINGLE_USER was never used.

The driver retained a read-only SERIALIZABLE transaction with TABLOCK/HOLDLOCK shared locks on the eight application tables and migration history while capturing the source, backing up, restoring, checking and comparing. These locks exclude conflicting writes to those tables until released. No source DML or database isolation option was changed. Source before/after schema comparison additionally checks structural drift. This is a short bounded local maintenance technique with potential writer blocking, not a claim that arbitrary administrator DDL or future writes are impossible.

The read-only transaction was rolled back solely to release its locks in finally. The backup work and new-database restoration used independent connections. Locks are now released. The final independent inspection again counted zero other development sessions; this is not an indefinite maintenance reservation.

For the next maintenance window, check processes/ports/sessions first. If the developer starts the API in a foreground terminal, stop only that identified Vault Finance host with Ctrl+C and wait for its process/listener/connections to close. Do not stop MSSQL$SQLEXPRESS, kill unrelated sessions, force SINGLE_USER or terminate arbitrary dotnet processes. Restart only after the explicitly approved migration, postflight, role/identity decision and write-readiness checks:

```powershell
dotnet run --project backend/src/VaultFinance.Api --launch-profile https --no-build
```

That start command was not executed in this recovery increment.

## Comparison evidence and source preservation

All nine exact table counts match in source before/after and the restored database:

| Relation | Source before | Restored | Source after |
| --- | ---: | ---: | ---: |
| Accounts | 0 | 0 | 0 |
| AspNetRoleClaims | 0 | 0 | 0 |
| AspNetRoles | 0 | 0 | 0 |
| AspNetUserClaims | 0 | 0 | 0 |
| AspNetUserLogins | 0 | 0 | 0 |
| AspNetUserRoles | 0 | 0 | 0 |
| AspNetUserTokens | 0 | 0 | 0 |
| AspNetUsers | 0 | 0 | 0 |
| __EFMigrationsHistory | 1 | 1 | 1 |

The single migration row matches InitialPersistence and product version 10.0.15. No financial journal table/operation was added to development or the restored copy.

Schema capture compares ordered object metadata/modification times, column types/nullability/identity/defaults, indexes and index columns, foreign keys/actions/trust, CHECK constraints and module definitions/settings. Its exact UTF-8 SHA-256 is identical in all three captures:

```text
AE938438D54D77D0E8CB6D5951E54C7479DFAB9BA6F73427960E9065FB5923D1
```

A subsequent independent read-only inspection also matches the earlier preparation baseline for development metadata/counts/history. The seven financial migrations remain pending. VaultFinanceJournalTests retains its eight migrations and was used only for read-only inventory, not as a backup-data source or restore target.

The promotion SQL still matches a fresh EF generation byte-for-byte:

```text
8874729202548DAB1536E3BEDC68303CAA77E88E0A02E38CB5E95F0A4E4D7B9D
```

EF again reports no model/snapshot changes. No migration or business code was changed. SQL necessarily records backup/restore bookkeeping and recovery/checkpoint metadata; preservation refers to the source schema/history/application counts, not byte-identical MDF/LDF or absent engine bookkeeping.

## Evidence and repeatable limited commands

Ignored evidence retained locally:

- `.local/recovery-acl-20261201_*.json`: fresh elevated DACL inspection, including DATA protection/reparse flags.
- `.local/recovery-20261201T153709813Z_5671a590c28b43c3acfb18bec9b374d7.json`: phase timings, source/header/file maps, schema captures/hashes, exact counts and comparison result.
- `.local/DevelopmentFinancialPromotion.recovery-review.sql`: independent EF-regenerated promotion script, never executed.
- Native msdb backupset/backupmediafamily/restorehistory rows: independent persisted confirmation, queried without credential/user payload output.

`backend/scripts/Invoke-DevelopmentRecoveryRehearsal.ps1` is a reviewed opt-in operations driver, not startup behavior. It creates no directory/credential/permission and never executes a migration. It requires fresh reviewed DATA ACL evidence, an exact local source/preflight, no conflicting sessions/API, capacity and file/name nonexistence checks. Every execution uses new names and retains its artifacts; do not rerun merely to recover a report that already exists.

For a separately authorized repeat of only backup/recovery, after refreshing the read-only ACL evidence:

```powershell
# Run from Vault-Finance. This creates ANOTHER retained backup and recovery database.
& ([scriptblock]::Create((Get-Content backend/scripts/Invoke-DevelopmentRecoveryRehearsal.ps1 -Raw))) -StorageAclEvidencePath '<fresh reviewed .local ACL report>' -ExecuteAuthorizedRecovery
```

Do not execute the old default-path Backup.sql while its configured Backup directory remains absent/unwritable. The successful run explicitly selected the existing DATA directory; it did not alter the SQL default backup setting.

## Remaining gates and exact next-increment commands - NOT executed

Recovery/storage feasibility is now verified for the current source. Before a later development promotion:

1. Obtain explicit authorization to apply exactly the seven pending migrations using the reviewed administrative migration identity. Backup/restore consent does not authorize migration.
2. Establish a fresh short maintenance window, stop only the identified API if running, recheck current secure configuration/live server/catalog/sessions, and compare source with this backup's captured baseline. If relevant source state changed or backup freshness is no longer acceptable, take and verify a new authorized backup/rehearsal as appropriate; do not assume this checkpoint covers future data.
3. Recheck available capacity and migration artifact hash/build/model. Keep writers stopped and apply only the pinned target through ONE reviewed execution method.
4. Run the full read-only postflight and verify original application counts unchanged, financial tables initially empty, complete ordered migration history, module definitions, constraints/triggers/indexes/permissions.
5. Before restarting the financial API, explicitly decide/provision the restricted runtime profile. The existing `ApplicationRuntimePermissions.sql` is database-only, not part of the EF migrations. Do not grant runtime sysadmin/db_owner; no identity/ACL grant is authorized or created here. New permanent principals and any permission change need separate consent.
6. Postman writes remain a separately authorized manual session after schema/runtime/HTTPS readiness. Diagnostics stay operator-only.

The exact approved-artifact EF command for that **future separately authorized migration** remains:

```powershell
dotnet ef database update 20261124181610_FinancialJournalInspection --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --context VaultFinanceDbContext --no-build -- --environment Development
```

Read-only preflight/postflight and alternate SQLCMD instructions are in [the development promotion procedure](development-database-promotion.md). The original InitialPersistence-only Update-Database.ps1 is not the financial promotion tool. Do not execute either migration method as part of this recovery validation.

## Limits and final verdict

- The backup and restored database share C: and the SQL DATA location with the source. This is an explicitly scoped local restore rehearsal, **not off-host/offline disaster recovery or protection against loss of that disk**. Keep retention/security decisions separate; no backup/rehearsal cleanup is authorized.
- This proves recovery of today's InitialPersistence database with empty application tables. It does not prove recovery/capacity of a populated financial journal, production load, or future schema/data versions.
- Schema/history/exact counts are compared; no arbitrary populated-row checksum or cryptographic tamper proof is claimed. Today's eight application tables are actually empty.
- SQL transport remains the existing local Encrypt=True / TrustServerCertificate=True. No TLS, UAC policy, ACL, service, server/global SQL permission or permanent credential changed.
- The administrative SQL identity is appropriate to the authorized DBA operation, not an approved runtime identity. Production identity, TLS, operations and native financial fault-injection gates remain open.
- No full application suite was rerun for this operations/documentation increment; the last 986 passing cases remain prior evidence. PowerShell syntax plus this real native SQL backup/VERIFYONLY/restore/CHECKDB/comparison execution are the new validation.
- Production remains unapproved. No commit or push.

**GO technically for the separately authorized development migration phase; stop before executing it.** Backup, actual recovery and CHECKDB are verified. A new authorization and fresh maintenance/preflight are still required; this verdict neither runs the migration nor approves restarting an administrative API host.
