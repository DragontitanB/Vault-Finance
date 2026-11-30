using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using VaultFinance.Application.FinancialInspection;
using VaultFinance.Infrastructure;
using VaultFinance.Infrastructure.Persistence;

namespace VaultFinance.IntegrationTests.Persistence;

public sealed class HardeningConfigurationTests
{
    [Theory]
    [InlineData("Encrypt=False;TrustServerCertificate=False", false)]
    [InlineData("Encrypt=True;TrustServerCertificate=True", false)]
    [InlineData("Encrypt=True;TrustServerCertificate=False", true)]
    [InlineData("Encrypt=Strict;TrustServerCertificate=False", true)]
    public void ProductionTransportPolicy_FailsClosedWithoutChangingAnyTlsSetting(string flags, bool allowed)
    {
        string configuration = "Server=localhost;Database=VaultFinanceDb;Integrated Security=True;" + flags;
        if (allowed) SqlConnectionSecurity.ValidateProductionTransport(configuration);
        else Assert.Throws<InvalidOperationException>(() => SqlConnectionSecurity.ValidateProductionTransport(configuration));
    }

    [Fact]
    public void OrdinaryComposition_DoesNotRegisterAdministrativeInspection()
    {
        var services = new ServiceCollection(); services.AddLogging(); services.AddInfrastructure(new ConfigurationBuilder().Build());
        using var provider = services.BuildServiceProvider(); using var scope = provider.CreateScope();
        Assert.Null(scope.ServiceProvider.GetService<IFinancialInspectionService>());
        Assert.Null(scope.ServiceProvider.GetService<IJournalInspectionReader>());
    }

    [Fact]
    public void AdministrativeComposition_RequiresAnExplicitSeparateConfiguration()
    {
        var services = new ServiceCollection(); services.AddFinancialDiagnostics(new ConfigurationBuilder().Build());
        using var provider = services.BuildServiceProvider(); using var scope = provider.CreateScope();
        var error = Assert.Throws<InvalidOperationException>(() => scope.ServiceProvider.GetRequiredService<IJournalInspectionReader>());
        Assert.Contains("DiagnosticsConnection", error.Message);
    }
}
