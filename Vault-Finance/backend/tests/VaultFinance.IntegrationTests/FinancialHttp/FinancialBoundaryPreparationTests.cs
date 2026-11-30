using System.Net;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text.Encodings.Web;
using System.Text.Json;
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using VaultFinance.Api.Contracts.Finance;
using VaultFinance.Api.Security;
using VaultFinance.Application.FinancialAccounts;

namespace VaultFinance.IntegrationTests.FinancialHttp;

// Probe-only test host: no financial service, database, business operation or production route is mapped.
public sealed class FinancialBoundaryPreparationTests
{
    [Theory]
    [InlineData("anonymous", HttpStatusCode.Unauthorized)]
    [InlineData("invalid-owner", HttpStatusCode.Unauthorized)]
    [InlineData("missing-csrf", HttpStatusCode.BadRequest)]
    [InlineData("invalid-csrf", HttpStatusCode.BadRequest)]
    [InlineData("missing-key", HttpStatusCode.BadRequest)]
    [InlineData("duplicate-key", HttpStatusCode.BadRequest)]
    [InlineData("invalid-key", HttpStatusCode.BadRequest)]
    [InlineData("oversized-key", HttpStatusCode.BadRequest)]
    [InlineData("numeric-money", HttpStatusCode.BadRequest)]
    [InlineData("spoofed-owner", HttpStatusCode.BadRequest)]
    [InlineData("valid", HttpStatusCode.OK)]
    public async Task Convention_RequiresClaimsCsrfStrictMoneyAndExactlyOneKey(string scenario, HttpStatusCode expected)
    {
        await using var host = await ProbeHost.CreateAsync(); using var client = host.Client(); Guid owner = Guid.NewGuid();
        if (scenario != "anonymous") client.DefaultRequestHeaders.Add("X-Test-Owner", scenario == "invalid-owner" ? "bad" : owner.ToString());
        if (scenario != "missing-csrf") await Csrf(client);
        if (scenario == "invalid-csrf") { client.DefaultRequestHeaders.Remove("X-CSRF-TOKEN"); client.DefaultRequestHeaders.Add("X-CSRF-TOKEN", "invalid"); }
        if (scenario != "missing-key") client.DefaultRequestHeaders.Add("Idempotency-Key", scenario == "invalid-key" ? "space key" : scenario == "oversized-key" ? new string('a', 129) : "synthetic-key");
        if (scenario == "duplicate-key") client.DefaultRequestHeaders.Add("Idempotency-Key", "another");
        string json = scenario == "numeric-money" ? "{\"amount\":0.01,\"currency\":\"USD\"}" : scenario == "spoofed-owner"
            ? "{\"amount\":\"0.01\",\"currency\":\"USD\",\"ownerId\":\"spoofed\"}" : "{\"amount\":\"0.01\",\"currency\":\"USD\"}";
        using var response = await client.PostAsync("/api/test-boundary", new StringContent(json, System.Text.Encoding.UTF8, "application/json"));
        Assert.Equal(expected, response.StatusCode); Assert.Equal(scenario == "valid" ? 1 : 0, host.Handled);
        if (scenario == "valid")
        {
            using var result = JsonDocument.Parse(await response.Content.ReadAsStringAsync()); Assert.Equal(owner, result.RootElement.GetProperty("ownerId").GetGuid());
        }
    }

    [Theory]
    [InlineData(true, 30)]
    [InlineData(false, 60)]
    public async Task Budgets_ApplyPerOwnerAndPerIp(bool sameOwner, int budget)
    {
        await using var host = await ProbeHost.CreateAsync(); using var client = host.Client();
        string owner = Guid.NewGuid().ToString(); client.DefaultRequestHeaders.Add("Idempotency-Key", "synthetic");
        for (int i = 0; i <= budget; i++)
        {
            client.DefaultRequestHeaders.Remove("X-Test-Owner"); client.DefaultRequestHeaders.Add("X-Test-Owner", sameOwner ? owner : Guid.NewGuid().ToString());
            await Csrf(client);
            using var response = await client.PostAsJsonAsync("/api/test-boundary", new { amount = "0.01", currency = "USD" });
            Assert.Equal(i < budget ? HttpStatusCode.OK : HttpStatusCode.TooManyRequests, response.StatusCode);
        }
        Assert.Equal(budget, host.Handled);
    }

    [Fact]
    public async Task ConcurrencyBudget_BlocksThirdRequestUntilTwoObservedHandlersComplete()
    {
        await using var host = await ProbeHost.CreateAsync(); using var client = host.Client();
        client.DefaultRequestHeaders.Add("X-Test-Owner", Guid.NewGuid().ToString()); client.DefaultRequestHeaders.Add("Idempotency-Key", "synthetic");
        await Csrf(client); client.DefaultRequestHeaders.Add("X-Test-Hold", "true");
        var first = client.PostAsJsonAsync("/api/test-boundary", new { amount = "0.01", currency = "USD" });
        var second = client.PostAsJsonAsync("/api/test-boundary", new { amount = "0.01", currency = "USD" });
        try
        {
            await host.Entered.Task.WaitAsync(TimeSpan.FromSeconds(5));
            using var third = await client.PostAsJsonAsync("/api/test-boundary", new { amount = "0.01", currency = "USD" });
            Assert.Equal(HttpStatusCode.TooManyRequests, third.StatusCode); Assert.False(first.IsCompleted); Assert.False(second.IsCompleted);
        }
        finally { host.Release.TrySetResult(); }
        foreach (var response in await Task.WhenAll(first, second)) { using (response) Assert.Equal(HttpStatusCode.OK, response.StatusCode); }
    }

