using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;
using VaultFinance.Domain.FinancialOperations;

namespace VaultFinance.Api.Contracts.Finance;

[JsonConverter(typeof(PositiveAmountJsonConverter))]
public sealed record PositiveAmount
{
    public decimal Value { get; }
    private PositiveAmount(decimal value) => Value = MonetaryText.Validate(value, allowZero: false);
    public static PositiveAmount FromDecimal(decimal value) => new(value);
    public override string ToString() => MonetaryText.Format(Value);
}

[JsonConverter(typeof(OpeningAmountJsonConverter))]
public sealed record OpeningAmount
{
    public decimal Value { get; }
    private OpeningAmount(decimal value) => Value = MonetaryText.Validate(value, allowZero: true);
    public static OpeningAmount FromDecimal(decimal value) => new(value);
    public override string ToString() => MonetaryText.Format(Value);
}

internal static class MonetaryText
{
    internal const int MaximumTextLength = 64;
    internal static string Format(decimal value) => value.ToString("0.00", CultureInfo.InvariantCulture);

    internal static decimal Validate(decimal value, bool allowZero)
    {
        if (value < 0m || (!allowZero && value == 0m) || value > FinancialAmount.MaximumValue || decimal.Round(value, 2) != value)
            throw new ArgumentOutOfRangeException(nameof(value), "Amount must have cent precision and be within the journal bounds.");
        return value;
    }

    internal static decimal Read(ref Utf8JsonReader reader, bool allowZero)
    {
        if (reader.TokenType != JsonTokenType.String)
            throw new JsonException("Monetary amounts must be decimal strings.");
        string text = reader.GetString()!;
        if (text.Length is < 1 or > MaximumTextLength)
            throw new JsonException("Monetary text length must be between 1 and 64 characters.");
        int dot = text.IndexOf('.');
        string integer = dot < 0 ? text : text[..dot];
        string fraction = dot < 0 ? "" : text[(dot + 1)..];
        if (integer.Length is < 1 or > 26 || (integer.Length > 1 && integer[0] == '0') ||
            integer.Any(c => c is < '0' or > '9') || (dot >= 0 && fraction.Length == 0) ||
            fraction.Any(c => c is < '0' or > '9'))
            throw new JsonException("Use unsigned ASCII decimal digits without spaces, grouping, exponents or leading zeros.");
        // Inspect the original lexeme BEFORE decimal parsing can discard meaningful digits.
        string effective = fraction.TrimEnd('0');
        if (effective.Length > 2)
            throw new JsonException("Amounts may have at most two effective decimal places; rounding is not allowed.");
        string exact = effective.Length == 0 ? integer : integer + "." + effective;
        if (!decimal.TryParse(exact, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out decimal amount))
            throw new JsonException("Amount exceeds the supported range.");
        try { return Validate(amount, allowZero); }
        catch (ArgumentOutOfRangeException) { throw new JsonException("Amount is outside the allowed financial bounds."); }
    }
}

public sealed class PositiveAmountJsonConverter : JsonConverter<PositiveAmount>
{
    public override bool HandleNull => true;
    public override PositiveAmount Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options) =>
        PositiveAmount.FromDecimal(MonetaryText.Read(ref reader, allowZero: false));
    public override void Write(Utf8JsonWriter writer, PositiveAmount value, JsonSerializerOptions options)
    {
        if (value is null) writer.WriteNullValue(); else writer.WriteStringValue(value.ToString());
    }
}

public sealed class OpeningAmountJsonConverter : JsonConverter<OpeningAmount>
{
    public override bool HandleNull => true;
    public override OpeningAmount Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options) =>
        OpeningAmount.FromDecimal(MonetaryText.Read(ref reader, allowZero: true));
    public override void Write(Utf8JsonWriter writer, OpeningAmount value, JsonSerializerOptions options)
    {
        if (value is null) writer.WriteNullValue(); else writer.WriteStringValue(value.ToString());
    }
}
