using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using VaultFinance.Application.FinancialAccounts;
using VaultFinance.IntegrationTests.Authentication;
using VaultFinance.IntegrationTests.Persistence;

namespace VaultFinance.IntegrationTests.FinancialHttp;

public sealed partial class FinancialApiSqlServerTests
{
    [SqlServerTheory]
    [InlineData("archived", HttpStatusCode.Conflict, "account.archived")]
    [InlineData("uninitialized", HttpStatusCode.Conflict, "account.uninitialized")]
    [InlineData("currency", HttpStatusCode.Conflict, "account.currency_mismatch")]
    [InlineData("invalid-currency", HttpStatusCode.BadRequest, "financial.invalid_input")]
    [InlineData("overflow", HttpStatusCode.UnprocessableEntity, "balance.limit_exceeded")]
    public async Task BusinessFailures_MapToStableSanitizedProblemDetails(string scenario, HttpStatusCode status, string code)
    {
        var client = await User(); Guid a = await Account(client);
        if (scenario != "uninitialized") await Ok(Post(client, Path(a, "opening"), Entry(scenario == "overflow" ? Maximum : "100.00"), "open"));
        if (scenario == "archived")
        {
            using var archived = await client.PostAsJsonAsync(Path(a, "archive"), new { }); Assert.Equal(HttpStatusCode.OK, archived.StatusCode);
        }
        await Error(Post(client, Path(a, "income"), Entry(currency: scenario == "currency" ? "USD" : scenario == "invalid-currency" ? "EUR" : "DOP")), status, code);
    }

    [SqlServerTheory]
    [InlineData("opening", "{\"amount\":\"0.00\",\"currency\":\"DOP\"}")]
    [InlineData("opening", "{\"amount\":\"0.00\",\"currency\":\"DOP\",\"reason\":null}")]
    [InlineData("opening/corrections", "{\"amount\":\"1.00\",\"currency\":\"DOP\",\"reason\":\"test\",\"expectedRevision\":0}")]
    [InlineData("opening/corrections", "{\"amount\":\"1.00\",\"currency\":\"DOP\",\"reason\":\"test\",\"expectedRevision\":\"1\"}")]
    [InlineData("income", "null")]
    [InlineData("income", "{}")]
    public async Task InvalidRequiredFields_DoNotReachFinancialExecution(string route, string body)
    {
        var client = await User(); Guid a = await Account(client);
        await Error(Post(client, Path(a, route), body), HttpStatusCode.BadRequest, "financial.invalid_input");
        var balance = await Ok(client.GetAsync(Path(a, "balance"))); Assert.False(balance.GetProperty("isInitialized").GetBoolean());
    }

