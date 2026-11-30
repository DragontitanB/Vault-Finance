using System.Diagnostics;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.DependencyInjection;
using VaultFinance.Infrastructure.Identity;
using VaultFinance.IntegrationTests.Persistence;

namespace VaultFinance.IntegrationTests.Authentication;

[Collection(FinancialSqlProtocolCollection.Name)]
public sealed class LoginConcurrencySqlServerTests(SqlServerFixture fixture) : IClassFixture<SqlServerFixture>
{
    [SqlServerFact]
    public async Task RollbackOnlyIdentityFixtures_ReproduceTheNativeDeadlockWithoutChangingAuthenticationLogic()
    {
        _ = fixture.Provider;
        var target = new SqlConnectionStringBuilder(SqlTestDatabase.ReadConnectionString())
            { Pooling = false, ApplicationName = "VaultFinance.IdentityFixtureDeadlock." + Guid.NewGuid().ToString("N") };
        await using var first = new SqlConnection(target.ConnectionString); await first.OpenAsync();
        await using var second = new SqlConnection(target.ConnectionString); await second.OpenAsync();
        await using var firstTransaction = (SqlTransaction)await first.BeginTransactionAsync();
        await using var secondTransaction = (SqlTransaction)await second.BeginTransactionAsync();
        Guid a = Guid.NewGuid(), b = Guid.NewGuid();
        async Task Seed(SqlConnection connection, SqlTransaction transaction, Guid id)
        {
            await using var command = connection.CreateCommand(); command.Transaction = transaction;
            command.CommandText = """
                INSERT INTO dbo.AspNetUsers (Id,UserName,NormalizedUserName,Email,NormalizedEmail,EmailConfirmed,
                    PhoneNumberConfirmed,TwoFactorEnabled,LockoutEnabled,AccessFailedCount)
                VALUES (@id,@email,@email,@email,@email,0,0,0,1,0);
                """;
            command.Parameters.AddWithValue("@id", id); command.Parameters.AddWithValue("@email", $"fixture-{id:N}@example.invalid"); await command.ExecuteNonQueryAsync();
        }
        async Task<int> Query(SqlConnection connection, SqlTransaction transaction, Guid id, bool email)
        {
            await using var command = connection.CreateCommand(); command.Transaction = transaction; command.CommandTimeout = 20;
            // Test-only forced scan reproduces the recorded PK-lock cycle despite changed row counts/plans.
            command.CommandText = "SELECT COUNT_BIG(*) FROM dbo.AspNetUsers WITH (INDEX(PK_AspNetUsers),ROWLOCK) WHERE "
                + (email ? "NormalizedEmail" : "NormalizedUserName") + "=@value;";
            command.Parameters.AddWithValue("@value", $"fixture-{id:N}@example.invalid");
            try { await command.ExecuteScalarAsync(); return 0; }
            catch (SqlException exception) when (exception.Number == 1205) { return 1205; }
        }
        try
        {
            await Seed(first, firstTransaction, a); await Seed(second, secondTransaction, b);
            var emailLookup = Query(first, firstTransaction, a, email: true);
            await ObserveBlockedSessions(target.ConnectionString, 1);
            var nameLookup = Query(second, secondTransaction, b, email: false);
            int[] results = await Task.WhenAll(emailLookup, nameLookup);
            Assert.Single(results, x => x == 1205); Assert.Single(results, x => x == 0);
        }
        finally
        {
            if (firstTransaction.Connection is not null) await firstTransaction.RollbackAsync();
            if (secondTransaction.Connection is not null) await secondTransaction.RollbackAsync();
        }
        await using var verify = first.CreateCommand(); verify.CommandText = "SELECT COUNT(*) FROM dbo.AspNetUsers WHERE Id IN (@a,@b);";
        verify.Parameters.AddWithValue("@a", a); verify.Parameters.AddWithValue("@b", b); Assert.Equal(0, Convert.ToInt32(await verify.ExecuteScalarAsync()));
    }
    [SqlServerTheory]
    [InlineData(1, false)]
    [InlineData(4, false)]
    [InlineData(4, true)]
    public async Task IndependentRestrictedLoginSessions_Return401UnderControlledContentionAndRecoverAfterLockout(int workers, bool sameUser)
    {
        _ = fixture.Provider;
        await using var principal = await RestrictedRuntimeFixture.CreateAsync();
        using var factory = new IndependentAuthenticationApiFactory(principal.ConnectionString, principal.User);
        var clients = Enumerable.Range(0, workers).Select(i =>
        {
            var client = factory.CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new("https://localhost"), AllowAutoRedirect = false });
            client.DefaultRequestHeaders.Add("X-Test-Client-IP", $"192.0.2.{i + 1}"); return client;
        }).ToArray();
        string password = Convert.ToHexString(RandomNumberGenerator.GetBytes(20));
        var emails = new List<string>(); var ids = new List<Guid>();
        try
        {
            for (int i = 0; i < workers; i++)
            {
                await RuntimePermissionsSqlServerTests.RefreshCsrf(clients[i]);
                string email = sameUser && i > 0 ? emails[0] : $"login-race-{Guid.NewGuid():N}@example.invalid"; emails.Add(email);
                if (!sameUser || i == 0)
                {
                    using var response = await clients[i].PostAsJsonAsync("/api/v1/auth/register", new { email, password });
                    Assert.True(response.StatusCode == HttpStatusCode.Created, factory.FailureDiagnostics.Describe());
                    using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync()); ids.Add(json.RootElement.GetProperty("id").GetGuid());
                }
            }
            await using var blocker = new SqlConnection(principal.ConnectionString); await blocker.OpenAsync();
            await using var transaction = (SqlTransaction)await blocker.BeginTransactionAsync();
            foreach (var id in ids.Order())
            {
                await using var hold = blocker.CreateCommand(); hold.Transaction = transaction;
                hold.CommandText = "SELECT Id FROM dbo.AspNetUsers WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_AspNetUsers(Id))) WHERE Id=@id;";
                hold.Parameters.AddWithValue("@id", id); Assert.Equal(id, (Guid)(await hold.ExecuteScalarAsync())!);
            }
            var requests = clients.Select((client, i) => client.PostAsJsonAsync("/api/v1/auth/login", new { email = emails[i], password = "Synthetic-wrong-password-000" })).ToArray();
            try { await ObserveBlockedSessions(principal.ConnectionString, workers); }
            finally { await transaction.RollbackAsync(); }
            foreach (var response in await Task.WhenAll(requests))
            {
                using (response) Assert.True(response.StatusCode == HttpStatusCode.Unauthorized,
                    $"Expected 401, got {(int)response.StatusCode}; {factory.FailureDiagnostics.Describe()}");
            }

            // A bounded sequential tail exercises the original ten-failure/expiry scenario, without retries.
            for (int attempt = 0; attempt < 10; attempt++)
            {
                clients[0].DefaultRequestHeaders.Remove("X-Test-Client-IP"); clients[0].DefaultRequestHeaders.Add("X-Test-Client-IP", $"198.51.100.{attempt + 1}");
                using var failed = await clients[0].PostAsJsonAsync("/api/v1/auth/login", new { email = emails[0], password = "Synthetic-wrong-password-000" });
                Assert.True(failed.StatusCode == HttpStatusCode.Unauthorized, factory.FailureDiagnostics.Describe());
            }
            clients[0].DefaultRequestHeaders.Remove("X-Test-Client-IP"); clients[0].DefaultRequestHeaders.Add("X-Test-Client-IP", "203.0.113.1");
            using var locked = await clients[0].PostAsJsonAsync("/api/v1/auth/login", new { email = emails[0], password }); Assert.Equal(HttpStatusCode.Unauthorized, locked.StatusCode);
            await using (var scope = factory.Services.CreateAsyncScope())
            {
                var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>(); var user = (await users.FindByEmailAsync(emails[0]))!;
                Assert.True(await users.IsLockedOutAsync(user)); Assert.True((await users.SetLockoutEndDateAsync(user, DateTimeOffset.UtcNow.AddMinutes(-1))).Succeeded);
            }
            using var recovered = await clients[0].PostAsJsonAsync("/api/v1/auth/login", new { email = emails[0], password });
            Assert.True(recovered.StatusCode == HttpStatusCode.OK, factory.FailureDiagnostics.Describe()); Assert.True(factory.RestrictedConnections >= workers);
        }
        finally { foreach (var client in clients) client.Dispose(); }
    }

    private static async Task ObserveBlockedSessions(string connectionString, int expected)
    {
        var target = new SqlConnectionStringBuilder(connectionString);
        await using var observer = new SqlConnection(connectionString); await observer.OpenAsync(); await using var command = observer.CreateCommand();
        command.CommandText = "SELECT COUNT(DISTINCT r.session_id) FROM sys.dm_exec_requests r JOIN sys.dm_exec_sessions s ON s.session_id=r.session_id WHERE s.program_name=@app AND r.wait_type LIKE N'LCK_M_%';";
        command.Parameters.AddWithValue("@app", target.ApplicationName); var watch = Stopwatch.StartNew();
        while (watch.Elapsed < TimeSpan.FromSeconds(10))
        {
            if (Convert.ToInt32(await command.ExecuteScalarAsync()) >= expected) return;
            await Task.Delay(25);
        }
        Assert.Fail("Did not observe the expected independent blocked login sessions.");
    }
}
