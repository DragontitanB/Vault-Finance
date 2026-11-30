using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;

namespace VaultFinance.IntegrationTests.FinancialHttp;

public sealed class FinancialApiDocumentationTests
{
    [Fact]
    public async Task DevelopmentOpenApi_DescribesActualRoutesMoneyHeadersCookieAndErrors()
    {
        using var factory = new WebApplicationFactory<Program>().WithWebHostBuilder(b => b.UseEnvironment("Development"));
        using var client = factory.CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new("https://localhost") });
        using var response = await client.GetAsync("/openapi/v1.json"); Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var document = json.RootElement; var schemas = document.GetProperty("components").GetProperty("schemas");
        var finance = document.GetProperty("paths").EnumerateObject().SelectMany(path => path.Value.EnumerateObject())
            .Where(method => method.Value.TryGetProperty("tags", out var tags) && tags.EnumerateArray().Any(t => t.GetString() == "Finance")).ToArray();
        Assert.Equal(7, finance.Length);
        Assert.Equal("cookie", document.GetProperty("components").GetProperty("securitySchemes").GetProperty("IdentityCookie").GetProperty("in").GetString());
        foreach (var method in finance)
        {
            var operation = method.Value;
            Assert.True(operation.GetProperty("security")[0].TryGetProperty("IdentityCookie", out _));
            var responses = operation.GetProperty("responses");
            foreach (string code in new[] { "200", "400", "401", "404", "409", "500", "503" }) Assert.True(responses.TryGetProperty(code, out _));
            var receipt = Resolve(responses.GetProperty("200").GetProperty("content").GetProperty("application/json").GetProperty("schema"), schemas);
            var amount = receipt.GetProperty("properties").EnumerateObject().First(p => p.Name is "amount" or "openingAmount");
            var money = Resolve(amount.Value, schemas);
            Assert.True(money.TryGetProperty("type", out var type), money.GetRawText());
            Assert.Contains("string", type.ToString());
            Assert.False(money.TryGetProperty("properties", out _));
            Assert.Equal(JsonValueKind.String, responses.GetProperty("200").GetProperty("content").GetProperty("application/json").GetProperty("example").GetProperty(amount.Name).ValueKind);
            if (method.Name != "post") continue;
            var headers = operation.GetProperty("parameters").EnumerateArray().Where(p => p.GetProperty("in").GetString() == "header").ToArray();
            foreach (string name in new[] { "Idempotency-Key", "X-CSRF-TOKEN" }) Assert.True(Assert.Single(headers, h => h.GetProperty("name").GetString() == name).GetProperty("required").GetBoolean());
            var body = operation.GetProperty("requestBody").GetProperty("content").GetProperty("application/json");
            Assert.True(body.TryGetProperty("example", out _));
            var input = Resolve(body.GetProperty("schema"), schemas);
            Assert.False(input.GetProperty("additionalProperties").GetBoolean());
            foreach (string code in new[] { "422", "429", "415" }) Assert.True(responses.TryGetProperty(code, out _));
        }
    }

    private static JsonElement Resolve(JsonElement schema, JsonElement schemas)
    {
        if (schema.TryGetProperty("oneOf", out var alternatives))
            return Resolve(alternatives.EnumerateArray().Single(x => !x.TryGetProperty("type", out var type) || type.GetString() != "null"), schemas);
        return schema.TryGetProperty("$ref", out var reference) ? schemas.GetProperty(reference.GetString()!.Split('/')[^1]) : schema;
    }
}
