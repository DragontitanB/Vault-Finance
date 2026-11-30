using VaultFinance.Api.Contracts.Finance;
using VaultFinance.Api.Security;
using VaultFinance.Application.FinancialAccounts;

namespace VaultFinance.Api.Endpoints;

public static class FinancialEndpoints
{
    public static IEndpointRouteBuilder MapFinancialEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1").WithTags("Finance");
        Describe<OpeningHttpReceipt>(group.MapPost("/accounts/{id:guid}/opening", Opening), "InitializeOpening",
            "Initialize a zero or positive financial opening.").RequireFinancialWrite();
        Describe<FinancialBalanceHttpResponse>(group.MapGet("/accounts/{id:guid}/balance", Balance), "GetFinancialBalance",
            "Read the owned account's current derived balance, including initialization state.", false).RequireFinancialRead();
        Describe<FinancialEntryHttpReceipt>(group.MapPost("/accounts/{id:guid}/income", Income), "RecordIncome",
            "Record a positive income.").RequireFinancialWrite();
        Describe<FinancialEntryHttpReceipt>(group.MapPost("/accounts/{id:guid}/expense", Expense), "RecordExpense",
            "Record a positive expense, subject to available funds.").RequireFinancialWrite();
        Describe<TransferHttpReceipt>(group.MapPost("/transfers", Transfer), "RecordTransfer",
            "Transfer between two distinct owned, initialized, same-currency accounts.").RequireFinancialWrite();
        Describe<ReversalHttpReceipt>(group.MapPost("/operations/{id:guid}/reversal", Reversal), "RecordReversal",
            "Fully compensate a persisted Income, Expense or Transfer.").RequireFinancialWrite();
        Describe<OpeningCorrectionHttpReceipt>(group.MapPost("/accounts/{id:guid}/opening/corrections", Correction), "CorrectOpening",
            "Atomically replace the current opening, checking the expected revision.").RequireFinancialWrite();
        return endpoints;
    }

    private static RouteHandlerBuilder Describe<T>(RouteHandlerBuilder route, string name, string summary, bool write = true)
    {
        route.WithName(name).WithSummary(summary).WithMetadata(new FinancialEndpointMetadata(write))
            .Produces<T>().ProducesProblem(400).ProducesProblem(401).ProducesProblem(404)
            .ProducesProblem(409).ProducesProblem(500).ProducesProblem(503);
        if (write) route.ProducesProblem(422).ProducesProblem(429).ProducesProblem(415);
        return route;
    }

    private static async Task<IResult> Opening(Guid id, OpeningHttpRequest request, HttpContext http,
        IFinancialAccountService service, CancellationToken cancellationToken)
    {
        var context = http.GetFinancialRequestContext();
        var result = await service.InitializeOpeningAsync(context.Owner,
            new(id, request.Amount.Value, request.Currency, request.Reason), context.IdempotencyKey, cancellationToken);
        return result.Failure is { } failure ? FinancialHttpErrors.From(failure, result.Errors)
            : Results.Ok(OpeningHttpReceipt.From(result.Receipt ?? throw Unconfirmed()));
    }

    private static async Task<IResult> Balance(Guid id, HttpContext http, IFinancialAccountService service, CancellationToken cancellationToken)
    {
        var result = await service.GetBalanceAsync(http.GetFinancialOwner(), id, cancellationToken);
        return result.Failure is { } failure ? FinancialHttpErrors.From(failure, write: false)
            : Results.Ok(FinancialBalanceHttpResponse.From(result.Balance ?? throw Unconfirmed()));
    }

    private static Task<IResult> Income(Guid id, FinancialEntryHttpRequest request, HttpContext http,
        IFinancialAccountService service, CancellationToken cancellationToken) => Entry(id, request, http, service, true, cancellationToken);

    private static Task<IResult> Expense(Guid id, FinancialEntryHttpRequest request, HttpContext http,
        IFinancialAccountService service, CancellationToken cancellationToken) => Entry(id, request, http, service, false, cancellationToken);

    private static async Task<IResult> Entry(Guid id, FinancialEntryHttpRequest request, HttpContext http,
        IFinancialAccountService service, bool income, CancellationToken cancellationToken)
    {
        var context = http.GetFinancialRequestContext();
        var input = new FinancialEntryRequest(id, request.Amount.Value, request.Currency, request.Reason);
        var result = income
            ? await service.RecordIncomeAsync(context.Owner, input, context.IdempotencyKey, cancellationToken)
            : await service.RecordExpenseAsync(context.Owner, input, context.IdempotencyKey, cancellationToken);
        return result.Failure is { } failure ? FinancialHttpErrors.From(failure, result.Errors)
            : Results.Ok(FinancialEntryHttpReceipt.From(result.Receipt ?? throw Unconfirmed()));
    }

    private static async Task<IResult> Transfer(TransferHttpRequest request, HttpContext http,
        IFinancialAccountService service, CancellationToken cancellationToken)
    {
        var context = http.GetFinancialRequestContext();
        var result = await service.RecordTransferAsync(context.Owner,
            new(request.SourceAccountId, request.DestinationAccountId, request.Amount.Value, request.Currency, request.Reason),
            context.IdempotencyKey, cancellationToken);
        return result.Failure is { } failure ? FinancialHttpErrors.From(failure, result.Errors)
            : Results.Ok(TransferHttpReceipt.From(result.Receipt ?? throw Unconfirmed()));
    }

    private static async Task<IResult> Reversal(Guid id, ReversalHttpRequest request, HttpContext http,
        IFinancialAccountService service, CancellationToken cancellationToken)
    {
        var context = http.GetFinancialRequestContext();
        var result = await service.RecordReversalAsync(context.Owner, new(id, request.Reason), context.IdempotencyKey, cancellationToken);
        return result.Failure is { } failure ? FinancialHttpErrors.From(failure, result.Errors)
            : Results.Ok(ReversalHttpReceipt.From(result.Receipt ?? throw Unconfirmed()));
    }

    private static async Task<IResult> Correction(Guid id, OpeningCorrectionHttpRequest request, HttpContext http,
        IFinancialAccountService service, CancellationToken cancellationToken)
    {
        var context = http.GetFinancialRequestContext();
        var result = await service.CorrectOpeningAsync(context.Owner,
            new(id, request.Amount.Value, request.Currency, request.ExpectedRevision, request.Reason), context.IdempotencyKey, cancellationToken);
        return result.Failure is { } failure ? FinancialHttpErrors.From(failure, result.Errors)
            : Results.Ok(OpeningCorrectionHttpReceipt.From(result.Receipt ?? throw Unconfirmed()));
    }

    private static InvalidOperationException Unconfirmed() => new("A financial outcome has no confirmed receipt.");
}

public sealed record FinancialEndpointMetadata(bool Write);
