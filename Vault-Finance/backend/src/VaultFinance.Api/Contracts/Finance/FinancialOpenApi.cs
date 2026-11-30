using System.Text.Json.Nodes;
using Microsoft.AspNetCore.OpenApi;
using Microsoft.OpenApi;
using VaultFinance.Api.Endpoints;

namespace VaultFinance.Api.Contracts.Finance;

public static class FinancialOpenApi
{
    public static OpenApiOptions AddFinancialDocumentation(this OpenApiOptions options)
    {
        options.AddSchemaTransformer((schema, context, _) =>
        {
            if (context.JsonTypeInfo.Type == typeof(PositiveAmount) || context.JsonTypeInfo.Type == typeof(OpeningAmount))
            {
                bool positive = context.JsonTypeInfo.Type == typeof(PositiveAmount);
                schema.Type = JsonSchemaType.String | ((schema.Type ?? 0) & JsonSchemaType.Null);
                schema.Properties = null;
                schema.Required = null;
                schema.Format = null;
                schema.MinLength = 1;
                schema.MaxLength = 64;
                schema.Pattern = positive
                    ? @"^(?=.*[1-9])(0|[1-9][0-9]{0,25})(\.[0-9]{1,2}0*)?$"
                    : @"^(0|[1-9][0-9]{0,25})(\.[0-9]{1,2}0*)?$";
                schema.Description = "Exact invariant decimal STRING, never a JSON number. Maximum 99999999999999999999999999.99; "
                    + (positive ? "minimum 0.01." : "zero permitted.")
                    + " At most two effective fractional digits; insignificant trailing zeros accepted. Responses use exactly two decimals.";
                schema.Examples = [JsonValue.Create("25.50")!];
            }
            return Task.CompletedTask;
        });
        options.AddOperationTransformer((operation, context, _) =>
        {
            var metadata = context.Description.ActionDescriptor.EndpointMetadata.OfType<FinancialEndpointMetadata>().SingleOrDefault();
            if (metadata is null) return Task.CompletedTask;
            operation.Description = "Same-origin HTTPS Identity cookie required. Owner comes only from verified server claims. No query parameters. "
                + (metadata.Write ? "Obtain X-CSRF-TOKEN from GET /api/v1/auth/csrf after login. Strict JSON rejects unknown/duplicate fields. "
                    + "200 confirms a durable receipt, including identical replay. Replay has the same status/body, no replay flag. "
                    + "503 or a lost response requires identical payload and the SAME key; never assume rollback. "
                    + "409 denotes state/key/version conflict, 422 funds/headroom rejection; business rejections persist. "
                    + "Limits: 30/minute/owner, 60/minute/direct-IP, two concurrent writes/owner; local process only."
                    : "Uninitialized: isInitialized=false, amount=null. Initialized zero: isInitialized=true, amount=\"0.00\".");
            operation.Security = [new OpenApiSecurityRequirement { [new OpenApiSecuritySchemeReference("IdentityCookie", context.Document)] = [] }];
            if (metadata.Write)
            {
                operation.Parameters ??= [];
                operation.Parameters.Add(new OpenApiParameter
                {
                    Name = "Idempotency-Key", In = ParameterLocation.Header, Required = true,
                    Description = "Exactly one case-sensitive owner/command-scoped key. Retain it across retries; changed intent conflicts.",
                    Schema = new OpenApiSchema { Type = JsonSchemaType.String, MinLength = 1, MaxLength = 128, Pattern = "^[A-Za-z0-9_-]+$" },
                    Example = JsonValue.Create("synthetic-intent-001")
                });
                operation.Parameters.Add(new OpenApiParameter
                {
                    Name = "X-CSRF-TOKEN", In = ParameterLocation.Header, Required = true,
                    Description = "One identity-bound request token, with its Secure antiforgery cookie. Refresh after login/logout.",
                    Schema = new OpenApiSchema { Type = JsonSchemaType.String }
                });
                if (operation.RequestBody?.Content?.TryGetValue("application/json", out var body) == true)
                    body.Example = JsonNode.Parse(RequestExample(operation.OperationId!));
            }
            if (operation.Responses?.TryGetValue("200", out var success) == true && success.Content?.TryGetValue("application/json", out var response) == true)
                response.Example = JsonNode.Parse(ResponseExample(operation.OperationId!));
            if (operation.Responses is not null)
                foreach (var (status, result) in operation.Responses)
                    if (ErrorDescription(status) is { } description) result.Description = description;
            return Task.CompletedTask;
        });
        options.AddDocumentTransformer((document, _, _) =>
        {
            document.Components ??= new();
            document.Components.SecuritySchemes ??= new Dictionary<string, IOpenApiSecurityScheme>();
            document.Components.SecuritySchemes["IdentityCookie"] = new OpenApiSecurityScheme
            {
                Type = SecuritySchemeType.ApiKey, In = ParameterLocation.Cookie, Name = "__Host-VaultFinance",
                Description = "HttpOnly Secure SameSite=Lax Identity cookie, issued only by login. Mutations also require cookie-bound CSRF."
            };
            return Task.CompletedTask;
        });
        return options;
    }

