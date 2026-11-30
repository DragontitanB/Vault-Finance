using System.Globalization;
using System.Text.Json;
using Microsoft.AspNetCore.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using VaultFinance.Api.Contracts.Finance;
using VaultFinance.Api.Security;
using VaultFinance.Application.FinancialAccounts;
using VaultFinance.Domain.FinancialOperations;
using VaultFinance.Domain.ValueObjects;

namespace VaultFinance.IntegrationTests.FinancialHttp;

public sealed class MonetaryContractTests
{
    private static JsonSerializerOptions Options()
    {
        var services = new ServiceCollection(); services.AddLogging(); services.AddFinancialHttpPreparation();
        using var provider = services.BuildServiceProvider();
        return new(provider.GetRequiredService<IOptions<JsonOptions>>().Value.SerializerOptions);
    }

    [Theory]
    [InlineData("0.01", "0.01")]
    [InlineData("1", "1.00")]
    [InlineData("1.2300", "1.23")]
    [InlineData("99999999999999999999999999.99", "99999999999999999999999999.99")]
    public void PositiveStrings_AreExactAndAgreeWithDomain(string text, string canonical)
    {
        var amount = JsonSerializer.Deserialize<PositiveAmount>(JsonSerializer.Serialize(text), Options())!;
        Assert.Equal(canonical, amount.ToString());
        Assert.Equal(amount.Value, new FinancialAmount(new Money(amount.Value, "USD")).Value.Amount);
        Assert.Equal(JsonSerializer.Serialize(canonical), JsonSerializer.Serialize(amount, Options()));
    }

