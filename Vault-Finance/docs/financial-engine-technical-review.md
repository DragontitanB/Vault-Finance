# Financial Engine Technical Review

**Follow-up, 2026-11-30:** sections 1–14 retain the original audit evidence and verdict. The [remediation matrix in section 15](#15-hardening-remediation-matrix-2026-11-30) supersedes implementation readiness: **GO only for implementing the financial API**, after the hardening and two full 871-case runs described there. Production remains unapproved.

Date: 2026-11-30, America/Santo_Domingo. Baseline: commit `05fa0ed` (`feat(finance): implement independent journal reconciliation`), clean working tree at review start. Scope: architecture, financial integrity, transactions, idempotency, security, reconciliation, tests and HTTP readiness. Vault Finance represents simulated personal-finance records, not bank funds or settlement.

## 1. Executive summary and verdict

**CONDITIONAL GO for the API implementation phase. No approval for production exposure.** The current controlled SQL boundary has substantial, independently exercised integrity safeguards. No exploitable SQL injection, ordinary-user cross-owner access path, or committed overdraft/partial transfer was demonstrated through the reviewed public writer procedures. That is a bounded review conclusion, not a proof that all possible executions are safe.

The next phase must establish lossless monetary HTTP parsing/serialization, authenticated owner construction, CSRF and abuse policies, and an explicit unknown-commit/cancellation contract before accepting financial HTTP writes. Restricted identities, certificate validation, deployment, fault-injection evidence and operations readiness are additional production gates. Existing successful tests cannot establish these absent deployment/transport boundaries.

Two diagnostic probes exposed confirmed boundary behavior: default JSON-to-decimal binding can erase meaningful excess fractional precision before Application validation, and the pure reconciliation evaluator accepts an unknown capture mode as Healthy. The latter is currently blocked by the real SQL adapter's mode check. An initial complete test run also observed an unexplained login HTTP 500; a focused retry and one complete repeat passed. All outcomes are retained below.

| Severity | Count | Interpretation |
| --- | ---: | --- |
| Critical | 0 | None demonstrated within the reviewed boundaries. |
| High | 2 | Monetary transport blocker and privileged deployment gap; conditions are explicit below. |
| Medium | 6 | Transport, failure semantics, availability, test reproducibility and API policy gaps. |
| Low | 3 | Diagnostic hardening, maintainability and document drift. |
| Informational | 1 | Inherent diagnostic evidence limits. |

These counts include confirmed readiness gaps and accepted design risks, not twelve confirmed exploitable vulnerabilities. No code, Domain, migration, stored procedure or enduring SQL permission was corrected during this review. Only this report is a tracked change. Ignored `.local` diagnostic scripts, pure probes and test artifacts support the evidence.

## 2. Method, environment and limits

Reviewed ADR-001/002, all eight financial design/increment documents, requirements, architecture, domain model, security and README; production source; schema/view/trigger definitions; current and historical writer resources; and the test inventory and relevant assertions, fixtures, gates and failure paths. Runtime case enumeration covers all 777 cases. No code-coverage instrumentation or percentage was produced, and no claim of formal verification or exhaustive path coverage is made.

Local SDK is 10.0.404. SQL Server reports Express Edition (64-bit), version 15.0.2210.4. Microsoft's [November 2026 GDR advisory](https://support.microsoft.com/en-gb/servicing/sql/sql-server-2019/general-distribution-release/kb5132751-november-2026) identifies that exact build; a low-looking GDR version is not evidence of an obsolete CU or an unpatched vulnerability. This review did not certify the entire OS, SQL component installation, certificate inventory or production environment.

Real SQL tests ran only against the existing, project-marked `VaultFinanceJournalTests`, with creation disabled. User Secrets did not contain SqlTestConnection. The audit process reused the local connection's transport/authentication configuration, explicitly replaced its catalog with the fixed test catalog, and validated server/catalog/authentication before use. Nothing was persisted to User Secrets. The fixture independently checks the ownership marker, known schema and migration history. Eight migrations were already applied before testing; no new migration was generated or applied.

The existing suite creates synthetic owned rows and temporary test principals/gate/fault triggers, then removes only objects whose generated identity/marker matches. Committed append-only test history is retained. No new corruption was inserted by audit probes; invalid audit inputs were represented only in memory. No development data, baseline trigger, writer procedure or database setting was modified. No native deadlock, connection kill, TLS interception or destructive fault injection was performed.

Read-only catalog inspection found all 12 current procedures equivalent to their latest frozen resource bodies. Comparison normalized only preceding comments, line endings and SQL Server's stored CREATE/CREATE OR ALTER declaration form, not statement bodies. Financial CHECKs/FKs were enabled and trusted; append-only triggers were enabled. Snapshot isolation and READ_COMMITTED_SNAPSHOT were both off. This is evidence for this instance/configuration, not for every supported configuration or plan.

## 3. Current architecture and trust boundaries

| Component | Actual responsibility | Assessment |
| --- | --- | --- |
| Domain | Money, Account, positive bounded FinancialAmount, immutable descriptors and posting metadata | No EF, Identity, HTTP, package or project dependency. Local snapshot checks deliberately do not prove durable funds or commit. |
| Application | FinancialAccountService, request/receipt/outcome contracts, narrow journal port; independent inspection evaluator and report contracts | Depends on Domain only. Shape normalization and early validation are coherent; decimal request records are internal contracts, not safe HTTP money parsers. |
| Infrastructure | Identity; EF records/mappings; parameterized SQL adapters; transaction-owning procedures, constraints, indexes, immutable view/triggers | References Application/Domain. FinancialOperation is not rehydrated through a current-state Domain factory. SQL is the authoritative financial consistency boundary. |
| API | Auth/account endpoints, server-claim owner extraction, ProblemDetails, HTTPS, antiforgery and authentication rate limits | References Application/Infrastructure for composition. No financial or diagnostic route exists. Its existing protection is not evidence for an unmapped future route. |

Project references in `backend/src/*/*.csproj` follow the intended direction. API use of Domain's AccountStatus is inward coupling, not an outward Domain dependency. No generic repository, mediator, distributed lock, queue or speculative service layer was introduced. No Clean Architecture violation was confirmed.

There is intentional rule duplication across Domain, Application and SQL because snapshots and client validation cannot replace persisted checks under locks. Historical SQL resources must remain frozen. The debt is maintaining a growing multi-command dispatcher, repeated numeric command codes, error/receipt versions and adapters together, not an architectural requirement to add more layers. See REV-10.

FinancialOwner and FinancialInspectionContext are **trusted internal inputs**, not authenticated capabilities. SQL's owner predicates prevent cross-owner combinations *for the supplied owner*. They cannot establish that this owner equals the human authenticated by HTTP. A compromised service principal or faulty owner-binding endpoint can choose another owner. Diagnostic SQL deliberately trusts an authorized operator to select an owner and is not end-user row-level security.

## 4. Findings

### REV-01 — High: ordinary decimal JSON binding loses intent before money validation

**Classification:** confirmed .NET boundary behavior; prospective financial HTTP defect if the internal DTOs are bound directly. No current financial HTTP endpoint is exploitable because none exists.

**Evidence:** [FinancialContracts](../backend/src/VaultFinance.Application/FinancialAccounts/FinancialContracts.cs), lines 17–44 and 69–91, uses decimal for requests and receipts. [FinancialAccountService.RecordEntryAsync/ValidatePositiveAmount](../backend/src/VaultFinance.Application/FinancialAccounts/FinancialAccountService.cs), lines 117–150, sees an already parsed decimal. [Money constructor](../backend/src/VaultFinance.Domain/ValueObjects/Money.cs), lines 10–19, correctly rejects excess precision that remains representable; it cannot recover digits previously rounded by a parser. [SqlFinancialJournal.ExecuteWriteAsync](../backend/src/VaultFinance.Infrastructure/Persistence/FinancialJournal/SqlFinancialJournal.cs), lines 139–144, likewise sends the parsed value to SQL, not the original HTTP lexeme.

**Reproduction:** an ignored local console probe used JsonSerializerDefaults.Web to deserialize FinancialEntryRequest, then called the real FinancialAccountService with a recording fake journal, with no SQL access:

```text
raw amount:       0.010000000000000000000000000001
parsed decimal:   0.0100000000000000000000000000
reached journal:  True
validation errors: 0
```

The control `10000000000000000000000000.001` remained representable and was rejected. This distinguishes genuine lexical precision loss from a general failure of Money validation.

**Impact/likelihood/conditions:** distinct meaningful numeric inputs can collapse to one validated intent/fingerprint if directly bound. Deliberate reproduction is reliable; ordinary clients are more likely to lose cents by using JavaScript Number at large supported magnitudes. Internal decimal receipts serialized directly as JSON numbers have the same client-side precision risk. This does not bypass SQL's balance limits or prove an overdraft.

**Recommendation/gate:** before financial HTTP writes, use transport DTOs with bounded invariant monetary strings, inspect meaningful fractional digits and magnitude before decimal conversion, and serialize amounts as strings. Reject exponent/group/locale coercion and duplicate/unknown fields under a documented policy. Keep internal decimal/SQL contracts and historical fingerprints unchanged. Add raw-body tests for excess representable and unrepresentable precision, range boundaries and JavaScript round trips. Do not fix this by rounding, widening SQL scale, or rejecting valid insignificant trailing zeros accidentally.

### REV-02 — High: restricted-role design is not the effective development deployment

**Classification:** confirmed deployment gap, not a demonstrated remote exploit or a failure of the tested roles.

**Evidence:** read-only `IS_SRVROLEMEMBER('sysadmin')` returned 1 for the configured local SQL session. Both financial and diagnostic roles had zero persistent members after test cleanup. [DependencyInjection.AddInfrastructure](../backend/src/VaultFinance.Infrastructure/DependencyInjection.cs), lines 23–38 and 94–98, uses DefaultConnection for account, financial and diagnostic adapters. [FinancialOwner](../backend/src/VaultFinance.Application/FinancialAccounts/FinancialContracts.cs), lines 5–14, checks only a nonempty Guid. [InitialFinancialWriter role DDL](../backend/src/VaultFinance.Infrastructure/Persistence/Migrations/Sql/InitialFinancialWriter.sql), lines 306–314, creates permissions but does not provision the application identity. Diagnostic grants/denials appear in [FinancialJournalInspection.sql](../backend/src/VaultFinance.Infrastructure/Persistence/Migrations/Sql/FinancialJournalInspection.sql), lines 79–97.

**Impact/likelihood/conditions:** reusing this development identity in an exposed deployment bypasses direct-DML denials and permits schema/trigger changes. Simply creating a role does not constrain a sysadmin. A SQL owner parameter cannot compensate for an untrusted HTTP owner binding. Conversely, granting the diagnostic role to the ordinary runtime identity would deny normal financial commands and is not a safe separation strategy.

**Recommendation/gate:** before deployable API acceptance, define and test the actual composition: separate migration/admin identity, non-owner runtime identity with the financial execution grants and only required Identity/Account privileges, and separate operator identity/host for diagnostics. Deny runtime DDL/permission administration. Where feasible restrict account updates to intended columns, rather than granting arbitrary owner/currency mutation. Bind FinancialOwner exclusively from validated server claims, preserving foreign/missing equivalence. Verify the whole application under the real restricted login, not only WITHOUT LOGIN probes. Current development database intentionally lacks financial schema; this review did not promote it.

### REV-03 — Medium: encrypted local SQL connection bypasses certificate validation

**Classification:** confirmed local configuration; production transport blocker if copied unchanged.

**Evidence:** safe connection-builder inspection returned only `Encrypt=True; TrustServerCertificate=True`; no connection value or credential was logged. The application passes the connection through at DependencyInjection lines 32–38. [Microsoft's SqlClient property documentation](https://learn.microsoft.com/en-us/dotnet/api/microsoft.data.sqlclient.sqlconnectionstringbuilder.trustservercertificate?view=sqlclient-dotnet-core-6.0) explains that this flag bypasses certificate-chain validation.

**Impact/likelihood/conditions:** encryption alone does not demonstrate server authentication. Risk is lower for this explicitly local loopback simulator; network deployment changes that condition. This is not evidence that TLS was disabled, nor that this audit changed it.

**Recommendation/gate:** retain the local exception explicitly for now; before production use a valid server certificate/hostname and certificate validation, verify the effective SqlClient connection, and test deployment without relaxing TLS. HTTPS TestServer cases do not negotiate real TLS and cannot certify either browser or SQL certificate trust.

### REV-04 — Medium: cancellation/ambiguous commit handling needs a transport contract and native evidence

**Classification:** confirmed adapter boundary and missing evidence; not proof of duplicated financial commits.

**Evidence:** [SqlFinancialJournal.ExecuteProtocolAsync](../backend/src/VaultFinance.Infrastructure/Persistence/FinancialJournal/SqlFinancialJournal.cs), lines 150–184 and 244–248. Three full attempts use new connection objects and the same request/key, with 50/100ms backoff. Known ambiguous SQL errors accumulate CommitOutcomeUnknown. When the token is cancelled the retry filter is disabled, and OperationCanceledException is not converted to a financial outcome. Cancellation during the backoff also escapes. The adapters do not expose a separate outcome-query port. Existing docs acknowledge native commit-response-loss/deadlock tests are absent.

**Impact/likelihood/conditions:** request abort near COMMIT can leave a durable result without an HTTP response or typed outcome. A generic 500/cancellation handler must not imply rollback, and clients must not mint a new key. Infrastructure permission/missing-procedure failures also escape rather than becoming normal business outcomes; exception middleware must sanitize them. No exactly-once response delivery is established.

**Recommendation/gate:** define request-abort versus server recovery budgets, an explicit unknown-result HTTP contract, and recovery by identical owner/type/key/payload. Bound connection/open/command/backoff/recovery together; current 15-second command timeouts are not an end-to-end SLA. Preserve diagnostic logging without payloads/secrets. Before production execute the native fault plan in section 9, including ambiguous success followed by failed recovery. Never retry individual INSERTs or use a new key to resolve uncertainty.

### REV-05 — Medium: coherent reconciliation imposes database-wide write blocking and bounded coverage

**Classification:** confirmed, documented availability/scalability tradeoff; no incoherent SQL capture was demonstrated.

**Evidence:** [CaptureFinancialJournalInspection](../backend/src/VaultFinance.Infrastructure/Persistence/Migrations/Sql/FinancialJournalInspection.sql), lines 14–35 and 47–70, retains six table S locks, counts the scope after acquiring all locks, rejects only when `rows > MaximumRows`, invokes the usual reader for every owned account and commits before its completion marker. [SqlJournalInspectionReader](../backend/src/VaultFinance.Infrastructure/Persistence/FinancialJournal/SqlJournalInspectionReader.cs), lines 18–55, enforces mode/count/completion with a 20-second command timeout. [JournalIntegrityEvaluator](../backend/src/VaultFinance.Application/FinancialInspection/JournalIntegrityEvaluator.cs), lines 150–210, performs repeated scans per effect/account/batch. Findings truncate only with Incomplete, lines 59–75.

**Impact/likelihood/conditions:** one operator can delay writers of unrelated owners; an oversized owner still acquires locks and performs counts before rejection. Twenty thousand rows is total metadata/effects/balances, not 20,000 monetary operations. Byte size, query cost and CPU work are not bounded merely by row count, and evaluation has worst-case quadratic scans. As histories grow, reports can become unavailable rather than unhealthy. A slow consumer can extend lock duration. Native timeout/deadlock produces execution failure, not a corruption finding.

**Boundary assessment:** SQL accepts exactly 20,000 counted rows and rejects 20,001; the adapter similarly permits a per-set count of exactly 20,000 and requires the total count to agree. Existing SQL tests at [FinancialInspectionSqlServerTests](../backend/tests/VaultFinance.IntegrationTests/Persistence/FinancialInspectionSqlServerTests.cs), lines 145–152, demonstrate rejection using MaximumRows=1, not actual 19,999/20,000/20,001 captures. The exact large boundaries, resource usage and slow-stream failure are not empirically certified by the 777 cases.

**Recommendation/gate:** keep diagnostics operator-only, serialize/budget operator runs and monitor blocking; document the capacity ceiling. Add exact-boundary and payload-size tests in an authorized isolated environment. Index the pure evaluation lookups and propagate a CPU budget before enlarging capacity. Any future chunking needs a coherent snapshot/checkpoint design; do not compare independent pages or silently turn Incomplete into Healthy. No automatic snapshot option change is recommended.

### REV-06 — Medium: a complete run observed an unresolved login HTTP 500

**Classification:** confirmed intermittent test failure, root cause undetermined.

**Evidence:** [AuthenticationApiTests.Login_FailuresCauseTemporaryLockoutAndSuccessfulLoginResumesAfterExpiry](../backend/tests/VaultFinance.IntegrationTests/Authentication/AuthenticationApiTests.cs), lines 145–171. The first full audit run failed at line 155: expected Unauthorized, actual InternalServerError during a failed-login iteration. It passed alone and during one subsequent complete run. Initial TRX output retains the assertion/stack, but not an underlying exception identifying the cause. The detailed repeated run did not reproduce the error.

**Impact/likelihood/conditions:** the failure violates the expected authentication contract and reduces confidence in reproducibility; one failure in this review is not an estimated failure probability. It could be test isolation, transient infrastructure or application behavior. A deadlock, Identity bug or exploitable login flaw has **not** been established.

**Recommendation/gate:** before API acceptance, investigate with per-test correlation and captured sanitized server exception/SQL error diagnostics on failure; exercise the relevant parallel HTTP fixture schedule. Do not add blind retries or change expected 401 to accept 500. Keep the initial failing evidence even when later runs pass.

### REV-07 — Medium: financial HTTP authorization/error/abuse policy remains unspecified in code

**Classification:** planned-boundary gap, not an anonymous route vulnerability in the current app.

**Evidence:** [Program](../backend/src/VaultFinance.Api/Program.cs), lines 32–40, maps only authentication and account routes. [AuthenticationRateLimits](../backend/src/VaultFinance.Api/Security/AuthenticationRateLimits.cs), lines 9–18 and 35–45, defines only per-IP login/register policies before authentication. [AccountEndpoints](../backend/src/VaultFinance.Api/Endpoints/AccountEndpoints.cs), lines 11–37 and 80–91, provides a good server-claim/404/error pattern but no FinancialFailure mapping. [CsrfProtectionMiddleware](../backend/src/VaultFinance.Api/Security/CsrfProtectionMiddleware.cs), lines 12–55, protects matched unsafe `/api` methods; authorization still requires endpoint metadata. No fallback require-auth policy is configured. AllowedHosts is `*` in appsettings.json, and no trusted forwarded-header deployment setup appears in Program.

**Impact/likelihood/conditions:** a future route mapped without RequireAuthorization, outside `/api`, directly to internal DTOs or without financial rate limits would bypass assumed boundary protections. A proxy deployment could aggregate all IP budgets or misinterpret HTTPS. Arbitrary X-Forwarded headers are not currently trusted, which is safer than trusting them indiscriminately. Process-local limits are not multi-instance abuse protection. Persistent business rejection/audit rows make unique-key floods a storage concern as well as lock load.

**Recommendation/gate:** implement and test the section 10 contract with authenticated owner and no mass assignment, mandatory CSRF/key validation, per-owner and IP/concurrency budgets, sanitized typed ProblemDetails and explicit retry behavior. If a user-keyed limiter is added, place it after authentication or otherwise ensure a validated identity is available. Configure trusted proxies/host allowlists and durable protected Data Protection keys before their deployment is used. Do not expose reconciliation, raw snapshots, fingerprints or SQL administration to ordinary users.

### REV-08 — Medium: SQL test exclusivity and retained-data lifecycle are process-local

**Classification:** confirmed fixture limitation; no cross-process collision was deliberately induced.

**Evidence:** [SqlTestDatabase](../backend/tests/VaultFinance.IntegrationTests/Persistence/SqlTestDatabase.cs), lines 13–15, 65–69 and 129–137, uses one fixed catalog, a process-local SemaphoreSlim and automatic application of known pending test migrations. [FinancialSqlProtocolCollection](../backend/tests/VaultFinance.IntegrationTests/Persistence/FinancialSqlProtocolCollection.cs), lines 3–8, serializes its financial classes within one runner. [AuthenticationApiFactory](../backend/tests/VaultFinance.IntegrationTests/Authentication/AuthenticationApiFactory.cs), lines 16–35, shares each test's connection/rollback transaction across request scopes. Temporary DDL lives on shared table metadata. Creation=0 disables creation, not pending migration application.

**Impact/likelihood/conditions:** two independent test runners or CI jobs can contend over migration/trigger metadata or global inspection locks despite distinct synthetic owners. Retained valid and administrative-probe histories also accumulate and affect future plan/capacity behavior. This does not establish the cause of REV-06. Current ownership checks are meaningful protection against accidental development targeting, not cross-process scheduling.

**Recommendation/gate:** coordinate the whole SQL suite with a CI resource lease or database-scoped test-run lease, or separately authorize isolated test catalogs. Keep history retention explicit; do not add automatic shared cleanup. Add an audit mode that refuses pending migrations rather than assuming a creation flag makes the fixture read-only. Current audit verified all eight migrations first, so fixture migration calls were no-ops.

### REV-09 — Low: pure evaluator does not validate the capture consistency mode

**Classification:** confirmed in-memory false Healthy case, currently guarded by the real adapter.

**Evidence/reproduction:** [JournalIntegrityEvaluator.Evaluate](../backend/src/VaultFinance.Application/FinancialInspection/JournalIntegrityEvaluator.cs), lines 10–19, checks completion/IDs/UTC/owner rows but not ConsistencyMode. Replacing only a valid synthetic snapshot's mode with an empty string or `unsupported-audit-probe` returned Healthy. [SqlJournalInspectionReader](../backend/src/VaultFinance.Infrastructure/Persistence/FinancialJournal/SqlJournalInspectionReader.cs), line 24, rejects non-`shared-table-locks-v1`, preventing that state on today's SQL path. FinancialInspectionService trusts its reader contract.

**Impact/likelihood/conditions:** an alternate adapter, imported snapshot or incorrectly composed diagnostic host could label unsupported provenance Healthy. No real SQL incoherence was demonstrated.

**Recommendation/gate:** validate recognized consistency provenance at the evaluator/service boundary and return Incomplete for unsupported modes; test empty/unknown modes. Keep the adapter check. This is hardening before alternate readers, not a reason to weaken SQL capture.

### REV-10 — Low: dispatcher/contract maintenance and test-oracle coupling need discipline

**Classification:** confirmed maintainability debt, not a demonstrated accounting defect.

**Evidence:** the current [ExecuteFinancialWrite](../backend/src/VaultFinance.Infrastructure/Persistence/Migrations/Sql/FinancialOpeningCorrectionWriter.sql), lines 46–405, combines six command shapes, receipts and outcomes; earlier resources contain frozen predecessors. FinancialAccountService repeats opening/correction validation, lines 9–31 and 77–106, and financial outcome records allow mutually incompatible nullable fields by construction. Some tests named independent read the same effects view: [FinancialTransferSqlServerTests](../backend/tests/VaultFinance.IntegrationTests/Persistence/FinancialTransferSqlServerTests.cs), line 279, and [FinancialReversalSqlServerTests](../backend/tests/VaultFinance.IntegrationTests/Persistence/FinancialReversalSqlServerTests.cs), line 259. Independent SQL sessions are not automatically independent algorithms. The later correction canonical-row oracle and reconciliation evaluator improve this significantly.

**Impact/likelihood/conditions:** adding commands/versions can drift command numbers, receipt decoders, business failure maps and equivalent assertions together. Unit stubs demonstrate orchestration but cannot prove SQL semantics. Exact row counts are useful atomicity checks but can be brittle if treated as the only business oracle.

**Recommendation:** keep historical resources frozen; use shared golden v1 fingerprint/receipt vectors, explicit command mapping checks and independent canonical monetary assertions. Preserve intentionally different production/reconciliation arithmetic implementations. Refactor current helpers only in a future reviewed increment; do not introduce generic repositories, mediator layers or a generalized financial workflow engine to address this debt.

### REV-11 — Low: current-status statements have drifted across design documents

**Classification:** confirmed document inconsistency, not a blocking contradiction in the financial representation.

**Evidence:** [ADR-002](decisions/ADR-002-financial-operation-journal.md), lines 5, 48 and 60, still says Reversal/correction are deferred/absent, while their implementations and current engine status are present. [Financial journal persistence](financial-journal-persistence.md), line 7, says seven migrations despite the inspection addition and eight actual history rows. Some older increment documents clearly label historical scope; other current-sounding statements do not.

**Impact/likelihood/conditions:** a future endpoint implementer can mistake historical exclusions for current restrictions or overlook a migration/permission dependency. Approved rules on archived zero cancellation and final-only correction balances agree with the actual latest writer; no representation-breaking contradiction was found.

**Recommendation:** in a later documentation change distinguish accepted enduring decisions, dated increment evidence and one current implementation matrix. Preserve ADR decision history, but annotate obsolete implementation-status claims. This audit intentionally changes none of those documents.

### REV-12 — Informational: Healthy does not certify facts the retained journal cannot prove

**Classification:** inherent, documented evidence limits.

**Evidence:** [JournalIntegrityEvaluator.Outcomes](../backend/src/VaultFinance.Application/FinancialInspection/JournalIntegrityEvaluator.Outcomes.cs), lines 38–46, cannot reconstruct a rejected request's missing payload. Account has no archive timestamp/history, and the captured data has no external statement or tamper-proof checkpoint. Unknown receipt/fingerprint/result versions correctly mark Incomplete, lines 30–44. Historical v1 receipts are compared to their original immutable facts, not the current revision/balance.

**Impact/likelihood/conditions:** a mutually consistent administrator rewrite, incorrect human intent, missing past archive-state evidence or wrong historical business rejection can evade semantic inspection. Recomputing the same missing facts from a view would not repair that limitation. Current timezone-rule recalculation can also require review if future rule-data changes reinterpret legitimate historical calendar facts; no such false positive was reproduced here.

**Recommendation:** retain explicit scope/coverage in reports and operator guidance. Add historical state evidence or externally anchored tamper/statement comparison only if requirements justify it. Do not market this as bank reconciliation, fraud proof, complete forensic integrity, or automatic repair.

## 5. Financial-integrity assessment

| Area | Reviewed mechanism and evidence | Boundary/remaining assurance |
| --- | --- | --- |
| Monetary precision | FinancialAmount max is exactly decimal(28,2), 26 integer digits plus two decimals. Money rejects effective scale >2. SQL takes wide amount text and verifies exact round trip before narrowing; current writer lines 65–96. | Correct for already represented inputs. HTTP lexical loss is REV-01. Generic Money's wider signed range must not be stored in that column. |
| Aggregate/intermediate overflow | ReadLockedFinancialBalance in InitialFinancialWriter.sql, lines 84–92, sums decimal(38,2), bounds it, then narrows. Current writer lines 244–268 uses bounded decimal(28,2) operands and widened intermediates. Correction subtraction/addition produces precision 29 then 30 at scale 2 before assignment to a sufficiently wide temporary. | No unchecked addition of two decimal(38,2) sums was found. SQL aggregate overflow fails closed; BigInteger reconstruction avoids CLR aggregate overflow. Unbounded history capacity remains an availability issue. |
| Opening/zero | Root revision exists even for zero, with no zero monetary operation. Existing root rejects duplicate initialization. | Zero and uninitialized remain distinguishable; no invented Balance column. |
| Income/Expense | Fresh balances under retained account anchors; exact source sufficiency/headroom; final reread; durable rejected outcome/audit only. | No committed-negative path found through compliant writes. A schema administrator inserting arbitrary rows is outside the writer boundary. |
| Transfer | One canonical row, two derived opposite effects; both owned initialized Active same-currency accounts; exact source/destination final bounds and conservation. | No independent writable legs or cross-owner/FX path. Per-account max is not a cap on combined pair wealth. |
| Reversal | Original fetched with owner predicate, eligible kinds only, effects derived from persisted original, account locks before uniqueness check, unique original-reference index. | At most one full inverse; ordinary Opening/Reversal targets reject. Exact archived compensation allowed only within bounds. |
| Corrections | Current immutable chain read under anchor, expected revision checked, unchanged amount rejects, optional compensation/replacement/version/outcome/audit commit together. | Validates final batch, not negative internal prefix. Positive replacement needs Active; exact positive-to-zero cancellation is allowed on Archived. Zero-to-zero follows unchanged rejection, not a fake movement. |
| Historical preservation | NO ACTION financial FKs, after-save EF guards, SQL append-only triggers and restricted execution role. | Not tamper evidence against DDL/admin privileges; role presence alone is insufficient (REV-02). |
| Dates/clock | Trusted SQL UTC timestamp and Santo Domingo effective date, no user date fields; per-account regression check before successful ordinary/correction posting. | Clock regression can intentionally make writes unavailable; timezone/clock deployment and historical interpretation remain operational responsibilities. |

SQL structural enforcement in [FinancialJournalConfiguration](../backend/src/VaultFinance.Infrastructure/Persistence/FinancialJournal/FinancialJournalConfiguration.cs), lines 29–199, includes explicit null/shape CHECK branches, same-owner/currency typed FKs, original-reference uniqueness, predecessor revision links, binary key collation and outcome/audit uniqueness. It does **not** alone guarantee funds, Active status, required cross-row membership or human authorization. Complete atomic writes and final-balance checks come from the protocol. [FinancialJournalPersistence.Sql](../backend/src/VaultFinance.Infrastructure/Persistence/Migrations/FinancialJournalPersistence.Sql.cs), lines 16–55, supplies the immutable triggers and effects projection. EF guards do not constrain raw administrative SQL; the SQL role/triggers are separate defenses.

## 6. Transactions, concurrency and idempotency

The authoritative writer is the latest ExecuteFinancialWrite, not the earliest resource with that name. It uses READ COMMITTED, XACT_ABORT ON, a transaction-owned owner/command/key application lock, a 5-second native lock timeout, and account U/HOLDLOCK anchors held through commit/rollback. The latest [AcquireFinancialAccountLocks](../backend/src/VaultFinance.Infrastructure/Persistence/Migrations/Sql/FinancialTransferWriter.sql), lines 12–32, sorts a private identifier set in SQL uniqueidentifier order and completes separate forced singleton PK seeks. It does not rely on sorting Account query output. Missing/foreign rows can take key-range resources; FK/index reads, escalation and administrative access still permit deadlocks.

Archive uses the actual owner-scoped EF UPDATE, [EfAccountStore](../backend/src/VaultFinance.Infrastructure/Persistence/EfAccountStore.cs), lines 41–48. Its conflicting write lock serializes with financial anchors. Conditional SQL rename protects against an intervening archive; active simultaneous renames remain last-write-wins by current policy. No user reactivation path was found.

ReadLockedFinancialBalance takes its protection from callers; public derived reads acquire the same U anchor and therefore also serialize same-account reads. The inspector's stronger six-table freeze protects its comparator calls. RCSI was not enabled locally, so code-level compatibility reasoning is not empirical evidence for a row-versioning-enabled deployment. U anchors and fresh later statements are the intended protection there; test the chosen production settings explicitly.

Independent pairs can wait on shared journal indexes; [FinancialTransferSqlServerTests.Concurrency](../backend/tests/VaultFinance.IntegrationTests/Persistence/FinancialTransferSqlServerTests.Concurrency.cs), lines 175–200, explicitly acknowledges this. Correct isolated effects are verified; independent physical progress, high throughput and deadlock freedom are not.

Idempotency scope is `(owner, server-selected command, case-sensitive ASCII key)`, independent of account ID. The key grammar is 1–128 letters/digits/hyphen/underscore with no trimming. SQL validates wide Unicode characters before varchar narrowing. Fingerprints are SHA-256 of versioned UTF-16LE canonical intent with lowercase Guid D forms, exact two-decimal amounts, semantic source/destination positions, normalized currency and length-prefixed reason; correction includes expected revision and reversal includes original ID. Generated IDs, current funds and clock are excluded.

Replay is resolved before mutable account/version/funds reevaluation, but after trusted context/input validation. Identical stored success or business rejection is stable. Changed valid payload conflicts without replacing history. The unique key and request lock protect lookup/insert, not an unprotected check-then-insert. Rejections retain only result/audit, and intentional reevaluation needs a new key. For an unknown commit, that new-key rule does **not** apply: first resolve the old key. Stored receipts report historical facts, not mutable balances. No v1 canonical collision from delimiter ambiguity was found; cryptographic collisions are not assumed impossible, but no practical collision weakness was demonstrated. New encodings need explicit version compatibility, not silent replacement of v1.

## 7. Security assessment

Existing account routes require authorization, derive a nonempty Guid from NameIdentifier and scope reads/updates by owner and ID. Foreign and missing resources return the same 404. Financial SQL similarly filters accounts/originals by supplied owner and does not reveal foreign archive/currency state before resolving missing participants. This protects resources only if the owner context is authentic. Future financial transport must never bind FinancialOwner, Validated* records, Domain entities, owner, kind, effects or recording dates from input.

Identity owns hashing/normalization and sign-in. Authentication cookie is HttpOnly/Secure/SameSite Lax with a 30-minute sliding lifetime and `__Host-` name; antiforgery cookie is HttpOnly/Secure/SameSite Strict. A cookie-bound request token is obtained from an anonymous noncached bootstrap, validated on matched unsafe `/api` methods including register/login/logout, and refreshed after identity changes. Login failures use one generic response and an unknown-user password verification path. Direct-IP login/register budgets and short Identity lockout are meaningful but not distributed credential-attack protection. Duplicate-email registration intentionally discloses existence; it is not a new enumeration discovery. Browser logout does not globally revoke copied cookies, as security.md already states.

No permissive CORS policy, JWT response, financial entity serialization, runtime dynamic SQL, sensitive EF logging, or SQL interpolation of user input was found in the reviewed entry points. ADO SqlCommand uses fixed stored-procedure names and typed parameters; EF account updates are parameterized and column-specific. Dynamic DDL in migrations and generated test gates is not client-controlled runtime SQL. Private writer/helper procedures remain ungranted, and diagnostic explicit DENYs prevail even in tested dual-role membership through fixed ownership chains.

Production still needs restricted runtime provisioning, validated SQL certificates, approved host/proxy configuration, durable encrypted Data Protection keys, appropriate edge protection, secrets management and operational access logging. No real credential was copied into the report, a tracked file or command argument. The review did not run an entire-git-history secret scanner or a broad penetration test. NuGet advisory results below are not a complete infrastructure vulnerability assessment.

## 8. Reconciliation assurance and test quality

Canonical reconstruction is independent of the view: the pure evaluator interprets each kind/reference and sums integer cents, then compares both projected effects and unchanged usual-reader results. It shares Domain bounds and receipt contract types, which is appropriate contract reuse; it does not call the writer's arithmetic. A view error can therefore be detected even when the ordinary balance reader shares that view. A defect in shared business requirements cannot be detected merely by implementing them twice.

Capture acquires all six retained S table locks before exporting payload, counts only after that freeze, and compares all result sets from the same retained state. Early lock-acquisition counts are discarded. A marker emitted after COMMIT, expected totals and end-of-stream are mandatory. NOLOCK, dirty reads, unsafe independent query snapshots or global database-option changes were not found. XACT_ABORT OFF is confined to this read-only diagnostic procedure to capture known validator rejections; writer settings remain ON. Scope filtering and cross-owner rejection prevent mixed-owner output, not access by an unauthorized privileged SQL operator.

Complete batch deltas prevent the valid correction prefix from being called corrupt. Historical v1 receipts and persisted rejections are handled without requiring nonexistent monetary operations. Unsupported versions or truncation are Incomplete; read/permission/cancellation/timeout errors are ExecutionFailed. Real adapter failure paths do not return Healthy with partial data. REV-09 is an additional boundary-hardening case, not evidence that this adapter currently returns partial captures as Healthy.

The 777-case inventory groups as follows:

| Area | Cases |
| --- | ---: |
| Money/Account/financial Domain primitives | 126 unit |
| Financial Application cases | 102 unit |
| Inspection service/evaluator | 58 unit |
| Health/authentication/account HTTP and authorization | 91 integration |
| Mapping/configuration/general SQL persistence | 85 integration |
| Opening/Income-Expense/Transfer/Reversal/correction SQL writers | 292 integration |
| SQL inspection | 23 integration |
| Total | 777 |

The count is not a coverage percentage. Many cases are theory expansions, not independent test designs. Unit service fakes test input normalization, dispatch and trusted-context forwarding; they cannot prove SQL ownership/locking. Rollback-shared HTTP fixtures test browser contracts, not independent financial commits. Native writer tests do use separate SQL sessions, held locks/applock gates and DMV observation of distinct blocked SPIDs before release. Task.WhenAll joins are not the only synchronization. The 25ms poll is bounded observation of actual contention, not a delay asserted to prove concurrency.

Temporary triggers are scoped to generated owners and validated by object ID/definition marker before removal; temporary users are checked by SID/catalog. The nonparallel financial collection handles same-runner metadata conflicts. It does not address another runner (REV-08). Fault triggers demonstrate pre-commit all-or-nothing rollback, not lost-commit-response recovery. Some view-based test helpers are weaker than their names suggest (REV-10). New corruption fixtures avoid weakening SQL checks, but demonstrate evaluator behavior in memory, not acceptance of impossible SQL states. Native deadlocks, commit transport failures, real 20,000-row edges, slow streaming, prolonged scale/load and RCSI deployment remain gaps.

## 9. Future native fault and reliability test strategy

This is a proposed strategy only. It requires a separately authorized disposable, unmistakably marked SQL environment or coordinated dedicated run; do not run adversarial faults against VaultFinanceDb or shared sessions.

1. **Real deadlock victim:** create independent controlled sessions and observe a writer paused while holding its account anchor and waiting on a test-owned audit resource. A high-priority test blocker holding that audit resource then requests the account anchor, creating an observable native lock cycle. Confirm the financial attempt receives native 1205, capture the filtered deadlock graph, release the blocker and verify the adapter's whole-request retry commits exactly once. This artificial administrator ordering proves recovery from a real victim; it does not prove ordinary compliant writers create that exact cycle. Do not infer native deadlock handling from 51080 fault triggers or ordinary lock timeouts.
2. **Before-commit loss:** sever only a verified test session while its transaction is gated before COMMIT. Confirm rollback from another connection and same-key retry producing one final outcome/audit. Verify DB ID, session/program marker and synthetic owner before any session fault.
3. **After-commit response loss:** in an isolated instrumented copy of the procedure, gate between COMMIT and result delivery; independently confirm the durable outcome, then lose the client connection. Same-key recovery must return that receipt without new effects. An audit trigger before COMMIT cannot prove this case. Genuine ambiguous-COMMIT tests should use a controlled transport fault and independently observed transaction completion; never disable TLS to inject it.
4. **Exhausted recovery/cancellation:** make all bounded recovery attempts unavailable after a potentially committed attempt, verify CommitOutcomeUnknown and no rollback claim, then restore availability and recover with the same key. Test cancellation at connect, lock wait, command execution, backoff and response consumption. Also test native constraint/audit failures after staged components and the exact historical receipt returned after later activity.
5. **Plan/scale matrix:** exercise hot account, opposite transfers, independent pairs, diagnostics and archive under the actual intended isolation/settings, rising retained histories and realistic index plans. Measure waits, retries, execution/lock duration and resource use. Schedule explicit 19,999/20,000/20,001 capture boundaries and streamed-result interruption. No performance budget has been measured in this audit.

## 10. Proposed financial HTTP contract — design only

All routes below are proposed, not implemented. Require cookie authentication, a valid server Guid claim, CSRF on mutations, strict DTO/member/query validation and bounded bodies/headers. Never expose diagnostics to an ordinary user route. All writes require exactly one Idempotency-Key header; reject empty/repeated/comma-coalesced/oversized/invalid keys before invoking Application. Preserve the existing key grammar; do not silently accept arbitrary UUID/header syntax and normalize it differently. The client retains one key per intent through timeouts/reconnects, not one key per network attempt. Scope and canonical payload remain selected by the server command.

| Proposed route | Request/response design |
| --- | --- |
| POST `/api/v1/accounts/{id}/opening` | amount string, currency, reason; path supplies account, claims supply owner. |
| POST `/api/v1/accounts/{id}/income` | positive amount string, currency, optional reason. |
| POST `/api/v1/accounts/{id}/expenses` | same entry shape, fixed Expense command. |
| POST `/api/v1/transfers` | distinct source/destination IDs, positive amount string, currency, optional reason; no owner or separate legs. |
| POST `/api/v1/financial-operations/{id}/reversals` | reason only; persisted original supplies all effects. |
| POST `/api/v1/accounts/{id}/opening-corrections` | nonnegative amount string, currency, expectedRevision, reason; no historical amount/original ID. |
| GET `/api/v1/accounts/{id}/balance` | initialized flag and exact amount string or null, currency; no implicit zero for uninitialized. |
| GET `/api/v1/accounts/{id}/financial-history` | bounded per-account history of complete batches, described below; new read case required. |

Prefer a bounded canonical display such as `"25.50"`; normalize accepted insignificant trailing zeros only after proving the original has no meaningful scale beyond cents. An example maximum is `"99999999999999999999999999.99"`. TypeScript should retain monetary strings or explicit integer-cent BigInt internally; never use Number to round-trip the supported range. The [ECMAScript Number safe-integer limit](https://tc39.es/ecma262/multipage/numbers-and-dates.html#sec-number.max_safe_integer) is far below the maximum journal cent coefficient. Do not change historical stored numeric JSON receipts; map their exact decimal values into a versioned HTTP response DTO with string amounts.

| Result | Proposed HTTP behavior |
| --- | --- |
| Posted or identical successful replay | 200 with the same immutable receipt. A consistent 200 avoids needing an unimplemented replay/new indicator. Use 201/Location only after a real queryable resource contract exists. |
| Malformed JSON, amount/key/ID shape, unknown/duplicate fields or query inputs | 400 typed validation ProblemDetails, no financial reservation. |
| Missing/foreign account or original | 404 identical resource-not-found ProblemDetails; an existing persisted rejected outcome still replays the same response. |
| Unauthenticated / missing CSRF | Existing 401 challenge / 400 invalid_csrf_token respectively; preserve current ordering. |
| Key payload conflict, archived/uninitialized/already initialized state, obsolete revision, unchanged opening, already reversed/nonreversible target | 409 with a stable domain code, no SQL detail. |
| Insufficient funds or prospective balance limit | 422 with stable business code and persisted-rejection semantics. Deliberate reevaluation needs a new key; first resolve any unknown prior attempt. |
| Rate/concurrency limit | 429, bounded Retry-After where meaningful; no business key reservation unless the writer was actually called. |
| Transient unavailable / unresolved commit | 503 with distinct stable codes; unknown explicitly means retry the identical key/payload, not that the operation failed. No fabricated rollback assertion. |
| Existing journal inconsistency / unexpected infrastructure failure | Sanitized 500 with correlation reference and operator alert; do not leak facts/SQL messages or treat corruption as an ordinary funds rejection. |

For history use a bounded keyset over complete per-account batch sequence and deterministic within-batch ordering, with an opaque scope/filter/version-bound cursor and a documented page-size ceiling. Return compensation and replacement together; do not offer intermediate BalanceAfter component cutoffs. Account anchors order commits for one account, but identity Sequence is not a global commit watermark: an owner-wide or cross-account feed can miss a late commit below its cursor. Such a feed needs a separately designed coherent snapshot/materialized result or commit-order boundary, not merely `Sequence <= MAX(Sequence)`. No historical read port or cursor integrity mechanism currently exists.

Use existing ProblemDetails consistently with stable string codes, trace/correlation ID and no sensitive fields. Before accepting a financial route, add actual authenticated HTTP tests for anonymous/foreign IDs in every participant position, claims-only owner binding, unknown fields, exact monetary JSON, header multiplicity, identity-bound CSRF, rate limits, stable success/rejection replay and unknown-result recovery. Passing service/SQL tests is not a substitute.

## 11. Verified guarantees, accepted MVP risks and gates

**Supported by source plus executed tests:** exact bounded SQL amount round trips; no zero monetary Opening; owner/currency references; global account-anchor ordering; concurrent overspending prevention for tested schedules; one canonical conserved Transfer; immutable original with at-most-one full inverse; final-only correction bounds and revision chains; same-key replay/conflict/stable rejection; staged pre-commit rollback including audit; runtime role direct-history denial under non-owner test users; coherent inspection against actual blocked writer sessions; independent exact reconstruction; nonhealthy incomplete/error reports; no persistent inspection writes for tested valid scopes; no pending EF model change.

**Not demonstrated:** absence of all races/deadlocks; native victim and physical commit-loss recovery; production principal/HTTP owner binding; production certificate trust; cross-process fixture exclusivity; large-history performance; exact real capture limits; alternate SQL isolation/deployment settings; arbitrary tampering or actual historical archive state; real-bank reconciliation. Some are missing deployment features rather than defective existing algorithms.

Acceptable for a consciously local, operator-run MVP: full double entry/credit/FX/partial reversals deferred; hot-account serialization; bounded aggregate reads; occasional explicit unavailable results; coarse short diagnostic freeze with operator scheduling; lifetime immutable synthetic histories/keys; documented missing forensic evidence; local privileged migration/test administration and certificate-trust exception **only while kept local and separate from an exposed runtime**. Acceptance is a recommendation to record, not invented user approval for a production exception.

| Gate | Must be resolved before accepting financial API writes | Additional production requirement |
| --- | --- | --- |
| Exact transport | REV-01 raw-lexeme parsing and string receipt/balance DTOs; historical v1 compatibility | Client/server round-trip compatibility suite and deployment schema versioning |
| Authorization/security | Claims-only owner, RequireAuthorization, CSRF and scoped foreign-ID behavior; no diagnostic user API | Real restricted runtime/diagnostic/migration identities; no sysadmin runtime; audited operator policy |
| Delivery/errors | Mandatory scoped key, stable ProblemDetails and cancellation/unknown-result policy | REV-04 native fault evidence, recovery observability and incident runbook |
| Abuse/hosting | Financial request and concurrency budgets and bounded inputs | Trusted proxy/host config, shared edge protection, validated SQL/browser TLS and durable protected Data Protection keys |
| Validation quality | Diagnose REV-06 or establish an evidence-backed isolation/root cause; preserve initial failure | Cross-process CI resource coordination, repeatable restricted-login acceptance and capacity tests |
| Deployment/operations | Test only against dedicated marked target; no implicit development promotion | Reviewed migration/backup/restore procedure, rollback/forward-fix policy, alerts, retention/capacity and secret/key recovery |

Backups/restore drills and physical storage failure/durability configuration were not audited, so SQL transaction semantics alone are not a disaster-recovery certification. Do not migrate VaultFinanceDb as part of closing this report.

## 12. Prioritized remediation plan

| Priority | Proposed increment | Verifiable exit |
| --- | --- | --- |
| P0 | Design/fix the monetary HTTP boundary and pin request/receipt/header/error contracts | Raw-body precision probes reject meaningful excess digits; safe string round trips at maximum; existing v1 fingerprints remain unchanged. |
| P0 | Investigate the intermittent login failure with sanitized per-test server evidence | Explain the 500 with reproducible root cause or bounded evidence; validate the correction in a separately authorized implementation task. No retry-to-green masking. |
| P0 | Implement financial HTTP authorization, CSRF, strict binding, rate/concurrency limits and unknown-result handling in small endpoint increments | Real HTTP same-owner/foreign-owner/header/CSRF/replay/error tests under isolated real SQL; no ordinary diagnostic route. |
| P1 before deployment | Provision/test restricted identities and validated TLS, then review target-specific migration/hosting configuration | Whole application works with intended low privileges; diagnostics isolated; no runtime DDL; encrypted authenticated server transport; keys/proxy/hosts documented. |
| P1 before production | Add native deadlock/commit-loss fault and exhausted-recovery tests | Actual native error/commit evidence, independent counts/effects, same-key durable recovery and honest unknown state. |
| P1 | Establish one SQL-runner lease and capacity/diagnostic budgets | Parallel CI cannot mutate shared test metadata; true capture limits/slow streams/load measured without shared-data cleanup. |
| P2 | Validate inspection provenance and optimize pure lookups; add missing diagnostic boundaries | Unsupported mode is Incomplete, large scopes bounded with clear errors, independent arithmetic preserved. |
| P2 | Consolidate current-status docs and contract golden vectors | No stale implementation matrix; historical ADR/resources retained; no schema rewrite or unnecessary abstraction. |

This plan proposes future authorized increments. No correction, endpoint, new package, migration, permission change, TLS change or automatic repair was implemented in this audit.

## 13. Executed validation and development-database preservation

| Execution | Actual result |
| --- | --- |
| SDK | 10.0.404 |
| Initial restore/build in restricted network environment | Restore succeeded but reported four NU1900 vulnerability-feed warnings; build succeeded with those four warnings. |
| Forced restore with accessible NuGet, audit enabled, versions unchanged | Succeeded without warnings; subsequent build: 0 warnings, 0 errors. |
| Direct/transitive NuGet advisory listing | Command succeeded, six projects, no vulnerable packages reported by configured NuGet source. Not a guarantee of absence of undisclosed issues. |
| EF has-pending-model-changes | No changes since last migration. |
| First complete SQL-enabled run | 286/286 unit passed; 490/491 integration passed; total 776 passed, 1 failed, 0 skipped. Login lockout test returned 500 instead of 401. |
| Focused login lockout diagnostic repeat | 1 passed, no failure; no correction applied. |
| One complete detailed repeat | 286/286 unit and 491/491 integration passed; total 777 passed, 0 failed, 0 skipped. Does not erase the observed intermittent failure. |
| Additional pure audit probes | Confirmed JSON precision loss before service validation and Healthy for unsupported/empty pure snapshot mode; no SQL writes and not counted as new regression tests. |
| Live SQL modules/schema controls | 12/12 current procedure bodies match frozen resources; eight applied migrations; no disabled/untrusted financial CHECK/FK or disabled append-only trigger; no nonbaseline financial trigger remained. |
| Effective local posture | sysadmin session; zero persistent financial/diagnostic role members; Encrypt true, TrustServerCertificate true; snapshot options off. |

Artifacts are ignored, local-only: `.local/technical-review-restore.log`, `.local/technical-review-tests.log`, `.local/test-results/technical-review/*.trx`, `.local/technical-review-lockout.log`, `.local/test-results/technical-review-lockout/*.trx`, `.local/technical-review-repeat.log`, `.local/test-results/technical-review-repeat/*.trx`, `.local/technical-review-package-audit.json`, and `.local/technical-review-probes.log`. Local module/target scripts provide repeatable read-only queries without printing secrets. Logs of synthetic test traffic are still diagnostic material, not public API responses.

Validation commands, after securely configuring the exact dedicated SqlTestConnection in the current process or API User Secrets:

```powershell
dotnet restore VaultFinance.slnx
dotnet build VaultFinance.slnx --no-restore
$env:VAULTFINANCE_SQL_TESTS = '1'
$env:VAULTFINANCE_SQL_TESTS_CREATE_DATABASE = '0'
try {
    # Review pending migrations first: creation=0 does not disable the fixture's Migrate call.
    dotnet test VaultFinance.slnx --no-build --no-restore --logger "trx;LogFilePrefix=technical-review" --results-directory .local/test-results/technical-review
} finally {
    $env:VAULTFINANCE_SQL_TESTS = $null
    $env:VAULTFINANCE_SQL_TESTS_CREATE_DATABASE = $null
}
dotnet ef migrations has-pending-model-changes --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --no-build
dotnet list VaultFinance.slnx package --vulnerable --include-transitive --no-restore --format json --output-version 1
```

A new before/after baseline, separate from November 24 artifacts, queried VaultFinanceDb only for EF history, object metadata/modification times and per-table row counts. The comparison remained identical after audit tests. It still contains only `20261123172009_InitialPersistence`, with no financial migration/procedure added. This is a catalog/count comparison, not a full row-content checksum or a forensic proof against unrelated external activity. Neither audit commands nor test target registrations wrote/migrated development. No global SQL option or TLS configuration was altered. No commit or push was performed.

## 14. Primary references

Repository evidence above is authoritative for what this implementation does. External references support platform behavior, not a claim that platform guidance automatically secures the application:

- [SQL decimal result precision/scale](https://learn.microsoft.com/en-us/sql/t-sql/data-types/precision-scale-and-length-transact-sql?view=sql-server-ver15).
- [SQL Server transaction locking and row versioning](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-locking-and-row-versioning-guide?view=sql-server-ver15).
- [SQL permissions and ownership boundaries](https://learn.microsoft.com/en-us/sql/relational-databases/security/permissions-database-engine?view=sql-server-ver15).
- [EF connection resiliency and transaction commit ambiguity](https://learn.microsoft.com/en-us/ef/core/miscellaneous/connection-resiliency). This implementation uses its own ADO protocol; citing EF does not mean EF retries protect it.
- [SqlClient TrustServerCertificate](https://learn.microsoft.com/en-us/dotnet/api/microsoft.data.sqlclient.sqlconnectionstringbuilder.trustservercertificate?view=sqlclient-dotnet-core-6.0).
- [ASP.NET Core trusted proxy configuration](https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/proxy-load-balancer?view=aspnetcore-10.0).
- [ECMAScript Number.MAX_SAFE_INTEGER](https://tc39.es/ecma262/multipage/numbers-and-dates.html#sec-number.max_safe_integer).
- [SQL Server 2019 GDR build 15.0.2210.4](https://support.microsoft.com/en-gb/servicing/sql/sql-server-2019/general-distribution-release/kb5132751-november-2026).

## 15. Hardening remediation matrix, 2026-11-30

The complete [hardening implementation/evidence](financial-engine-hardening.md) distinguishes pre-API preparation from production deployment. Status does not change the original severity or erase the initial failed execution. Resolved means the demonstrated defect was corrected; Mitigated means the coding prerequisite is addressed with explicit residual deployment/acceptance work; Deferred means an acknowledged limitation outside this pre-API increment. No financial endpoint is mapped.

| Finding | Status | Evidence and justification | Remaining gate |
| --- | --- | --- | --- |
| REV-01 High: money transport precision | Resolved | API PositiveAmount/OpeningAmount inspect original string digits before parsing, reject numeric/exponent/ambiguous JSON, enforce journal bounds and serialize exact invariant strings. Forty-five monetary contract cases cover original rounding examples, min/max, zero distinction, strict DTOs and exact responses. Internal decimal/v1 SQL receipts are unchanged. | Future financial mappings must use these transport contracts; raw-body endpoint tests are API-phase acceptance work. |
| REV-02 High: effective runtime privileges | Mitigated | Reviewed database-only ApplicationRuntimePermissions.sql, no credentials/logins, explicit target/schema/ownership/drift guards. Restricted temporary contexts execute Identity/account HTTP and all six public SQL commands; direct journal DML, immutable-field updates, DDL and diagnostic access are denied. Ordinary DI no longer registers diagnostics; the administrative extension requires DiagnosticsConnection. | Actual permanent non-owner runtime/operator/migration identities and whole financial-adapter deployment require authorized provisioning; current local administration remains sysadmin. Not production approved. |
| REV-03 Medium: SQL certificate validation | Mitigated | Non-Development persistence resolution rejects disabled encryption or TrustServerCertificate=True; configuration tests cover allowed/rejected settings. Existing local SQL TLS settings/certificates were not changed. | Trusted production certificate/hostname and actual verified connection handshake. |
| REV-04 Medium: cancellation/unknown commit | Mitigated | Linked 30-second write budget, bounded attempts and explicit pre-dispatch unavailable versus post-dispatch unknown outcomes; same-key recovery remains authoritative. Independent blocked SQL cancellation tests prove no partial effects in that schedule and one result after same-key resolution. Prepared ProblemDetails distinguishes 503 unknown/unavailable. | Physical financial COMMIT-response-loss/native-deadlock recovery and production latency/alert evidence remain unexecuted. The Identity deadlock test does not certify the financial retry branch. |
| REV-05 Medium: reconciliation blocking/capacity | Deferred | Operator-only registration/permission separation limits exposure; coherent table-lock capture and explicit incomplete/error behavior remain intact. No capacity increase or unsafe paging was introduced. | Large boundaries, slow consumers, optimized evaluator/lookups and production blocking/load budgets. No ordinary diagnostic endpoint. |
| REV-06 Medium: intermittent login 500 | Resolved | Existing system_health event at 13:23:05.554 UTC matches the failing audit interval and shows two uncommitted Identity-fixture transactions deadlocking on PK_AspNetUsers. A controlled two-session reproduction yields native 1205 and rolls both synthetic users back. Long-lived rollback fixture classes now share the nonparallel SQL collection; all original cases/assertions remain. Three independent restricted-login scenarios retain actual single/same-user/different-user contention and lockout recovery. Safe failure diagnostics capture future exception types/SQL codes. Both final complete runs pass. | Historical request/SPID correlation and peer test-method name were not retained; attribution rests on event/time/query/transaction correlation and reproduced mechanism, not a recovered original exception. Future 500s still need investigation. No authentication retry or production Identity algorithm change. |
| REV-07 Medium: financial HTTP policies | Mitigated | Reusable RequireFinancialWrite prepares authorization, claims-only owner, strict Idempotency-Key, owner/IP/concurrency limits and context; existing global CSRF remains mandatory. Authentication precedes owner-based limits; duplicate JSON names reject. Thirty-one probe/error cases verify prepared behavior without financial business endpoints. | Actual route wiring, BOLA/foreign-ID and real cookie/CSRF/replay tests belong to API implementation/acceptance; hosts/proxies/shared edge protection remain production work. |
| REV-08 Medium: runner/fixture exclusivity | Mitigated | Dedicated database session application lock spans the test-host process; independent session rejection is tested. All long rollback/DDL fixtures are coordinated, while per-case native concurrency remains. VAULTFINANCE_SQL_TESTS_MIGRATE=0 refuses pending migrations and avoids Migrate calls. | Cross-host operational CI lease discipline, capacity of retained history and unexpected connection-loss handling; no shared-data purge is authorized. |
| REV-09 Low: unsupported capture provenance | Resolved | Pure evaluator now returns Incomplete/inspection.consistency_unsupported for empty/unknown modes. Two new pure cases cover it; the SQL adapter's separate guard remains. Existing synthetic fixtures simulate the supported contract explicitly. | Additional adapters must provide the same coherent provenance contract. |
| REV-10 Low: dispatcher/oracle maintenance | Deferred | SQL resources remain frozen. Current hardening adds targeted contracts/tests without a generic repository or financial workflow framework. | Golden vectors/consolidation and future dispatcher evolution, preserving independent monetary reconstruction. |
| REV-11 Low: current-status drift | Resolved | ADR-002 now has an explicit current implementation scope and marks older increment sections historical. Persistence documents eight migrations; security/README reflect implemented workflows and changed middleware/diagnostic composition. Accepted decisions are unchanged. | Keep dated increment evidence distinct from the current implementation matrix. |
| REV-12 Informational: unavailable forensic facts | Deferred | Missing rejected payloads, historical archive state, externally anchored tamper/statement evidence and simulated-finance scope remain explicit limitations. | New evidence models only if separately required; no claim of bank reconciliation or fraud proof. |

### Follow-up validation

- Restore: existing stable packages, succeeded; build: zero warnings/errors. EF reports no pending model changes. No migration is added or altered.
- Both complete final runs: **288 unit + 583 integration = 871 passed**, zero failed and zero skipped. All 777 previous cases remain; 94 are new (2 pure Application and 92 API-contract/configuration/SQL cases).
- Restricted profile: Identity/account HTTP plus all six public writer commands work in temporary database-scoped execution contexts; no permanent server credential, login or global permission was created. Identity-fixture native-deadlock reproduction and cancellation/replay cases pass independently.
- Independent read-only comparison confirms VaultFinanceDb has identical object metadata, table row counts and InitialPersistence-only history compared with the hardening baseline. This is not a full row-content checksum. Test catalog history remains eight migrations, and all 12 frozen procedure bodies match. CHECKs/FKs/triggers remain enabled/trusted.
- Local transport remains Encrypt=True/TrustServerCertificate=True and the original administrative login remains sysadmin; neither setting was changed. The financial role's new persistent member is the project application role, not a login/user. Temporary hardening principals are removed with SID/catalog checks; valid synthetic history is retained.
- During implementation, the first investigation run exposed synthetic fixture labels incompatible with the new provenance check; fixtures were aligned without removing corruption assertions. Probe-host Data Protection/Event Log configuration failures were corrected within the new test host, without changing production keys/TLS. Intermediate diagnosis runs are not represented as final successful complete validation.

**New verdict: GO exclusively for implementing the financial API with the prepared contracts/conventions.** No known pre-implementation blocker remains open in this matrix. API acceptance still requires real endpoint tests, and production remains blocked by the listed identity/TLS/fault-injection/hosting/operations requirements. No commit or push was performed.
