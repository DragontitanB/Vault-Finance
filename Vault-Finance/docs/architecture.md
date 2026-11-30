# Architecture

## Current structure

The [financial REST adapter](financial-api.md) maps seven authenticated routes to IFinancialAccountService. It constructs owner context from verified cookie claims, uses dedicated exact string-money request/receipt DTOs, enforces CSRF/idempotency/rate conventions and maps typed outcomes to sanitized ProblemDetails. It contains no financial arithmetic, database locking, replay persistence or transaction logic. No Domain/Application/Infrastructure dependency, schema or procedure changes are required. Financial schema remains test-only; development promotion and production approval are separate gates.

[Financial reconciliation](financial-reconciliation.md) adds owner-scoped inspection contracts and a pure, independent canonical-row evaluator in Application. Infrastructure captures immutable facts, effects-view rows and usual-reader results under one bounded read-only SQL transaction. Retained shared table locks supply coherence without database-option changes, at the documented cost of temporarily blocking writers across owners. A separate diagnostic role and trusted administrative capability protect this internal use case. No HTTP route, repair, scheduling or Domain change is introduced.

Vault Finance is a modular monolith using Clean Architecture: one deployable API and inward-facing compile-time dependencies. Domain implements Money, Account and immutable financial operation primitives. Application owns authentication contracts and account/financial use cases. Infrastructure implements Identity authentication, the account persistence port and financial journal storage using EF Core SQL Server. API owns HTTP endpoints, ProblemDetails mapping, CSRF enforcement, and rate limiting. Opening, Income/Expense/Transfer/Reversal and derived-balance reads use the shared controlled SQL protocol. Atomic opening corrections use expected revisions and one final-balance transaction.

[ADR-002](decisions/ADR-002-financial-operation-journal.md) accepts the immutable journal and [derived balance/writer contract](financial-engine-design.md). The [persistence increment](financial-journal-persistence.md) maps Infrastructure-owned records, preserving Domain and stored historical dates. The shared writer enforces initialization, complete batches, exact funds/headroom, canonical replay and locked derived reads. [Transfer](financial-transfers.md) locks both owned accounts through sequential forced PK seeks in native SQL Guid order, records one canonical operation/two derived effects and checks conservation. Real archive/financial serialization is tested. Shared journal-index contention and deadlocks remain possible. [Complete Reversal](financial-reversals.md) now derives inverse effects from owned persisted Income/Expense/Transfer, validates uniqueness under those anchors and permits bounded archived-account compensation. The existing unique index complements the protocol. [Opening correction](financial-opening-corrections.md) now validates its current immutable chain under the same account anchor, appends compensation/replacement and the next revision together, and checks final balances without rejecting a negative uncommitted prefix. Its private opening validator adds no general reconciliation service. Application exposes these cases through IFinancialJournal; the thin financial HTTP adapter invokes IFinancialAccountService.

| Layer | Responsibility | Allowed direct dependencies |
| --- | --- | --- |
| Domain | Business concepts, value objects, and invariants | None |
| Application | Use cases, orchestration, and ports required by concrete use cases | Domain |
| Infrastructure | EF Core/SQL Server persistence, Identity stores, and service registration | Application, Domain |
| Api | HTTP transport, configuration, and dependency injection composition | Application, Infrastructure |

Api references Infrastructure to register concrete adapters at the composition root. Future endpoint behavior should call Application use cases rather than access persistence directly. Infrastructure implementations satisfy ports defined where they are needed. Domain must not reference ASP.NET Core, EF Core, Identity, or another solution project.

## Planned module boundaries

Identity, accounts, categorization, transactions/transfers, budgets, and auditing are candidate logical boundaries. Introduce feature organization inside the existing layers as use cases arrive. Identity-specific types belong in Infrastructure; the domain refers to an owner identifier without inheriting from IdentityUser.

There are no dedicated module assemblies, module loading mechanisms, inter-module events, or cross-module contracts yet. Revisit boundaries using implemented business behavior instead of adding empty abstractions now.

## HTTP foundation

Authentication routes are explicitly mapped under /api/v1/auth: register, login, logout, me, and csrf. No default Identity endpoint set is mapped. Application credential DTOs contain no framework types; Identity types and storage remain in Infrastructure. The Identity adapter is the implementation of these concrete use cases, rather than a generic repository or mediator layer.

Account routes are grouped under /api/v1/accounts and require authorization at group level. AccountEndpoints obtains the non-empty Guid owner only from the authenticated NameIdentifier claim; handlers never bind a client owner identifier. Inputs and outputs are DTOs, never tracked/domain entities. Account request DTOs use the .NET JSON unmapped-member rule to reject extra fields such as ownerId, userId, status, currency on rename, and invented balances.

