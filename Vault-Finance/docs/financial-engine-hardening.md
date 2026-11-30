# Financial Engine Hardening

Historical hardening increment: the subsequent [financial REST API](financial-api.md) now maps and tests the seven routes using these contracts. References here to future/absent financial endpoints describe the completed pre-API preparation, not current implementation status. Production gates remain open.

Date: 2026-11-30. Scope: close prerequisites for implementing financial HTTP endpoints, without mapping those endpoints. This is simulated personal finance. Production is not approved.

## Scope and readiness

The complete [technical review](financial-engine-technical-review.md) was reviewed, including its evidence, risks and release gates. The pre-API work is exact monetary transport, trusted HTTP context/key/error/abuse preparation, investigation of the login failure, and a demonstrably restricted database permission profile. Permanent service identities, trusted certificates, native financial commit-loss/deadlock recovery evidence, high-volume diagnostics and production operations remain deployment gates.

**Verdict: GO for implementing the financial API using the prepared contracts and conventions.** This is not approval to expose routes, migrate development or deploy production. Actual financial endpoint authorization/CSRF/BOLA/replay/error tests are mandatory acceptance work in that implementation phase; they cannot be claimed complete before routes exist. The historical login failure now has timestamp-correlated native deadlock evidence, a controlled reproduction, a fixture-isolation correction and retained concurrent-login coverage. The complete remediation matrix is appended to the review.

Money, Account, FinancialOperation, all eight migrations, the effects view, triggers and writer procedures are unchanged. No package, credential, frontend, repair or financial endpoint is added. The SQL permission script was applied only in the existing dedicated test catalog. VaultFinanceDb is not a test target and remains at InitialPersistence.

## Exact monetary HTTP contract

API-only types live in `Contracts/Finance`; Application retains its internal decimal requests/receipts and historical v1 SQL encoding. Never bind an internal decimal financial request directly to HTTP or return its numeric amounts directly to JavaScript.

| Type | Allowed values | Use |
| --- | --- | --- |
| PositiveAmount | 0.01 through 99999999999999999999999999.99 | Income, Expense, Transfer and original magnitude in reversal receipts |
| OpeningAmount | Zero through the same maximum | Initial opening, opening correction, balances and old/new opening receipt values |

Both are immutable reference types with JSON converters that require a string token. They inspect the original decoded string before decimal conversion:

- 1–64 ASCII characters, at most 26 integer digits, no sign or leading zeros except the integer `0`.
- Optional decimal point followed by at least one digit. No whitespace, grouping, decimal commas, exponent, NaN, Infinity or Unicode digit lookalikes.
- At most two **effective** fractional digits. Insignificant trailing zeros are accepted within the length limit, matching Money: `"1.2300"` becomes `"1.23"`. A meaningful third or later digit rejects before parsing.
- Only the validated exact integer/cent representation is converted using invariant culture; no float/double or rounding step is involved.
- Numeric JSON tokens, booleans, objects, arrays and null monetary input reject. Missing required Amount rejects. Nullable response balance amounts serialize as JSON null only for uninitialized accounts.

Examples:

```json
{"amount":"25.50","currency":"DOP","reason":"Synthetic income"}
```

```json
{"amount":"0.00","currency":"USD","expectedRevision":1,"reason":"Synthetic correction"}
```

`0.010000000000000000000000000001` as a JSON number rejects because numbers are forbidden. The same content inside a string rejects because its original meaningful scale exceeds two. It cannot become 0.01 before validation. `"100000000000000000000000000.00"` rejects the supported range. `"0.00"` rejects PositiveAmount but is valid for OpeningAmount. Programmatic FromDecimal factories also reject excess precision, negatives and range violations.

Strict transport DTOs reject unknown fields, including owner, status, historical effects and timestamps. Global HTTP JSON options reject duplicate names, including names that collide under the web serializer's property matching. Application still validates currency normalization, reasons, IDs and business state; required JSON presence alone is not a replacement for these checks.

