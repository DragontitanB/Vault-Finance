using VaultFinance.Application.FinancialAccounts;

namespace VaultFinance.Api.Contracts.Finance;

public static class FinancialHttpErrors
{
    public static IResult From(FinancialFailure failure, IReadOnlyDictionary<string, string[]>? errors = null, bool write = true)
    {
        if (failure == FinancialFailure.InvalidInput && errors is not null)
            return Results.ValidationProblem(errors.ToDictionary(x => x.Key, x => x.Value),
                extensions: new Dictionary<string, object?> { ["code"] = "financial.invalid_input" });
        var (status, code) = failure switch
        {
            FinancialFailure.InvalidInput => (400, "financial.invalid_input"),
            FinancialFailure.NotFound => (404, "financial.resource_not_found"),
            FinancialFailure.InsufficientFunds => (422, "funds.insufficient"),
            FinancialFailure.BalanceLimitExceeded => (422, "balance.limit_exceeded"),
            FinancialFailure.TemporarilyUnavailable => (503, "financial.temporarily_unavailable"),
            FinancialFailure.CommitOutcomeUnknown => (503, "financial.commit_outcome_unknown"),
            FinancialFailure.JournalInconsistent => (500, "financial.journal_inconsistent"),
            FinancialFailure.Archived => (409, "account.archived"),
            FinancialFailure.CurrencyMismatch => (409, "account.currency_mismatch"),
            FinancialFailure.AlreadyInitialized => (409, "opening.already_initialized"),
            FinancialFailure.IdempotencyConflict => (409, "idempotency.conflict"),
            FinancialFailure.Uninitialized => (409, "account.uninitialized"),
            FinancialFailure.OperationNotReversible => (409, "operation.not_reversible"),
            FinancialFailure.AlreadyReversed => (409, "reversal.already_reversed"),
            FinancialFailure.OpeningVersionConflict => (409, "opening.version_conflict"),
            FinancialFailure.OpeningUnchanged => (409, "opening.unchanged"),
            FinancialFailure.OpeningRevisionLimitExceeded => (409, "opening.revision_limit_exceeded"),
            _ => throw new ArgumentOutOfRangeException(nameof(failure))
        };
        return Results.Problem(statusCode: status, title: status >= 500 ? "The financial request could not be completed reliably." : "The financial request was rejected.",
            extensions: new Dictionary<string, object?> { ["code"] = code, ["retrySameKey"] = write && status == 503 });
    }
}
