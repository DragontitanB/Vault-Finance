using System.Data;
using Microsoft.Data.SqlClient;

namespace VaultFinance.IntegrationTests.Persistence;

internal sealed class RestrictedRuntimeFixture : IAsyncDisposable
{
    private readonly byte[] sid;
    private readonly bool diagnostic;
    public string User { get; }
    public string ConnectionString { get; }
    private RestrictedRuntimeFixture(string connectionString, byte[] sid, string user, bool diagnostic)
    { ConnectionString = connectionString; this.sid = sid; User = user; this.diagnostic = diagnostic; }

    public static async Task<RestrictedRuntimeFixture> CreateAsync(bool diagnostic = false)
    {
        var target = new SqlConnectionStringBuilder(SqlTestDatabase.ReadConnectionString())
            { Pooling = false, ApplicationName = "VaultFinance.HardeningTests." + Guid.NewGuid().ToString("N") };
        await using var admin = new SqlConnection(target.ConnectionString); await admin.OpenAsync();
        await using var command = admin.CreateCommand();
        command.CommandText = "EXEC sys.sp_set_session_context @key=N'VaultFinance.ProvisioningTarget',@value=N'VaultFinanceJournalTests';";
        await command.ExecuteNonQueryAsync();
        command.CommandText = await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory, "Sql", "ApplicationRuntimePermissions.sql"));
        await command.ExecuteNonQueryAsync();
        string user = "vf_hardening_" + Guid.NewGuid().ToString("N");
        command.CommandText = $"CREATE USER [{user}] WITHOUT LOGIN; ALTER ROLE VaultFinanceApplicationRuntime ADD MEMBER [{user}]; "
            + (diagnostic ? $"ALTER ROLE VaultFinanceJournalDiagnostics ADD MEMBER [{user}]; " : "")
            + "SELECT sid FROM sys.database_principals WHERE name=@user;";
        command.Parameters.AddWithValue("@user", user); byte[] sid = (byte[])(await command.ExecuteScalarAsync())!;
        return new(target.ConnectionString, sid, user, diagnostic);
    }
    public async Task<SqlConnection> OpenAsync()
    {
        var connection = new SqlConnection(ConnectionString); await connection.OpenAsync();
        try
        {
            await using var command = connection.CreateCommand(); command.CommandText = $"EXECUTE AS USER=N'{User}';";
            await command.ExecuteNonQueryAsync(); return connection;
        }
        catch { await connection.DisposeAsync(); throw; }
    }
    public async ValueTask DisposeAsync()
    {
        await using var admin = new SqlConnection(ConnectionString); await admin.OpenAsync(); await using var command = admin.CreateCommand();
        command.CommandText = $"""
            IF DB_NAME()<>N'VaultFinanceJournalTests'
               OR NOT EXISTS(SELECT 1 FROM sys.database_principals WHERE name=@user AND sid=@sid AND type='S')
                THROW 51091,'Hardening principal ownership changed; cleanup refused.',1;
            """ + (diagnostic ? $"ALTER ROLE VaultFinanceJournalDiagnostics DROP MEMBER [{User}]; " : "")
            + $"ALTER ROLE VaultFinanceApplicationRuntime DROP MEMBER [{User}]; DROP USER [{User}];";
        command.Parameters.AddWithValue("@user", User); command.Parameters.Add("@sid", SqlDbType.VarBinary, 85).Value = sid;
        await command.ExecuteNonQueryAsync();
    }
}