Response mappers cover opening, entry, transfer, reversal, correction and balance. Amounts are always invariant strings with exactly two fractional digits, even at the maximum; uninitialized amount is null and initialized zero is `"0.00"`. Mapping rejects inconsistent initialization/amount pairs. Stored receipts remain numeric v1 JSON: only the separate HTTP DTO changes representation. No fingerprint/receipt history is rewritten.

### TypeScript boundary

```typescript
// Transport examples only; no frontend is implemented.
type DecimalAmount = string;
type FinancialEntryInput = {
  amount: DecimalAmount;
  currency: "DOP" | "USD";
  reason?: string;
};
type AccountBalance = {
  accountId: string;
  currency: "DOP" | "USD";
  isInitialized: boolean;
  amount: DecimalAmount | null;
};
```

Keep text through form entry, JSON and response handling. Never use Number, parseFloat, unary `+`, or `toFixed` to prepare money. If local arithmetic is necessary, parse already validated strings to integer cents with BigInt and retain the currency; JSON transport remains strings. The backend remains authoritative for funds, precision and limits. Client validation is advisory.

## Prepared HTTP security and errors

No financial route is mapped. Future POST mappings must use `RequireFinancialWrite()` from FinancialHttpPreparation and stay under `/api`. The convention requires authorization, exactly one valid nonempty Guid NameIdentifier claim, and one Idempotency-Key header containing 1–128 ASCII letters/digits/hyphen/underscore. It rejects repeated/coalesced, empty, oversized or malformed keys; it never trims them. FinancialRequestContext stores only this server-derived owner and key. Future handlers obtain it from GetFinancialRequestContext, not body/query data.

The existing CsrfProtectionMiddleware still requires a valid cookie-bound X-CSRF-TOKEN on all matched unsafe `/api` calls. The convention does not grant a CSRF exemption. Authentication now precedes rate limiting so owner partitions use validated claims. Auth/account protections remain enabled. Prepared financial metadata activates 60 requests/minute per direct IP, 30/minute per owner, and at most two concurrent requests per owner, without queues. They are process-local ceilings, not production DDoS protection or measured capacity targets. Configure trusted proxies and edge budgets before deployment; arbitrary client IP headers are not trusted by production code.

FinancialHttpErrors prepares sanitized stable ProblemDetails: 400 malformed input, 404 missing/foreign resource, 409 state/version/key conflict, 422 funds/headroom rejection, 503 unavailable/unknown result, and 500 journal inconsistency. Unknown and transient results explicitly instruct reuse of the same key. No raw SQL message, payload, key, token or exception is included. Full endpoint mapping and operational alerts remain API-phase work. Probe routes in the test project execute no financial service and are absent from production.

## Cancellation and commit uncertainty

SqlFinancialJournal now applies a 30-second linked write budget across connect, command, response and retry delay, while retaining three attempts, existing native command timeouts and the original canonical key/payload. This is a cooperative cancellation budget, not a guarantee that SQL rollback/disposal completes at an exact wall-clock deadline.

- A cancellation before any possible dispatch returns TemporarilyUnavailable without consuming the key.
- A cancellation after dispatch is conservatively CommitOutcomeUnknown. A blocked test request may actually roll back, but the adapter does not infer that from a cancellation signal.
- Prior ambiguity is preserved if a later connect/backoff is cancelled. A failed connection before dispatch alone is not classified as an unknown financial commit.
- Once cancelled, there is no automatic continuation with a new key. A later identical request resolves the original durable scope through the existing replay protocol. A future HTTP client abort may prevent delivery of any response; that also requires same-key recovery.

Independent SQL cancellation tests observe the native blocked session, cancel the adapter, verify the conservative result and absence of partial records in that controlled schedule, then resolve with the same key and verify one complete outcome. They do not prove physical response loss during COMMIT. The native deadlock reproduced for login is an Identity-fixture diagnostic, not a test of the financial writer's native-deadlock retry path. Those production fault scenarios remain explicitly pending.

