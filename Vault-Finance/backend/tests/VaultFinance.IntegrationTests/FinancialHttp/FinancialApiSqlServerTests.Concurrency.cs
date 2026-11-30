using System.Data;
using System.Diagnostics;
using System.Net;
using Microsoft.Data.SqlClient;
using VaultFinance.IntegrationTests.Persistence;

namespace VaultFinance.IntegrationTests.FinancialHttp;

public sealed partial class FinancialApiSqlServerTests
{
    [SqlServerTheory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task IndependentHttpWrites_ContendInSqlAndProduceOneIdempotentOrSolventResult(bool sameKey)
    {
        var client = await User(); Guid a = await Account(client);
        await Ok(Post(client, Path(a, "opening"), Entry("100.00"), "open"));
        await using var blocker = new SqlConnection(connectionString); await blocker.OpenAsync();
        await using var transaction = (SqlTransaction)await blocker.BeginTransactionAsync();
        await Hold(blocker, transaction, a);
        string action = sameKey ? "income" : "expense";
        var first = Post(client, Path(a, action), Entry("70.00"), "race");
        var second = Post(client, Path(a, action), Entry("70.00"), sameKey ? "race" : "other-race");
        var both = Task.WhenAll(first, second);
        try
        {
            await ObserveBlocked(2); Assert.False(both.IsCompleted);
            await Error(Post(client, Path(a, "income"), Entry(), "third"), HttpStatusCode.TooManyRequests, "rate_limit_exceeded");
        }
        finally { await transaction.RollbackAsync(); await both; }
        var results = await both;
        using var one = results[0]; using var two = results[1];
        if (sameKey)
        {
            Assert.Equal(HttpStatusCode.OK, one.StatusCode); Assert.Equal(one.StatusCode, two.StatusCode);
            Assert.Equal(await one.Content.ReadAsStringAsync(), await two.Content.ReadAsStringAsync());
            Assert.Equal(170m, await Balance(client, a));
        }
        else
        {
            Assert.Single(results, x => x.StatusCode == HttpStatusCode.OK);
            Assert.Single(results, x => x.StatusCode == HttpStatusCode.UnprocessableEntity);
            Assert.Equal(30m, await Balance(client, a));
        }
        await using var verify = new SqlConnection(connectionString); await verify.OpenAsync();
        await using var count = verify.CreateCommand();
        count.CommandText = "SELECT COUNT(*) FROM dbo.FinancialOperations WHERE SourceAccountId=@a OR DestinationAccountId=@a;";
        count.Parameters.AddWithValue("@a", a); Assert.Equal(2, Convert.ToInt32(await count.ExecuteScalarAsync()));
    }

    private static async Task Hold(SqlConnection connection, SqlTransaction transaction, Guid account)
    {
        await using var command = connection.CreateCommand(); command.Transaction = transaction;
        command.CommandText = "SELECT Id FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id))) WHERE Id=@id;";
        command.Parameters.AddWithValue("@id", account); Assert.Equal(account, (Guid)(await command.ExecuteScalarAsync())!);
    }
    private async Task ObserveBlocked(int expected)
    {
        await using var connection = new SqlConnection(connectionString); await connection.OpenAsync();
        await using var command = connection.CreateCommand();
        command.CommandText = """
            SELECT COUNT(DISTINCT r.session_id) FROM sys.dm_exec_requests r
            JOIN sys.dm_exec_sessions s ON s.session_id=r.session_id
            WHERE r.database_id=DB_ID() AND s.program_name=@app AND r.wait_type LIKE N'LCK_M_%';
            """;
        command.Parameters.AddWithValue("@app", new SqlConnectionStringBuilder(connectionString).ApplicationName);
        var clock = Stopwatch.StartNew();
        while (clock.Elapsed < TimeSpan.FromSeconds(8))
        {
            if (Convert.ToInt32(await command.ExecuteScalarAsync()) >= expected) return;
            await Task.Delay(25); // Bounded DMV observation, not timing-based proof of concurrency.
        }
        Assert.Fail("Independent financial HTTP SQL sessions were not observed waiting on native locks.");
    }
}