AccountService in Application orchestrates the existing domain constructor, Rename, and Archive operations. IAccountStore is a narrow port for the actual owned-resource queries and updates. EfAccountStore implements it using EF; there is no generic repository, exposed IQueryable, new base class, mediator, or added package.

Every existing-account read/update includes UserId and Id in its database predicate. A foreign account and a nonexistent account return the same 404 account_not_found. The DTO contains only Id, Name, Currency, and the Active/Archived state. Invalid input returns ValidationProblem 400; renaming an owned archived account returns 409 account_archived.

Registration returns 201 without signing in. Login returns 200 and a secure non-persistent cookie. Logout returns 204 and removes the browser session. /me returns only Id/Email. An anonymous CSRF bootstrap supports registration/login protection; the token must be refreshed after identity transitions. No JWT is returned.

The API uses minimal endpoints. GET /health calls a small typed handler and returns HTTP 200 with {"status":"ok"}. It is explicitly anonymous and short-circuits routing after HTTPS redirection, before authentication/authorization/antiforgery middleware. Even an attached authentication cookie must not trigger Identity stamp validation or a SQL query for health. No database checks or dependency readiness claims exist.

HTTPS redirection is enabled. The local https launch profile binds ports 7143 and 5102 and selects Development. OpenAPI JSON is mapped only in Development at /openapi/v1.json; no documentation UI is installed.

The explicit pipeline places rate limiting before authentication, then the global /api CSRF guard before authorization and framework antiforgery. For protected business endpoints outside /api/v1/auth, the guard challenges anonymous callers with 401 first. Authenticated mutations still require CSRF; the existing anonymous-auth-route CSRF contract is unchanged. ProblemDetails handles errors without exposing internals. API responses are no-cache/no-store. Production HSTS is enabled, and current Kestrel request bodies are limited to 16 KiB.

## Account reads and writes

List defaults to page=1, pageSize=20, all states, and sort=name. Page is bounded to 1–10000 and pageSize to 1–100. The optional status is Active or Archived (case-insensitive); sort is name or name_desc. Names are ordered using SQL Server collation, with Id ascending as a unique tie-breaker. Responses contain items, page, pageSize, and owner/status-filtered totalCount. Unknown/repeated query parameters are rejected; non-list account routes accept no query parameters.

Reads use AsNoTracking and DTO projections. Mutation snapshots are detached domain objects: the application invokes domain behavior, then the adapter updates only the intended column. Rename uses one conditional ExecuteUpdate with owner, Id, and Active state in the WHERE clause, so a concurrent archive cannot be overwritten by an outdated active snapshot. Archive updates only Status to Archived and remains idempotent. No operation updates owner/currency or physically deletes a row.

Active-account concurrent renames use last-write-wins; no ETag/version token is claimed. List count and page are separate read queries, not a point-in-time snapshot; concurrent changes may move offset page boundaries. These limits do not justify changing the existing schema for this iteration.

