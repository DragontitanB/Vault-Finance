# Financial REST API

Date: 2026-11-30. Scope: the seven financial endpoints below, backed by the existing Application service and SQL journal. Vault Finance simulates personal-finance records, not bank funds or payment settlement. Production is not approved.

## Deployment boundary

Status update, 2026-12-01: the [separately authorized development promotion](development-database-promotion-execution-2026-12-01.md) has now applied all seven pending migrations to VaultFinanceDb. The original HTTP-increment observations below remain historical evidence. API startup/manual financial requests remain blocked until a restricted Windows runtime identity and its configuration/HTTPS access are approved and verified; the current administrative SQL connection must not run the API. No manual financial request has been executed.

No migration, procedure, permission, Domain or financial business rule changes in this increment. `VaultFinanceDb` intentionally retains only InitialPersistence and **cannot execute these financial commands yet**. API startup never migrates. Do not retarget DefaultConnection to the test catalog or run an unreviewed database update to make examples work.

End-to-end validation uses WebApplicationFactory with an explicit test-only persistence registration for the existing marked `VaultFinanceJournalTests`, committed synthetic owners and independent SQL writer connections. A future interactive financial host requires separately approved schema promotion, restricted service identity and secure configuration. The ordinary local host can still serve `/health`, authentication, account management and Development-only OpenAPI without that promotion. Missing financial procedures are deployment errors, never a fabricated successful response.

## Endpoints and transport

All paths are under `/api/v1`. Every endpoint requires the existing Identity cookie. Mutations additionally require a valid identity/cookie-bound CSRF token and exactly one Idempotency-Key header. Success is **200**, including replay. There is no 201/Location pointing to an unavailable operation-detail endpoint.

| Method and path | JSON input | Response |
| --- | --- | --- |
| POST `/accounts/{id}/opening` | amount, currency, reason | OpeningHttpReceipt |
| GET `/accounts/{id}/balance` | None; no key or CSRF needed | FinancialBalanceHttpResponse |
| POST `/accounts/{id}/income` | amount, currency, optional reason | FinancialEntryHttpReceipt, kind 2 |
| POST `/accounts/{id}/expense` | amount, currency, optional reason | FinancialEntryHttpReceipt, kind 3 |
| POST `/transfers` | sourceAccountId, destinationAccountId, amount, currency, optional reason | TransferHttpReceipt, kind 4 |
| POST `/operations/{id}/reversal` | reason only | ReversalHttpReceipt, kind 5 |
| POST `/accounts/{id}/opening/corrections` | amount, currency, expectedRevision, reason | OpeningCorrectionHttpReceipt |

These are the requested final paths; they supersede the older audit's design-only plural `expenses`, `financial-operations/.../reversals` and `opening-corrections` proposals. No paginated history, budget, diagnostic or reconciliation endpoint is mapped.

