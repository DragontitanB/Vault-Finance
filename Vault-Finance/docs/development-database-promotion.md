# Development Database Promotion and Manual Financial API Validation

Current status, 2026-12-01: **the separately authorized development promotion succeeded.** VaultFinanceDb on DRAGON\SQLEXPRESS now has all eight versioned migrations. The seven pending migrations were applied once through the reviewed SQLCMD wrapper, with exit code 0. Backup adequacy, original record hashes, Identity preservation, empty financial tables, structural checks and CHECKDB passed. See the [execution record and runtime gate](development-database-promotion-execution-2026-12-01.md). **NO-GO for starting the API/manual financial requests until a separately approved restricted Windows runtime identity is provisioned and verified.** The existing administrative connection must not host the API. Production remains unapproved.

Earlier recovery follow-up, 2026-12-01: backup/VERIFYONLY/real restore/CHECKDB and schema/history/exact-count comparison succeeded using the existing protected SQL DATA directory. No ACL or default backup location was changed; the absent Backup directory was not created. The [retained recovery evidence](development-recovery-validation-2026-12-01.md) records the unique backup/recovery database, timings, safeguards and limits. Its InitialPersistence-only observations describe the pre-promotion state. The historical NO-GO and unexecuted statements below remain dated preparation evidence, superseded by the execution record for current development status.

Historical preparation record, 2026-11-30: **at that point no development migration, backup, restore, permission provisioning or manual HTTP movement had been executed.** The subsequent recovery and promotion records supersede the corresponding readiness gates. This is a personal-finance simulator. Production remains unapproved.

**Historical preparation verdict: NO-GO.** Script/inventory checks passed, while backup/recovery and operational decisions were still pending. Recovery is now verified as recorded above; explicit promotion authorization and fresh maintenance/preflight remain mandatory, with runtime readiness required before API use. Do not interpret this document or a Postman flag as authorization to execute migrations.

## 1. Verified inventory and target

Inspection used the **current** process DefaultConnection override, if present, otherwise the API's current User Secrets. It parsed only approved local Windows-authentication targets and then connected independently to verify SQL Server properties and DB_NAME, rather than trusting an old connection value. No connection value or credential was printed.

| Item | Observed during preparation |
| --- | --- |
| Configured development target | localhost\SQLEXPRESS / VaultFinanceDb |
| SQL-reported server, machine, instance | DRAGON\SQLEXPRESS; DRAGON; SQLEXPRESS |
| Engine | SQL Server 2019 Express, 15.0.2210.4 |
| Both databases | ONLINE, compatibility level 150, SIMPLE recovery |
| Development history | InitialPersistence only |
| Dedicated history | All eight migrations; project ownership marker VaultFinance.JournalPersistenceTests.v1 |
| Development contents | Nine application/history tables; zero rows in each of the eight application tables; one history row |
| Effective local administrative connection | sysadmin=1, db_owner=1, database CONTROL=1 |
| SQL transport | Existing Encrypt=True / TrustServerCertificate=True preserved; no certificate/TLS changes |
| .NET / EF tooling | SDK 10.0.404; existing stable EF 10.0.15 |
| HTTP environment | Existing `https` launch profile sets Development; tooling explicitly uses `--environment Development` |
| HTTPS URL | https://localhost:7143 from launchSettings.json; HTTP 5102 redirects and is not the Postman target |

Environment is not an intrinsic database property. Recheck the host configuration and secure connection immediately before a later execution. No interactive API host was started for this preparation.

