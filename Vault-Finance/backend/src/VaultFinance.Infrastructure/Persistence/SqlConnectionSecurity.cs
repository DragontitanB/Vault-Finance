using Microsoft.Data.SqlClient;

namespace VaultFinance.Infrastructure.Persistence;

public static class SqlConnectionSecurity
{
    public static void ValidateProductionTransport(string connectionString)
    {
        var target = new SqlConnectionStringBuilder(connectionString);
        if (target.TrustServerCertificate || target.Encrypt == SqlConnectionEncryptOption.Optional)
            throw new InvalidOperationException("Production SQL requires encryption and certificate validation. Connection values are not logged.");
    }
}
