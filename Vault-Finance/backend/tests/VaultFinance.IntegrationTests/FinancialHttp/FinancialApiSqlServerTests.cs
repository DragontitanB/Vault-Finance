using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using VaultFinance.IntegrationTests.Authentication;
using VaultFinance.IntegrationTests.Persistence;

namespace VaultFinance.IntegrationTests.FinancialHttp;

// Real cookie/CSRF pipeline and committed synthetic users. Every writer attempt opens its own SQL session.
[Collection(FinancialSqlProtocolCollection.Name)]
public sealed partial class FinancialApiSqlServerTests(SqlServerFixture fixture) : IClassFixture<SqlServerFixture>, IAsyncLifetime
{
    private IndependentAuthenticationApiFactory factory = null!;
    private string connectionString = null!;
    private readonly List<HttpClient> clients = [];
    private const string Maximum = "99999999999999999999999999.99";

    public Task InitializeAsync()
    {
        if (Environment.GetEnvironmentVariable("VAULTFINANCE_SQL_TESTS") != "1") return Task.CompletedTask;
        _ = fixture.Provider;
        connectionString = new SqlConnectionStringBuilder(SqlTestDatabase.ReadConnectionString())
        { ApplicationName = "VaultFinance.FinancialHttp." + Guid.NewGuid().ToString("N"), Pooling = false }.ConnectionString;
        factory = new(connectionString);
        return Task.CompletedTask;
    }

    public async Task DisposeAsync()
    {
        foreach (var client in clients) client.Dispose();
        if (factory is not null) await factory.DisposeAsync();
    }