## Database permission profile and reproducible provisioning

`backend/scripts/sql/ApplicationRuntimePermissions.sql` is an explicit database-scoped provisioning script, not a migration or startup action. It creates no login/user/credential. It requires an exact session-selected VaultFinanceDb or VaultFinanceJournalTests, the full reviewed journal migration/roles, and the test ownership marker for the latter. It refuses unexpected application-role ownership, inheritance or explicit grants instead of silently preserving broad privilege drift. VaultFinanceDb currently lacks that financial migration and must not be provisioned by this task.

| Identity/profile | Intended permissions |
| --- | --- |
| Migration/provisioning operator | Separately approved schema/role administration; never the runtime identity. No permanent operator credential is created here. |
| VaultFinanceApplicationRuntime | SELECT/INSERT/UPDATE AspNetUsers required by Identity EF stores, including lockout/concurrency/security-stamp and hash upgrades; SELECT standard Identity relation tables; SELECT/INSERT Accounts; UPDATE only mutable account fields through immutable-column DENYs; no deletes; inherits the fixed public financial procedure grants through VaultFinanceFinancialRuntime. |
| VaultFinanceFinancialRuntime | Existing execute-only financial boundary; direct journal DML/SELECT and view SELECT remain denied, private helpers/dispatcher ungranted. |
| VaultFinanceJournalDiagnostics | Fixed read-only capture only; existing table/mutator denials retained, plus Identity-table denials so combined membership cannot introduce Identity writes. No ordinary-user inspection capability. |

One runtime connection identity is sufficient for current Identity, Account Management and controlled financial procedures; a separate writer login adds no current boundary benefit. Migration/provisioning and diagnostics must have separate identities. Ordinary AddInfrastructure no longer registers inspection services. An administrative host must explicitly call AddFinancialDiagnostics and supply DiagnosticsConnection; it never falls back to DefaultConnection. A connection key is not a guarantee of a distinct principal: operators must provision and verify that separation.

Accounts uses a table UPDATE grant with explicit DENYs on Id/UserId/Currency. This avoids SQL Server's legacy behavior where a column GRANT can override a table DENY and undermine mixed-role diagnostic isolation. Every new account column requires a permission review. Identity writes outside the current registration/login flows, user deletion, claims/role administration, MFA and recovery may require future explicitly reviewed grants; they are not silently enabled.

After an authorized operator verifies the target and approved migrations, the same session can select the intended catalog and execute the reviewed file:

```sql
-- Dedicated test target only for this increment; not a development promotion command.
USE [VaultFinanceJournalTests];
EXEC sys.sp_set_session_context
    @key=N'VaultFinance.ProvisioningTarget', @value=N'VaultFinanceJournalTests';
-- Execute the complete reviewed ApplicationRuntimePermissions.sql on this session.
```

Permanent login/user creation and membership assignment are intentionally not automated. A deployment operator must select approved service accounts, create/map them and inspect effective grants, role inheritance, ownership and server privileges. Do not put passwords or real connection strings in scripts or CLI arguments. Runtime must not be dbo, db_owner, sysadmin or a DDL/permission administrator. The script is not an instance-wide privilege-removal tool and cannot constrain sysadmin.

### What the restricted tests actually prove

Fresh WITHOUT LOGIN users are generated only in the validated dedicated database and removed using SID/catalog checks. Real independent SQL sessions use EXECUTE AS USER and verify their effective database identity, no db_owner, no database CONTROL and no CREATE TABLE. Network authentication still uses the approved local test administrator to establish those test contexts; this is not a permanent restricted-login deployment.

Identity/account HTTP tests use an EF connection interceptor to establish and verify that restricted context on every opened connection, with pooling disabled. They test register/login/me/logout and create/rename/archive. Separate restricted sessions execute all six public financial procedures and read the final balance. They are not a claim that the production financial adapter has been deployed with a real restricted network login. Direct SELECT/INSERT/UPDATE/DELETE on all five journal tables, immutable account updates, deletes, private helper calls and ordinary diagnostic execution are denied. Combined runtime/diagnostic membership still cannot write Accounts, Identity or the journal, while the read-only capture completes. No production principal or server permission was changed.

