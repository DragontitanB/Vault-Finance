using System.Text.Json.Serialization;
using VaultFinance.Application.FinancialAccounts;
using VaultFinance.Domain.FinancialOperations;

namespace VaultFinance.Api.Contracts.Finance;

// Transport contracts only: account/original path IDs and owner context are supplied separately by the server.
[JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
public sealed record OpeningHttpRequest
{
    public required OpeningAmount Amount { get; init; }
    public required string Currency { get; init; }
    public required string Reason { get; init; }
}

[JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
public sealed record OpeningCorrectionHttpRequest
{
    public required OpeningAmount Amount { get; init; }
    public required string Currency { get; init; }
    [JsonNumberHandling(JsonNumberHandling.Strict)]
    public required int ExpectedRevision { get; init; }
    public required string Reason { get; init; }
}

[JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
public sealed record FinancialEntryHttpRequest
{
    public required PositiveAmount Amount { get; init; }
    public required string Currency { get; init; }
    public string? Reason { get; init; }
}

[JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
public sealed record TransferHttpRequest
{
    public required Guid SourceAccountId { get; init; }
    public required Guid DestinationAccountId { get; init; }
    public required PositiveAmount Amount { get; init; }
    public required string Currency { get; init; }
    public string? Reason { get; init; }
}

[JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]
public sealed record ReversalHttpRequest
{
    public required string Reason { get; init; }
}

public sealed record FinancialBalanceHttpResponse(Guid AccountId, string Currency, bool IsInitialized, OpeningAmount? Amount)
{
    public static FinancialBalanceHttpResponse From(DerivedAccountBalance balance)
    {
        if (balance.IsInitialized != balance.Amount.HasValue) throw new InvalidOperationException("Balance initialization and amount disagree.");
        return new(balance.AccountId, balance.Currency, balance.IsInitialized,
            balance.Amount.HasValue ? OpeningAmount.FromDecimal(balance.Amount.Value) : null);
    }
}

public sealed record OpeningHttpReceipt(int ReceiptVersion, Guid AccountId, Guid BatchId, Guid? OperationId,
    int Revision, OpeningAmount OpeningAmount, string Currency, DateTimeOffset RecordedAtUtc, DateOnly EffectiveDate)
{
    public static OpeningHttpReceipt From(OpeningReceipt r) => new(r.ReceiptVersion, r.AccountId, r.BatchId, r.OperationId,
        r.Revision, Finance.OpeningAmount.FromDecimal(r.OpeningAmount), r.Currency, r.RecordedAtUtc, r.EffectiveDate);
}

public sealed record FinancialEntryHttpReceipt(int ReceiptVersion, Guid AccountId, Guid BatchId, Guid OperationId,
    FinancialOperationKind Kind, PositiveAmount Amount, string Currency, DateTimeOffset RecordedAtUtc, DateOnly EffectiveDate)
{
    public static FinancialEntryHttpReceipt From(FinancialEntryReceipt r) => new(r.ReceiptVersion, r.AccountId, r.BatchId,
        r.OperationId, r.Kind, PositiveAmount.FromDecimal(r.Amount), r.Currency, r.RecordedAtUtc, r.EffectiveDate);
}

public sealed record TransferHttpReceipt(int ReceiptVersion, Guid SourceAccountId, Guid DestinationAccountId,
    Guid BatchId, Guid OperationId, FinancialOperationKind Kind, PositiveAmount Amount, string Currency,
    DateTimeOffset RecordedAtUtc, DateOnly EffectiveDate)
{
    public static TransferHttpReceipt From(FinancialTransferReceipt r) => new(r.ReceiptVersion, r.SourceAccountId,
        r.DestinationAccountId, r.BatchId, r.OperationId, r.Kind, PositiveAmount.FromDecimal(r.Amount), r.Currency, r.RecordedAtUtc, r.EffectiveDate);
}

public sealed record ReversalHttpReceipt(int ReceiptVersion, Guid OriginalOperationId, FinancialOperationKind OriginalOperationKind,
    Guid BatchId, Guid OperationId, FinancialOperationKind Kind, PositiveAmount Amount, string Currency,
    Guid? DebitAccountId, Guid? CreditAccountId, DateTimeOffset RecordedAtUtc, DateOnly EffectiveDate)
{
    public static ReversalHttpReceipt From(FinancialReversalReceipt r) => new(r.ReceiptVersion, r.OriginalOperationId,
        r.OriginalOperationKind, r.BatchId, r.OperationId, r.Kind, PositiveAmount.FromDecimal(r.Amount), r.Currency,
        r.DebitAccountId, r.CreditAccountId, r.RecordedAtUtc, r.EffectiveDate);
}

public sealed record OpeningCorrectionHttpReceipt(int ReceiptVersion, Guid AccountId, Guid BatchId, int PreviousRevision,
    int Revision, Guid? PreviousOpeningOperationId, Guid? CompensationOperationId, Guid? OpeningOperationId,
    OpeningAmount PreviousOpeningAmount, OpeningAmount OpeningAmount, string Currency,
    DateTimeOffset RecordedAtUtc, DateOnly EffectiveDate)
{
    public static OpeningCorrectionHttpReceipt From(OpeningCorrectionReceipt r) => new(r.ReceiptVersion, r.AccountId,
        r.BatchId, r.PreviousRevision, r.Revision, r.PreviousOpeningOperationId, r.CompensationOperationId,
        r.OpeningOperationId, Finance.OpeningAmount.FromDecimal(r.PreviousOpeningAmount),
        Finance.OpeningAmount.FromDecimal(r.OpeningAmount), r.Currency, r.RecordedAtUtc, r.EffectiveDate);
}