References: [EF conditional updates and affected rows](https://learn.microsoft.com/en-us/ef/core/saving/execute-insert-update-delete) and [strict JSON unmapped-member handling](https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/missing-members).

## Configuration

The default WebApplication builder loads shared settings, environment-specific settings, environment variables, and command-line overrides. Development also loads the API's existing UserSecretsId. DefaultConnection comes from ConnectionStrings:DefaultConnection in User Secrets or environment configuration, never tracked settings. Tracked configuration contains logging and the template host setting only. Logging providers are explicitly limited to the console.

global.json selects the installed stable SDK feature band and disallows previews. NuGet.Config declares NuGet.org as the only package source, without credentials. Package versions are explicit. Each project enables nullable reference types and implicit usings.

Production hosting, host allowlists, certificates, reverse proxy trust, exception handling policy, and deployment secrets require a later hosting design. The development profile does not provide those deployment controls.

## Testing

UnitTests references Domain and Application, with no Api or Infrastructure project reference. Tests cover Money construction, normalization, precision, value equality, signed arithmetic, incompatible currencies, overflow, and exactness at decimal boundaries. Account tests cover valid creation, identifiers, name and currency validation, safe renaming, archive transitions, and rejection of edits after archiving. The original handler unit test was replaced by domain tests; the existing HTTP integration tests still protect the health contract.

IntegrationTests references Api, Infrastructure, and Microsoft.AspNetCore.Mvc.Testing. Existing WebApplicationFactory tests remain unchanged. Additional tests verify mappings, secure cookie/antiforgery options, database target validation, and health without DefaultConnection. These configuration/HTTP tests do not require SQL Server.

Opt-in SQL tests require a separate SqlTestConnection for the marked local VaultFinanceJournalTests database. They never fall back to VaultFinanceDb. Explicit creation/migration is allowed only after target/ownership checks; no database is dropped/reset. Most synthetic data rolls back; one committed immutable history group per preservation test is retained. Tests use real SQL Server, including independent connections for metadata/history checks, without EF InMemory. Set VAULTFINANCE_SQL_TESTS=1 to enable; see the dedicated persistence document for lifecycle and results.

## Persistence and materialization

Infrastructure owns VaultFinanceDbContext, an IdentityDbContext<ApplicationUser, IdentityRole<Guid>, Guid>, and ApplicationUser, which derives from IdentityUser<Guid>. Domain references neither Identity nor EF. Official EF Core, SQL Server, Identity stores, Design tooling, and the local dotnet-ef tool are pinned to stable 10.0.15. Design is private to the API startup project; migrations and the model snapshot live under Infrastructure/Persistence/Migrations.

UseSqlServer explicitly selects compatibility level 150 for SQL Server 2019. This selects EF's generated SQL behavior; it does not upgrade the server. DefaultConnection must name VaultFinanceDb, and attempts to resolve persistence for another database are rejected. Connection configuration is evaluated when the scoped context is resolved, allowing anonymous process health to function without SQL configuration or a connection attempt.

Compatibility reference: [EF Core 10 SQL Server compatibility behavior](https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-10.0/breaking-changes). Materialization reference: [EF constructor binding](https://learn.microsoft.com/en-us/ef/core/modeling/constructors).

AccountConfiguration explicitly maps get-only Id, UserId, and Currency so EF can bind the existing four-argument Account constructor. The constructor validates identity, ownership, name, and currency. EF then restores the persisted Status through its private setter, preserving Archived on reload. No parameterless constructor, public setters, EF annotations, or domain changes were needed.

Accounts has a caller-supplied Guid primary key, an AspNetUsers foreign key using NO ACTION/Restrict deletion, indexes on UserId and (UserId, Status), nvarchar(100) names, varchar(3) currency, and integer status. CHECK constraints enforce non-empty identifiers, trimmed non-empty names, uppercase DOP/USD, and Active/Archived values. EF rejects changes to UserId/Currency after insertion. This guards tracked updates; it is not database authorization against arbitrary privileged SQL.

A user can own multiple accounts in either supported currency. No unique-owner or single-currency-per-user constraint exists. Money is not mapped as an entity or stored independently. Journal records explicitly store positive decimal(28,2) magnitudes matching FinancialAmount, not the full generic Money range. No balance column is added. Accounts gains only the composite alternate key required for owner/currency FKs.

FinancialPostingBatchRecord restores stored UTC/date/timezone facts rather than reconstructing FinancialPostingContext. FinancialOperationRecord copies validated descriptors and maps nullable magnitude/participants/original reference through Fluent API. Five append-only tables, typed/composite FKs, unique indexes and a keyless effects view complement future writer validation. SQL triggers and EF guards reject updates/deletes; they do not implement a controlled INSERT writer or prove sufficient funds.

## Migration operations

The initial migration is 20261123172009_InitialPersistence. API startup never runs Migrate or EnsureCreated. The reviewed local Update-Database.ps1 script reads secure configuration, validates local SQLEXPRESS/Windows authentication/VaultFinanceDb, and refuses foreign tables, application data, or unexpected migration history. Its master connection is used only to read catalog existence; EF applies the schema exclusively to VaultFinanceDb and creates that database if absent.

The script is deliberately limited to this initial schema, not a general production deployment tool. Once real data or later migrations exist, use a separately reviewed deployment procedure. It performs no backup, deletion, truncation, seeding, or automatic recovery.

FinancialJournalPersistence (20261123215517) is additive and forward-only. Its reviewed SQL adds no destructive existing-table operation and was applied only to the dedicated test database. The initial script now names InitialPersistence explicitly, preventing implicit application of later migrations. Development application commands and all remaining writer guarantees are documented in financial-journal-persistence.md.

## Deferred implementation

Account creation, owned listing/detail, rename, and idempotent archive are implemented with owner-scoped authorization. Email confirmation/recovery/MFA, global session revocation, production Data Protection key storage, distributed abuse protection, general optimistic concurrency/versioning, React and TypeScript remain deferred; financial HTTP authorization/CSRF is implemented and tested. Opening, Income/Expense/Transfer/Reversal execution/replay/audit and derived reads are implemented; opening correction is implemented through the same financial HTTP boundary.

Use direct, explicit use-case composition first. Add a port only when a real application use case needs an external capability. Do not add generic repositories, speculative service layers, messaging infrastructure, caching, or mediator packages.

See [ADR-001](decisions/ADR-001-modular-monolith.md) for rationale and tradeoffs.