    [Theory]
    [InlineData("0")]
    [InlineData("0.00")]
    [InlineData("0.000000")]
    public void Zero_IsAllowedOnlyForOpeningAndCorrection(string text)
    {
        Assert.Equal(0m, JsonSerializer.Deserialize<OpeningAmount>(JsonSerializer.Serialize(text), Options())!.Value);
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<PositiveAmount>(JsonSerializer.Serialize(text), Options()));
    }

    [Theory]
    [InlineData("")]
    [InlineData("-1")]
    [InlineData("-0")]
    [InlineData("+1")]
    [InlineData("01")]
    [InlineData(".01")]
    [InlineData("1.")]
    [InlineData("1,000.00")]
    [InlineData("1,23")]
    [InlineData("1 000")]
    [InlineData("1e2")]
    [InlineData("1E-2")]
    [InlineData(" 1.00")]
    [InlineData("1.00\t")]
    [InlineData("\uFF11.00")]
    [InlineData("1..00")]
    [InlineData("NaN")]
    [InlineData("Infinity")]
    [InlineData("0.001")]
    [InlineData("0.010000000000000000000000000001")]
    [InlineData("99999999999999999999999999.991")]
    [InlineData("100000000000000000000000000.00")]
    public void Text_IsRejectedBeforeAnyNarrowing(string text)
    {
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<PositiveAmount>(JsonSerializer.Serialize(text), Options()));
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<OpeningAmount>(JsonSerializer.Serialize(text), Options()));
    }

    [Theory]
    [InlineData("1")]
    [InlineData("0.01")]
    [InlineData("1e-2")]
    [InlineData("null")]
    [InlineData("true")]
    [InlineData("[]")]
    [InlineData("{}")]
    [InlineData("\"1\" \"2\"")]
    public void NonStringJsonTokens_AreRejected(string json)
    {
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<PositiveAmount>(json, Options()));
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<OpeningAmount>(json, Options()));
    }

    [Fact]
    public void BoundedText_TrailingZerosAndInvariantCultureNeverRound()
    {
        string valid = "1." + new string('0', 62);
        Assert.Equal(1m, JsonSerializer.Deserialize<PositiveAmount>(JsonSerializer.Serialize(valid), Options())!.Value);
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<PositiveAmount>(JsonSerializer.Serialize(valid + "0"), Options()));
        var culture = CultureInfo.CurrentCulture;
        try
        {
            CultureInfo.CurrentCulture = new CultureInfo("es-DO");
            Assert.Equal("\"1250.25\"", JsonSerializer.Serialize(PositiveAmount.FromDecimal(1250.25m), Options()));
            Assert.Throws<ArgumentOutOfRangeException>(() => PositiveAmount.FromDecimal(1.001m));
            Assert.Throws<ArgumentOutOfRangeException>(() => OpeningAmount.FromDecimal(-1m));
        }
        finally { CultureInfo.CurrentCulture = culture; }
    }

    [Theory]
    [InlineData("{\"currency\":\"USD\"}")]
    [InlineData("{\"amount\":null,\"currency\":\"USD\"}")]
    [InlineData("{\"amount\":0.01,\"currency\":\"USD\"}")]
    [InlineData("{\"amount\":\"0.01\",\"currency\":\"USD\",\"ownerId\":\"spoofed\"}")]
    [InlineData("{\"amount\":\"0.01\",\"amount\":\"1.00\",\"currency\":\"USD\"}")]
    [InlineData("{\"amount\":\"0.01\",\"Amount\":\"1.00\",\"currency\":\"USD\"}")]
    public void EntryDto_RejectsMissingNumericNullDuplicateAndSensitiveMembers(string json) =>
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<FinancialEntryHttpRequest>(json, Options()));

    [Fact]
    public void ReceiptsAndBalances_WriteOnlyExactStringAmountsWithoutChangingStoredV1Contracts()
    {
        decimal max = FinancialAmount.MaximumValue;
        var entry = new FinancialEntryReceipt(1, Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), FinancialOperationKind.Income,
            max, "DOP", DateTimeOffset.UtcNow, new DateOnly(2026, 11, 30));
        using var raw = JsonDocument.Parse(JsonSerializer.Serialize(entry, Options()));
        using var http = JsonDocument.Parse(JsonSerializer.Serialize(FinancialEntryHttpReceipt.From(entry), Options()));
        Assert.Equal(JsonValueKind.Number, raw.RootElement.GetProperty("amount").ValueKind);
        Assert.Equal("99999999999999999999999999.99", http.RootElement.GetProperty("amount").GetString());
        foreach (var value in new decimal?[] { null, 0m, max })
        {
            using var balance = JsonDocument.Parse(JsonSerializer.Serialize(
                FinancialBalanceHttpResponse.From(new(entry.AccountId, "DOP", value.HasValue, value)), Options()));
            Assert.Equal(value.HasValue ? JsonValueKind.String : JsonValueKind.Null, balance.RootElement.GetProperty("amount").ValueKind);
        }
        var correction = OpeningCorrectionHttpReceipt.From(new(1, entry.AccountId, entry.BatchId, 1, 2, null, null, entry.OperationId,
            0m, max, "DOP", entry.RecordedAtUtc, entry.EffectiveDate));
        using var corrected = JsonDocument.Parse(JsonSerializer.Serialize(correction, Options()));
        Assert.Equal("0.00", corrected.RootElement.GetProperty("previousOpeningAmount").GetString());
        Assert.Equal("99999999999999999999999999.99", corrected.RootElement.GetProperty("openingAmount").GetString());
        Assert.Equal(max, TransferHttpReceipt.From(new(1, entry.AccountId, Guid.NewGuid(), entry.BatchId, entry.OperationId,
            FinancialOperationKind.Transfer, max, "DOP", entry.RecordedAtUtc, entry.EffectiveDate)).Amount.Value);
        Assert.Equal(max, ReversalHttpReceipt.From(new(1, Guid.NewGuid(), FinancialOperationKind.Income, entry.BatchId,
            entry.OperationId, FinancialOperationKind.Reversal, max, "DOP", entry.AccountId, null, entry.RecordedAtUtc, entry.EffectiveDate)).Amount.Value);
        Assert.Equal(0m, OpeningHttpReceipt.From(new(1, entry.AccountId, entry.BatchId, null, 1, 0m, "DOP", entry.RecordedAtUtc, entry.EffectiveDate)).OpeningAmount.Value);
    }
}