The project application role and reviewed database grants persist only in VaultFinanceJournalTests. Temporary test users do not; valid committed synthetic financial history is retained. This is provisioning state in a test database, not a new EF migration.

## Login HTTP 500: evidence, cause and correction

The original audit log/TRX retains HTTP 500 versus expected 401 but no server exception or request SPID. Focused repeats alone did not explain it. Read-only inspection of existing system_health event files found a matching dedicated-database deadlock at **2026-11-30 13:23:05.554 UTC**, inside the failing test interval (09:23:05 local).

The victim was session 57, with session 55 as its peer. Both were EF Core sessions in a `user_transaction`, READ COMMITTED, transaction count 1. The victim queried AspNetUsers by NormalizedEmail; the peer queried by NormalizedUserName. Both lock resources were PK_AspNetUsers, each with an X owner and S waiter. Only timestamps, transaction/session/lock metadata and predicate classifications were extracted; SQL bodies, values and credentials were not published. The ring buffer had no retained matching evidence; the existing event files supplied it. No event session was created or reconfigured.

The old HTTP fixtures keep their newly inserted Identity users uncommitted for the entire test and share that transaction across request scopes. Parallel fixture classes can therefore retain X locks on different new user rows while Identity validation lookups scan/lookup the PK and request S locks held by the peer. That creates a real deadlock unrelated to invalid credential business behavior. A test-only controlled reproduction creates two synthetic uncommitted users, forces a PK scan to reproduce the recorded lock cycle independently of current optimizer choices, observes the first blocked session, starts the second lookup and verifies exactly one native 1205 victim. The original query plan was not retained by this audit. Both transactions roll back and independent verification finds neither user. No real user or financial history is deleted.

AuthenticationApiTests, AccountApiTests and rollback persistence tests now share the existing nonparallel SQL protocol collection. All original assertions/cases remain. This isolates long-lived rollback fixtures and shared test DDL; it does not disable authentication concurrency. New tests use committed synthetic users and independent request connections under the restricted profile, observe simultaneous blocked SQL sessions, exercise same-user and different-user failures, confirm lockout and recovery, and require 401 rather than accepting 500. Identity/password logic has no added retry.

The historical event lacks a per-request correlation ID, so the peer test method cannot be recovered with certainty. Timestamp/database/query/transaction evidence and the controlled same-mechanism reproduction support the fixture attribution; the demonstrated fixture isolation defect is corrected. This does not promise that every future login 500 has the same cause. SafeFailureDiagnostics now captures a per-factory correlation, exception-type chains and SQL number/class/state on failure, excluding messages, formatter state, parameters, bodies and secrets.

## SQL test reproducibility

After verifying the catalog ownership marker, SqlTestDatabase acquires a session-owned exclusive database application lock for the entire test-host process. Another independent session cannot acquire the test-run resource; the regression test verifies immediate rejection. It coordinates cooperating test runners, not privileged administrators. A disconnected test-host process releases its session lock; no permanent server option is required.

`VAULTFINANCE_SQL_TESTS_MIGRATE=0` explicitly refuses pending migrations and skips Migrate. Creation=0 alone never meant read-only provisioning. The test-run lease, ownership guard, generated object/SID checks and collection isolation address different risks; none authorizes clearing shared data. Retained histories can still grow and affect query plans/capacity.

## Configuration and remaining production gates

Non-Development persistence resolution now rejects disabled SQL encryption or TrustServerCertificate=True. It changes no connection value, certificate, instance option or TLS setting. Local development/test transport remains unchanged; production requires a trusted certificate/hostname, validated encryption and the actual restricted service identity. Process liveness remains independent of persistence resolution. Unit configuration checks prove rejection/acceptance of flags, not an actual production TLS handshake.

