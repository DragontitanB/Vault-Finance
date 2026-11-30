using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.RateLimiting;
using VaultFinance.Application.FinancialAccounts;

namespace VaultFinance.Api.Security;

public sealed record FinancialRequestContext(FinancialOwner Owner, string IdempotencyKey);

// Shared boundary for all financial routes; SQL remains the authority for financial rules.
public static class FinancialHttpPreparation
{
    public const string WritePolicy = "financial-write";
    private sealed class FinancialWriteMarker;
    private static readonly object ContextKey = new();

    public static IServiceCollection AddFinancialHttpPreparation(this IServiceCollection services)
    {
        services.ConfigureHttpJsonOptions(options => options.SerializerOptions.AllowDuplicateProperties = false);
        services.AddRateLimiter(options =>
        {
            options.GlobalLimiter = PartitionedRateLimiter.CreateChained(
                // Reject an exhausted owner before charging the coarse shared-IP safety budget.
                PartitionedRateLimiter.Create<HttpContext, string>(context => Window(context, byOwner: true, permits: 30)),
                PartitionedRateLimiter.Create<HttpContext, string>(context => Window(context, byOwner: false, permits: 60)));
            options.AddPolicy(WritePolicy, context => RateLimitPartition.GetConcurrencyLimiter(
                OwnerKey(context), _ => new ConcurrencyLimiterOptions { PermitLimit = 2, QueueLimit = 0 }));
        });
        return services;
    }

    public static RouteHandlerBuilder RequireFinancialWrite(this RouteHandlerBuilder endpoint) =>
        endpoint.RequireAuthorization().WithMetadata(new FinancialWriteMarker()).RequireRateLimiting(WritePolicy)
            .AddEndpointFilter(async (context, next) =>
            {
                var http = context.HttpContext;
                if (!TryOwner(http.User, out var owner))
                    return Results.Problem(statusCode: 401, title: "Authentication is required.");
                if (!http.Request.Path.StartsWithSegments("/api") || !HttpMethods.IsPost(http.Request.Method))
                    return Results.Problem(statusCode: 500, title: "Invalid financial route configuration.");
                if (http.Request.Query.Count != 0) return InvalidQuery();
                if (!http.Request.Headers.TryGetValue("Idempotency-Key", out var values) || values.Count != 1 || !ValidKey(values[0]))
                    return Results.Problem(statusCode: 400, title: "A valid Idempotency-Key header is required.",
                        extensions: new Dictionary<string, object?> { ["code"] = "invalid_idempotency_key" });
                http.Items[ContextKey] = new FinancialRequestContext(owner!, values[0]!);
                return await next(context);
            });

    public static RouteHandlerBuilder RequireFinancialRead(this RouteHandlerBuilder endpoint) =>
        endpoint.RequireAuthorization().AddEndpointFilter(async (context, next) =>
        {
            if (!TryOwner(context.HttpContext.User, out _))
                return Results.Problem(statusCode: 401, title: "Authentication is required.");
            if (context.HttpContext.Request.Query.Count != 0) return InvalidQuery();
            return await next(context);
        });

    public static FinancialOwner GetFinancialOwner(this HttpContext context) =>
        TryOwner(context.User, out var owner) ? owner! : throw new InvalidOperationException("A verified financial owner is required.");

    private static IResult InvalidQuery() => Results.Problem(statusCode: 400,
        title: "Financial routes do not accept query parameters.",
        extensions: new Dictionary<string, object?> { ["code"] = "financial.invalid_input" });

    public static FinancialRequestContext GetFinancialRequestContext(this HttpContext context) =>
        context.Items.TryGetValue(ContextKey, out var value) && value is FinancialRequestContext financial
            ? financial : throw new InvalidOperationException("RequireFinancialWrite must run before accessing financial context.");

    private static bool ValidKey(string? key) => !string.IsNullOrEmpty(key) && key.Length <= 128 &&
        key.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_');
    private static bool TryOwner(ClaimsPrincipal principal, out FinancialOwner? owner)
    {
        owner = null;
        var claims = principal.FindAll(ClaimTypes.NameIdentifier).ToArray();
        if (principal.Identity?.IsAuthenticated != true || claims.Length != 1 || !Guid.TryParse(claims[0].Value, out var id) || id == Guid.Empty) return false;
        owner = new(id); return true;
    }
    private static string OwnerKey(HttpContext context) => TryOwner(context.User, out var owner) ? owner!.UserId.ToString("D") : "anonymous";
    private static RateLimitPartition<string> Window(HttpContext context, bool byOwner, int permits)
    {
        if (context.GetEndpoint()?.Metadata.GetMetadata<FinancialWriteMarker>() is null)
            return RateLimitPartition.GetNoLimiter("not-financial");
        return RateLimitPartition.GetSlidingWindowLimiter(byOwner ? OwnerKey(context) : context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            _ => new SlidingWindowRateLimiterOptions { PermitLimit = permits, Window = TimeSpan.FromMinutes(1), SegmentsPerWindow = 4, QueueLimit = 0, AutoReplenishment = true });
    }
}
