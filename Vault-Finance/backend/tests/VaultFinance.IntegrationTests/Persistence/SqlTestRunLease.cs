using Microsoft.Data.SqlClient;

namespace VaultFinance.IntegrationTests.Persistence;

// Held for the test-host process lifetime, so another runner cannot share test DDL/metadata.
internal static class SqlTestRunLease
{
    internal const string Resource = "VaultFinance.SQLTests.Run.v1";
    private static SqlConnection? lease;
    public static async Task AcquireAsync(string connectionString)
    {
        if (lease is not null)
        {
            if (lease.State != System.Data.ConnectionState.Open) throw new InvalidOperationException("The SQL test-run lease was lost; stop this run.");
            return;
        }
        var target = new SqlConnectionStringBuilder(SqlTestDatabase.ValidateConnectionString(connectionString)) { Pooling = false, ApplicationName = "VaultFinance.TestRunLease" };
        var connection = new SqlConnection(target.ConnectionString);
        try
        {
            await connection.OpenAsync(); await using var command = connection.CreateCommand();
            command.CommandText = "DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource=@resource,@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=0; SELECT @r;";
            command.Parameters.AddWithValue("@resource", Resource);
            if (Convert.ToInt32(await command.ExecuteScalarAsync()) < 0) throw new InvalidOperationException("Another SQL test runner owns the dedicated database. No migration/test cleanup was attempted by this runner.");
            lease = connection;
            AppDomain.CurrentDomain.ProcessExit += (_, _) => lease?.Dispose();
        }
        catch { await connection.DisposeAsync(); throw; }
    }
}
