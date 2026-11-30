using VaultFinance.Api.Endpoints;
using VaultFinance.Infrastructure;
using VaultFinance.Api.Security;
using VaultFinance.Application.Accounts;
using VaultFinance.Api.Contracts.Finance;
using Microsoft.AspNetCore.Diagnostics;

var builder = WebApplication.CreateBuilder(args);

builder.Logging.ClearProviders();
builder.Logging.AddConsole();

builder.Services.AddOpenApi(options => options.AddFinancialDocumentation());
builder.Services.AddInfrastructure(builder.Configuration);
builder.Services.AddScoped<IAccountService, AccountService>();
builder.Services.AddProblemDetails(options => options.CustomizeProblemDetails = context =>
{
    var endpoint = context.HttpContext.GetEndpoint() ?? context.HttpContext.Features.Get<IExceptionHandlerFeature>()?.Endpoint;
    var financial = endpoint?.Metadata.GetMetadata<FinancialEndpointMetadata>();
    if (financial is null) return;
    context.ProblemDetails.Extensions.TryAdd("code", context.ProblemDetails.Status switch
    {
        400 => "financial.invalid_input",
        401 => "authentication_required",
        415 => "unsupported_media_type",
        _ => "financial.request_failed"
    });
    context.ProblemDetails.Extensions.TryAdd("traceId", context.HttpContext.TraceIdentifier);
    if (financial.Write && context.ProblemDetails.Status >= 500)
        context.ProblemDetails.Extensions.TryAdd("retrySameKey", true);
});
builder.Services.AddAuthenticationRateLimits();
builder.Services.AddFinancialHttpPreparation();
builder.WebHost.ConfigureKestrel(options => options.Limits.MaxRequestBodySize = 16_384);

var app = builder.Build();
app.UseExceptionHandler();
app.UseStatusCodePages();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

if (!app.Environment.IsDevelopment())
{
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseRouting();
app.UseAuthentication();
app.UseRateLimiter();
app.UseMiddleware<CsrfProtectionMiddleware>();
app.UseAuthorization();
app.UseAntiforgery();
app.MapAuthenticationEndpoints();
app.MapAccountEndpoints();
app.MapFinancialEndpoints();

app.MapGet("/health", HealthEndpoint.Handle)
    .WithName("GetHealth")
    .WithSummary("Reports API process liveness only.")
    .AllowAnonymous()
    .ShortCircuit();

app.Run();

// Makes the entry point accessible to WebApplicationFactory.
public partial class Program { }