| Order | Migration | VaultFinanceDb | VaultFinanceJournalTests | Reviewed effect |
| --- | --- | --- | --- | --- |
| 1 | 20261123172009_InitialPersistence | Applied | Applied | Existing Identity/Accounts schema; excluded from promotion script |
| 2 | 20261123215517_FinancialJournalPersistence | Pending | Applied | Accounts owner/currency alternate key; five journal tables, keys/FKs/CHECKs/indexes; five append-only triggers and effects view |
| 3 | 20261123224234_InitialFinancialWriter | Pending | Applied | Four opening/read/lock procedures; financial role, EXECUTE grants and direct-history denials |
| 4 | 20261124145702_FinancialIncomeExpenseWriter | Pending | Applied | Shared private transaction dispatcher, opening wrapper replacement, Income/Expense wrappers and grants |
| 5 | 20261124152847_FinancialTransferWriter | Pending | Applied | Deterministic lock helper/dispatcher replacements; Transfer wrapper and grant |
| 6 | 20261124160033_FinancialReversalWriter | Pending | Applied | Dispatcher replacement; Reversal wrapper and grant |
| 7 | 20261124162754_FinancialOpeningCorrectionWriter | Pending | Applied | Opening validator, dispatcher replacement, correction wrapper and grant |
| 8 | 20261124181610_FinancialJournalInspection | Pending | Applied | Read-only inspection procedure, diagnostic role, grants and explicit denials |

The five new tables are FinancialPostingBatches, FinancialOperations, FinancialOpeningVersions, FinancialRequestOutcomes and FinancialAuditEntries. FinancialAccountMovements is a view, not another writable balance table. There are 12 final financial procedures. Accounts receives only AK_Accounts_UserId_Currency_Id; Identity tables/columns and existing rows are not changed. Existing accounts, if any appear before execution, remain financially uninitialized rather than receiving an invented opening.

EF reports no model/snapshot differences. No migration file was changed. The test database is evidence for already-applied migrations, **never a data source to copy** into development.

## 2. Artifacts and SQL review

| Artifact | Purpose |
| --- | --- |
| `backend/scripts/Inspect-DevelopmentPromotion.ps1` | Read-only secure target/history inspection for both catalogs; Before/After expectations; local baseline comparison |
| `backend/scripts/sql/DevelopmentFinancialPromotion.generated.sql` | Unedited EF-generated idempotent script, InitialPersistence exclusive through FinancialJournalInspection inclusive |
| `backend/scripts/sql/DevelopmentFinancialPromotion.Preflight.sql` | Read-only strict development target/history/schema/constraint checks and original application row counts |
| `backend/scripts/sql/DevelopmentFinancialPromotion.Postflight.sql` | Read-only checks after promotion and before manual data: eight migrations, five empty tables, view, 12 procedures, append-only/unique/FK guards and permission inventory |
| `backend/scripts/sql/DevelopmentFinancialPromotion.sql` | SQLCMD stop-on-error wrapper around preflight, generated SQL and postflight |
| `backend/scripts/sql/DevelopmentFinancialPromotion.Backup.sql` | Future explicit backup/verification action; default accident gate refuses execution |
| `backend/postman/VaultFinance.Development.postman_collection.json` | Importable v2.1 collection with 28 sequential requests and contract assertions |
| `backend/postman/VaultFinance.Local.postman_environment.json` | Clean local variables; authorization=false and all secret/ID/key values empty |
| `backend/scripts/Validate-PostmanArtifacts.mjs` | Dependency-free JSON/route/script checks and an offline synthetic response fixture; sends no requests |

Generated SQL SHA-256:

```text
8874729202548DAB1536E3BEDC68303CAA77E88E0A02E38CB5E95F0A4E4D7B9D
```

Fresh independent EF regeneration produced the same bytes/hash. Review found seven transaction boundaries and seven matching migration-history inserts, in order. All 23 frozen SQL resource batches match the decoded generated batches after removing only EF's uniform four-space conditional indentation; SQL statement/string contents are retained. Other decoded DDL supplies the five triggers, view and filtered indexes. The final dispatcher/lock definitions supersede their earlier versions chronologically, not by editing historical migrations.

No DROP TABLE, DROP COLUMN, DROP INDEX, DROP CONSTRAINT, TRUNCATE TABLE or ALTER COLUMN occurs. The Accounts unique constraint and new FKs/indexes can still take schema locks and fail if the baseline has drifted; additive does not mean lock-free or risk-free. No INSERT of users/accounts/financial history is executed by migrations: INSERT statements inside stored-procedure definitions are future command logic; top-level data writes are EF history bookkeeping. No synthetic fixture data is copied. No global server permission/option, TLS setting, login or database user is created.