    [SqlServerFact]
    public async Task SameKeyChangedIntent_ConflictsAndHistoricalReplayDoesNotRecompute()
    {
        var client = await User(); Guid a = await Account(client), b = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("100.00"), "open-a"));
        await Ok(Post(client, Path(b, "opening"), Entry("0.00"), "open-b"));
        var receipt = await Ok(Post(client, "/api/v1/transfers", Transfer(a, b), "key"));
        await Error(Post(client, "/api/v1/transfers", Transfer(b, a), "key"), HttpStatusCode.Conflict, "idempotency.conflict");
        await Error(Post(client, "/api/v1/transfers", Transfer(a, b).Replace("25.50", "25.51"), "key"), HttpStatusCode.Conflict, "idempotency.conflict");
        await Ok(Post(client, Path(a, "income"), Entry("10.00"), "later"));
        Assert.Equal(receipt.GetRawText(), (await Ok(Post(client, "/api/v1/transfers", Transfer(a, b), "key"))).GetRawText());
    }

    [SqlServerFact]
    public async Task ZeroOpeningCorrectionsAndArchivedCancellation_UseApprovedPolicyWithoutFakeMoney()
    {
        var client = await User(); Guid a = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("0.00"), "open"));
        await Error(Post(client, Path(a, "opening/corrections"), Correction(1, "0.00"), "unchanged"), HttpStatusCode.Conflict, "opening.unchanged");
        var positive = await Ok(Post(client, Path(a, "opening/corrections"), Correction(1), "positive"));
        Assert.Equal(System.Text.Json.JsonValueKind.Null, positive.GetProperty("compensationOperationId").ValueKind);
        using var archive = await client.PostAsJsonAsync(Path(a, "archive"), new { }); Assert.Equal(HttpStatusCode.OK, archive.StatusCode);
        var zero = await Ok(Post(client, Path(a, "opening/corrections"), Correction(2, "0.00"), "cancel"));
        Assert.Equal(System.Text.Json.JsonValueKind.Null, zero.GetProperty("openingOperationId").ValueKind);
        Assert.Equal(3, zero.GetProperty("revision").GetInt32()); Assert.Equal(0m, await Balance(client, a));
        await Error(Post(client, Path(a, "opening/corrections"), Correction(3, "1.00"), "forbidden"), HttpStatusCode.Conflict, "account.archived");
    }

    // Only these failure-boundary cases substitute the journal port. Normal financial HTTP tests use real SQL.
    // Real adapter cancellation/rollback/same-key recovery is separately retained in the SQL writer suite.
    [SqlServerTheory]
    [InlineData("unknown", HttpStatusCode.ServiceUnavailable, "financial.commit_outcome_unknown")]
    [InlineData("unavailable", HttpStatusCode.ServiceUnavailable, "financial.temporarily_unavailable")]
    [InlineData("inconsistent", HttpStatusCode.InternalServerError, "financial.journal_inconsistent")]
    [InlineData("unconfirmed", HttpStatusCode.InternalServerError, "financial.request_failed")]
    [InlineData("exception", HttpStatusCode.InternalServerError, "financial.request_failed")]
    public async Task UnconfirmedAndTechnicalOutcomes_NeverReturnSuccessOrInternalDetails(string scenario, HttpStatusCode status, string code)
    {
        await factory.DisposeAsync(); var journal = new FailureJournal(scenario);
        factory = new IndependentAuthenticationApiFactory(connectionString, configureServices: services =>
        {
            services.RemoveAll<IFinancialJournal>(); services.AddSingleton<IFinancialJournal>(journal);
        });
        var client = await User(); Guid a = await Account(client);
        using var response = await Post(client, Path(a, "income"), Entry(), "recovery-key");
        Assert.Equal(status, response.StatusCode); var problem = await Json(response);
        Assert.Equal(code, problem.GetProperty("code").GetString());
        Assert.DoesNotContain("private-database-detail", problem.GetRawText());
        if (status == HttpStatusCode.ServiceUnavailable)
        {
            Assert.True(problem.GetProperty("retrySameKey").GetBoolean());
            Assert.DoesNotContain("rolled back", problem.GetRawText());
        }
        Assert.Equal("recovery-key", journal.Key);
    }

    private sealed class FailureJournal(string scenario) : IFinancialJournal
    {
        public string? Key { get; private set; }
        public Task<FinancialEntryOutcome> RecordIncomeAsync(FinancialOwner owner, ValidatedFinancialEntry entry, CancellationToken token)
        {
            Key = entry.IdempotencyKey;
            if (scenario == "exception") throw new InvalidOperationException("private-database-detail");
            FinancialFailure? failure = scenario switch
            {
                "unknown" => FinancialFailure.CommitOutcomeUnknown,
                "unavailable" => FinancialFailure.TemporarilyUnavailable,
                "inconsistent" => FinancialFailure.JournalInconsistent,
                _ => null
            };
            return Task.FromResult(new FinancialEntryOutcome(Failure: failure));
        }
        public Task<OpeningOutcome> InitializeOpeningAsync(FinancialOwner o, ValidatedOpening r, CancellationToken t) => throw new NotSupportedException();
        public Task<OpeningCorrectionOutcome> CorrectOpeningAsync(FinancialOwner o, ValidatedOpeningCorrection r, CancellationToken t) => throw new NotSupportedException();
        public Task<FinancialEntryOutcome> RecordExpenseAsync(FinancialOwner o, ValidatedFinancialEntry r, CancellationToken t) => throw new NotSupportedException();
        public Task<FinancialTransferOutcome> RecordTransferAsync(FinancialOwner o, ValidatedFinancialTransfer r, CancellationToken t) => throw new NotSupportedException();
        public Task<FinancialReversalOutcome> RecordReversalAsync(FinancialOwner o, ValidatedFinancialReversal r, CancellationToken t) => throw new NotSupportedException();
        public Task<BalanceOutcome> GetBalanceAsync(FinancialOwner o, Guid a, CancellationToken t) => throw new NotSupportedException();
    }
}
