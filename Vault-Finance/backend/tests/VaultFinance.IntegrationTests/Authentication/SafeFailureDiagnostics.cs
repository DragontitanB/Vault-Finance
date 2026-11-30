using System.Collections.Concurrent;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Logging;

namespace VaultFinance.IntegrationTests.Authentication;

// Keep failure evidence without retaining messages, SQL parameters, credentials or request bodies.
internal sealed class SafeFailureDiagnostics : ILoggerProvider
{
    private readonly ConcurrentQueue<string> failures = new();
    private readonly Guid correlation = Guid.NewGuid();
    public ILogger CreateLogger(string categoryName) => new SafeLogger(this, categoryName);
    public string Describe() => $"testCorrelation={correlation:D}; " + string.Join(" | ", failures);
    public void Dispose() { }
    private sealed class SafeLogger(SafeFailureDiagnostics owner, string category) : ILogger
    {
        public bool IsEnabled(LogLevel logLevel) => logLevel >= LogLevel.Warning;
        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
        public void Log<TState>(LogLevel level, EventId eventId, TState state, Exception? exception, Func<TState, Exception?, string> formatter)
        {
            if (!IsEnabled(level) || exception is null || owner.failures.Count >= 100) return;
            var types = new List<string>();
            for (var current = exception; current is not null && types.Count < 8; current = current.InnerException)
                types.Add(current is SqlException sql ? $"SqlException(number={sql.Number},class={sql.Class},state={sql.State})" : current.GetType().Name);
            owner.failures.Enqueue($"{category}/{eventId.Id}: {string.Join(" -> ", types)}");
        }
    }
}