The generated file deliberately contains only provider output and **has no standalone target guard**. Do not select it in an arbitrary SSMS connection or execute it with continue-on-error. Prefer the pinned EF command after preflight, or the supplied SQLCMD wrapper using `-b`, whose first batch checks the live server/catalog and aborts on errors. Do not execute both alternatives. [EF guidance](https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying) describes history-based idempotent scripts and the importance of reviewing execution/transaction behavior.

## 3. Authorization and privilege boundaries

These actions require a **separate explicit developer decision**: creating/verifying the backup, restoring a rehearsal database, applying seven development migrations, applying runtime database permissions, choosing the identity used for local manual validation, and sending the Postman writes. No such decision is inferred from this preparation request.

| Identity/action | Required scope and limits |
| --- | --- |
| Migration/provisioning operator | Existing database administration identity able to create/alter tables, constraints, indexes, triggers, view, procedures and roles, write EF history and grant/deny database-object permissions. Reviewed database CONTROL/db_owner covers these tasks; server sysadmin is not required for an existing database. A narrowly itemized temporary operator grant requires its own review, not a guessed minimal permission list. |
| Backup operator | BACKUP DATABASE permission (normally db_backupoperator/db_owner/sysadmin) and SQL **service account** filesystem access. Client filesystem rights alone do not suffice. |
| Restore rehearsal operator | Separately approved CREATE DATABASE/restore authority and exclusive new file paths; not a runtime capability. No server grant is made here. |
| Ordinary application runtime | VaultFinanceApplicationRuntime from the reviewed provisioning script, inheriting financial fixed-procedure EXECUTE; Identity user and mutable Account permissions only. No sysadmin/db_owner/DDL and no direct journal access. |
| Diagnostic operator | Separate identity/host and DiagnosticsConnection; capture-only role, not an ordinary-user API capability. Combining diagnostic membership with runtime is not a safe deployment; its DENYs deliberately prevent writes. |

`backend/scripts/sql/ApplicationRuntimePermissions.sql` was reviewed, not applied. It is **not an EF migration**, and the generated promotion script does not include it. The migration-created financial role alone cannot run Identity/Account Management under a newly restricted runtime identity. After an authorized promotion an operator may separately approve database-only provisioning:

```sql
-- Only after all eight migrations and postflight are verified; not executed in this increment.
USE [VaultFinanceDb];
EXEC sys.sp_set_session_context
    @key=N'VaultFinance.ProvisioningTarget', @value=N'VaultFinanceDb';
-- Execute the complete reviewed backend/scripts/sql/ApplicationRuntimePermissions.sql
-- on THIS SAME session. It creates no login/user or membership for a human/service identity.
```

Review effective role inheritance, object/column DENYs, database ownership and any server privilege before assigning a runtime principal in a separate administrative step. Do not create permanent users or credentials as part of this procedure. Temporary-principal permission tests from hardening remain prior evidence, not proof of a permanently restricted current local runtime.

The verified local Windows connection is currently sysadmin; using it to start the API bypasses role denials. A developer choosing an isolated localhost-only manual demo under that identity must explicitly acknowledge this local limitation. Do not expose that host externally or call it least-privilege deployment. Production still needs a real restricted service identity, trusted SQL certificate validation, host/proxy/edge controls, durable protected Data Protection keys and the other [hardening gates](financial-engine-hardening.md). This preparation changes none of them.

## 4. Backup and recovery gate — not executed

Stop the API, diagnostics and any other developer writer to VaultFinanceDb. Identify the processes before stopping them; do not kill unrelated SQL sessions. Record the exact preflight counts/history, approved code/script hash, SQL build, time, reviewer and maintenance window. Keep writers stopped until postflight succeeds. There is no multi-migration all-or-nothing guarantee.

The observed SQL default backup directory is:

```text
C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\Backup
```

