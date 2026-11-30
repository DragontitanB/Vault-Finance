namespace VaultFinance.IntegrationTests.Persistence;

// Test-owned triggers share metadata, and rollback-only HTTP fixtures retain Identity row locks.
// Serialize those fixture classes; concurrency cases still use independent SQL sessions within a case.
[CollectionDefinition(FinancialSqlProtocolCollection.Name, DisableParallelization = true)]
public sealed class FinancialSqlProtocolCollection
{
    public const string Name = "Financial SQL protocol";
}