    private HttpClient Client()
    {
        var client = factory.CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new("https://localhost"), AllowAutoRedirect = false });
        clients.Add(client); return client;
    }

    private async Task<HttpClient> User()
    {
        var client = Client();
        await RuntimePermissionsSqlServerTests.RefreshCsrf(client);
        string email = $"http-finance-{Guid.NewGuid():N}@example.invalid";
        string password = Convert.ToHexString(RandomNumberGenerator.GetBytes(20));
        using var registered = await client.PostAsJsonAsync("/api/v1/auth/register", new { email, password });
        Assert.True(registered.StatusCode == HttpStatusCode.Created, factory.FailureDiagnostics.Describe());
        using var login = await client.PostAsJsonAsync("/api/v1/auth/login", new { email, password });
        Assert.True(login.StatusCode == HttpStatusCode.OK, factory.FailureDiagnostics.Describe());
        await RuntimePermissionsSqlServerTests.RefreshCsrf(client);
        return client;
    }

    private static async Task<Guid> Account(HttpClient client, string currency = "DOP")
    {
        using var created = await client.PostAsJsonAsync("/api/v1/accounts", new { name = "Synthetic HTTP account", currency });
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var body = await Json(created); return body.GetProperty("id").GetGuid();
    }

    private static string Path(Guid account, string action) => $"/api/v1/accounts/{account:D}/{action}";
    private static string Entry(string amount = "25.50", string currency = "DOP") => JsonSerializer.Serialize(new { amount, currency, reason = "Synthetic HTTP activity" });
    private static string Transfer(Guid source, Guid destination) => JsonSerializer.Serialize(new
        { sourceAccountId = source, destinationAccountId = destination, amount = "25.50", currency = "DOP", reason = "Synthetic HTTP transfer" });
    private static string Correction(int revision, string amount = "80.00") => JsonSerializer.Serialize(new
        { amount, currency = "DOP", expectedRevision = revision, reason = "Synthetic HTTP correction" });
    private const string Inverse = """{"reason":"Synthetic HTTP reversal"}""";
    private static async Task<JsonElement> Json(HttpResponseMessage response)
    {
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        return document.RootElement.Clone();
    }

    private static Task<HttpResponseMessage> Post(HttpClient client, string path, string body, string? key = "fresh-key")
    {
        var request = new HttpRequestMessage(HttpMethod.Post, path) { Content = new StringContent(body, Encoding.UTF8, "application/json") };
        if (key is not null) request.Headers.TryAddWithoutValidation("Idempotency-Key", key);
        return SendAndDispose(client, request);
    }
    private static async Task<HttpResponseMessage> SendAndDispose(HttpClient client, HttpRequestMessage request)
    {
        using (request) return await client.SendAsync(request);
    }
    private static async Task<JsonElement> Ok(Task<HttpResponseMessage> task)
    {
        using var response = await task;
        string body = await response.Content.ReadAsStringAsync();
        Assert.True(response.StatusCode == HttpStatusCode.OK, $"Expected 200; received {(int)response.StatusCode}: {body}");
        Assert.Null(response.Headers.Location);
        Assert.Contains("no-store", response.Headers.CacheControl!.ToString());
        using var document = JsonDocument.Parse(body);
        return document.RootElement.Clone();
    }
    private static async Task Error(Task<HttpResponseMessage> task, HttpStatusCode status, string? code = null)
    {
        using var response = await task; Assert.Equal(status, response.StatusCode);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
        var body = await Json(response); Assert.Equal((int)status, body.GetProperty("status").GetInt32());
        if (code is not null) Assert.Equal(code, body.GetProperty("code").GetString());
        var text = body.GetRawText();
        Assert.DoesNotContain("SqlException", text); Assert.DoesNotContain("PasswordHash", text);
        Assert.DoesNotContain("ConnectionString", text); Assert.False(body.TryGetProperty("exception", out _));
    }

    [SqlServerTheory]
    [InlineData("0.00", "DOP")]
    [InlineData("100.00", "DOP")]
    [InlineData("0.01", "USD")]
    [InlineData(Maximum, "USD")]
    public async Task OpeningAndBalance_AreExactAndDistinguishUninitializedZero(string amount, string currency)
    {
        var client = await User(); Guid account = await Account(client, currency);
        var before = await Ok(client.GetAsync(Path(account, "balance")));
        Assert.False(before.GetProperty("isInitialized").GetBoolean()); Assert.Equal(JsonValueKind.Null, before.GetProperty("amount").ValueKind);
        var posted = await Ok(Post(client, Path(account, "opening"), Entry(amount, currency)));
        Assert.Equal(posted.GetRawText(), (await Ok(Post(client, Path(account, "opening"), Entry(amount, currency)))).GetRawText());
        Assert.Equal(amount, posted.GetProperty("openingAmount").GetString()); Assert.Equal(1, posted.GetProperty("revision").GetInt32());
        Assert.Equal(amount == "0.00", posted.GetProperty("operationId").ValueKind == JsonValueKind.Null);
        var after = await Ok(client.GetAsync(Path(account, "balance")));
        Assert.True(after.GetProperty("isInitialized").GetBoolean()); Assert.Equal(amount, after.GetProperty("amount").GetString());
        Assert.Equal(currency, after.GetProperty("currency").GetString());
    }

    [SqlServerTheory]
    [InlineData("income")]
    [InlineData("expense")]
    [InlineData("transfer")]
    public async Task EntriesTransfersAndTheirReversals_PreserveFundsAndHistoricalReceipts(string action)
    {
        var client = await User(); Guid a = await Account(client), b = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("100.00"), "open-a"));
        await Ok(Post(client, Path(b, "opening"), Entry("0.00"), "open-b"));
        string path = action == "transfer" ? "/api/v1/transfers" : Path(a, action);
        string input = action == "transfer" ? Transfer(a, b) : Entry();
        var original = await Ok(Post(client, path, input, "activity"));
        Assert.Equal("25.50", original.GetProperty("amount").GetString());
        Assert.Equal(action == "income" ? 125.50m : 74.50m, await Balance(client, a));
        if (action == "transfer") Assert.Equal(100m, await Balance(client, a) + await Balance(client, b));
        Guid id = original.GetProperty("operationId").GetGuid();
        string reversalPath = $"/api/v1/operations/{id:D}/reversal";
        var reversed = await Ok(Post(client, reversalPath, Inverse, "reverse"));
        Assert.Equal(id, reversed.GetProperty("originalOperationId").GetGuid());
        Assert.Equal("25.50", reversed.GetProperty("amount").GetString());
        Assert.Equal(100m, await Balance(client, a)); Assert.Equal(0m, await Balance(client, b));
        Assert.Equal(original.GetRawText(), (await Ok(Post(client, path, input, "activity"))).GetRawText());
        Assert.Equal(reversed.GetRawText(), (await Ok(Post(client, reversalPath, Inverse, "reverse"))).GetRawText());
        await Error(Post(client, reversalPath, Inverse, "second-inverse"), HttpStatusCode.Conflict, "reversal.already_reversed");
        await AssertCanonical(a, b, action == "transfer" ? 4 : 2, 100m);
    }

    [SqlServerFact]
    public async Task ExactAvailableExpenseAndPersistentRejection_RequireANewIntentForReevaluation()
    {
        var client = await User(); Guid a = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("25.50"), "open"));
        await Ok(Post(client, Path(a, "expense"), Entry(), "all")); Assert.Equal(0m, await Balance(client, a));
        await Error(Post(client, Path(a, "expense"), Entry(), "rejected"), HttpStatusCode.UnprocessableEntity, "funds.insufficient");
        await Ok(Post(client, Path(a, "income"), Entry(), "funds"));
        await Error(Post(client, Path(a, "expense"), Entry(), "rejected"), HttpStatusCode.UnprocessableEntity, "funds.insufficient");
        await Ok(Post(client, Path(a, "expense"), Entry(), "new-intent")); Assert.Equal(0m, await Balance(client, a));
    }

    [SqlServerFact]
    public async Task Correction_ValidatesFinalBatchAndExpectedRevisionAndReplaysHistoricalResult()
    {
        var client = await User(); Guid a = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("100.00"), "open"));
        await Ok(Post(client, Path(a, "expense"), Entry("80.00"), "spend"));
        var corrected = await Ok(Post(client, Path(a, "opening/corrections"), Correction(1), "correct"));
        Assert.Equal(2, corrected.GetProperty("revision").GetInt32()); Assert.Equal("100.00", corrected.GetProperty("previousOpeningAmount").GetString());
        Assert.Equal(0m, await Balance(client, a));
        await Error(Post(client, Path(a, "opening/corrections"), Correction(1, "90.00"), "stale"), HttpStatusCode.Conflict, "opening.version_conflict");
        await Ok(Post(client, Path(a, "opening/corrections"), Correction(2, "90.00"), "later"));
        Assert.Equal(corrected.GetRawText(), (await Ok(Post(client, Path(a, "opening/corrections"), Correction(1), "correct"))).GetRawText());
        await Error(Post(client, Path(a, "opening/corrections"), Correction(2), "correct"), HttpStatusCode.Conflict, "idempotency.conflict");
        Assert.Equal(10m, await Balance(client, a));
    }

    private static async Task<decimal> Balance(HttpClient client, Guid id) => decimal.Parse(
        (await Ok(client.GetAsync(Path(id, "balance")))).GetProperty("amount").GetString()!, CultureInfo.InvariantCulture);

    // Independent canonical reconstruction, NOT the production effects view or balance procedure.
    private async Task AssertCanonical(Guid a, Guid b, int effects, decimal expectedTotal)
    {
        await using var connection = new SqlConnection(connectionString); await connection.OpenAsync();
        await using var command = connection.CreateCommand();
        command.CommandText = """
            SELECT o.Kind,o.Amount,o.SourceAccountId,o.DestinationAccountId,
                   p.Kind,p.Amount,p.SourceAccountId,p.DestinationAccountId
            FROM dbo.FinancialOperations o LEFT JOIN dbo.FinancialOperations p ON p.Id=o.OriginalOperationId
            WHERE o.SourceAccountId IN (@a,@b) OR o.DestinationAccountId IN (@a,@b)
               OR p.SourceAccountId IN (@a,@b) OR p.DestinationAccountId IN (@a,@b);
            """;
        command.Parameters.AddWithValue("@a", a); command.Parameters.AddWithValue("@b", b);
        await using var rows = await command.ExecuteReaderAsync(); decimal total = 0m; int count = 0;
        while (await rows.ReadAsync())
        {
            bool reversal = rows.GetInt32(0) == 5; int offset = reversal ? 4 : 0;
            decimal amount = rows.GetDecimal(offset + 1) * (reversal ? -1m : 1m);
            // Opening is excluded only from the effect-count assertion, never from the balance reconstruction.
            if (!rows.IsDBNull(offset + 2)) { total -= amount; if (rows.GetInt32(offset) != 1) count++; }
            if (!rows.IsDBNull(offset + 3)) { total += amount; if (rows.GetInt32(offset) != 1) count++; }
        }
        Assert.Equal(effects, count); Assert.Equal(expectedTotal, total);
    }
}