Directory existence, SQL service ACLs, available disk space and recovery storage capacity are **not certified** by merely reading this server property. The operator must verify them before authorizing backup. Use approved storage outside the OneDrive workspace, restrict access because backups contain Identity password hashes/personal data, and do not commit/upload backup media. No filesystem ACL or encryption/certificate is modified here.

After separate authorization, select VaultFinanceDb on DRAGON\SQLEXPRESS, rerun preflight, and explicitly set the backup accident gate on that session:

```sql
USE [VaultFinanceDb];
EXEC sys.sp_set_session_context
    @key=N'VaultFinance.BackupAuthorized', @value=N'VaultFinanceDb';
-- Execute DevelopmentFinancialPromotion.Backup.sql in this SAME session.
```

The prepared backup script uses a fresh UTC-date/Guid filename, refuses an existing path or unavailable parent directory, and uses COPY_ONLY, CHECKSUM, NOINIT, NOFORMAT and STOP_ON_ERROR. It neither overwrites nor deletes older backups; even a path race does not enable INIT/FORMAT. It assumes neither compression nor native backup encryption on Express. Keep old backups; retention deletion is outside this task. [COPY_ONLY semantics](https://learn.microsoft.com/en-us/sql/relational-databases/backup-restore/copy-only-backups-sql-server?view=sql-server-ver15) preserve the existing differential base.

Record the returned path locally. Inspect RESTORE HEADERONLY: DatabaseName=VaultFinanceDb, expected start/finish times/name, full/copy-only backup, expected backup position and checksums. The script runs RESTORE VERIFYONLY WITH CHECKSUM, STOP_ON_ERROR. Do not continue after any failure or partial backup. [VERIFYONLY](https://learn.microsoft.com/en-us/sql/t-sql/statements/restore-statements-verifyonly-transact-sql?view=sql-server-ver15) checks readability/backup checksums but does not certify all database structures or prove a real restore.

Perform a **separately authorized isolated restore rehearsal** before migration:

1. Run RESTORE FILELISTONLY from the verified new backup. Review every actual logical data/log name; do not assume the two names from this document.
2. Select a fresh unmistakable name such as `VaultFinanceRecoveryReview_<UTC>_<Guid>` and verify DB_ID is null. This name is not the shared test catalog or development. Record the new name, approved backup and all destination files.
3. Use RESTORE DATABASE to that new name with a MOVE for **every** actual file, each to an approved non-existing path, WITH RECOVERY, CHECKSUM, STOP_ON_ERROR. Do not use WITH REPLACE or overwrite development/test/other files. Verify directory/file capacity and SQL service ACLs first. No restore is executed here.
4. Run DBCC CHECKDB on the restored copy WITH NO_INFOMSGS, ALL_ERRORMSGS, **without repair options**. Verify InitialPersistence-only history, Identity/Account counts and expected database contents. A clean small source today does not excuse skipping backup recovery.
5. Keep the restore evidence and backup. Do not automatically delete the rehearsal database/files; cleanup needs a later explicitly identified authorization.

Actual operator template (replace all placeholders after FILELISTONLY; never execute unchanged):

```sql
-- Separate authorized session, never the runtime API.
RESTORE FILELISTONLY FROM DISK=N'<approved new backup path>';
IF DB_ID(N'<approved new rehearsal database>') IS NOT NULL
    THROW 51090,'Rehearsal target already exists; stop.',1;
-- Also verify ALL physical destination paths do not exist before RESTORE.
RESTORE DATABASE [<approved new rehearsal database>]
FROM DISK=N'<approved new backup path>'
WITH FILE=1,
     MOVE N'<actual data logical name>' TO N'<approved unused data path>',
     MOVE N'<actual log logical name>' TO N'<approved unused log path>',
     RECOVERY,CHECKSUM,STOP_ON_ERROR;
-- Add MOVE clauses for any additional FILELISTONLY rows.
DBCC CHECKDB(N'<approved new rehearsal database>') WITH NO_INFOMSGS,ALL_ERRORMSGS;
```

Current SIMPLE recovery does not offer a transaction-log point-in-time recovery plan here. With writers quiesced, the verified pre-migration full backup is the rollback reference. If migration fails, keep writers stopped, preserve logs and inspect committed migration prefixes. These financial migrations deliberately refuse Down; **do not** run a downgrade/remove applied migrations, delete history rows, drop new objects or repair data to force success. Prefer a reviewed forward correction/resume for a consistent prefix. Replacing VaultFinanceDb from backup would discard any later writes and requires a separate recovery authorization, verified target/data-loss decision and restore plan; it is not an automatic fallback.

## 5. Exact preparation and later promotion commands

Run from the Vault-Finance directory. Preserve existing local CLI-cache settings if used; never place the real connection string in arguments, transcripts or tracked configuration.

**Safe preparation commands (already performed or repeatable without promotion):**

```powershell
dotnet --version
dotnet build VaultFinance.slnx --no-restore
dotnet ef migrations has-pending-model-changes --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --no-build -- --environment Development
dotnet ef migrations script 20261123172009_InitialPersistence 20261124181610_FinancialJournalInspection --idempotent --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --context VaultFinanceDbContext --no-build --output .local/DevelopmentFinancialPromotion.review.sql -- --environment Development
Get-FileHash backend/scripts/sql/DevelopmentFinancialPromotion.generated.sql -Algorithm SHA256
Get-FileHash .local/DevelopmentFinancialPromotion.review.sql -Algorithm SHA256
node backend/scripts/Validate-PostmanArtifacts.mjs
```

Read-only current-target inventory:

```powershell
# Direct invocation when local script policy permits:
& ./backend/scripts/Inspect-DevelopmentPromotion.ps1 -Phase Before -ComparePreparationBaseline
# If that policy blocks scripts, from Vault-Finance use the same reviewed script block:
& ([scriptblock]::Create((Get-Content backend/scripts/Inspect-DevelopmentPromotion.ps1 -Raw))) -Phase Before -ComparePreparationBaseline
```

The initial preparation captured `.local/development-promotion-preparation-baseline.json` using Before without Compare. It uses CreateNew and refuses to overwrite evidence. On a different workstation create a new baseline only after target review; archive an older baseline under an explicitly new name rather than deleting/overwriting it. This local evidence excludes user row values. A count/metadata comparison is not a full content checksum, backup or proof against concurrent changes; the later maintenance freeze is essential.

**Future execution alternative A — pinned EF command, NOT executed:**

After developer approval, fresh preflight, backup verification/recovery rehearsal and maintenance freeze, recheck that the current DefaultConnection from User Secrets/environment still targets exactly the verified development catalog. Stop if any override/source changed. Do not log its value.

```powershell
# DO NOT execute before the separate authorization and backup gates are closed.
dotnet ef database update 20261124181610_FinancialJournalInspection --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --context VaultFinanceDbContext --no-build -- --environment Development
if ($LASTEXITCODE -ne 0) { throw 'Promotion failed. Keep writers stopped and investigate; do not blindly retry.' }
```

Use the exact reviewed build/script inventory; rebuild/review if code or migration sources change. The explicit target avoids accidentally applying a future migration. `backend/scripts/Update-Database.ps1` remains pinned to InitialPersistence and is **not** this promotion command. API startup remains migration-free.

**Future execution alternative B — reviewed SQLCMD wrapper, NOT executed:**

The existing local ODBC sqlcmd is available. The command below explicitly selects the same local instance/catalog/Windows authentication, keeps current encrypted transport with the documented existing local certificate-trust exception, and aborts on SQL errors. `-C` matches the already observed local exception; it does not certify server trust and must not become a production recipe. If the approved connection flags have changed, stop and review this command instead of relaxing TLS.

```powershell
# From Vault-Finance, only after separate authorization and verified backup.
sqlcmd -S 'localhost\SQLEXPRESS' -d VaultFinanceDb -E -N -C -b -r 1 -i backend/scripts/sql/DevelopmentFinancialPromotion.sql -o .local/development-promotion-execution.log
if ($LASTEXITCODE -ne 0) { throw 'Promotion failed. Keep writers stopped; retain logs.' }
```

Do not replace `-d VaultFinanceDb` with master; do not run the generated file directly. The wrapper includes no USE that could silently choose another database. Preflight requires the operator's dbo default schema because EF DDL uses unqualified table names. The wrapper explicitly sets the connection-only ANSI/QUOTED_IDENTIFIER/ARITHABORT options required for filtered indexes and NUMERIC_ROUNDABORT OFF, plus XACT_ABORT ON; it changes no database/instance option. SQLCMD `:On Error exit` and `-b` prevent continuing into later batches after a failed guard or migration. Disconnecting rolls back an open failed transaction but cannot undo earlier committed migrations. This alternative has not been executed during preparation.

For either alternative run the Postflight SQL on the same independently verified development target before API/manual writes. With EF alternative A, postflight is a separate read-only step. Then:

```powershell
& ([scriptblock]::Create((Get-Content backend/scripts/Inspect-DevelopmentPromotion.ps1 -Raw))) -Phase After
dotnet ef migrations has-pending-model-changes --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --no-build -- --environment Development
```

Compare saved preflight application counts (currently all zero); the newly created five financial tables must still be empty. Inspect the 12 procedure definitions against their latest frozen source bodies, accounting only for provider indentation/declaration formatting; do not ignore changed string literals or logic. Review enabled/trusted CHECKs/FKs, NO ACTION financial relationships, unique reversal/idempotency indexes, five append-only triggers and role permissions. Postflight presence checks complement this definition review, not replace it. If approved separately, apply/verify ApplicationRuntimePermissions and the chosen existing local identity boundary before starting the API.

### Detecting an interrupted or partial promotion

The generated SQL has **seven separate transactions**, each with its own history INSERT/COMMIT. A failure can leave a valid chronological prefix applied; it does not imply all seven rolled back. Query ordered __EFMigrationsHistory and compare exact IDs, then inventory objects/constraints/modules for the last committed and first pending migration. A missing history row plus unexpected financial objects, history holes/unknown IDs, disabled constraints or changed procedure bodies is a stop condition. History alone cannot certify schema integrity after manual/admin drift. Do not insert/delete history rows or skip a failed migration. Preserve the failing native error securely; publish only sanitized diagnostics. Any resume/forward corrective migration/recovery is a separate reviewed execution decision.

## 6. Postman setup — no manual requests executed

Read [financial-api.md](financial-api.md), [FinancialApi.http](../backend/src/VaultFinance.Api/FinancialApi.http) and the actual endpoint/DTO definitions before use. Import the collection and clean environment from backend/postman into Postman Desktop supporting `pm.execution.skipRequest`. Use one sequential Collection Runner iteration with no parallel execution/retry and leave TLS certificate verification enabled. If localhost certificate trust fails, stop for an authorized trust configuration; do not turn verification off or switch to HTTP.

After restricted runtime provisioning/effective-permission verification and manual-session authorization, start the unchanged API **under that approved Windows runtime identity**, with its own secure configuration, readable application files, Data Protection storage and trusted development HTTPS certificate. Do not execute this from the current sysadmin SQL context. The [execution record](development-database-promotion-execution-2026-12-01.md#runtime-identity-decision-and-next-authorized-increment) defines the remaining gate:

```powershell
dotnet run --project backend/src/VaultFinance.Api --launch-profile https --no-build
```

Confirm Development and the secure DefaultConnection without printing secrets. A localhost URL alone does not attest which database the host uses; the earlier SQL target inspection is mandatory. Do not point DefaultConnection at VaultFinanceJournalTests or copy its data into development.

Select the imported local environment. Only after the approved manual-session decision set **local** `developmentPromotionApproved` to string `true` and supply a synthetic 15–128-character `demoPassword` with at least four distinct characters. Keep passwords/tokens local and masked; never sync/share/export a populated environment or Postman run/console containing credentials/cookies. This flag is an accidental-execution guard, not database authorization/attestation. The exported default is false; protected requests are skipped until enabled. No password, cookie or token is shipped in either JSON artifact.

The HTTP origin is exactly https://localhost:7143 as defined in launchSettings. Cookies are managed by Postman's cookie jar; the collection has no Cookie/Authorization/owner headers and introduces no JWT. Use a fresh reviewed localhost cookie context; do not import unrelated saved cookies. Anonymous bootstrap provides an antiforgery cookie/request token. Register/login send X-CSRF-TOKEN with the jar cookie; login emits the HttpOnly Secure auth cookie and resets the antiforgery context. Request 04 refreshes the token **after login**. Logout requires the authenticated token, clears browser authentication and the collection clears its stored token. No script reads HttpOnly cookie values or puts them in variables.

Each new financial intent has a distinct key variable generated from Postman's Guid dynamic variable. First Send stores its resolved request body; retrying that item retains the same key/body even if the current opening revision has advanced. The explicit transfer replay requires the existing transfer key/payload and original receipt; it cannot generate a new intent. Amounts are always quoted strings; expectedRevision is the actual integer captured from a receipt, not a fabricated revision or monetary Number.

If status/body assertions fail, the collection halts and sets sessionHalted=true. 503/connection loss/unknown result is **not proof of rollback**. Preserve key/payload/route IDs; do not start a new Health session to generate fresh keys. After investigating, explicitly clear only the halted flag; if needed, reuse the authentication/bootstrap requests to reauthenticate and refresh CSRF, preserving the original owner's context. Then resend the **original intent item** with its stored key/body. Do not change account/original IDs or body/key caches. Investigate unexpected 5xx rather than masking them with retries. New sessions reset variables only when no halted financial intent remains. Use new keys only for genuinely new intent or deliberate reevaluation of a known persisted business rejection.

## 7. Expected demonstration

The collection has 28 requests because balance checkpoints, bootstrap and authenticated-user verification are explicit. These are **expected**, not observed development results. All data is a new synthetic application user/accounts; no SQL login/user is provisioned.

| Requests | Action | Expected status/result |
| --- | --- | --- |
| 00 | Health, initialize a fresh demo session | 200 `{ "status":"ok" }`; new synthetic email, no SQL liveness claim |
| 01–04 | Anonymous CSRF, register, login, authenticated CSRF refresh | 200 / 201 / 200 / 200; cookies stay in jar, token refreshed |
| 05 | /auth/me | 200, only id and email |
| 06–07 | Create main and savings DOP accounts | 201 each; capture actual IDs |
| 08 | Main opening `"10000.00"` | 200; capture actual revision 1 |
| 09 | Savings opening `"0.00"` | 200; initialized zero, operationId=null |
| 10 | Income `"5000.00"` into main | 200; main 15000.00 |
| 11 | Expense `"2500.00"` from main | 200; main 12500.00 |
| 12 | Transfer `"3000.00"` main → savings | 200; one canonical Transfer receipt |
| 13–14 | Balance main/savings | 200; `"9500.00"` / `"3000.00"` |
| 15–17 | Replay exact transfer, reread both balances | 200 and original receipt; still `"9500.00"` / `"3000.00"` |
| 18 | Expense `"9600.00"` from main | 422 `funds.insufficient`; persisted rejection/audit only, no balance change |
| 19 | Full reversal of the captured transfer | 200; amount/accounts derived from original, not client-supplied |
| 20–21 | Balance main/savings | 200; `"12500.00"` / `"0.00"` |
| 22 | Correct main opening to `"12000.00"` using captured expectedRevision | 200; previous opening `"10000.00"`, revision advances to 2; atomic compensation/replacement |
| 23–24 | Final balances | 200; main `"14500.00"`, savings `"0.00"` |
| 25–27 | Logout, /me, financial balance without session | 204 / 401 / 401 |

Final main balance is 12000.00 corrected principal + 5000.00 income − 2500.00 expense = 14500.00; transfer plus its full inverse cancel. The rejected expense contributes nothing. Transfers conserve total 12500.00 before the opening correction; the correction intentionally changes simulated principal by +2000.00. The demonstration never edits/deletes confirmed history.

One run remains below the existing owner/IP financial budgets (30/60 per minute, two concurrent writes maximum), login 5/minute and registration 3/minute per direct IP. Rapid reruns or other local activity can legitimately produce 429. Respect actual Retry-After when provided; do not disable budgets or add artificial retries. Do not export populated demo environments, and do not delete committed synthetic history as cleanup. Browser logout does not globally revoke copied cookies, per the existing security contract.

## 8. Validation performed and remaining evidence

- Clean working tree at start; only preparation scripts, Postman artifacts, this document and README links added. Domain/API/Infrastructure behavior, migration sources and global permissions remain unchanged.
- Build: zero warnings/errors. EF: no pending model changes. All seven pending IDs and both live histories verified using separate read-only connections; preflight executed successfully in read-only mode against development.
- Generated SQL matches fresh EF generation byte-for-byte with the hash above; 23/23 frozen resource batches match; structural destructive-operation scan empty. This is source/generation verification, not a new development deployment.
- Both JSON documents parse. The dependency-free Node validator checks 28 paths/methods against real endpoint mappings, clean variables/approval defaults, HTTPS origin from launchSettings, absence of manual auth/cookie/owner headers and the syntax of 39 JavaScript units. Its offline BigInt-cent fixture exercises the full expected arithmetic checkpoints, key/body replay, correction revision retention and refusal to reset uncertain intents. **No real HTTP or SQL movement is performed by this validator.** Python's optional jsonschema module was unavailable; no package was installed. Validation is explicit structural/script verification, not a full external JSON Schema engine or an actual Postman Desktop import/run.
- Backup, VERIFYONLY, restore/DBCC rehearsal, postflight against promoted development, runtime provisioning and actual Postman cookie/TLS demonstration are **not executed**, because they belong to the later authorized phase. Prepared backup SQL is reviewed, not claimed runtime-proven. Disk/ACL/backup capacity and actual recovery remain open gates.
- The previous two full application suites passed 986 cases (288 unit, 698 integration). Those are retained prior results, not represented as a new full-suite execution for documentation-only changes. No test is disabled. No corruption/fault injection or development write was performed.
- Final independent Before/Compare inspection **confirmed identical** development object metadata/modification times, row counts and InitialPersistence history. The preparation baseline also matches the earlier financial-API baseline. The final preflight, including the dbo default-schema guard, passed. This is bounded preservation evidence, not a full row-content hash or forensic certification.

Preparation diagnostics: the first inspector script-block invocation lacked PSScriptRoot; its root resolution was corrected before successful SQL inspection. Initial offline validation exposed fixture-only attempts to replay after simulated logout and a test-runner assertion-propagation mismatch; the fixture now models a later CSRF refresh and Postman's recorded-test behavior. These were tooling checks, with no HTTP/SQL writes and no production rule changes.

**Historical preparation stop point:** execution was NO-GO before verified recovery. The current technical GO is limited by the 2026-12-01 follow-up and its remaining explicit authorization/maintenance/runtime gates. A later decision does not approve production, automatically authorize global permissions, or permit backup/history deletion.

Platform references: [EF reviewed/idempotent migration scripts](https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying), [backup permissions and SQL service filesystem access](https://learn.microsoft.com/en-us/sql/relational-databases/backup-restore/create-a-full-database-backup-sql-server?view=sql-server-ver15), [VERIFYONLY limits](https://learn.microsoft.com/en-us/sql/t-sql/statements/restore-statements-verifyonly-transact-sql?view=sql-server-ver15), [Postman Collection v2.1](https://schema.postman.com/json/collection/v2.1.0/docs/index.html), [Postman execution guards](https://learning.postman.com/docs/tests-and-scripts/write-scripts/postman-sandbox-reference/pm-execution/), [Postman variable scope](https://learning.postman.com/docs/tests-and-scripts/write-scripts/postman-sandbox-reference/pm-variables/).