    private static string? ErrorDescription(string status) => status switch
    {
        "400" => "Invalid input: financial.invalid_input, invalid_idempotency_key, invalid_csrf_token or https_required. No financial write reservation.",
        "401" => "Authentication required: authentication_required. No redirects to an HTML login page.",
        "404" => "financial.resource_not_found: foreign and missing resources are indistinguishable.",
        "409" => "State/intent conflict: account.archived, account.currency_mismatch, opening.already_initialized, account.uninitialized, "
            + "idempotency.conflict, operation.not_reversible, reversal.already_reversed, opening.version_conflict, opening.unchanged, opening.revision_limit_exceeded.",
        "415" => "unsupported_media_type: financial request bodies require application/json.",
        "422" => "Persisted business rejection: funds.insufficient or balance.limit_exceeded. Identical replay remains rejected.",
        "429" => "rate_limit_exceeded. Retry-After only when supplied by the limiter; no financial reservation.",
        "500" => "financial.journal_inconsistent or sanitized financial.request_failed. Never infer that an uncertain write rolled back.",
        "503" => "financial.temporarily_unavailable or financial.commit_outcome_unknown. For writes retry the SAME key and payload (retrySameKey=true).",
        _ => null
    };

    private static string RequestExample(string operation) => operation switch
    {
        "RecordReversal" => """{"reason":"Synthetic correction of recorded activity"}""",
        "RecordTransfer" => """{"sourceAccountId":"11111111-1111-4111-8111-111111111111","destinationAccountId":"22222222-2222-4222-8222-222222222222","amount":"25.50","currency":"DOP","reason":"Synthetic transfer"}""",
        "CorrectOpening" => """{"amount":"80.00","currency":"DOP","expectedRevision":1,"reason":"Synthetic opening correction"}""",
        "InitializeOpening" => """{"amount":"100.00","currency":"DOP","reason":"Synthetic opening"}""",
        _ => """{"amount":"25.50","currency":"DOP","reason":"Synthetic activity"}"""
    };

    private static string ResponseExample(string operation)
    {
        // Examples are generated through the actual public serializers, keeping money as strings.
        var account = Guid.Parse("11111111-1111-4111-8111-111111111111");
        var other = Guid.Parse("22222222-2222-4222-8222-222222222222");
        var batch = Guid.Parse("33333333-3333-4333-8333-333333333333");
        var id = Guid.Parse("44444444-4444-4444-8444-444444444444");
        var utc = new DateTimeOffset(2026, 11, 30, 16, 0, 0, TimeSpan.Zero);
        var date = new DateOnly(2026, 11, 30);
        object receipt = operation switch
        {
            "GetFinancialBalance" => new FinancialBalanceHttpResponse(account, "DOP", true, OpeningAmount.FromDecimal(100m)),
            "InitializeOpening" => new OpeningHttpReceipt(1, account, batch, id, 1, OpeningAmount.FromDecimal(100m), "DOP", utc, date),
            "CorrectOpening" => new OpeningCorrectionHttpReceipt(1, account, batch, 1, 2, other, id, account,
                OpeningAmount.FromDecimal(100m), OpeningAmount.FromDecimal(80m), "DOP", utc, date),
            "RecordTransfer" => new TransferHttpReceipt(1, account, other, batch, id, Domain.FinancialOperations.FinancialOperationKind.Transfer,
                PositiveAmount.FromDecimal(25.50m), "DOP", utc, date),
            "RecordReversal" => new ReversalHttpReceipt(1, other, Domain.FinancialOperations.FinancialOperationKind.Income, batch, id,
                Domain.FinancialOperations.FinancialOperationKind.Reversal, PositiveAmount.FromDecimal(25.50m), "DOP", account, null, utc, date),
            _ => new FinancialEntryHttpReceipt(1, account, batch, id, operation == "RecordIncome"
                ? Domain.FinancialOperations.FinancialOperationKind.Income : Domain.FinancialOperations.FinancialOperationKind.Expense,
                PositiveAmount.FromDecimal(25.50m), "DOP", utc, date)
        };
        return System.Text.Json.JsonSerializer.Serialize(receipt, new System.Text.Json.JsonSerializerOptions(System.Text.Json.JsonSerializerDefaults.Web));
    }
}
