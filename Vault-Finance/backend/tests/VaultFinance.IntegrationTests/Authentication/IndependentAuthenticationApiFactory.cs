using System.Data.Common;
using System.Net;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging;
using VaultFinance.Infrastructure.Persistence;
using VaultFinance.IntegrationTests.Persistence;

namespace VaultFinance.IntegrationTests.Authentication;

// Committed synthetic users, independent EF connections per request. No shared ambient transaction.
internal sealed class IndependentAuthenticationApiFactory(string connectionString, string? databaseUser = null,
    Action<IServiceCollection>? configureServices = null) : WebApplicationFactory<Program>
{
    public SafeFailureDiagnostics FailureDiagnostics { get; } = new();
    public int RestrictedConnections => interceptor?.Connections ?? 0;
    private readonly ImpersonationInterceptor? interceptor = databaseUser is null ? null : new(databaseUser);
    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        string validated = SqlTestDatabase.ValidateConnectionString(connectionString);
        builder.UseEnvironment("Production");
        builder.ConfigureTestServices(services =>
        {
            services.AddLogging(logging => logging.AddProvider(FailureDiagnostics));
            services.AddDataProtection().UseEphemeralDataProtectionProvider();
            services.RemoveAll<VaultFinanceDbContext>();
            services.RemoveAll<DbContextOptions<VaultFinanceDbContext>>();
            services.RemoveAll<IDbContextOptionsConfiguration<VaultFinanceDbContext>>();
            services.AddDbContext<VaultFinanceDbContext>(options =>
            {
                options.UseSqlServer(validated, sql => sql.UseCompatibilityLevel(150));
                if (interceptor is not null) options.AddInterceptors(interceptor);
            });
            services.AddSingleton<IStartupFilter, TestAddressFilter>();
            configureServices?.Invoke(services);
        });
    }
    private sealed class ImpersonationInterceptor : DbConnectionInterceptor
    {
        private readonly string user;
        public int Connections;
        public ImpersonationInterceptor(string user)
        {
            if (!Regex.IsMatch(user, "^vf_hardening_[a-f0-9]{32}$")) throw new ArgumentException("Unexpected test principal.");
            this.user = user;
        }
        public override async Task ConnectionOpenedAsync(DbConnection connection, ConnectionEndEventData eventData, CancellationToken cancellationToken = default)
        {
            await using var command = connection.CreateCommand(); command.CommandText = $"EXECUTE AS USER=N'{user}'; SELECT CASE WHEN CURRENT_USER=N'{user}' AND IS_MEMBER('db_owner')=0 THEN 1 ELSE 0 END;";
            if (Convert.ToInt32(await command.ExecuteScalarAsync(cancellationToken)) != 1) throw new InvalidOperationException("Restricted session verification failed.");
            Interlocked.Increment(ref Connections);
        }
        public override void ConnectionOpened(DbConnection connection, ConnectionEndEventData eventData)
        {
            using var command = connection.CreateCommand(); command.CommandText = $"EXECUTE AS USER=N'{user}'; SELECT CASE WHEN CURRENT_USER=N'{user}' AND IS_MEMBER('db_owner')=0 THEN 1 ELSE 0 END;";
            if (Convert.ToInt32(command.ExecuteScalar()) != 1) throw new InvalidOperationException("Restricted session verification failed.");
            Interlocked.Increment(ref Connections);
        }
    }
    private sealed class TestAddressFilter : IStartupFilter
    {
        public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> next) => app =>
        {
            app.Use(async (context, nextMiddleware) =>
            {
                if (IPAddress.TryParse(context.Request.Headers["X-Test-Client-IP"], out var ip)) context.Connection.RemoteIpAddress = ip;
                await nextMiddleware();
            });
            next(app);
        };
    }
}