Production also still requires host allowlists, trusted proxy configuration, shared edge protection, durable encrypted Data Protection keys and recovery, safe operator access logging, target-specific migration/backup/restore procedures, secrets management, capacity tests and financial native commit-loss/deadlock recovery evidence. There is no production approval. The diagnostic table-lock strategy, 20,000-row ceiling, quadratic checks, missing rejected payload/history evidence and lack of cryptographic tamper evidence remain documented limits. Do not expose diagnostic snapshots or raw history storage to ordinary users.

The pure evaluator now returns Incomplete for unknown/empty consistency modes; it no longer reports Healthy solely because an unsupported adapter set IsComplete=true. The real adapter's independent check remains. Synthetic evaluator fixtures explicitly simulate the supported capture contract; they do not claim to take SQL locks.

## Validation and artifacts

The final suite retains all 777 earlier cases and adds 94: two pure Application cases plus 92 API-contract/security/configuration/SQL cases. No test is disabled. Monetary tests run in the integration project because their types belong to API; Domain/Application unit tests keep their original references.

Final validation: restore succeeded with existing stable versions; build had zero warnings/errors; EF reports no pending model changes. **Both complete final runs passed 288 unit and 583 integration cases (871 total), zero failed/skipped.** Native regression tests observed exactly the intended Identity deadlock victim and controlled SQL contention; no financial commit-response-loss test was executed.

Development-time failures are not hidden: the first investigation run exposed 47 unit failures because synthetic fixtures still used their old, now unsupported mode label; fixtures were aligned with the simulated supported contract, preserving every corruption assertion. The new probe host initially attempted normal Data Protection/Event Log resources in the restricted environment; it was corrected to use test-only ephemeral keys and no Windows Event Log provider, without changing production keys or TLS. Intermediate probe runs used during diagnosis were not final complete validations. The original audit failure remains retained separately.

Ignored local evidence includes `.local/hardening-restore.log`, `hardening-investigation-1.log`, `hardening-permissions.log`, `hardening-login.log`, `hardening-native.log`, `hardening-boundary.log`, `hardening-final-1.log`, `hardening-final-2.log`, matching TRX directories under `.local/test-results/`, and sanitized historical deadlock metadata in `hardening-login-deadlock-details.json`. No raw deadlock SQL/password material was copied into tracked files.

From Vault-Finance, configure the exact dedicated SqlTestConnection securely, then run:

```powershell
dotnet restore VaultFinance.slnx
dotnet build VaultFinance.slnx --no-restore
$env:VAULTFINANCE_SQL_TESTS = '1'
$env:VAULTFINANCE_SQL_TESTS_CREATE_DATABASE = '0'
$env:VAULTFINANCE_SQL_TESTS_MIGRATE = '0'
try {
    dotnet test VaultFinance.slnx --no-build --no-restore --logger "trx;LogFilePrefix=hardening" --results-directory .local/test-results/hardening
} finally {
    $env:VAULTFINANCE_SQL_TESTS = $null
    $env:VAULTFINANCE_SQL_TESTS_CREATE_DATABASE = $null
    $env:VAULTFINANCE_SQL_TESTS_MIGRATE = $null
}
dotnet ef migrations has-pending-model-changes --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --no-build
```

Read-only before/after development checks compare EF history, object metadata/modification times and table row counts against a new hardening baseline. This is not a full row-content checksum. No migration or financial operation targets VaultFinanceDb. Final comparisons and repeat counts are recorded in the review matrix. No commit or push is performed.

Platform references: [SQL DENY precedence and its column exception](https://learn.microsoft.com/en-us/sql/t-sql/statements/deny-transact-sql?view=sql-server-ver15), [JSON duplicate-name rejection](https://learn.microsoft.com/en-us/dotnet/api/system.text.json.jsonserializeroptions.allowduplicateproperties?view=net-10.0), [ASP.NET Core rate limiting](https://learn.microsoft.com/en-us/aspnet/core/performance/rate-limit?view=aspnetcore-10.0).
