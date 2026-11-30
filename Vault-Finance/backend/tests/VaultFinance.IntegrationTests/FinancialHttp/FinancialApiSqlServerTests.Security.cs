using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using VaultFinance.IntegrationTests.Persistence;

namespace VaultFinance.IntegrationTests.FinancialHttp;

public sealed partial class FinancialApiSqlServerTests
{
    public static TheoryData<string> Routes => new() { "opening", "balance", "income", "expense", "transfer", "reversal", "correction" };
    private static (string Path, string Body) Route(string action, Guid account, Guid other, Guid original) => action switch
    {
        "transfer" => ("/api/v1/transfers", Transfer(account, other)),
        "reversal" => ($"/api/v1/operations/{original:D}/reversal", Inverse),
        "correction" => (Path(account, "opening/corrections"), Correction(1)),
        _ => (Path(account, action), Entry())
    };

    [SqlServerTheory]
    [MemberData(nameof(Routes))]
    public async Task EveryRoute_RejectsAnonymousWithoutUsingSql(string action)
    {
        var route = Route(action, Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var client = Client();
        await Error(action == "balance" ? client.GetAsync(route.Path) : Post(client, route.Path, route.Body), HttpStatusCode.Unauthorized);
    }

    [SqlServerTheory]
    [MemberData(nameof(Routes))]
    [InlineData("transfer-destination")]
    public async Task EveryParticipant_IsOwnerScopedAndForeignEqualsMissing(string action)
    {
        var a = await User(); var b = await User();
        Guid owned = await Account(a), other = await Account(b);
        await Ok(Post(a, Path(owned, "opening"), Entry("100.00"), "open"));
        var original = await Ok(Post(a, Path(owned, "income"), Entry(), "original"));
        Guid operation = original.GetProperty("operationId").GetGuid();
        var foreign = action == "transfer-destination" ? Route("transfer", other, owned, operation) : Route(action, owned, other, operation);
        var missing = action == "transfer-destination" ? Route("transfer", other, Guid.NewGuid(), Guid.NewGuid()) : Route(action, Guid.NewGuid(), other, Guid.NewGuid());
        using var first = action == "balance" ? await b.GetAsync(foreign.Path) : await Post(b, foreign.Path, foreign.Body, "foreign");
        using var second = action == "balance" ? await b.GetAsync(missing.Path) : await Post(b, missing.Path, missing.Body, "missing");
        Assert.Equal(HttpStatusCode.NotFound, first.StatusCode); Assert.Equal(first.StatusCode, second.StatusCode);
        var one = await Json(first); var two = await Json(second);
        Assert.Equal(one.GetProperty("code").GetString(), two.GetProperty("code").GetString());
        Assert.Equal(one.GetProperty("title").GetString(), two.GetProperty("title").GetString());
        Assert.False(one.TryGetProperty("accountId", out _)); Assert.Equal(125.50m, await Balance(a, owned));
    }

    [SqlServerTheory]
    [InlineData("opening", "missing")]
    [InlineData("income", "missing")]
    [InlineData("expense", "missing")]
    [InlineData("transfer", "missing")]
    [InlineData("reversal", "missing")]
    [InlineData("correction", "missing")]
    [InlineData("opening", "invalid")]
    [InlineData("income", "invalid")]
    [InlineData("expense", "invalid")]
    [InlineData("transfer", "invalid")]
    [InlineData("reversal", "invalid")]
    [InlineData("correction", "invalid")]
    [InlineData("opening", "foreign")]
    [InlineData("income", "foreign")]
    [InlineData("expense", "foreign")]
    [InlineData("transfer", "foreign")]
    [InlineData("reversal", "foreign")]
    [InlineData("correction", "foreign")]
    public async Task AllMutators_RequireCookieAndIdentityBoundCsrf(string action, string mode)
    {
        var client = await User(); var route = Route(action, Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        client.DefaultRequestHeaders.Remove("X-CSRF-TOKEN");
        if (mode == "invalid") client.DefaultRequestHeaders.Add("X-CSRF-TOKEN", "invalid");
        if (mode == "foreign")
        {
            var foreign = Client(); using var bootstrap = await foreign.GetAsync("/api/v1/auth/csrf");
            client.DefaultRequestHeaders.Add("X-CSRF-TOKEN", (await Json(bootstrap)).GetProperty("token").GetString());
        }
        await Error(Post(client, route.Path, route.Body), HttpStatusCode.BadRequest, "invalid_csrf_token");
    }

    [SqlServerTheory]
    [InlineData("1", false)]
    [InlineData("0.010000000000000000000000000001", false)]
    [InlineData("\"0.010000000000000000000000000001\"", false)]
    [InlineData("\"10000000000000000000000000.001\"", false)]
    [InlineData("\"100000000000000000000000000.00\"", false)]
    [InlineData("\"1e2\"", false)]
    [InlineData("\"1,000.00\"", false)]
    [InlineData("\"1,23\"", false)]
    [InlineData("\" 1.00\"", false)]
    [InlineData("\"01.00\"", false)]
    [InlineData("\"-1.00\"", false)]
    [InlineData("\"0.00\"", false)]
    [InlineData("null", false)]
    [InlineData("true", false)]
    [InlineData("{}", false)]
    [InlineData("\"0.01\"", true)]
    [InlineData("\"1.2300\"", true)]
    [InlineData("\"99999999999999999999999999.99\"", true)]
    public async Task HttpMoney_ValidatesOriginalTokenBeforeConversion(string token, bool valid)
    {
        var client = await User(); var a = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("0.00"), "open"));
        var request = Post(client, Path(a, "income"), "{\"amount\":" + token + ",\"currency\":\"DOP\"}", "lexeme");
        if (valid)
        {
            var receipt = await Ok(request);
            Assert.Equal(JsonValueKind.String, receipt.GetProperty("amount").ValueKind);
            Assert.Equal(decimal.Parse(token.Trim('"'), System.Globalization.CultureInfo.InvariantCulture), await Balance(client, a));
        }
        else
        {
            await Error(request, HttpStatusCode.BadRequest, "financial.invalid_input");
            // A rejected HTTP shape never consumes its key.
            await Ok(Post(client, Path(a, "income"), Entry("0.01"), "lexeme"));
            Assert.Equal(0.01m, await Balance(client, a));
        }
    }

