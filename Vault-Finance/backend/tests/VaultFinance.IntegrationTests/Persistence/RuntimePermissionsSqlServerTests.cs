using System.Data;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.DependencyInjection;
using VaultFinance.Application.FinancialInspection;
using VaultFinance.IntegrationTests.Authentication;

namespace VaultFinance.IntegrationTests.Persistence;

[Collection(FinancialSqlProtocolCollection.Name)]
public sealed class RuntimePermissionsSqlServerTests(SqlServerFixture fixture) : IClassFixture<SqlServerFixture>
{
    [SqlServerFact]
    public async Task TestRunLease_RejectsAnotherIndependentSession()
    {
        _ = fixture.Provider;
        await using var connection = new SqlConnection(SqlTestDatabase.ReadConnectionString()); await connection.OpenAsync();
        await using var command = connection.CreateCommand();
        command.CommandText = "DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource=@resource,@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=0; SELECT @r;";
        command.Parameters.AddWithValue("@resource", SqlTestRunLease.Resource);
        Assert.Equal(-1, Convert.ToInt32(await command.ExecuteScalarAsync()));
    }
    [SqlServerTheory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task EffectivePermissions_DenyHistoryDmlDdlAndProtectDiagnosticIsolation(bool diagnostic)
    {
        _ = fixture.Provider;
        await using var principal = await RestrictedRuntimeFixture.CreateAsync(diagnostic);
        await using var connection = await principal.OpenAsync(); await using var command = connection.CreateCommand();
        command.CommandText = "SELECT CURRENT_USER,IS_MEMBER('db_owner'),HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','CONTROL'),HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','CREATE TABLE');";
        await using (var facts = await command.ExecuteReaderAsync())
        {
            Assert.True(await facts.ReadAsync()); Assert.Equal(principal.User, facts.GetString(0));
            Assert.Equal(0, facts.GetInt32(1)); Assert.Equal(0, facts.GetInt32(2)); Assert.Equal(0, facts.GetInt32(3));
        }
        foreach (string table in new[] { "FinancialPostingBatches", "FinancialOperations", "FinancialOpeningVersions", "FinancialRequestOutcomes", "FinancialAuditEntries" })
        foreach (string sql in new[] { $"SELECT COUNT(*) FROM dbo.{table};", $"INSERT INTO dbo.{table} DEFAULT VALUES;", $"UPDATE dbo.{table} SET UserId=UserId WHERE 1=0;", $"DELETE FROM dbo.{table} WHERE 1=0;" })
        {
            command.CommandText = sql; Assert.Equal(229, (await Assert.ThrowsAsync<SqlException>(() => command.ExecuteNonQueryAsync())).Number);
        }
        foreach (string sql in new[] { "UPDATE dbo.Accounts SET Currency=Currency WHERE 1=0;", "UPDATE dbo.Accounts SET UserId=UserId WHERE 1=0;",
            "DELETE FROM dbo.Accounts WHERE 1=0;", "DELETE FROM dbo.AspNetUsers WHERE 1=0;", "EXEC dbo.AcquireFinancialAccountLocks NULL,NULL;" })
        {
            command.CommandText = sql; Assert.Contains((await Assert.ThrowsAsync<SqlException>(() => command.ExecuteNonQueryAsync())).Number, new[] { 229, 230 });
        }
        command.Parameters.Add("@owner", SqlDbType.UniqueIdentifier).Value = Guid.NewGuid();
        if (!diagnostic)
        {
            command.CommandText = "EXEC dbo.CaptureFinancialJournalInspection @owner;";
            Assert.Equal(229, (await Assert.ThrowsAsync<SqlException>(() => command.ExecuteNonQueryAsync())).Number);
        }
        else
        {
            foreach (string sql in new[] { "UPDATE dbo.Accounts SET Name=Name WHERE 1=0;", "UPDATE dbo.Accounts SET Status=Status WHERE 1=0;",
                "UPDATE dbo.AspNetUsers SET AccessFailedCount=AccessFailedCount WHERE 1=0;", "SELECT COUNT(*) FROM dbo.AspNetUsers;",
                "EXEC dbo.RecordFinancialIncome @owner,@owner,N'1.00',N'USD',NULL,N'forbidden';" })
            {
                command.CommandText = sql; Assert.Equal(229, (await Assert.ThrowsAsync<SqlException>(() => command.ExecuteNonQueryAsync())).Number);
            }
            command.CommandText = "EXEC dbo.CaptureFinancialJournalInspection @owner;";
            await using var result = await command.ExecuteReaderAsync(); bool complete = false;
            do
            {
                while (await result.ReadAsync()) if (result.FieldCount == 4 && result.GetName(2) == "IsComplete") complete = result.GetBoolean(2);
            } while (await result.NextResultAsync());
            Assert.True(complete);
        }
    }

    [SqlServerFact]
    public async Task RestrictedRuntime_SupportsRealIdentityAccountHttpAndEveryFinancialCommand()
    {
        await using var principal = await RestrictedRuntimeFixture.CreateAsync();
        using var factory = new IndependentAuthenticationApiFactory(principal.ConnectionString, principal.User);
        using var client = factory.CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new("https://localhost"), AllowAutoRedirect = false });
        string email = $"restricted-{Guid.NewGuid():N}@example.invalid", password = Convert.ToHexString(RandomNumberGenerator.GetBytes(20));
        await RefreshCsrf(client);
        using var registered = await client.PostAsJsonAsync("/api/v1/auth/register", new { email, password });
        Assert.True(registered.StatusCode == HttpStatusCode.Created, factory.FailureDiagnostics.Describe());
        using var userJson = JsonDocument.Parse(await registered.Content.ReadAsStringAsync()); Guid owner = userJson.RootElement.GetProperty("id").GetGuid();
        using var login = await client.PostAsJsonAsync("/api/v1/auth/login", new { email, password });
        Assert.True(login.StatusCode == HttpStatusCode.OK, factory.FailureDiagnostics.Describe()); await RefreshCsrf(client);
        Guid a = await Account(client, "Synthetic restricted A"), b = await Account(client, "Synthetic restricted B");
        async Task<JsonDocument> Post(string sql)
        {
            await using var connection = await principal.OpenAsync(); await using var command = connection.CreateCommand();
            command.CommandText = sql; command.Parameters.AddWithValue("@owner", owner); command.Parameters.AddWithValue("@a", a); command.Parameters.AddWithValue("@b", b);
            await using var result = await command.ExecuteReaderAsync(); Assert.True(await result.ReadAsync());
            Assert.DoesNotContain(result.GetString(0), new[] { "account.not_found", "account.archived", "account.uninitialized" });
            return JsonDocument.Parse(result.GetString(1));
        }
        using var openedA = await Post("EXEC dbo.InitializeFinancialOpening @owner,@a,N'100.00',N'USD',N'Synthetic opening',N'open-a';");
        using var openedB = await Post("EXEC dbo.InitializeFinancialOpening @owner,@b,N'0.00',N'USD',N'Synthetic opening',N'open-b';");
        using var income = await Post("EXEC dbo.RecordFinancialIncome @owner,@a,N'20.00',N'USD',NULL,N'income';");
        using var expense = await Post("EXEC dbo.RecordFinancialExpense @owner,@a,N'10.00',N'USD',NULL,N'expense';");
        using var transfer = await Post("EXEC dbo.RecordFinancialTransfer @owner,@a,@b,N'30.00',N'USD',NULL,N'transfer';");
        Guid original = transfer.RootElement.GetProperty("operationId").GetGuid();
        using var reversed = await Post($"EXEC dbo.RecordFinancialReversal @owner,'{original:D}',N'Synthetic inverse',N'reverse';");
        using var corrected = await Post("EXEC dbo.CorrectFinancialOpening @owner,@a,N'80.00',N'USD',1,N'Synthetic correction',N'correct';");
        Assert.Equal(2, corrected.RootElement.GetProperty("revision").GetInt32());
        await using (var connection = await principal.OpenAsync())
        await using (var command = connection.CreateCommand())
        {
            command.CommandText = "EXEC dbo.GetDerivedFinancialBalance @owner,@a;";
            command.Parameters.AddWithValue("@owner", owner); command.Parameters.AddWithValue("@a", a);
            await using var result = await command.ExecuteReaderAsync(); Assert.True(await result.ReadAsync()); Assert.Equal("balance.read", result.GetString(0)); Assert.Equal(90m, result.GetDecimal(3));
        }
        using var renamed = await client.PatchAsJsonAsync($"/api/v1/accounts/{a:D}", new { name = "Synthetic renamed" });
        Assert.True(renamed.StatusCode == HttpStatusCode.OK, factory.FailureDiagnostics.Describe());
        using var archived = await client.PostAsJsonAsync($"/api/v1/accounts/{a:D}/archive", new { });
        Assert.True(archived.StatusCode == HttpStatusCode.OK, factory.FailureDiagnostics.Describe());
        using var me = await client.GetAsync("/api/v1/auth/me"); Assert.Equal(HttpStatusCode.OK, me.StatusCode);
        using var logout = await client.PostAsync("/api/v1/auth/logout", null); Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);
        using var after = await client.GetAsync("/api/v1/auth/me"); Assert.Equal(HttpStatusCode.Unauthorized, after.StatusCode);
        Assert.True(factory.RestrictedConnections > 5);
        using var scope = factory.Services.CreateScope(); Assert.Null(scope.ServiceProvider.GetService<IFinancialInspectionService>());
    }

    internal static async Task RefreshCsrf(HttpClient client)
    {
        using var json = JsonDocument.Parse(await client.GetStringAsync("/api/v1/auth/csrf"));
        client.DefaultRequestHeaders.Remove("X-CSRF-TOKEN"); client.DefaultRequestHeaders.Add("X-CSRF-TOKEN", json.RootElement.GetProperty("token").GetString());
    }
    private static async Task<Guid> Account(HttpClient client, string name)
    {
        using var response = await client.PostAsJsonAsync("/api/v1/accounts", new { name, currency = "USD" }); Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync()); return json.RootElement.GetProperty("id").GetGuid();
    }
}