Amounts are exact JSON **strings**. Opening/correction accept zero; Income/Expense/Transfer require at least `"0.01"`. Maximum is `"99999999999999999999999999.99"`. The original decoded text is validated before invariant decimal conversion. At most 26 integer digits, two effective fractional digits and 64 total characters; insignificant trailing zeros such as `"1.2300"` are accepted. No signs, leading zeros other than `0`, spaces, grouping, comma decimals, scientific notation or meaningful extra digits. Numeric JSON tokens reject, even if their numeric value would fit. Responses always use exactly two decimals, without double/float conversion. See the [hardening contract](financial-engine-hardening.md#exact-monetary-http-contract).

Currency normalization/validation remains in Application/Money: DOP or USD. Required reasons are trimmed, 1–200 UTF-16 code units; optional whitespace reasons become null. ExpectedRevision is a positive JSON integer, not a string or fraction. Guid values must be nonempty. Malformed path Guid syntax does not match the `:guid` route and returns routing 404; a syntactically valid empty Guid returns 400. Unknown and duplicate body members reject, including case-colliding names. No query parameters are supported. JSON member matching follows the existing web serializer's case-insensitive policy.

Clients cannot supply owner/user IDs, account IDs already supplied by the path, timestamps, effective dates, kinds, computed balances, historical amounts/effects or audit fields. Unknown body/query fields reject; owner-like headers are never read as authorization. Transfer participant IDs are the two declared body fields. Reversal's original ID is supplied only by its route; all compensating effects come from the persisted original. Root null/missing required members and malformed JSON return 400; unsupported request media types return 415. Kestrel's existing 16,384-byte request-body ceiling remains; exceeding it can return 413.

### Examples

Initialize a zero opening:

```json
{"amount":"0.00","currency":"DOP","reason":"Initial simulated position"}
```

Positive opening, income or expense input (reason is required only for opening):

```json
{"amount":"100.00","currency":"DOP","reason":"Synthetic activity"}
```

Example opening receipt; identifiers and dates are illustrative:

```json
{
  "receiptVersion":1,
  "accountId":"11111111-1111-4111-8111-111111111111",
  "batchId":"33333333-3333-4333-8333-333333333333",
  "operationId":null,
  "revision":1,
  "openingAmount":"0.00",
  "currency":"DOP",
  "recordedAtUtc":"2026-11-30T16:00:00+00:00",
  "effectiveDate":"2026-11-30"
}
```

The optional monetary operation ID is null for a zero opening, while batch/revision/result/audit still exist. Balance responses distinguish absence of initialization:

```json
{"accountId":"11111111-1111-4111-8111-111111111111","currency":"DOP","isInitialized":false,"amount":null}
```

```json
{"accountId":"11111111-1111-4111-8111-111111111111","currency":"DOP","isInitialized":true,"amount":"0.00"}
```

Transfer:

```json
{
  "sourceAccountId":"11111111-1111-4111-8111-111111111111",
  "destinationAccountId":"22222222-2222-4222-8222-222222222222",
  "amount":"25.50",
  "currency":"DOP",
  "reason":"Synthetic allocation"
}
```

Reversal body:

```json
{"reason":"Synthetic activity was recorded by mistake"}
```

Opening correction body:

```json
{"amount":"80.00","currency":"DOP","expectedRevision":1,"reason":"Correct simulated initial position"}
```

Receipt shapes are the dedicated [HTTP contracts](../backend/src/VaultFinance.Api/Contracts/Finance/FinancialHttpContracts.cs), never Domain/storage entities. Opening and correction use `openingAmount`; correction also includes `previousOpeningAmount`, previous/new revisions and optional compensation/replacement IDs. Entries/transfer/reversal use `amount`. Reversal includes original ID/kind and derived debit/credit account IDs. Kinds retain the existing numeric enum representation: Opening=1, Income=2, Expense=3, Transfer=4, Reversal=5. There is no mutable reversed status or current balance inside a receipt. IDs are UUID strings; UTC instants and accounting dates retain the persisted representation. Each complete request/response shape also has a Development OpenAPI example.

TypeScript must retain amounts as strings through forms and JSON; do not use Number, parseFloat, unary plus or floating arithmetic. A local exact calculation can use validated integer cents/BigInt, but the server remains authoritative. No frontend is implemented.

## Authentication, CSRF and ownership

1. Over HTTPS, GET `/api/v1/auth/csrf` and retain its Secure HttpOnly antiforgery cookie and returned request token.
2. Register/login with that cookie and a single X-CSRF-TOKEN header; Identity emits the HttpOnly Secure `__Host-VaultFinance` authentication cookie (SameSite=Lax).
3. After login, GET csrf again with the authenticated cookie. Login resets the old antiforgery context; refresh the token/cookie pair rather than reusing the anonymous token.
4. Send both cookies, the authenticated CSRF header, JSON and one Idempotency-Key on each financial POST. GET balance requires only authentication.
5. Refresh CSRF after identity changes; logout retains the existing CSRF requirement and clears browser authentication.

The existing middleware rejects missing/invalid/foreign-context CSRF with 400 `invalid_csrf_token`. Anonymous protected routes challenge with 401 before CSRF validation, subject to earlier abuse ceilings. It applies to every matched unsafe `/api` operation, including all six financial mutators. No exemption or permissive CORS policy is introduced.

RequireFinancialWrite/Read require exactly one authenticated nonempty Guid NameIdentifier claim. Owner is constructed exclusively from it. Application and SQL scope every account/original and transfer participant to that owner. Foreign and missing resources return the same 404/code/title; per-request trace IDs naturally differ. SQL trusts this authenticated backend context rather than authenticating the human itself. A compromised application/admin principal remains outside that guarantee. Diagnostics are neither registered in ordinary composition nor exposed by these endpoints.

## Idempotency and delivery

Exactly one `Idempotency-Key`: 1–128 case-sensitive ASCII letters/digits/hyphen/underscore, no trimming. Missing, repeated, comma-coalesced, oversized or malformed headers return 400 `invalid_idempotency_key`. Scope remains owner/server-selected command/key, independent of account ID. HTTP does not compute new fingerprints or store replay state; the unchanged writer owns canonical normalization, hashing, key locking, receipts and retained rejections.

An identical successful replay returns the same **200 and receipt body**, not a recalculated current balance. No new/replay indicator exists in Application, so no such header is invented. Cache-Control remains no-cache/no-store; trace/correlation metadata and other request-level headers are not promised byte-identical. Changed valid payload in the same scope returns 409 `idempotency.conflict`. Prior receipt formats/hashes remain unchanged internally; only their HTTP amounts are string-mapped.

Business rejections persist with audit and replay their original status/code even after funds, archive state or opening revision changes. Intentional reevaluation after a known rejection requires a new key. JSON/CSRF/auth/key/rate failures before Application/SQL do not reserve a financial key. A stale correction includes its expected revision in intent; a replay resolves its historical outcome before reevaluating the current revision.

503 `financial.commit_outcome_unknown` means confirmation could not be established, **not that the write rolled back**. Keep the original key and identical payload to recover. The distinct `financial.temporarily_unavailable` response also directs same-key retry for writes. The adapter retains its bounded whole-protocol retries and 30-second cooperative write budget; handlers propagate RequestAborted. Aborting a browser connection can prevent any HTTP response. Lost responses and unexpected 5xx also require resolving the original intent/key before attempting new financial intent. There is no exactly-once response-delivery claim, automatic background retry or new outcome-query endpoint.

## Complete Application-to-HTTP mapping

| Application outcome | HTTP | Stable code |
| --- | --- | --- |
| Confirmed receipt / identical posted replay | 200 | Receipt, no error code |
| InvalidInput, including validation dictionary | 400 | financial.invalid_input |
| NotFound | 404 | financial.resource_not_found |
| Archived | 409 | account.archived |
| CurrencyMismatch | 409 | account.currency_mismatch |
| AlreadyInitialized | 409 | opening.already_initialized |
| Uninitialized | 409 | account.uninitialized |
| IdempotencyConflict | 409 | idempotency.conflict |
| OperationNotReversible | 409 | operation.not_reversible |
| AlreadyReversed | 409 | reversal.already_reversed |
| OpeningVersionConflict | 409 | opening.version_conflict |
| OpeningUnchanged | 409 | opening.unchanged |
| OpeningRevisionLimitExceeded | 409 | opening.revision_limit_exceeded |
| InsufficientFunds | 422 | funds.insufficient |
| BalanceLimitExceeded | 422 | balance.limit_exceeded |
| TemporarilyUnavailable | 503 | financial.temporarily_unavailable |
| CommitOutcomeUnknown | 503 | financial.commit_outcome_unknown |
| JournalInconsistent | 500 | financial.journal_inconsistent |
| Unexpected exception or absent confirmed receipt | 500 | financial.request_failed |

422 preserves the reviewed hardening/audit contract for funds/headroom rejection; these are not reclassified as generic 409 conflicts. Transport additionally uses 401 authentication_required, 400 invalid_csrf_token / invalid_idempotency_key / https_required, 415 unsupported_media_type, and 429 rate_limit_exceeded. A malformed/unmatched route has ordinary routing 404 rather than the financial resource lookup contract. Framework/server rejections outside a matched endpoint can have a generic ProblemDetails/status without a financial code. No SQL message, stack, fingerprint, key or payload is returned. Financial ProblemDetails include traceId for correlation; validation failures include an errors dictionary. SQL inconsistency/technical errors must be investigated rather than treated as normal insufficient funds.

```json
{"title":"The financial request was rejected.","status":422,"code":"funds.insufficient","retrySameKey":false,"traceId":"illustrative-request-reference"}
```

```json
{"title":"The financial request could not be completed reliably.","status":503,"code":"financial.commit_outcome_unknown","retrySameKey":true,"traceId":"illustrative-request-reference"}
```

`retrySameKey` on a write 503 means recovery guidance; false on a known business rejection does not mean retrying it will reevaluate state. A GET has no financial key. Unconfirmed/exception outcomes never produce 200, and unexpected financial write 500 responses conservatively retain same-key recovery guidance. Bodies may also include standard ProblemDetails type/instance fields.

## Rate limits and operational limits

The prepared financial-write policy remains process-local: 30/minute per validated owner, an additional 60/minute per direct IP, and two concurrent writes per owner without queues. Identity is authenticated before partition selection. Owner quota is checked before IP quota: attempts already rejected by an exhausted owner do not consume the shared-IP ceiling. The strengthened shared-IP test exhausts A, issues 35 more rejected A attempts and still permits B's complete 30-request budget. The secondary aggregate IP ceiling can still affect busy NAT users; it is an explicitly coarse host-safety ceiling, not a per-human quota or distributed protection. Requests rejected later by transport/CSRF can consume these early limits. Balance GET is not charged as a financial write; read capacity/edge budgets remain a deployment consideration. Existing login/register limits and Identity lockout remain enabled. Retry-After is emitted only when the limiter supplies meaningful retry metadata; no duration is fabricated for concurrency rejection.

No trusted proxy or client owner/IP header is introduced. Test-only X-Test-Client-IP handling remains confined to the test factory. Multiple API instances have separate in-memory counters; shared edge limits, host/proxy allowlists, durable encrypted Data Protection keys and production capacity budgets remain deployment gates.

The endpoints add no transactions, locks, balance arithmetic, fingerprinting or direct journal writes. These remain in the approved SQL protocol. The API cannot promise deadlock freedom, physical lost-COMMIT-response recovery evidence, bank reconciliation, production TLS trust or safe deployment using the current local administrator. Financial SQL/diagnostic least privilege remains demonstrated through the existing temporary-principal tests, not a newly provisioned permanent network login. No TLS/permission changes were made here.

## Reproducible verification

Use the [HTTP request examples](../backend/src/VaultFinance.Api/FinancialApi.http) with a cookie-capable client and local secret/environment values only after a separately approved financial host exists. Keep password/cookie/token variables out of tracked files and logs. The examples are not a development migration command.

For automated end-to-end verification, configure the dedicated SqlTestConnection securely, then run from Vault-Finance:

```powershell
dotnet restore VaultFinance.slnx
dotnet build VaultFinance.slnx --no-restore
$env:VAULTFINANCE_SQL_TESTS = '1'
$env:VAULTFINANCE_SQL_TESTS_CREATE_DATABASE = '0'
$env:VAULTFINANCE_SQL_TESTS_MIGRATE = '0'
try {
    dotnet test VaultFinance.slnx --no-build --no-restore --logger "trx;LogFilePrefix=financial-api" --results-directory .local/test-results/financial-api
} finally {
    $env:VAULTFINANCE_SQL_TESTS = $null
    $env:VAULTFINANCE_SQL_TESTS_CREATE_DATABASE = $null
    $env:VAULTFINANCE_SQL_TESTS_MIGRATE = $null
}
dotnet ef migrations has-pending-model-changes --project backend/src/VaultFinance.Infrastructure --startup-project backend/src/VaultFinance.Api --no-build -- --environment Development
```

The fixture validates local server, exact catalog, authentication, project marker, known schema/history and the SQL test-run lease. Migration=0 refuses pending migrations. It never resets or purges histories. Committed synthetic data is retained; no real data is used. DMV contention checks require test-operator visibility, not extra runtime permission. Do not run competing SQL test-host processes against this shared catalog.

OpenAPI is still mapped only in Development at `/openapi/v1.json`. It documents all seven routes, cookie authentication, write key/CSRF headers, strict DTOs, string-money schemas, complete request/response examples and relevant response codes using built-in [.NET OpenAPI transformers](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/openapi/customize-openapi?view=aspnetcore-10.0). No extra package or UI is installed. Its nullable balance schema uses a null alternative plus the exact string schema, rather than a numeric amount.

## Validation evidence

Restore succeeded with the existing stable packages and NuGet audit enabled. Final build: zero warnings/errors. Both complete SQL-enabled runs passed **288 unit + 698 integration = 986 cases**, zero failed/skipped. The final TRX case-ID comparison retains **all 871 previous cases** and adds **115**: 114 SQL-enabled HTTP cases and one OpenAPI contract case. Some early-rejection cases intentionally never reach the financial writer. Five explicitly substituted journal-port cases synthesize unavailable/unknown/inconsistent/unconfirmed/exception outcomes; all other new financial routes use the real Application/SQL registration. Existing native SQL cancellation/recovery tests remain; physical network loss during COMMIT is not newly fault-injected. No required case is disabled.

EF reports no pending model changes. Independent read-only before/after queries confirm identical development object metadata/modification times, row counts and InitialPersistence-only history. This is not a full row-content checksum. The dedicated test database still has the same eight migrations and 12 procedures; all 12 bodies match their latest frozen resources. No nonbaseline financial trigger remains, and CHECK/FK/append-only protections remain enabled/trusted. No migration or procedure is created/modified/applied by this increment; no financial schema or command targets VaultFinanceDb.

Ignored local evidence: `.local/financial-api-restore.log`, `financial-api-build.log`, `financial-api-first.log` (81 passes), `financial-api-focused.log` (initial 98 passes/3 failures), `financial-api-corrections.log` (6 passes), `financial-api-rate.log`, `financial-api-full.log`, `financial-api-final.log`, matching TRX under `.local/test-results/financial-api-*`, and the independent `.local/financial-api-development-before.json` metadata/count baseline. These files contain no real credential/connection string. The final complete run is `financial-api-final`; earlier focused runs are not represented as complete-suite results.

New HTTP contention cases use two simultaneously blocked, distinct native SQL sessions observed through DMVs before releasing a held account anchor. They verify identical concurrent retry, no duplicate canonical movement, concurrent overspending prevention and the two-write concurrency ceiling. These are controlled schedules, not an exhaustive HTTP race/load/deadlock proof. Existing SQL mixed-writer/archive/reversal/correction concurrency tests remain intact. An independent test oracle reconstructs entry/transfer/reversal totals directly from canonical rows/references without calling the usual effects view.

Development-time findings were not hidden: the first expanded run passed 98/101 cases and exposed missing stable codes on two unhandled 500 paths and a documentation-test assumption about nullable schemas. ProblemDetails now uses the exception feature's captured endpoint metadata, and the test follows the valid null/string schema alternatives. A concurrent intermediate build hit Windows DLL file locks from the still-running test host; subsequent build/test execution is sequential. No financial rule, SQL integrity check or assertion was relaxed to resolve these issues.

### Change inventory

| Files | Change |
| --- | --- |
| Api/Endpoints/FinancialEndpoints.cs | Seven thin routes, request/receipt adaptation, authorization conventions and response metadata |
| Api/Contracts/Finance/FinancialOpenApi.cs | String-money schemas, cookie/header requirements, examples and response codes |
| Api/Contracts/Finance/FinancialHttpContracts.cs | Strict numeric JSON representation for expectedRevision |
| Api/Contracts/Finance/FinancialHttpErrors.cs | Stable validation code; same-key recovery guidance scoped to writes |
| Api/Security/FinancialHttpPreparation.cs | Read owner validation, strict queries, owner-before-IP quota ordering |
| Api/Program.cs | Financial route/OpenAPI registration; sanitized stable ProblemDetails with captured exception endpoint context |
| Api/FinancialApi.http | Reproducible requests with environment-only credentials/cookies/tokens |
| IntegrationTests/FinancialHttp/FinancialApiSqlServerTests*.cs | Real HTTP operations, validation, owner/CSRF/key isolation, exact money, replay/errors, controlled native SQL contention and independent canonical assertions |
| IntegrationTests/FinancialHttp/FinancialApiDocumentationTests.cs | Actual generated OpenAPI consistency, including nullable string amounts |
| IntegrationTests/Authentication/IndependentAuthenticationApiFactory.cs | Optional test-only service customization for the five failure-boundary cases; defaults/real SQL behavior preserved |
| README, architecture/security/design/ADR-002/hardening documentation | Current API status, historical-increment annotations and deployment limitations; ADR architecture decisions unchanged |

No production readiness claim, automatic repair, frontend, new financial use case, permanent credential, TLS/global permission change, commit or push is part of this increment.