    [SqlServerTheory]
    [InlineData("\"ownerId\":\"11111111-1111-4111-8111-111111111111\"")]
    [InlineData("\"userId\":\"11111111-1111-4111-8111-111111111111\"")]
    [InlineData("\"accountId\":\"11111111-1111-4111-8111-111111111111\"")]
    [InlineData("\"balance\":\"100.00\"")]
    [InlineData("\"recordedAtUtc\":\"2026-01-01T00:00:00Z\"")]
    [InlineData("\"amount\":\"2.00\"")]
    [InlineData("\"Amount\":\"2.00\"")]
    public async Task UnknownAndDuplicateFields_AreRejected(string extra)
    {
        var client = await User(); var a = await Account(client);
        await Error(Post(client, Path(a, "income"), "{\"amount\":\"1.00\",\"currency\":\"DOP\"," + extra + "}"),
            HttpStatusCode.BadRequest, "financial.invalid_input");
    }

    [SqlServerTheory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("with space")]
    [InlineData("one,two")]
    [InlineData("oversized")]
    [InlineData("multiple")]
    public async Task IdempotencyHeader_IsMandatoryUnambiguousAndBounded(string? key)
    {
        var client = await User(); var a = await Account(client);
        if (key == "multiple")
        {
            client.DefaultRequestHeaders.TryAddWithoutValidation("Idempotency-Key", new[] { "one", "two" }); key = null;
        }
        await Error(Post(client, Path(a, "opening"), Entry(), key == "oversized" ? new string('a', 129) : key),
            HttpStatusCode.BadRequest, "invalid_idempotency_key");
    }

    [SqlServerTheory]
    [InlineData("opening")]
    [InlineData("income")]
    [InlineData("expense")]
    [InlineData("transfer")]
    [InlineData("reversal")]
    [InlineData("correction")]
    public async Task AllMutators_RejectQueryOwnerSpoofing(string action)
    {
        var client = await User(); var route = Route(action, Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await Error(Post(client, route.Path + "?ownerId=" + Guid.NewGuid(), route.Body), HttpStatusCode.BadRequest, "financial.invalid_input");
    }

    [SqlServerTheory]
    [InlineData("opening")]
    [InlineData("income")]
    [InlineData("expense")]
    [InlineData("transfer")]
    [InlineData("reversal")]
    [InlineData("correction")]
    public async Task EveryInputContract_RejectsOwnerMassAssignment(string action)
    {
        var client = await User(); var route = Route(action, Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        string input = route.Body[..^1] + ",\"ownerId\":\"11111111-1111-4111-8111-111111111111\"}";
        await Error(Post(client, route.Path, input), HttpStatusCode.BadRequest, "financial.invalid_input");
    }

    [SqlServerTheory]
    [MemberData(nameof(Routes))]
    public async Task EmptyIdentifiers_AreApplicationValidationErrors(string action)
    {
        var client = await User(); var route = Route(action, Guid.Empty, Guid.NewGuid(), Guid.Empty);
        await Error(action == "balance" ? client.GetAsync(route.Path) : Post(client, route.Path, route.Body),
            HttpStatusCode.BadRequest, "financial.invalid_input");
    }

    [SqlServerFact]
    public async Task HeadersNeverOverrideCookieOwner_AndReadQueriesAreRejected()
    {
        var a = await User(); var b = await User(); Guid account = await Account(a);
        using var me = await a.GetAsync("/api/v1/auth/me"); var owner = (await Json(me)).GetProperty("id").GetGuid();
        b.DefaultRequestHeaders.Add("ownerId", owner.ToString()); b.DefaultRequestHeaders.Add("X-Owner-Id", owner.ToString());
        await Error(b.GetAsync(Path(account, "balance")), HttpStatusCode.NotFound, "financial.resource_not_found");
        await Error(a.GetAsync(Path(account, "balance") + "?ownerId=" + owner), HttpStatusCode.BadRequest, "financial.invalid_input");
    }

    [SqlServerFact]
    public async Task OwnerBudget_DoesNotConsumeAnotherOwnersBudgetBehindTheSameIp()
    {
        var a = await User(); var b = await User(); Guid account = await Account(a), other = await Account(b);
        for (int i = 0; i < 30; i++)
            await Error(Post(a, Path(account, "opening"), "{\"amount\":1,\"currency\":\"DOP\"}"), HttpStatusCode.BadRequest);
        for (int i = 0; i < 35; i++)
            await Error(Post(a, Path(account, "opening"), Entry()), HttpStatusCode.TooManyRequests, "rate_limit_exceeded");
        await Ok(Post(b, Path(other, "opening"), Entry()));
        // Owner-rejected attempts must not exhaust the shared-IP budget for B.
        for (int i = 0; i < 29; i++)
            await Error(Post(b, Path(other, "income"), "{\"amount\":1,\"currency\":\"DOP\"}"), HttpStatusCode.BadRequest);
        using var health = await a.GetAsync("/health"); Assert.Equal(HttpStatusCode.OK, health.StatusCode);
        using var me = await a.GetAsync("/api/v1/auth/me"); Assert.Equal(HttpStatusCode.OK, me.StatusCode);
    }
}