    public static IEnumerable<object[]> Failures() => Enum.GetValues<FinancialFailure>().Select(f => new object[] { f });
    [Theory]
    [MemberData(nameof(Failures))]
    public async Task FinancialErrors_HaveStableSanitizedCodesAndUnknownNeverClaimsRollback(FinancialFailure failure)
    {
        var services = new ServiceCollection(); services.AddLogging(); services.AddProblemDetails(); services.AddFinancialHttpPreparation();
        using var provider = services.BuildServiceProvider(); var context = new DefaultHttpContext { RequestServices = provider };
        context.Response.Body = new MemoryStream(); await FinancialHttpErrors.From(failure).ExecuteAsync(context);
        context.Response.Body.Position = 0; using var json = await JsonDocument.ParseAsync(context.Response.Body);
        Assert.Equal(context.Response.StatusCode, json.RootElement.GetProperty("status").GetInt32());
        int expected = failure switch
        {
            FinancialFailure.InvalidInput => 400, FinancialFailure.NotFound => 404,
            FinancialFailure.InsufficientFunds or FinancialFailure.BalanceLimitExceeded => 422,
            FinancialFailure.TemporarilyUnavailable or FinancialFailure.CommitOutcomeUnknown => 503,
            FinancialFailure.JournalInconsistent => 500, _ => 409
        };
        Assert.Equal(expected, context.Response.StatusCode);
        Assert.False(string.IsNullOrWhiteSpace(json.RootElement.GetProperty("code").GetString()));
        Assert.False(json.RootElement.TryGetProperty("exception", out _));
        if (failure == FinancialFailure.CommitOutcomeUnknown)
        {
            Assert.Equal(503, context.Response.StatusCode); Assert.Equal("financial.commit_outcome_unknown", json.RootElement.GetProperty("code").GetString());
            Assert.True(json.RootElement.GetProperty("retrySameKey").GetBoolean());
        }
    }

    private static async Task Csrf(HttpClient client)
    {
        using var response = await client.GetAsync("/api/test-csrf");
        if (response.Headers.TryGetValues("Set-Cookie", out var values))
        { client.DefaultRequestHeaders.Remove("Cookie"); client.DefaultRequestHeaders.Add("Cookie", values.Single().Split(';')[0]); }
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync()); client.DefaultRequestHeaders.Remove("X-CSRF-TOKEN");
        client.DefaultRequestHeaders.Add("X-CSRF-TOKEN", json.RootElement.GetProperty("token").GetString());
    }

    private sealed class ProbeHost : IAsyncDisposable
    {
        public TestServer Server => application.GetTestServer();
        public int Handled;
        public TaskCompletionSource Entered { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public TaskCompletionSource Release { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        private readonly WebApplication application;
        private ProbeHost()
        {
            var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = "Development" });
            builder.Logging.ClearProviders();
            builder.WebHost.UseTestServer();
            var services = builder.Services;
            services.AddDataProtection().UseEphemeralDataProtectionProvider();
            services.AddRouting(); services.AddProblemDetails(); services.AddAuthorization(); services.AddAuthentication("test").AddScheme<AuthenticationSchemeOptions, ProbeAuthentication>("test", _ => { });
            services.AddAntiforgery(options => { options.HeaderName = "X-CSRF-TOKEN"; options.Cookie.SecurePolicy = CookieSecurePolicy.Always; });
            services.AddAuthenticationRateLimits(); services.AddFinancialHttpPreparation();
            var app = builder.Build();
            app.UseRouting(); app.UseAuthentication(); app.UseRateLimiter(); app.UseMiddleware<CsrfProtectionMiddleware>(); app.UseAuthorization();
            app.MapGet("/api/test-csrf", (HttpContext c, IAntiforgery anti) => Results.Ok(new { token = anti.GetAndStoreTokens(c).RequestToken })).AllowAnonymous();
            app.MapPost("/api/test-boundary", async (HttpContext c, FinancialEntryHttpRequest request) =>
            {
                int handled = Interlocked.Increment(ref Handled);
                if (c.Request.Headers.ContainsKey("X-Test-Hold"))
                { if (handled == 2) Entered.TrySetResult(); await Release.Task.WaitAsync(c.RequestAborted); }
                return Results.Ok(new { ownerId = c.GetFinancialRequestContext().Owner.UserId });
            }).RequireFinancialWrite();
            application = app;
        }
        public static async Task<ProbeHost> CreateAsync() { var host = new ProbeHost(); await host.application.StartAsync(); return host; }
        public HttpClient Client() { var client = Server.CreateClient(); client.BaseAddress = new("https://localhost"); client.Timeout = TimeSpan.FromSeconds(10); return client; }
        public ValueTask DisposeAsync() => application.DisposeAsync();
    }
    private sealed class ProbeAuthentication(IOptionsMonitor<AuthenticationSchemeOptions> options, ILoggerFactory logger, UrlEncoder encoder)
        : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
    {
        protected override Task<AuthenticateResult> HandleAuthenticateAsync()
        {
            string? owner = Request.Headers["X-Test-Owner"].FirstOrDefault();
            return Task.FromResult(owner is null ? AuthenticateResult.NoResult() : AuthenticateResult.Success(new AuthenticationTicket(
                new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, owner)], "test")), "test")));
        }
    }
}
