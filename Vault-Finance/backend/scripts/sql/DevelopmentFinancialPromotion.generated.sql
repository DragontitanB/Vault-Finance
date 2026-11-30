BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    ALTER TABLE [Accounts] ADD CONSTRAINT [AK_Accounts_UserId_Currency_Id] UNIQUE ([UserId], [Currency], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE TABLE [FinancialPostingBatches] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [Sequence] bigint NOT NULL IDENTITY,
        [CommandType] int NOT NULL,
        [RecordedAtUtc] datetimeoffset(7) NOT NULL,
        [EffectiveDate] date NOT NULL,
        [AccountingTimeZone] varchar(64) NOT NULL,
        CONSTRAINT [PK_FinancialPostingBatches] PRIMARY KEY NONCLUSTERED ([Id]),
        CONSTRAINT [AK_FinancialPostingBatches_UserId_CommandType_Id] UNIQUE ([UserId], [CommandType], [Id]),
        CONSTRAINT [AK_FinancialPostingBatches_UserId_Id] UNIQUE ([UserId], [Id]),
        CONSTRAINT [CK_FinancialPostingBatches_Command] CHECK ([CommandType] IN (1,2,3,4,5,6)),
        CONSTRAINT [CK_FinancialPostingBatches_Ids] CHECK ([Id] <> '00000000-0000-0000-0000-000000000000' AND [UserId] <> '00000000-0000-0000-0000-000000000000'),
        CONSTRAINT [CK_FinancialPostingBatches_Utc] CHECK (DATEPART(TZOFFSET, [RecordedAtUtc]) = 0 AND [RecordedAtUtc] > CONVERT(datetimeoffset(7), '0001-01-01T00:00:00+00:00')),
        CONSTRAINT [CK_FinancialPostingBatches_Zone] CHECK ([AccountingTimeZone] COLLATE Latin1_General_100_BIN2 = 'America/Santo_Domingo' AND DATALENGTH([AccountingTimeZone]) = 21),
        CONSTRAINT [FK_FinancialPostingBatches_AspNetUsers_UserId] FOREIGN KEY ([UserId]) REFERENCES [AspNetUsers] ([Id])
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE TABLE [FinancialOperations] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [BatchId] uniqueidentifier NOT NULL,
        [Kind] int NOT NULL,
        [Currency] varchar(3) NOT NULL,
        [Amount] decimal(28,2) NULL,
        [SourceAccountId] uniqueidentifier NULL,
        [DestinationAccountId] uniqueidentifier NULL,
        [OriginalOperationId] uniqueidentifier NULL,
        [OriginalOperationKind] int NULL,
        [Reason] nvarchar(200) NULL,
        CONSTRAINT [PK_FinancialOperations] PRIMARY KEY ([Id]),
        CONSTRAINT [AK_FinancialOperations_UserId_Currency_BatchId_Id_Kind] UNIQUE ([UserId], [Currency], [BatchId], [Id], [Kind]),
        CONSTRAINT [AK_FinancialOperations_UserId_Currency_Id_Kind] UNIQUE ([UserId], [Currency], [Id], [Kind]),
        CONSTRAINT [CK_FinancialOperations_Currency] CHECK ([Currency] COLLATE Latin1_General_100_BIN2 IN ('DOP','USD') AND DATALENGTH([Currency]) = 3),
        CONSTRAINT [CK_FinancialOperations_Ids] CHECK ([Id] <> '00000000-0000-0000-0000-000000000000' AND [UserId] <> '00000000-0000-0000-0000-000000000000' AND [BatchId] <> '00000000-0000-0000-0000-000000000000'),
        CONSTRAINT [CK_FinancialOperations_Reason] CHECK ([Reason] IS NULL OR (DATALENGTH([Reason]) BETWEEN 2 AND 400 AND DATALENGTH([Reason]) = DATALENGTH(TRIM(NCHAR(9) + NCHAR(10) + NCHAR(11) + NCHAR(12) + NCHAR(13) + NCHAR(32) + NCHAR(133) + NCHAR(160) + NCHAR(5760) + NCHAR(8192) + NCHAR(8193) + NCHAR(8194) + NCHAR(8195) + NCHAR(8196) + NCHAR(8197) + NCHAR(8198) + NCHAR(8199) + NCHAR(8200) + NCHAR(8201) + NCHAR(8202) + NCHAR(8232) + NCHAR(8233) + NCHAR(8239) + NCHAR(8287) + NCHAR(12288) FROM [Reason])))),
        CONSTRAINT [CK_FinancialOperations_Shape] CHECK ((
      [Kind] IN (1,2,3,4) AND [Amount] IS NOT NULL AND [Amount] > 0
      AND [OriginalOperationId] IS NULL AND [OriginalOperationKind] IS NULL
      AND (
        ([Kind] IN (1,2) AND [SourceAccountId] IS NULL AND [DestinationAccountId] IS NOT NULL)
        OR ([Kind] = 3 AND [SourceAccountId] IS NOT NULL AND [DestinationAccountId] IS NULL)
        OR ([Kind] = 4 AND [SourceAccountId] IS NOT NULL AND [DestinationAccountId] IS NOT NULL AND [SourceAccountId] <> [DestinationAccountId])
      )
      AND ([Kind] <> 1 OR [Reason] IS NOT NULL)
    )
    OR (
      [Kind] = 5 AND [Amount] IS NULL AND [SourceAccountId] IS NULL AND [DestinationAccountId] IS NULL
      AND [OriginalOperationId] IS NOT NULL AND [OriginalOperationId] <> [Id]
      AND [OriginalOperationKind] IS NOT NULL AND [OriginalOperationKind] IN (1,2,3,4)
      AND [Reason] IS NOT NULL
    )),
        CONSTRAINT [FK_FinancialOperations_Accounts_UserId_Currency_DestinationAccountId] FOREIGN KEY ([UserId], [Currency], [DestinationAccountId]) REFERENCES [Accounts] ([UserId], [Currency], [Id]),
        CONSTRAINT [FK_FinancialOperations_Accounts_UserId_Currency_SourceAccountId] FOREIGN KEY ([UserId], [Currency], [SourceAccountId]) REFERENCES [Accounts] ([UserId], [Currency], [Id]),
        CONSTRAINT [FK_FinancialOperations_FinancialOperations_UserId_Currency_OriginalOperationId_OriginalOperationKind] FOREIGN KEY ([UserId], [Currency], [OriginalOperationId], [OriginalOperationKind]) REFERENCES [FinancialOperations] ([UserId], [Currency], [Id], [Kind]),
        CONSTRAINT [FK_FinancialOperations_FinancialPostingBatches_UserId_BatchId] FOREIGN KEY ([UserId], [BatchId]) REFERENCES [FinancialPostingBatches] ([UserId], [Id])
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE TABLE [FinancialRequestOutcomes] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [CommandType] int NOT NULL,
        [IdempotencyKey] varchar(128) COLLATE Latin1_General_100_BIN2 NOT NULL,
        [PayloadFingerprint] char(64) NOT NULL,
        [FingerprintVersion] int NOT NULL,
        [OutcomeKind] int NOT NULL,
        [BatchId] uniqueidentifier NULL,
        [ResultCode] varchar(64) NOT NULL,
        [ReceiptJson] nvarchar(max) NOT NULL,
        [RecordedAtUtc] datetimeoffset(7) NOT NULL,
        CONSTRAINT [PK_FinancialRequestOutcomes] PRIMARY KEY ([Id]),
        CONSTRAINT [AK_FinancialRequestOutcomes_UserId_Id] UNIQUE ([UserId], [Id]),
        CONSTRAINT [CK_FinancialRequestOutcomes_Code] CHECK (DATALENGTH([ResultCode]) BETWEEN 1 AND 64 AND [ResultCode] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^A-Za-z0-9_.-]%'),
        CONSTRAINT [CK_FinancialRequestOutcomes_Command] CHECK ([CommandType] IN (1,2,3,4,5,6)),
        CONSTRAINT [CK_FinancialRequestOutcomes_Fingerprint] CHECK (DATALENGTH([PayloadFingerprint]) = 64 AND [PayloadFingerprint] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9A-F]%' AND [FingerprintVersion] > 0),
        CONSTRAINT [CK_FinancialRequestOutcomes_Ids] CHECK ([Id] <> '00000000-0000-0000-0000-000000000000' AND [UserId] <> '00000000-0000-0000-0000-000000000000'),
        CONSTRAINT [CK_FinancialRequestOutcomes_Key] CHECK (DATALENGTH([IdempotencyKey]) BETWEEN 1 AND 128 AND [IdempotencyKey] NOT LIKE '%[^A-Za-z0-9_-]%' COLLATE Latin1_General_100_BIN2),
        CONSTRAINT [CK_FinancialRequestOutcomes_Receipt] CHECK (ISJSON([ReceiptJson]) = 1 AND DATALENGTH([ReceiptJson]) <= 32768),
        CONSTRAINT [CK_FinancialRequestOutcomes_Result] CHECK (([OutcomeKind] = 1 AND [BatchId] IS NOT NULL) OR ([OutcomeKind] = 2 AND [BatchId] IS NULL)),
        CONSTRAINT [CK_FinancialRequestOutcomes_Utc] CHECK (DATEPART(TZOFFSET, [RecordedAtUtc]) = 0 AND [RecordedAtUtc] > CONVERT(datetimeoffset(7), '0001-01-01T00:00:00+00:00')),
        CONSTRAINT [FK_FinancialRequestOutcomes_AspNetUsers_UserId] FOREIGN KEY ([UserId]) REFERENCES [AspNetUsers] ([Id]),
        CONSTRAINT [FK_FinancialRequestOutcomes_FinancialPostingBatches_UserId_CommandType_BatchId] FOREIGN KEY ([UserId], [CommandType], [BatchId]) REFERENCES [FinancialPostingBatches] ([UserId], [CommandType], [Id])
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE TABLE [FinancialOpeningVersions] (
        [UserId] uniqueidentifier NOT NULL,
        [Currency] varchar(3) NOT NULL,
        [AccountId] uniqueidentifier NOT NULL,
        [Revision] int NOT NULL,
        [PreviousRevision] int NULL,
        [BatchId] uniqueidentifier NOT NULL,
        [OpeningOperationId] uniqueidentifier NULL,
        [OpeningOperationKind] int NULL,
        [Reason] nvarchar(200) NOT NULL,
        CONSTRAINT [PK_FinancialOpeningVersions] PRIMARY KEY ([UserId], [Currency], [AccountId], [Revision]),
        CONSTRAINT [CK_FinancialOpeningVersions_Currency] CHECK ([Currency] COLLATE Latin1_General_100_BIN2 IN ('DOP','USD') AND DATALENGTH([Currency]) = 3),
        CONSTRAINT [CK_FinancialOpeningVersions_Opening] CHECK (([OpeningOperationId] IS NULL AND [OpeningOperationKind] IS NULL)
    OR ([OpeningOperationId] IS NOT NULL AND [OpeningOperationKind] IS NOT NULL AND [OpeningOperationKind] = 1)),
        CONSTRAINT [CK_FinancialOpeningVersions_Reason] CHECK (DATALENGTH([Reason]) BETWEEN 2 AND 400 AND DATALENGTH([Reason]) = DATALENGTH(TRIM(NCHAR(9) + NCHAR(10) + NCHAR(11) + NCHAR(12) + NCHAR(13) + NCHAR(32) + NCHAR(133) + NCHAR(160) + NCHAR(5760) + NCHAR(8192) + NCHAR(8193) + NCHAR(8194) + NCHAR(8195) + NCHAR(8196) + NCHAR(8197) + NCHAR(8198) + NCHAR(8199) + NCHAR(8200) + NCHAR(8201) + NCHAR(8202) + NCHAR(8232) + NCHAR(8233) + NCHAR(8239) + NCHAR(8287) + NCHAR(12288) FROM [Reason]))),
        CONSTRAINT [CK_FinancialOpeningVersions_Revision] CHECK (([Revision] = 1 AND [PreviousRevision] IS NULL)
    OR ([Revision] > 1 AND [PreviousRevision] IS NOT NULL AND [PreviousRevision] = [Revision] - 1)),
        CONSTRAINT [FK_FinancialOpeningVersions_Accounts_UserId_Currency_AccountId] FOREIGN KEY ([UserId], [Currency], [AccountId]) REFERENCES [Accounts] ([UserId], [Currency], [Id]),
        CONSTRAINT [FK_FinancialOpeningVersions_FinancialOpeningVersions_UserId_Currency_AccountId_PreviousRevision] FOREIGN KEY ([UserId], [Currency], [AccountId], [PreviousRevision]) REFERENCES [FinancialOpeningVersions] ([UserId], [Currency], [AccountId], [Revision]),
        CONSTRAINT [FK_FinancialOpeningVersions_FinancialOperations_UserId_Currency_BatchId_OpeningOperationId_OpeningOperationKind] FOREIGN KEY ([UserId], [Currency], [BatchId], [OpeningOperationId], [OpeningOperationKind]) REFERENCES [FinancialOperations] ([UserId], [Currency], [BatchId], [Id], [Kind]),
        CONSTRAINT [FK_FinancialOpeningVersions_FinancialPostingBatches_UserId_BatchId] FOREIGN KEY ([UserId], [BatchId]) REFERENCES [FinancialPostingBatches] ([UserId], [Id])
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE TABLE [FinancialAuditEntries] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [OutcomeId] uniqueidentifier NOT NULL,
        [RecordedAtUtc] datetimeoffset(7) NOT NULL,
        [Action] varchar(64) NOT NULL,
        [SummaryJson] nvarchar(max) NOT NULL,
        CONSTRAINT [PK_FinancialAuditEntries] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_FinancialAuditEntries_Action] CHECK (DATALENGTH([Action]) BETWEEN 1 AND 64 AND [Action] COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^A-Za-z0-9_.-]%'),
        CONSTRAINT [CK_FinancialAuditEntries_Ids] CHECK ([Id] <> '00000000-0000-0000-0000-000000000000' AND [UserId] <> '00000000-0000-0000-0000-000000000000'),
        CONSTRAINT [CK_FinancialAuditEntries_Summary] CHECK (ISJSON([SummaryJson]) = 1 AND DATALENGTH([SummaryJson]) <= 8192),
        CONSTRAINT [CK_FinancialAuditEntries_Utc] CHECK (DATEPART(TZOFFSET, [RecordedAtUtc]) = 0 AND [RecordedAtUtc] > CONVERT(datetimeoffset(7), '0001-01-01T00:00:00+00:00')),
        CONSTRAINT [FK_FinancialAuditEntries_FinancialRequestOutcomes_UserId_OutcomeId] FOREIGN KEY ([UserId], [OutcomeId]) REFERENCES [FinancialRequestOutcomes] ([UserId], [Id])
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE UNIQUE INDEX [IX_FinancialAuditEntries_UserId_OutcomeId] ON [FinancialAuditEntries] ([UserId], [OutcomeId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOpeningVersions_UserId_BatchId] ON [FinancialOpeningVersions] ([UserId], [BatchId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOpeningVersions_UserId_Currency_AccountId_PreviousRevision] ON [FinancialOpeningVersions] ([UserId], [Currency], [AccountId], [PreviousRevision]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOpeningVersions_UserId_Currency_BatchId_OpeningOperationId_OpeningOperationKind] ON [FinancialOpeningVersions] ([UserId], [Currency], [BatchId], [OpeningOperationId], [OpeningOperationKind]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_FinancialOpeningVersions_UserId_OpeningOperationId] ON [FinancialOpeningVersions] ([UserId], [OpeningOperationId]) WHERE [OpeningOperationId] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOperations_UserId_BatchId] ON [FinancialOperations] ([UserId], [BatchId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOperations_UserId_Currency_DestinationAccountId_BatchId] ON [FinancialOperations] ([UserId], [Currency], [DestinationAccountId], [BatchId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOperations_UserId_Currency_OriginalOperationId_OriginalOperationKind] ON [FinancialOperations] ([UserId], [Currency], [OriginalOperationId], [OriginalOperationKind]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialOperations_UserId_Currency_SourceAccountId_BatchId] ON [FinancialOperations] ([UserId], [Currency], [SourceAccountId], [BatchId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_FinancialOperations_UserId_OriginalOperationId] ON [FinancialOperations] ([UserId], [OriginalOperationId]) WHERE [OriginalOperationId] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE UNIQUE CLUSTERED INDEX [IX_FinancialPostingBatches_Sequence] ON [FinancialPostingBatches] ([Sequence]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialPostingBatches_UserId_EffectiveDate_Sequence] ON [FinancialPostingBatches] ([UserId], [EffectiveDate], [Sequence]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_FinancialRequestOutcomes_UserId_BatchId] ON [FinancialRequestOutcomes] ([UserId], [BatchId]) WHERE [BatchId] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE INDEX [IX_FinancialRequestOutcomes_UserId_CommandType_BatchId] ON [FinancialRequestOutcomes] ([UserId], [CommandType], [BatchId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    CREATE UNIQUE INDEX [IX_FinancialRequestOutcomes_UserId_CommandType_IdempotencyKey] ON [FinancialRequestOutcomes] ([UserId], [CommandType], [IdempotencyKey]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE TRIGGER [dbo].[TR_FinancialPostingBatches_AppendOnly]
    ON [dbo].[FinancialPostingBatches]
    INSTEAD OF UPDATE, DELETE
    AS
    BEGIN
        SET NOCOUNT ON;
        THROW 51001, ''Financial journal history is append-only.'', 1;
    END;');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE TRIGGER [dbo].[TR_FinancialOperations_AppendOnly]
    ON [dbo].[FinancialOperations]
    INSTEAD OF UPDATE, DELETE
    AS
    BEGIN
        SET NOCOUNT ON;
        THROW 51001, ''Financial journal history is append-only.'', 1;
    END;');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE TRIGGER [dbo].[TR_FinancialOpeningVersions_AppendOnly]
    ON [dbo].[FinancialOpeningVersions]
    INSTEAD OF UPDATE, DELETE
    AS
    BEGIN
        SET NOCOUNT ON;
        THROW 51001, ''Financial journal history is append-only.'', 1;
    END;');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE TRIGGER [dbo].[TR_FinancialRequestOutcomes_AppendOnly]
    ON [dbo].[FinancialRequestOutcomes]
    INSTEAD OF UPDATE, DELETE
    AS
    BEGIN
        SET NOCOUNT ON;
        THROW 51001, ''Financial journal history is append-only.'', 1;
    END;');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE TRIGGER [dbo].[TR_FinancialAuditEntries_AppendOnly]
    ON [dbo].[FinancialAuditEntries]
    INSTEAD OF UPDATE, DELETE
    AS
    BEGIN
        SET NOCOUNT ON;
        THROW 51001, ''Financial journal history is append-only.'', 1;
    END;');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    EXEC(N'CREATE VIEW [dbo].[FinancialAccountMovements]
    AS
    WITH OrdinaryEffects AS (
        SELECT [Id] AS [OperationId], [UserId], [DestinationAccountId] AS [AccountId],
               [Currency], [BatchId], [Kind], [Amount] AS [SignedAmount]
        FROM [dbo].[FinancialOperations]
        WHERE [Kind] IN (1,2,4)
        UNION ALL
        SELECT [Id], [UserId], [SourceAccountId], [Currency], [BatchId], [Kind],
               CAST(-[Amount] AS decimal(28,2))
        FROM [dbo].[FinancialOperations]
        WHERE [Kind] IN (3,4)
    ),
    AllEffects AS (
        SELECT [OperationId], [UserId], [AccountId], [Currency], [BatchId], [Kind], [SignedAmount]
        FROM OrdinaryEffects
        UNION ALL
        SELECT r.[Id], r.[UserId], e.[AccountId], r.[Currency], r.[BatchId], r.[Kind],
               CAST(-e.[SignedAmount] AS decimal(28,2))
        FROM [dbo].[FinancialOperations] r
        JOIN OrdinaryEffects e ON e.[OperationId] = r.[OriginalOperationId] AND e.[UserId] = r.[UserId]
        WHERE r.[Kind] = 5
    )
    SELECT e.[OperationId], e.[UserId], e.[AccountId], e.[Currency], e.[BatchId],
           b.[Sequence] AS [BatchSequence], b.[RecordedAtUtc], b.[EffectiveDate], e.[Kind], e.[SignedAmount]
    FROM AllEffects e
    JOIN [dbo].[FinancialPostingBatches] b ON b.[Id] = e.[BatchId] AND b.[UserId] = e.[UserId];');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123215517_FinancialJournalPersistence'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261123215517_FinancialJournalPersistence', N'10.0.15');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123224234_InitialFinancialWriter'
)
BEGIN
    EXEC(N'-- Frozen DDL for 20261123224234_InitialFinancialWriter. Do not edit after application.
    CREATE PROCEDURE [dbo].[AcquireFinancialAccountLocks]
        @UserId uniqueidentifier,
        @FirstAccountId uniqueidentifier,
        @SecondAccountId uniqueidentifier = NULL
    AS
    BEGIN
        SET NOCOUNT ON;
        IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1
            THROW 51011, ''Account locks require an active committable transaction.'', 1;

        DECLARE @ids table ([Id] uniqueidentifier NOT NULL PRIMARY KEY);
        INSERT INTO @ids VALUES (@FirstAccountId);
        IF @SecondAccountId IS NOT NULL AND @SecondAccountId <> @FirstAccountId
            INSERT INTO @ids VALUES (@SecondAccountId);

        -- SQL uniqueidentifier order, not CLR Guid.CompareTo. Lock sequentially on the PK.
        DECLARE @id uniqueidentifier, @locked uniqueidentifier;
        DECLARE account_locks CURSOR LOCAL FAST_FORWARD FOR SELECT [Id] FROM @ids ORDER BY [Id];
        OPEN account_locks;
        FETCH NEXT FROM account_locks INTO @id;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @locked = [Id]
            FROM [dbo].[Accounts] WITH (UPDLOCK, HOLDLOCK, ROWLOCK, INDEX([PK_Accounts]))
            WHERE [Id] = @id AND [UserId] = @UserId;
            FETCH NEXT FROM account_locks INTO @id;
        END;
        CLOSE account_locks;
        DEALLOCATE account_locks;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123224234_InitialFinancialWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[ReadLockedFinancialBalance]
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier,
        @Currency varchar(3),
        @IsInitialized bit OUTPUT,
        @Balance decimal(28,2) OUTPUT
    AS
    BEGIN
        SET NOCOUNT ON;
        IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1
            THROW 51011, ''Balance validation requires the caller account lock and transaction.'', 1;

        SET @IsInitialized = CASE WHEN EXISTS (
            SELECT 1 FROM [dbo].[FinancialOpeningVersions]
            WHERE [UserId] = @UserId AND [AccountId] = @AccountId AND [Currency] = @Currency AND [Revision] = 1
        ) THEN 1 ELSE 0 END;

        -- Every relevant batch must have its final posted outcome and audit.
        IF EXISTS (
            SELECT 1 FROM (
                SELECT [BatchId] FROM [dbo].[FinancialAccountMovements]
                WHERE [UserId] = @UserId AND [AccountId] = @AccountId
                UNION
                SELECT [BatchId] FROM [dbo].[FinancialOpeningVersions]
                WHERE [UserId] = @UserId AND [AccountId] = @AccountId
            ) related
            WHERE NOT EXISTS (
                SELECT 1 FROM [dbo].[FinancialPostingBatches] b
                JOIN [dbo].[FinancialRequestOutcomes] r
                  ON r.[UserId] = b.[UserId] AND r.[BatchId] = b.[Id]
                 AND r.[CommandType] = b.[CommandType] AND r.[OutcomeKind] = 1
                JOIN [dbo].[FinancialAuditEntries] a ON a.[UserId] = r.[UserId] AND a.[OutcomeId] = r.[Id]
                WHERE b.[Id] = related.[BatchId] AND b.[UserId] = @UserId
            )
        )
            THROW 51020, ''Incomplete financial history requires investigation.'', 1;

        IF EXISTS (
            SELECT 1 FROM [dbo].[FinancialOpeningVersions] v
            JOIN [dbo].[FinancialOperations] o ON o.[Id] = v.[OpeningOperationId] AND o.[UserId] = v.[UserId]
            WHERE v.[UserId] = @UserId AND v.[AccountId] = @AccountId
              AND (o.[DestinationAccountId] <> @AccountId OR o.[Currency] <> @Currency)
        )
            THROW 51020, ''The opening reference does not match the account.'', 1;

        IF @IsInitialized = 0 AND EXISTS (
            SELECT 1 FROM [dbo].[FinancialAccountMovements] WHERE [UserId] = @UserId AND [AccountId] = @AccountId
        )
            THROW 51020, ''Movements exist without financial initialization.'', 1;

        DECLARE @total decimal(38,2);
        SELECT @total = COALESCE(SUM([SignedAmount]), 0)
        FROM [dbo].[FinancialAccountMovements]
        WHERE [UserId] = @UserId AND [AccountId] = @AccountId AND [Currency] = @Currency;

        IF @total < 0 OR @total > CONVERT(decimal(28,2), ''99999999999999999999999999.99'')
            THROW 51020, ''The derived balance is outside the supported range.'', 1;
        -- Check decimal(38,2) before narrowing or sending it to CLR decimal.
        SET @Balance = CASE WHEN @IsInitialized = 1 THEN CONVERT(decimal(28,2), @total) ELSE NULL END;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123224234_InitialFinancialWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[InitializeFinancialOpening]
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier,
        @AmountText nvarchar(max),
        @Currency nvarchar(max),
        @Reason nvarchar(max),
        @IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT <> 0
            THROW 51011, ''The financial protocol cannot join an ambient transaction.'', 1;

        DECLARE @empty uniqueidentifier = ''00000000-0000-0000-0000-000000000000'';
        DECLARE @amount decimal(28,2) = TRY_CONVERT(decimal(28,2), @AmountText);
        DECLARE @trim nvarchar(64) = NCHAR(9)+NCHAR(10)+NCHAR(11)+NCHAR(12)+NCHAR(13)+NCHAR(32)+NCHAR(133)+NCHAR(160)+NCHAR(5760)+NCHAR(8192)+NCHAR(8193)+NCHAR(8194)+NCHAR(8195)+NCHAR(8196)+NCHAR(8197)+NCHAR(8198)+NCHAR(8199)+NCHAR(8200)+NCHAR(8201)+NCHAR(8202)+NCHAR(8232)+NCHAR(8233)+NCHAR(8239)+NCHAR(8287)+NCHAR(12288);

        -- Wide inputs prevent parameter narrowing from erasing invalid precision/text.
        IF @UserId IS NULL OR @UserId = @empty OR @AccountId IS NULL OR @AccountId = @empty
            OR @amount IS NULL OR @amount < 0
            OR @AmountText IS NULL OR DATALENGTH(@AmountText) NOT BETWEEN 8 AND 58
            OR DATALENGTH(CONVERT(nvarchar(40), @amount)) <> DATALENGTH(@AmountText)
            OR CONVERT(nvarchar(40), @amount) COLLATE Latin1_General_100_BIN2 <> @AmountText COLLATE Latin1_General_100_BIN2
            OR @Currency IS NULL OR DATALENGTH(@Currency) <> 6
            OR @Currency COLLATE Latin1_General_100_BIN2 NOT IN (N''DOP'', N''USD'')
            OR @Reason IS NULL OR DATALENGTH(@Reason) NOT BETWEEN 2 AND 400
            OR DATALENGTH(@Reason) <> DATALENGTH(TRIM(@trim FROM @Reason))
            OR @IdempotencyKey IS NULL OR DATALENGTH(@IdempotencyKey) NOT BETWEEN 2 AND 256
            THROW 51010, ''Invalid financial protocol input.'', 1;

        DECLARE @position int = 1, @character int;
        WHILE @position <= DATALENGTH(@IdempotencyKey) / 2
        BEGIN
            SET @character = UNICODE(SUBSTRING(@IdempotencyKey, @position, 1));
            IF NOT (@character BETWEEN 48 AND 57 OR @character BETWEEN 65 AND 90
                OR @character BETWEEN 97 AND 122 OR @character IN (45,95))
                THROW 51010, ''Invalid idempotency key.'', 1;
            SET @position += 1;
        END;

        IF NOT EXISTS (SELECT 1 FROM [dbo].[AspNetUsers] WHERE [Id] = @UserId)
            THROW 51010, ''The trusted owner context is invalid.'', 1;

        DECLARE @key varchar(128) = CONVERT(varchar(128), @IdempotencyKey);
        DECLARE @ccy varchar(3) = CONVERT(varchar(3), @Currency);
        -- v1: UTF-16LE, no BOM. Fixed fields + a length-prefixed final Unicode reason.
        DECLARE @canonical nvarchar(max) = N''VF-OPEN'' + NCHAR(10) + N''1'' + NCHAR(10)
            + LOWER(CONVERT(nvarchar(36), @AccountId)) + NCHAR(10) + @AmountText + NCHAR(10)
            + @Currency + NCHAR(10) + CONVERT(nvarchar(10), DATALENGTH(@Reason)/2) + N'':'' + @Reason;
        DECLARE @fingerprint char(64) = CONVERT(char(64), HASHBYTES(''SHA2_256'', CONVERT(varbinary(max), @canonical)), 2);
        DECLARE @resource nvarchar(255) = N''VF:1:'' + CONVERT(nvarchar(36), @UserId) + N'':''
            + CONVERT(nvarchar(64), HASHBYTES(''SHA2_256'', CONVERT(varbinary(max), @IdempotencyKey)), 2);
        DECLARE @code varchar(64), @receipt nvarchar(max), @existingHash char(64), @existingVersion int;
        DECLARE @outcome uniqueidentifier, @lockResult int;

        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
        BEGIN TRY
            BEGIN TRANSACTION;
            EXEC @lockResult = sys.sp_getapplock @Resource=@resource, @LockMode=''Exclusive'',
                @LockOwner=''Transaction'', @LockTimeout=5000, @DbPrincipal=''public'';
            IF @lockResult < 0
                THROW 51030, ''The financial request lock could not be acquired.'', 1;

            SELECT @outcome=[Id], @existingHash=[PayloadFingerprint], @existingVersion=[FingerprintVersion],
                   @code=[ResultCode], @receipt=[ReceiptJson]
            FROM [dbo].[FinancialRequestOutcomes]
            WHERE [UserId]=@UserId AND [CommandType]=1 AND [IdempotencyKey]=@key;

            IF @outcome IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM [dbo].[FinancialAuditEntries] WHERE [UserId]=@UserId AND [OutcomeId]=@outcome)
                    THROW 51020, ''The stored result has incomplete audit history.'', 1;
                IF @existingVersion <> 1 OR @existingHash COLLATE Latin1_General_100_BIN2 <> @fingerprint COLLATE Latin1_General_100_BIN2
                BEGIN
                    SET @code = ''idempotency.conflict'';
                    SET @receipt = N''{"receiptVersion":1,"failure":"idempotency.conflict"}'';
                END;
                COMMIT;
                SELECT @code AS [ResultCode], @receipt AS [ReceiptJson];
                RETURN;
            END;

            EXEC [dbo].[AcquireFinancialAccountLocks] @UserId, @AccountId;
            DECLARE @accountCurrency varchar(3), @status int;
            SELECT @accountCurrency=[Currency], @status=[Status]
            FROM [dbo].[Accounts] WITH (UPDLOCK, HOLDLOCK, ROWLOCK, INDEX([PK_Accounts]))
            WHERE [Id]=@AccountId AND [UserId]=@UserId;

            DECLARE @recorded datetimeoffset(7) = TODATETIMEOFFSET(SYSUTCDATETIME(), ''+00:00'');
            DECLARE @effective date = CONVERT(date, @recorded AT TIME ZONE ''SA Western Standard Time'');
            DECLARE @initialized bit, @balance decimal(28,2);
            SET @code = NULL;

            IF @accountCurrency IS NULL SET @code = ''account.not_found'';
            ELSE IF @status <> 1 SET @code = ''account.archived'';
            ELSE IF @accountCurrency <> @ccy SET @code = ''account.currency_mismatch'';
            ELSE
            BEGIN
                EXEC [dbo].[ReadLockedFinancialBalance] @UserId, @AccountId, @ccy, @initialized OUTPUT, @balance OUTPUT;
                IF @initialized = 1 SET @code = ''opening.already_initialized'';
            END;

            SET @outcome = NEWID();
            DECLARE @batch uniqueidentifier = NULL, @operation uniqueidentifier = NULL;
            DECLARE @outcomeKind int = 2;
            IF @code IS NULL
            BEGIN
                SET @batch = NEWID();
                SET @outcomeKind = 1;
                SET @code = ''opening.initialized'';
                INSERT INTO [dbo].[FinancialPostingBatches]
                    ([Id],[UserId],[CommandType],[RecordedAtUtc],[EffectiveDate],[AccountingTimeZone])
                VALUES (@batch,@UserId,1,@recorded,@effective,''America/Santo_Domingo'');

                IF @amount > 0
                BEGIN
                    SET @operation = NEWID();
                    INSERT INTO [dbo].[FinancialOperations]
                        ([Id],[UserId],[BatchId],[Kind],[Currency],[Amount],[SourceAccountId],[DestinationAccountId],
                         [OriginalOperationId],[OriginalOperationKind],[Reason])
                    VALUES (@operation,@UserId,@batch,1,@ccy,@amount,NULL,@AccountId,NULL,NULL,@Reason);
                END;

                INSERT INTO [dbo].[FinancialOpeningVersions]
                    ([UserId],[Currency],[AccountId],[Revision],[PreviousRevision],[BatchId],
                     [OpeningOperationId],[OpeningOperationKind],[Reason])
                VALUES (@UserId,@ccy,@AccountId,1,NULL,@batch,@operation,
                        CASE WHEN @operation IS NULL THEN NULL ELSE 1 END,@Reason);

                SET @receipt = (SELECT 1 AS [receiptVersion], @AccountId AS [accountId], @batch AS [batchId],
                    @operation AS [operationId], 1 AS [revision], @amount AS [openingAmount], @ccy AS [currency],
                    @recorded AS [recordedAtUtc], @effective AS [effectiveDate]
                    FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER);
            END
            ELSE
                SET @receipt = (SELECT 1 AS [receiptVersion], @code AS [failure] FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);

            INSERT INTO [dbo].[FinancialRequestOutcomes]
                ([Id],[UserId],[CommandType],[IdempotencyKey],[PayloadFingerprint],[FingerprintVersion],
                 [OutcomeKind],[BatchId],[ResultCode],[ReceiptJson],[RecordedAtUtc])
            VALUES (@outcome,@UserId,1,@key,@fingerprint,1,@outcomeKind,@batch,@code,@receipt,@recorded);

            DECLARE @summary nvarchar(max) = (SELECT @AccountId AS [accountId], @batch AS [batchId]
                FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER);
            INSERT INTO [dbo].[FinancialAuditEntries] ([Id],[UserId],[OutcomeId],[RecordedAtUtc],[Action],[SummaryJson])
            VALUES (NEWID(),@UserId,@outcome,@recorded,
                CASE WHEN @outcomeKind=1 THEN ''financial.opening.posted'' ELSE ''financial.opening.rejected'' END,@summary);

            IF @outcomeKind = 1
            BEGIN
                EXEC [dbo].[ReadLockedFinancialBalance] @UserId, @AccountId, @ccy, @initialized OUTPUT, @balance OUTPUT;
                IF @initialized <> 1 OR @balance IS NULL OR @balance <> @amount
                    THROW 51020, ''Opening final-batch validation failed.'', 1;
            END;

            COMMIT;
            SELECT @code AS [ResultCode], @receipt AS [ReceiptJson];
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123224234_InitialFinancialWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[GetDerivedFinancialBalance]
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier
    AS
    BEGIN
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT <> 0
            THROW 51011, ''The financial read cannot join an ambient transaction.'', 1;
        IF @UserId IS NULL OR @AccountId IS NULL
           OR @UserId=''00000000-0000-0000-0000-000000000000''
           OR @AccountId=''00000000-0000-0000-0000-000000000000''
            THROW 51010, ''Invalid financial read input.'', 1;

        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
        BEGIN TRY
            BEGIN TRANSACTION;
            -- U locks serialize readers with financial writers even under RCSI.
            EXEC [dbo].[AcquireFinancialAccountLocks] @UserId, @AccountId;
            DECLARE @currency varchar(3), @initialized bit, @balance decimal(28,2);
            SELECT @currency=[Currency] FROM [dbo].[Accounts] WHERE [UserId]=@UserId AND [Id]=@AccountId;
            IF @currency IS NULL
            BEGIN
                COMMIT;
                SELECT CONVERT(varchar(64),''account.not_found'') AS [ResultCode],
                    CONVERT(varchar(3),NULL) AS [Currency], CONVERT(bit,NULL) AS [IsInitialized],
                    CONVERT(decimal(28,2),NULL) AS [Amount];
                RETURN;
            END;

            EXEC [dbo].[ReadLockedFinancialBalance] @UserId, @AccountId, @currency, @initialized OUTPUT, @balance OUTPUT;
            COMMIT;
            SELECT CONVERT(varchar(64),''balance.read'') AS [ResultCode], @currency AS [Currency],
                @initialized AS [IsInitialized], @balance AS [Amount];
        END TRY
        BEGIN CATCH
            IF XACT_STATE() <> 0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123224234_InitialFinancialWriter'
)
BEGIN
    EXEC(N'
    CREATE ROLE [VaultFinanceFinancialRuntime] AUTHORIZATION [dbo];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::[dbo].[FinancialPostingBatches] TO [VaultFinanceFinancialRuntime];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::[dbo].[FinancialOperations] TO [VaultFinanceFinancialRuntime];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::[dbo].[FinancialOpeningVersions] TO [VaultFinanceFinancialRuntime];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::[dbo].[FinancialRequestOutcomes] TO [VaultFinanceFinancialRuntime];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::[dbo].[FinancialAuditEntries] TO [VaultFinanceFinancialRuntime];
    DENY SELECT ON OBJECT::[dbo].[FinancialAccountMovements] TO [VaultFinanceFinancialRuntime];
    GRANT EXECUTE ON OBJECT::[dbo].[InitializeFinancialOpening] TO [VaultFinanceFinancialRuntime];
    GRANT EXECUTE ON OBJECT::[dbo].[GetDerivedFinancialBalance] TO [VaultFinanceFinancialRuntime];
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123224234_InitialFinancialWriter'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261123224234_InitialFinancialWriter', N'10.0.15');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124145702_FinancialIncomeExpenseWriter'
)
BEGIN
    EXEC(N'-- Frozen DDL for the Income/Expense increment. Applied migrations remain unchanged.
    CREATE PROCEDURE [dbo].[ExecuteFinancialWrite]
        @CommandType int,
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier,
        @AmountText nvarchar(max),
        @Currency nvarchar(max),
        @Reason nvarchar(max),
        @IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT <> 0
            THROW 51011, ''The financial protocol cannot join an ambient transaction.'', 1;

        DECLARE @empty uniqueidentifier=''00000000-0000-0000-0000-000000000000'';
        DECLARE @amount decimal(28,2)=TRY_CONVERT(decimal(28,2),@AmountText);
        DECLARE @trim nvarchar(64)=NCHAR(9)+NCHAR(10)+NCHAR(11)+NCHAR(12)+NCHAR(13)+NCHAR(32)+NCHAR(133)+NCHAR(160)+NCHAR(5760)+NCHAR(8192)+NCHAR(8193)+NCHAR(8194)+NCHAR(8195)+NCHAR(8196)+NCHAR(8197)+NCHAR(8198)+NCHAR(8199)+NCHAR(8200)+NCHAR(8201)+NCHAR(8202)+NCHAR(8232)+NCHAR(8233)+NCHAR(8239)+NCHAR(8287)+NCHAR(12288);

        IF @CommandType IS NULL OR @CommandType NOT IN (1,3,4)
           OR @UserId IS NULL OR @UserId=@empty OR @AccountId IS NULL OR @AccountId=@empty
           OR @amount IS NULL OR @amount<0 OR (@CommandType<>1 AND @amount=0)
           OR @AmountText IS NULL OR DATALENGTH(@AmountText) NOT BETWEEN 8 AND 58
           OR DATALENGTH(CONVERT(nvarchar(40),@amount))<>DATALENGTH(@AmountText)
           OR CONVERT(nvarchar(40),@amount) COLLATE Latin1_General_100_BIN2<>@AmountText COLLATE Latin1_General_100_BIN2
           OR @Currency IS NULL OR DATALENGTH(@Currency)<>6
           OR @Currency COLLATE Latin1_General_100_BIN2 NOT IN (N''DOP'',N''USD'')
           OR (@CommandType=1 AND @Reason IS NULL)
           OR (@Reason IS NOT NULL AND (DATALENGTH(@Reason) NOT BETWEEN 2 AND 400
               OR DATALENGTH(@Reason)<>DATALENGTH(TRIM(@trim FROM @Reason))))
           OR @IdempotencyKey IS NULL OR DATALENGTH(@IdempotencyKey) NOT BETWEEN 2 AND 256
            THROW 51010, ''Invalid financial protocol input.'', 1;

        DECLARE @position int=1,@character int;
        WHILE @position<=DATALENGTH(@IdempotencyKey)/2
        BEGIN
            SET @character=UNICODE(SUBSTRING(@IdempotencyKey,@position,1));
            IF NOT (@character BETWEEN 48 AND 57 OR @character BETWEEN 65 AND 90
                 OR @character BETWEEN 97 AND 122 OR @character IN (45,95))
                THROW 51010, ''Invalid idempotency key.'', 1;
            SET @position+=1;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.AspNetUsers WHERE Id=@UserId)
            THROW 51010, ''The trusted owner context is invalid.'', 1;

        DECLARE @key varchar(128)=CONVERT(varchar(128),@IdempotencyKey),@ccy varchar(3)=CONVERT(varchar(3),@Currency);
        DECLARE @header nvarchar(16)=CASE @CommandType WHEN 1 THEN N''VF-OPEN'' WHEN 3 THEN N''VF-INCOME'' ELSE N''VF-EXPENSE'' END;
        DECLARE @name varchar(16)=CASE @CommandType WHEN 1 THEN ''opening'' WHEN 3 THEN ''income'' ELSE ''expense'' END;
        DECLARE @kind int=CASE @CommandType WHEN 1 THEN 1 WHEN 3 THEN 2 ELSE 3 END;
        DECLARE @reasonTail nvarchar(max)=CASE WHEN @Reason IS NULL THEN N''-1:''
            ELSE CONVERT(nvarchar(10),DATALENGTH(@Reason)/2)+N'':''+@Reason END;
        -- Opening v1 bytes stay identical to InitialFinancialWriter. New types have distinct headers.
        DECLARE @canonical nvarchar(max)=@header+NCHAR(10)+N''1''+NCHAR(10)
            +LOWER(CONVERT(nvarchar(36),@AccountId))+NCHAR(10)+@AmountText+NCHAR(10)+@Currency+NCHAR(10)+@reasonTail;
        DECLARE @fingerprint char(64)=CONVERT(char(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@canonical)),2);
        DECLARE @resource nvarchar(255)=N''VF:''+CONVERT(nvarchar(10),@CommandType)+N'':''
            +CONVERT(nvarchar(36),@UserId)+N'':''
            +CONVERT(nvarchar(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@IdempotencyKey)),2);
        DECLARE @code varchar(64),@receipt nvarchar(max),@existingHash char(64),@existingVersion int;
        DECLARE @outcome uniqueidentifier,@lockResult int;
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

        BEGIN TRY
            BEGIN TRANSACTION;
            EXEC @lockResult=sys.sp_getapplock @Resource=@resource,@LockMode=''Exclusive'',
                @LockOwner=''Transaction'',@LockTimeout=5000,@DbPrincipal=''public'';
            IF @lockResult<0
                THROW 51030, ''The financial request lock could not be acquired.'', 1;

            SELECT @outcome=Id,@existingHash=PayloadFingerprint,@existingVersion=FingerprintVersion,
                   @code=ResultCode,@receipt=ReceiptJson
            FROM dbo.FinancialRequestOutcomes
            WHERE UserId=@UserId AND CommandType=@CommandType AND IdempotencyKey=@key;
            IF @outcome IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM dbo.FinancialAuditEntries WHERE UserId=@UserId AND OutcomeId=@outcome)
                    THROW 51020, ''The stored result has incomplete audit history.'', 1;
                IF @existingVersion<>1 OR @existingHash COLLATE Latin1_General_100_BIN2<>@fingerprint COLLATE Latin1_General_100_BIN2
                BEGIN
                    SET @code=''idempotency.conflict'';
                    SET @receipt=N''{"receiptVersion":1,"failure":"idempotency.conflict"}'';
                END;
                COMMIT;
                SELECT @code AS ResultCode,@receipt AS ReceiptJson;
                RETURN;
            END;

            EXEC dbo.AcquireFinancialAccountLocks @UserId,@AccountId;
            DECLARE @accountCurrency varchar(3),@status int,@initialized bit,@balance decimal(28,2);
            SELECT @accountCurrency=Currency,@status=Status
            FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,INDEX(PK_Accounts))
            WHERE Id=@AccountId AND UserId=@UserId;
            SET @code=NULL;
            IF @accountCurrency IS NULL SET @code=''account.not_found'';
            ELSE IF @status<>1 SET @code=''account.archived'';
            ELSE IF @accountCurrency<>@ccy SET @code=''account.currency_mismatch'';
            ELSE
            BEGIN
                EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                IF @CommandType=1 AND @initialized=1 SET @code=''opening.already_initialized'';
                ELSE IF @CommandType<>1 AND @initialized=0 SET @code=''account.uninitialized'';
            END;

            DECLARE @recorded datetimeoffset(7)=TODATETIMEOFFSET(SYSUTCDATETIME(),''+00:00'');
            DECLARE @effective date=CONVERT(date,@recorded AT TIME ZONE ''SA Western Standard Time'');
            DECLARE @expected decimal(29,2);
            IF @code IS NULL
            BEGIN
                IF @CommandType=1 SET @expected=@amount;
                ELSE
                BEGIN
                    IF @balance IS NULL
                        THROW 51020, ''An initialized account has no valid balance.'', 1;
                    -- Two bounded decimal(28,2) operands produce exact decimal(29,2), never decimal(38,2) arithmetic.
                    SET @expected=CASE WHEN @CommandType=3 THEN @balance+@amount ELSE @balance-@amount END;
                    IF @expected<0 SET @code=''funds.insufficient'';
                    ELSE IF @expected>CONVERT(decimal(28,2),''99999999999999999999999999.99'')
                        SET @code=''balance.limit_exceeded'';

                    DECLARE @lastUtc datetimeoffset(7),@lastDate date;
                    SELECT @lastUtc=MAX(b.RecordedAtUtc),@lastDate=MAX(b.EffectiveDate)
                    FROM dbo.FinancialPostingBatches b
                    JOIN (
                        SELECT BatchId FROM dbo.FinancialAccountMovements WHERE UserId=@UserId AND AccountId=@AccountId
                        UNION
                        SELECT BatchId FROM dbo.FinancialOpeningVersions WHERE UserId=@UserId AND AccountId=@AccountId
                    ) related ON related.BatchId=b.Id
                    WHERE b.UserId=@UserId;
                    IF @code IS NULL AND (@lastUtc>@recorded OR @lastDate>@effective)
                        THROW 51020, ''Financial recording time or accounting date regressed.'', 1;
                END;
            END;

            SET @outcome=NEWID();
            DECLARE @batch uniqueidentifier=NULL,@operation uniqueidentifier=NULL,@outcomeKind int=2;
            IF @code IS NULL
            BEGIN
                SET @batch=NEWID();
                SET @outcomeKind=1;
                SET @code=CASE WHEN @CommandType=1 THEN ''opening.initialized'' ELSE @name+''.posted'' END;
                INSERT INTO dbo.FinancialPostingBatches (Id,UserId,CommandType,RecordedAtUtc,EffectiveDate,AccountingTimeZone)
                VALUES (@batch,@UserId,@CommandType,@recorded,@effective,''America/Santo_Domingo'');

                IF @amount>0
                BEGIN
                    SET @operation=NEWID();
                    INSERT INTO dbo.FinancialOperations
                        (Id,UserId,BatchId,Kind,Currency,Amount,SourceAccountId,DestinationAccountId,
                         OriginalOperationId,OriginalOperationKind,Reason)
                    VALUES (@operation,@UserId,@batch,@kind,@ccy,@amount,
                        CASE WHEN @CommandType=4 THEN @AccountId ELSE NULL END,
                        CASE WHEN @CommandType<>4 THEN @AccountId ELSE NULL END,NULL,NULL,@Reason);
                END;
                IF @CommandType=1
                BEGIN
                    INSERT INTO dbo.FinancialOpeningVersions
                        (UserId,Currency,AccountId,Revision,PreviousRevision,BatchId,OpeningOperationId,OpeningOperationKind,Reason)
                    VALUES (@UserId,@ccy,@AccountId,1,NULL,@batch,@operation,CASE WHEN @operation IS NULL THEN NULL ELSE 1 END,@Reason);
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        1 AS revision,@amount AS openingAmount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                END
                ELSE
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        @kind AS kind,@amount AS amount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            END
            ELSE
                SET @receipt=(SELECT 1 AS receiptVersion,@code AS failure FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);

            INSERT INTO dbo.FinancialRequestOutcomes
                (Id,UserId,CommandType,IdempotencyKey,PayloadFingerprint,FingerprintVersion,OutcomeKind,BatchId,ResultCode,ReceiptJson,RecordedAtUtc)
            VALUES (@outcome,@UserId,@CommandType,@key,@fingerprint,1,@outcomeKind,@batch,@code,@receipt,@recorded);
            DECLARE @summary nvarchar(max)=(SELECT @AccountId AS accountId,@batch AS batchId
                FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            INSERT INTO dbo.FinancialAuditEntries (Id,UserId,OutcomeId,RecordedAtUtc,Action,SummaryJson)
            VALUES (NEWID(),@UserId,@outcome,@recorded,''financial.''+@name+CASE WHEN @outcomeKind=1 THEN ''.posted'' ELSE ''.rejected'' END,@summary);

            IF @outcomeKind=1
            BEGIN
                EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                IF @initialized<>1 OR @balance IS NULL OR @balance<>@expected
                    THROW 51020, ''Financial final-batch validation failed.'', 1;
            END;
            COMMIT;
            SELECT @code AS ResultCode,@receipt AS ReceiptJson;
        END TRY
        BEGIN CATCH
            IF XACT_STATE()<>0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124145702_FinancialIncomeExpenseWriter'
)
BEGIN
    EXEC(N'
    CREATE OR ALTER PROCEDURE [dbo].[InitializeFinancialOpening]
        @UserId uniqueidentifier,@AccountId uniqueidentifier,@AmountText nvarchar(max),
        @Currency nvarchar(max),@Reason nvarchar(max),@IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        EXEC dbo.ExecuteFinancialWrite 1,@UserId,@AccountId,@AmountText,@Currency,@Reason,@IdempotencyKey;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124145702_FinancialIncomeExpenseWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[RecordFinancialIncome]
        @UserId uniqueidentifier,@AccountId uniqueidentifier,@AmountText nvarchar(max),
        @Currency nvarchar(max),@Reason nvarchar(max)=NULL,@IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        EXEC dbo.ExecuteFinancialWrite 3,@UserId,@AccountId,@AmountText,@Currency,@Reason,@IdempotencyKey;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124145702_FinancialIncomeExpenseWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[RecordFinancialExpense]
        @UserId uniqueidentifier,@AccountId uniqueidentifier,@AmountText nvarchar(max),
        @Currency nvarchar(max),@Reason nvarchar(max)=NULL,@IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        EXEC dbo.ExecuteFinancialWrite 4,@UserId,@AccountId,@AmountText,@Currency,@Reason,@IdempotencyKey;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124145702_FinancialIncomeExpenseWriter'
)
BEGIN
    EXEC(N'
    GRANT EXECUTE ON OBJECT::[dbo].[RecordFinancialIncome] TO [VaultFinanceFinancialRuntime];
    GRANT EXECUTE ON OBJECT::[dbo].[RecordFinancialExpense] TO [VaultFinanceFinancialRuntime];
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124145702_FinancialIncomeExpenseWriter'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124145702_FinancialIncomeExpenseWriter', N'10.0.15');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124152847_FinancialTransferWriter'
)
BEGIN
    EXEC(N'-- Frozen transfer increment. No prior migration resource is edited.
    CREATE OR ALTER PROCEDURE [dbo].[AcquireFinancialAccountLocks]
        @UserId uniqueidentifier,
        @FirstAccountId uniqueidentifier,
        @SecondAccountId uniqueidentifier = NULL
    AS
    BEGIN
        SET NOCOUNT ON;
        IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1
            THROW 51011, ''Account locks require an active committable transaction.'', 1;

        DECLARE @ids table ([Id] uniqueidentifier NOT NULL PRIMARY KEY);
        INSERT INTO @ids VALUES (@FirstAccountId);
        IF @SecondAccountId IS NOT NULL AND @SecondAccountId <> @FirstAccountId
            INSERT INTO @ids VALUES (@SecondAccountId);

        -- The cursor sorts a private table of identifiers, NOT Account rows.
        -- Each loop issues a separate singleton PK seek and completes before the next lookup.
        -- FORCESEEK prevents a scan from acquiring unrelated account U locks out of order.
        DECLARE @id uniqueidentifier, @locked uniqueidentifier;
        DECLARE account_locks CURSOR LOCAL FAST_FORWARD FOR SELECT [Id] FROM @ids ORDER BY [Id];
        OPEN account_locks;
        FETCH NEXT FROM account_locks INTO @id;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @locked = [Id]
            FROM [dbo].[Accounts] WITH (UPDLOCK, HOLDLOCK, ROWLOCK, FORCESEEK([PK_Accounts]([Id])))
            WHERE [Id] = @id AND [UserId] = @UserId;
            FETCH NEXT FROM account_locks INTO @id;
        END;
        CLOSE account_locks;
        DEALLOCATE account_locks;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124152847_FinancialTransferWriter'
)
BEGIN
    EXEC(N'
    -- One shared transaction owner. Legacy fingerprints/receipts remain byte-compatible.
    CREATE OR ALTER PROCEDURE [dbo].[ExecuteFinancialWrite]
        @CommandType int,
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier,
        @AmountText nvarchar(max),
        @Currency nvarchar(max),
        @Reason nvarchar(max),
        @IdempotencyKey nvarchar(max),
        @DestinationAccountId uniqueidentifier=NULL
    AS
    BEGIN
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT <> 0
            THROW 51011, ''The financial protocol cannot join an ambient transaction.'', 1;

        DECLARE @empty uniqueidentifier=''00000000-0000-0000-0000-000000000000'';
        DECLARE @amount decimal(28,2)=TRY_CONVERT(decimal(28,2),@AmountText);
        DECLARE @trim nvarchar(64)=NCHAR(9)+NCHAR(10)+NCHAR(11)+NCHAR(12)+NCHAR(13)+NCHAR(32)+NCHAR(133)+NCHAR(160)+NCHAR(5760)+NCHAR(8192)+NCHAR(8193)+NCHAR(8194)+NCHAR(8195)+NCHAR(8196)+NCHAR(8197)+NCHAR(8198)+NCHAR(8199)+NCHAR(8200)+NCHAR(8201)+NCHAR(8202)+NCHAR(8232)+NCHAR(8233)+NCHAR(8239)+NCHAR(8287)+NCHAR(12288);

        IF @CommandType IS NULL OR @CommandType NOT IN (1,3,4,5)
           OR @UserId IS NULL OR @UserId=@empty OR @AccountId IS NULL OR @AccountId=@empty
           OR (@CommandType=5 AND (@DestinationAccountId IS NULL OR @DestinationAccountId=@empty OR @DestinationAccountId=@AccountId))
           OR (@CommandType<>5 AND @DestinationAccountId IS NOT NULL)
           OR @amount IS NULL OR @amount<0 OR (@CommandType<>1 AND @amount=0)
           OR @AmountText IS NULL OR DATALENGTH(@AmountText) NOT BETWEEN 8 AND 58
           OR DATALENGTH(CONVERT(nvarchar(40),@amount))<>DATALENGTH(@AmountText)
           OR CONVERT(nvarchar(40),@amount) COLLATE Latin1_General_100_BIN2<>@AmountText COLLATE Latin1_General_100_BIN2
           OR @Currency IS NULL OR DATALENGTH(@Currency)<>6
           OR @Currency COLLATE Latin1_General_100_BIN2 NOT IN (N''DOP'',N''USD'')
           OR (@CommandType=1 AND @Reason IS NULL)
           OR (@Reason IS NOT NULL AND (DATALENGTH(@Reason) NOT BETWEEN 2 AND 400
               OR DATALENGTH(@Reason)<>DATALENGTH(TRIM(@trim FROM @Reason))))
           OR @IdempotencyKey IS NULL OR DATALENGTH(@IdempotencyKey) NOT BETWEEN 2 AND 256
            THROW 51010, ''Invalid financial protocol input.'', 1;

        DECLARE @position int=1,@character int;
        WHILE @position<=DATALENGTH(@IdempotencyKey)/2
        BEGIN
            SET @character=UNICODE(SUBSTRING(@IdempotencyKey,@position,1));
            IF NOT (@character BETWEEN 48 AND 57 OR @character BETWEEN 65 AND 90
                 OR @character BETWEEN 97 AND 122 OR @character IN (45,95))
                THROW 51010, ''Invalid idempotency key.'', 1;
            SET @position+=1;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.AspNetUsers WHERE Id=@UserId)
            THROW 51010, ''The trusted owner context is invalid.'', 1;

        DECLARE @key varchar(128)=CONVERT(varchar(128),@IdempotencyKey),@ccy varchar(3)=CONVERT(varchar(3),@Currency);
        DECLARE @header nvarchar(16)=CASE @CommandType WHEN 1 THEN N''VF-OPEN'' WHEN 3 THEN N''VF-INCOME'' WHEN 4 THEN N''VF-EXPENSE'' ELSE N''VF-TRANSFER'' END;
        DECLARE @name varchar(16)=CASE @CommandType WHEN 1 THEN ''opening'' WHEN 3 THEN ''income'' WHEN 4 THEN ''expense'' ELSE ''transfer'' END;
        DECLARE @kind int=CASE @CommandType WHEN 1 THEN 1 WHEN 3 THEN 2 WHEN 4 THEN 3 ELSE 4 END;
        DECLARE @reasonTail nvarchar(max)=CASE WHEN @Reason IS NULL THEN N''-1:''
            ELSE CONVERT(nvarchar(10),DATALENGTH(@Reason)/2)+N'':''+@Reason END;
        -- Opening v1 bytes stay identical to InitialFinancialWriter. New types have distinct headers.
        DECLARE @canonical nvarchar(max)=@header+NCHAR(10)+N''1''+NCHAR(10)
            +LOWER(CONVERT(nvarchar(36),@AccountId))+NCHAR(10)
            +CASE WHEN @CommandType=5 THEN LOWER(CONVERT(nvarchar(36),@DestinationAccountId))+NCHAR(10) ELSE N'''' END
            +@AmountText+NCHAR(10)+@Currency+NCHAR(10)+@reasonTail;
        DECLARE @fingerprint char(64)=CONVERT(char(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@canonical)),2);
        DECLARE @resource nvarchar(255)=N''VF:''+CONVERT(nvarchar(10),@CommandType)+N'':''
            +CONVERT(nvarchar(36),@UserId)+N'':''
            +CONVERT(nvarchar(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@IdempotencyKey)),2);
        DECLARE @code varchar(64),@receipt nvarchar(max),@existingHash char(64),@existingVersion int;
        DECLARE @outcome uniqueidentifier,@lockResult int;
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

        BEGIN TRY
            BEGIN TRANSACTION;
            EXEC @lockResult=sys.sp_getapplock @Resource=@resource,@LockMode=''Exclusive'',
                @LockOwner=''Transaction'',@LockTimeout=5000,@DbPrincipal=''public'';
            IF @lockResult<0
                THROW 51030, ''The financial request lock could not be acquired.'', 1;

            SELECT @outcome=Id,@existingHash=PayloadFingerprint,@existingVersion=FingerprintVersion,
                   @code=ResultCode,@receipt=ReceiptJson
            FROM dbo.FinancialRequestOutcomes
            WHERE UserId=@UserId AND CommandType=@CommandType AND IdempotencyKey=@key;
            IF @outcome IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM dbo.FinancialAuditEntries WHERE UserId=@UserId AND OutcomeId=@outcome)
                    THROW 51020, ''The stored result has incomplete audit history.'', 1;
                IF @existingVersion<>1 OR @existingHash COLLATE Latin1_General_100_BIN2<>@fingerprint COLLATE Latin1_General_100_BIN2
                BEGIN
                    SET @code=''idempotency.conflict'';
                    SET @receipt=N''{"receiptVersion":1,"failure":"idempotency.conflict"}'';
                END;
                COMMIT;
                SELECT @code AS ResultCode,@receipt AS ReceiptJson;
                RETURN;
            END;

            EXEC dbo.AcquireFinancialAccountLocks @UserId,@AccountId,@DestinationAccountId;
            DECLARE @accountCurrency varchar(3),@status int,@initialized bit,@balance decimal(28,2);
            DECLARE @destinationCurrency varchar(3),@destinationStatus int,@destinationInitialized bit,@destinationBalance decimal(28,2);
            SELECT @accountCurrency=Currency,@status=Status
            FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id)))
            WHERE Id=@AccountId AND UserId=@UserId;
            IF @CommandType=5
                SELECT @destinationCurrency=Currency,@destinationStatus=Status
                FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id)))
                WHERE Id=@DestinationAccountId AND UserId=@UserId;
            SET @code=NULL;
            -- Resolve both owned participants before exposing any other account-state rejection.
            IF @accountCurrency IS NULL OR (@CommandType=5 AND @destinationCurrency IS NULL) SET @code=''account.not_found'';
            ELSE IF @status<>1 OR (@CommandType=5 AND @destinationStatus<>1) SET @code=''account.archived'';
            ELSE IF @accountCurrency<>@ccy OR (@CommandType=5 AND @destinationCurrency<>@ccy) SET @code=''account.currency_mismatch'';
            ELSE
            BEGIN
                EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                IF @CommandType=5
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@DestinationAccountId,@ccy,@destinationInitialized OUTPUT,@destinationBalance OUTPUT;
                IF @CommandType=1 AND @initialized=1 SET @code=''opening.already_initialized'';
                ELSE IF @CommandType<>1 AND (@initialized=0 OR (@CommandType=5 AND @destinationInitialized=0)) SET @code=''account.uninitialized'';
            END;

            DECLARE @recorded datetimeoffset(7)=TODATETIMEOFFSET(SYSUTCDATETIME(),''+00:00'');
            DECLARE @effective date=CONVERT(date,@recorded AT TIME ZONE ''SA Western Standard Time'');
            DECLARE @expected decimal(29,2),@destinationExpected decimal(29,2),@combinedBefore decimal(29,2);
            IF @code IS NULL
            BEGIN
                IF @CommandType=1 SET @expected=@amount;
                ELSE
                BEGIN
                    IF @balance IS NULL
                        THROW 51020, ''An initialized account has no valid balance.'', 1;
                    -- Two bounded decimal(28,2) operands produce exact decimal(29,2), never decimal(38,2) arithmetic.
                    SET @expected=CASE WHEN @CommandType=3 THEN @balance+@amount ELSE @balance-@amount END;
                    IF @CommandType=5
                    BEGIN
                        IF @destinationBalance IS NULL
                            THROW 51020, ''An initialized destination has no valid balance.'', 1;
                        SET @destinationExpected=@destinationBalance+@amount;
                        SET @combinedBefore=@balance+@destinationBalance;
                        -- decimal(29,2) + decimal(29,2) stays exact in decimal(30,2).
                        IF @expected+@destinationExpected<>@combinedBefore
                            THROW 51020, ''Transfer conservation validation failed.'', 1;
                    END;
                    IF @expected<0 SET @code=''funds.insufficient'';
                    ELSE IF @expected>CONVERT(decimal(28,2),''99999999999999999999999999.99'')
                         OR (@CommandType=5 AND @destinationExpected>CONVERT(decimal(28,2),''99999999999999999999999999.99''))
                        SET @code=''balance.limit_exceeded'';

                    DECLARE @lastUtc datetimeoffset(7),@lastDate date;
                    SELECT @lastUtc=MAX(b.RecordedAtUtc),@lastDate=MAX(b.EffectiveDate)
                    FROM dbo.FinancialPostingBatches b
                    JOIN (
                        SELECT BatchId FROM dbo.FinancialAccountMovements WHERE UserId=@UserId AND AccountId IN (@AccountId,@DestinationAccountId)
                        UNION
                        SELECT BatchId FROM dbo.FinancialOpeningVersions WHERE UserId=@UserId AND AccountId IN (@AccountId,@DestinationAccountId)
                    ) related ON related.BatchId=b.Id
                    WHERE b.UserId=@UserId;
                    IF @code IS NULL AND (@lastUtc>@recorded OR @lastDate>@effective)
                        THROW 51020, ''Financial recording time or accounting date regressed.'', 1;
                END;
            END;

            SET @outcome=NEWID();
            DECLARE @batch uniqueidentifier=NULL,@operation uniqueidentifier=NULL,@outcomeKind int=2;
            IF @code IS NULL
            BEGIN
                SET @batch=NEWID();
                SET @outcomeKind=1;
                SET @code=CASE WHEN @CommandType=1 THEN ''opening.initialized'' ELSE @name+''.posted'' END;
                INSERT INTO dbo.FinancialPostingBatches (Id,UserId,CommandType,RecordedAtUtc,EffectiveDate,AccountingTimeZone)
                VALUES (@batch,@UserId,@CommandType,@recorded,@effective,''America/Santo_Domingo'');

                IF @amount>0
                BEGIN
                    SET @operation=NEWID();
                    INSERT INTO dbo.FinancialOperations
                        (Id,UserId,BatchId,Kind,Currency,Amount,SourceAccountId,DestinationAccountId,
                         OriginalOperationId,OriginalOperationKind,Reason)
                    VALUES (@operation,@UserId,@batch,@kind,@ccy,@amount,
                        CASE WHEN @CommandType IN (4,5) THEN @AccountId ELSE NULL END,
                        CASE WHEN @CommandType=5 THEN @DestinationAccountId WHEN @CommandType=4 THEN NULL ELSE @AccountId END,NULL,NULL,@Reason);
                END;
                IF @CommandType=1
                BEGIN
                    INSERT INTO dbo.FinancialOpeningVersions
                        (UserId,Currency,AccountId,Revision,PreviousRevision,BatchId,OpeningOperationId,OpeningOperationKind,Reason)
                    VALUES (@UserId,@ccy,@AccountId,1,NULL,@batch,@operation,CASE WHEN @operation IS NULL THEN NULL ELSE 1 END,@Reason);
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        1 AS revision,@amount AS openingAmount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                END
                ELSE IF @CommandType=5
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS sourceAccountId,@DestinationAccountId AS destinationAccountId,
                        @batch AS batchId,@operation AS operationId,@kind AS kind,@amount AS amount,@ccy AS currency,
                        @recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                ELSE
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        @kind AS kind,@amount AS amount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            END
            ELSE
                SET @receipt=(SELECT 1 AS receiptVersion,@code AS failure FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);

            INSERT INTO dbo.FinancialRequestOutcomes
                (Id,UserId,CommandType,IdempotencyKey,PayloadFingerprint,FingerprintVersion,OutcomeKind,BatchId,ResultCode,ReceiptJson,RecordedAtUtc)
            VALUES (@outcome,@UserId,@CommandType,@key,@fingerprint,1,@outcomeKind,@batch,@code,@receipt,@recorded);
            DECLARE @summary nvarchar(max);
            IF @CommandType=5
                SET @summary=(SELECT @AccountId AS sourceAccountId,@DestinationAccountId AS destinationAccountId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            ELSE
                SET @summary=(SELECT @AccountId AS accountId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            INSERT INTO dbo.FinancialAuditEntries (Id,UserId,OutcomeId,RecordedAtUtc,Action,SummaryJson)
            VALUES (NEWID(),@UserId,@outcome,@recorded,''financial.''+@name+CASE WHEN @outcomeKind=1 THEN ''.posted'' ELSE ''.rejected'' END,@summary);

            IF @outcomeKind=1
            BEGIN
                EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                IF @initialized<>1 OR @balance IS NULL OR @balance<>@expected
                    THROW 51020, ''Financial final-batch validation failed.'', 1;
                IF @CommandType=5
                BEGIN
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@DestinationAccountId,@ccy,@destinationInitialized OUTPUT,@destinationBalance OUTPUT;
                    IF @destinationInitialized<>1 OR @destinationBalance IS NULL OR @destinationBalance<>@destinationExpected
                        THROW 51020, ''Transfer destination final-batch validation failed.'', 1;
                    IF @balance+@destinationBalance<>@combinedBefore
                        THROW 51020, ''Transfer final conservation validation failed.'', 1;
                END;
            END;
            COMMIT;
            SELECT @code AS ResultCode,@receipt AS ReceiptJson;
        END TRY
        BEGIN CATCH
            IF XACT_STATE()<>0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124152847_FinancialTransferWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[RecordFinancialTransfer]
        @UserId uniqueidentifier,@SourceAccountId uniqueidentifier,@DestinationAccountId uniqueidentifier,
        @AmountText nvarchar(max),@Currency nvarchar(max),@Reason nvarchar(max)=NULL,@IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        EXEC dbo.ExecuteFinancialWrite @CommandType=5,@UserId=@UserId,@AccountId=@SourceAccountId,
            @AmountText=@AmountText,@Currency=@Currency,@Reason=@Reason,@IdempotencyKey=@IdempotencyKey,
            @DestinationAccountId=@DestinationAccountId;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124152847_FinancialTransferWriter'
)
BEGIN
    EXEC(N'
    GRANT EXECUTE ON OBJECT::[dbo].[RecordFinancialTransfer] TO [VaultFinanceFinancialRuntime];
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124152847_FinancialTransferWriter'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124152847_FinancialTransferWriter', N'10.0.15');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160033_FinancialReversalWriter'
)
BEGIN
    EXEC(N'-- Frozen reversal increment; previous migration resources remain unchanged.
    CREATE OR ALTER PROCEDURE [dbo].[ExecuteFinancialWrite]
        @CommandType int,
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier,
        @AmountText nvarchar(max),
        @Currency nvarchar(max),
        @Reason nvarchar(max),
        @IdempotencyKey nvarchar(max),
        @DestinationAccountId uniqueidentifier=NULL,
        @OriginalOperationId uniqueidentifier=NULL
    AS
    BEGIN
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT <> 0
            THROW 51011, ''The financial protocol cannot join an ambient transaction.'', 1;

        DECLARE @empty uniqueidentifier=''00000000-0000-0000-0000-000000000000'';
        DECLARE @amount decimal(28,2)=TRY_CONVERT(decimal(28,2),@AmountText);
        DECLARE @trim nvarchar(64)=NCHAR(9)+NCHAR(10)+NCHAR(11)+NCHAR(12)+NCHAR(13)+NCHAR(32)+NCHAR(133)+NCHAR(160)+NCHAR(5760)+NCHAR(8192)+NCHAR(8193)+NCHAR(8194)+NCHAR(8195)+NCHAR(8196)+NCHAR(8197)+NCHAR(8198)+NCHAR(8199)+NCHAR(8200)+NCHAR(8201)+NCHAR(8202)+NCHAR(8232)+NCHAR(8233)+NCHAR(8239)+NCHAR(8287)+NCHAR(12288);

        IF @CommandType IS NULL OR @CommandType NOT IN (1,3,4,5,6)
           OR @UserId IS NULL OR @UserId=@empty
           OR (@CommandType IN (1,6) AND @Reason IS NULL)
           OR (@Reason IS NOT NULL AND (DATALENGTH(@Reason) NOT BETWEEN 2 AND 400
               OR DATALENGTH(@Reason)<>DATALENGTH(TRIM(@trim FROM @Reason))))
           OR @IdempotencyKey IS NULL OR DATALENGTH(@IdempotencyKey) NOT BETWEEN 2 AND 256
            THROW 51010, ''Invalid financial protocol input.'', 1;
        IF @CommandType=6
        BEGIN
            -- Reversal input cannot contain copied monetary effects or participants.
            IF @OriginalOperationId IS NULL OR @OriginalOperationId=@empty
               OR @AccountId IS NOT NULL OR @DestinationAccountId IS NOT NULL
               OR @AmountText IS NOT NULL OR @Currency IS NOT NULL
                THROW 51010, ''Invalid reversal protocol input.'', 1;
        END
        ELSE IF @OriginalOperationId IS NOT NULL OR @AccountId IS NULL OR @AccountId=@empty
           OR (@CommandType=5 AND (@DestinationAccountId IS NULL OR @DestinationAccountId=@empty OR @DestinationAccountId=@AccountId))
           OR (@CommandType<>5 AND @DestinationAccountId IS NOT NULL)
           OR @amount IS NULL OR @amount<0 OR (@CommandType<>1 AND @amount=0)
           OR @AmountText IS NULL OR DATALENGTH(@AmountText) NOT BETWEEN 8 AND 58
           OR DATALENGTH(CONVERT(nvarchar(40),@amount))<>DATALENGTH(@AmountText)
           OR CONVERT(nvarchar(40),@amount) COLLATE Latin1_General_100_BIN2<>@AmountText COLLATE Latin1_General_100_BIN2
           OR @Currency IS NULL OR DATALENGTH(@Currency)<>6
           OR @Currency COLLATE Latin1_General_100_BIN2 NOT IN (N''DOP'',N''USD'')
            THROW 51010, ''Invalid financial protocol input.'', 1;

        DECLARE @position int=1,@character int;
        WHILE @position<=DATALENGTH(@IdempotencyKey)/2
        BEGIN
            SET @character=UNICODE(SUBSTRING(@IdempotencyKey,@position,1));
            IF NOT (@character BETWEEN 48 AND 57 OR @character BETWEEN 65 AND 90
                 OR @character BETWEEN 97 AND 122 OR @character IN (45,95))
                THROW 51010, ''Invalid idempotency key.'', 1;
            SET @position+=1;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.AspNetUsers WHERE Id=@UserId)
            THROW 51010, ''The trusted owner context is invalid.'', 1;

        DECLARE @key varchar(128)=CONVERT(varchar(128),@IdempotencyKey),@ccy varchar(3)=CONVERT(varchar(3),@Currency);
        DECLARE @header nvarchar(16)=CASE @CommandType WHEN 1 THEN N''VF-OPEN'' WHEN 3 THEN N''VF-INCOME'' WHEN 4 THEN N''VF-EXPENSE'' WHEN 5 THEN N''VF-TRANSFER'' ELSE N''VF-REVERSE'' END;
        DECLARE @name varchar(16)=CASE @CommandType WHEN 1 THEN ''opening'' WHEN 3 THEN ''income'' WHEN 4 THEN ''expense'' WHEN 5 THEN ''transfer'' ELSE ''reversal'' END;
        DECLARE @kind int=CASE @CommandType WHEN 1 THEN 1 WHEN 3 THEN 2 WHEN 4 THEN 3 WHEN 5 THEN 4 ELSE 5 END;
        DECLARE @reasonTail nvarchar(max)=CASE WHEN @Reason IS NULL THEN N''-1:''
            ELSE CONVERT(nvarchar(10),DATALENGTH(@Reason)/2)+N'':''+@Reason END;
        -- Opening v1 bytes stay identical to InitialFinancialWriter. New types have distinct headers.
        DECLARE @canonical nvarchar(max)=@header+NCHAR(10)+N''1''+NCHAR(10)
            +LOWER(CONVERT(nvarchar(36),@AccountId))+NCHAR(10)
            +CASE WHEN @CommandType=5 THEN LOWER(CONVERT(nvarchar(36),@DestinationAccountId))+NCHAR(10) ELSE N'''' END
            +@AmountText+NCHAR(10)+@Currency+NCHAR(10)+@reasonTail;
        IF @CommandType=6
            SET @canonical=N''VF-REVERSE''+NCHAR(10)+N''1''+NCHAR(10)
                +LOWER(CONVERT(nvarchar(36),@OriginalOperationId))+NCHAR(10)+@reasonTail;
        DECLARE @fingerprint char(64)=CONVERT(char(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@canonical)),2);
        DECLARE @resource nvarchar(255)=N''VF:''+CONVERT(nvarchar(10),@CommandType)+N'':''
            +CONVERT(nvarchar(36),@UserId)+N'':''
            +CONVERT(nvarchar(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@IdempotencyKey)),2);
        DECLARE @code varchar(64),@receipt nvarchar(max),@existingHash char(64),@existingVersion int;
        DECLARE @outcome uniqueidentifier,@lockResult int;
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

        BEGIN TRY
            BEGIN TRANSACTION;
            EXEC @lockResult=sys.sp_getapplock @Resource=@resource,@LockMode=''Exclusive'',
                @LockOwner=''Transaction'',@LockTimeout=5000,@DbPrincipal=''public'';
            IF @lockResult<0
                THROW 51030, ''The financial request lock could not be acquired.'', 1;

            SELECT @outcome=Id,@existingHash=PayloadFingerprint,@existingVersion=FingerprintVersion,
                   @code=ResultCode,@receipt=ReceiptJson
            FROM dbo.FinancialRequestOutcomes
            WHERE UserId=@UserId AND CommandType=@CommandType AND IdempotencyKey=@key;
            IF @outcome IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM dbo.FinancialAuditEntries WHERE UserId=@UserId AND OutcomeId=@outcome)
                    THROW 51020, ''The stored result has incomplete audit history.'', 1;
                IF @existingVersion<>1 OR @existingHash COLLATE Latin1_General_100_BIN2<>@fingerprint COLLATE Latin1_General_100_BIN2
                BEGIN
                    SET @code=''idempotency.conflict'';
                    SET @receipt=N''{"receiptVersion":1,"failure":"idempotency.conflict"}'';
                END;
                COMMIT;
                SELECT @code AS ResultCode,@receipt AS ReceiptJson;
                RETURN;
            END;

            SET @code=NULL;
            DECLARE @originalKind int,@originalBatch uniqueidentifier;
            IF @CommandType=6
            BEGIN
                -- Originals are immutable. No retained original U lock precedes Account anchors.
                SELECT @originalKind=Kind,@originalBatch=BatchId,@ccy=Currency,@amount=Amount,
                    @AccountId=CASE WHEN Kind=3 THEN SourceAccountId ELSE DestinationAccountId END,
                    @DestinationAccountId=CASE WHEN Kind=4 THEN SourceAccountId ELSE NULL END
                FROM dbo.FinancialOperations WITH (FORCESEEK(PK_FinancialOperations(Id)))
                WHERE Id=@OriginalOperationId AND UserId=@UserId;
                IF @originalKind IS NULL SET @code=''operation.not_found'';
                ELSE IF @originalKind NOT IN (2,3,4) SET @code=''operation.not_reversible'';
                ELSE IF NOT EXISTS (
                    SELECT 1 FROM dbo.FinancialPostingBatches b
                    JOIN dbo.FinancialRequestOutcomes r ON r.UserId=b.UserId AND r.BatchId=b.Id
                        AND r.CommandType=b.CommandType AND r.OutcomeKind=1
                    JOIN dbo.FinancialAuditEntries a ON a.UserId=r.UserId AND a.OutcomeId=r.Id
                    WHERE b.Id=@originalBatch AND b.UserId=@UserId
                        AND b.CommandType=CASE @originalKind WHEN 2 THEN 3 WHEN 3 THEN 4 ELSE 5 END)
                    THROW 51020, ''The original operation has incomplete or incompatible confirmation history.'', 1;
            END;
            DECLARE @isPair bit=CASE WHEN @CommandType=5 OR (@CommandType=6 AND @originalKind=4) THEN 1 ELSE 0 END;
            DECLARE @accountCurrency varchar(3),@status int,@initialized bit,@balance decimal(28,2);
            DECLARE @destinationCurrency varchar(3),@destinationStatus int,@destinationInitialized bit,@destinationBalance decimal(28,2);
            IF @code IS NULL
            BEGIN
                EXEC dbo.AcquireFinancialAccountLocks @UserId,@AccountId,@DestinationAccountId;
                SELECT @accountCurrency=Currency,@status=Status
                FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id)))
                WHERE Id=@AccountId AND UserId=@UserId;
                IF @isPair=1
                    SELECT @destinationCurrency=Currency,@destinationStatus=Status
                    FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id)))
                    WHERE Id=@DestinationAccountId AND UserId=@UserId;

                IF @CommandType=6
                BEGIN
                    IF @accountCurrency IS NULL OR (@isPair=1 AND @destinationCurrency IS NULL)
                       OR @accountCurrency<>@ccy OR (@isPair=1 AND @destinationCurrency<>@ccy)
                        THROW 51020, ''The immutable original participants are inconsistent.'', 1;
                    -- Contenders hold the same anchors before checking the unique original reference.
                    DECLARE @priorReversal uniqueidentifier,@priorBatch uniqueidentifier;
                    SELECT @priorReversal=Id,@priorBatch=BatchId FROM dbo.FinancialOperations
                    WHERE UserId=@UserId AND OriginalOperationId=@OriginalOperationId;
                    IF @priorReversal IS NOT NULL
                    BEGIN
                        IF NOT EXISTS (
                            SELECT 1 FROM dbo.FinancialPostingBatches b
                            JOIN dbo.FinancialRequestOutcomes r ON r.UserId=b.UserId AND r.BatchId=b.Id
                                AND r.CommandType=b.CommandType AND r.OutcomeKind=1
                            JOIN dbo.FinancialAuditEntries a ON a.UserId=r.UserId AND a.OutcomeId=r.Id
                            WHERE b.Id=@priorBatch AND b.UserId=@UserId)
                            THROW 51020, ''The existing reversal has incomplete confirmation history.'', 1;
                        SET @code=''reversal.already_reversed'';
                    END;
                END
                ELSE IF @accountCurrency IS NULL OR (@isPair=1 AND @destinationCurrency IS NULL) SET @code=''account.not_found'';
                ELSE IF @status<>1 OR (@isPair=1 AND @destinationStatus<>1) SET @code=''account.archived'';
                ELSE IF @accountCurrency<>@ccy OR (@isPair=1 AND @destinationCurrency<>@ccy) SET @code=''account.currency_mismatch'';

                IF @code IS NULL
                BEGIN
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                    IF @isPair=1
                        EXEC dbo.ReadLockedFinancialBalance @UserId,@DestinationAccountId,@ccy,@destinationInitialized OUTPUT,@destinationBalance OUTPUT;
                    IF @CommandType=6 AND (@initialized=0 OR (@isPair=1 AND @destinationInitialized=0))
                        THROW 51020, ''The original operation has an uninitialized participant.'', 1;
                    IF @CommandType=1 AND @initialized=1 SET @code=''opening.already_initialized'';
                    ELSE IF @CommandType<>1 AND (@initialized=0 OR (@isPair=1 AND @destinationInitialized=0)) SET @code=''account.uninitialized'';
                END;
            END;

            DECLARE @recorded datetimeoffset(7)=TODATETIMEOFFSET(SYSUTCDATETIME(),''+00:00'');
            DECLARE @effective date=CONVERT(date,@recorded AT TIME ZONE ''SA Western Standard Time'');
            DECLARE @expected decimal(29,2),@destinationExpected decimal(29,2),@combinedBefore decimal(29,2);
            IF @code IS NULL
            BEGIN
                IF @CommandType=1 SET @expected=@amount;
                ELSE
                BEGIN
                    IF @balance IS NULL
                        THROW 51020, ''An initialized account has no valid balance.'', 1;
                    -- Two bounded decimal(28,2) operands produce exact decimal(29,2), never decimal(38,2) arithmetic.
                    SET @expected=CASE WHEN @CommandType=3 OR (@CommandType=6 AND @originalKind=3) THEN @balance+@amount ELSE @balance-@amount END;
                    IF @isPair=1
                    BEGIN
                        IF @destinationBalance IS NULL
                            THROW 51020, ''An initialized destination has no valid balance.'', 1;
                        SET @destinationExpected=@destinationBalance+@amount;
                        SET @combinedBefore=@balance+@destinationBalance;
                        -- decimal(29,2) + decimal(29,2) stays exact in decimal(30,2).
                        IF @expected+@destinationExpected<>@combinedBefore
                            THROW 51020, ''Transfer conservation validation failed.'', 1;
                    END;
                    IF @expected<0 SET @code=''funds.insufficient'';
                    ELSE IF @expected>CONVERT(decimal(28,2),''99999999999999999999999999.99'')
                         OR (@isPair=1 AND @destinationExpected>CONVERT(decimal(28,2),''99999999999999999999999999.99''))
                        SET @code=''balance.limit_exceeded'';

                    DECLARE @lastUtc datetimeoffset(7),@lastDate date;
                    SELECT @lastUtc=MAX(b.RecordedAtUtc),@lastDate=MAX(b.EffectiveDate)
                    FROM dbo.FinancialPostingBatches b
                    JOIN (
                        SELECT BatchId FROM dbo.FinancialAccountMovements WHERE UserId=@UserId AND AccountId IN (@AccountId,@DestinationAccountId)
                        UNION
                        SELECT BatchId FROM dbo.FinancialOpeningVersions WHERE UserId=@UserId AND AccountId IN (@AccountId,@DestinationAccountId)
                    ) related ON related.BatchId=b.Id
                    WHERE b.UserId=@UserId;
                    IF @code IS NULL AND (@lastUtc>@recorded OR @lastDate>@effective)
                        THROW 51020, ''Financial recording time or accounting date regressed.'', 1;
                END;
            END;

            SET @outcome=NEWID();
            DECLARE @batch uniqueidentifier=NULL,@operation uniqueidentifier=NULL,@outcomeKind int=2;
            IF @code IS NULL
            BEGIN
                SET @batch=NEWID();
                SET @outcomeKind=1;
                SET @code=CASE WHEN @CommandType=1 THEN ''opening.initialized'' ELSE @name+''.posted'' END;
                INSERT INTO dbo.FinancialPostingBatches (Id,UserId,CommandType,RecordedAtUtc,EffectiveDate,AccountingTimeZone)
                VALUES (@batch,@UserId,@CommandType,@recorded,@effective,''America/Santo_Domingo'');

                IF @amount>0
                BEGIN
                    SET @operation=NEWID();
                    INSERT INTO dbo.FinancialOperations
                        (Id,UserId,BatchId,Kind,Currency,Amount,SourceAccountId,DestinationAccountId,
                         OriginalOperationId,OriginalOperationKind,Reason)
                    VALUES (@operation,@UserId,@batch,@kind,@ccy,CASE WHEN @CommandType=6 THEN NULL ELSE @amount END,
                        CASE WHEN @CommandType=6 THEN NULL WHEN @CommandType IN (4,5) THEN @AccountId ELSE NULL END,
                        CASE WHEN @CommandType=6 THEN NULL WHEN @CommandType=5 THEN @DestinationAccountId WHEN @CommandType=4 THEN NULL ELSE @AccountId END,
                        CASE WHEN @CommandType=6 THEN @OriginalOperationId ELSE NULL END,
                        CASE WHEN @CommandType=6 THEN @originalKind ELSE NULL END,@Reason);
                END;
                IF @CommandType=1
                BEGIN
                    INSERT INTO dbo.FinancialOpeningVersions
                        (UserId,Currency,AccountId,Revision,PreviousRevision,BatchId,OpeningOperationId,OpeningOperationKind,Reason)
                    VALUES (@UserId,@ccy,@AccountId,1,NULL,@batch,@operation,CASE WHEN @operation IS NULL THEN NULL ELSE 1 END,@Reason);
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        1 AS revision,@amount AS openingAmount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                END
                ELSE IF @CommandType=6
                    SET @receipt=(SELECT 1 AS receiptVersion,@OriginalOperationId AS originalOperationId,@originalKind AS originalOperationKind,
                        @batch AS batchId,@operation AS operationId,@kind AS kind,@amount AS amount,@ccy AS currency,
                        CASE WHEN @originalKind IN (2,4) THEN @AccountId ELSE NULL END AS debitAccountId,
                        CASE WHEN @originalKind=3 THEN @AccountId WHEN @originalKind=4 THEN @DestinationAccountId ELSE NULL END AS creditAccountId,
                        @recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                ELSE IF @CommandType=5
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS sourceAccountId,@DestinationAccountId AS destinationAccountId,
                        @batch AS batchId,@operation AS operationId,@kind AS kind,@amount AS amount,@ccy AS currency,
                        @recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                ELSE
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        @kind AS kind,@amount AS amount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            END
            ELSE
                SET @receipt=(SELECT 1 AS receiptVersion,@code AS failure FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);

            INSERT INTO dbo.FinancialRequestOutcomes
                (Id,UserId,CommandType,IdempotencyKey,PayloadFingerprint,FingerprintVersion,OutcomeKind,BatchId,ResultCode,ReceiptJson,RecordedAtUtc)
            VALUES (@outcome,@UserId,@CommandType,@key,@fingerprint,1,@outcomeKind,@batch,@code,@receipt,@recorded);
            DECLARE @summary nvarchar(max);
            IF @CommandType=6
                SET @summary=(SELECT @OriginalOperationId AS originalOperationId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            ELSE IF @CommandType=5
                SET @summary=(SELECT @AccountId AS sourceAccountId,@DestinationAccountId AS destinationAccountId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            ELSE
                SET @summary=(SELECT @AccountId AS accountId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            INSERT INTO dbo.FinancialAuditEntries (Id,UserId,OutcomeId,RecordedAtUtc,Action,SummaryJson)
            VALUES (NEWID(),@UserId,@outcome,@recorded,''financial.''+@name+CASE WHEN @outcomeKind=1 THEN ''.posted'' ELSE ''.rejected'' END,@summary);

            IF @outcomeKind=1
            BEGIN
                EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                IF @initialized<>1 OR @balance IS NULL OR @balance<>@expected
                    THROW 51020, ''Financial final-batch validation failed.'', 1;
                IF @isPair=1
                BEGIN
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@DestinationAccountId,@ccy,@destinationInitialized OUTPUT,@destinationBalance OUTPUT;
                    IF @destinationInitialized<>1 OR @destinationBalance IS NULL OR @destinationBalance<>@destinationExpected
                        THROW 51020, ''Transfer destination final-batch validation failed.'', 1;
                    IF @balance+@destinationBalance<>@combinedBefore
                        THROW 51020, ''Transfer final conservation validation failed.'', 1;
                END;
            END;
            COMMIT;
            SELECT @code AS ResultCode,@receipt AS ReceiptJson;
        END TRY
        BEGIN CATCH
            IF XACT_STATE()<>0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160033_FinancialReversalWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[RecordFinancialReversal]
        @UserId uniqueidentifier,@OriginalOperationId uniqueidentifier,
        @Reason nvarchar(max),@IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        EXEC dbo.ExecuteFinancialWrite @CommandType=6,@UserId=@UserId,@AccountId=NULL,
            @AmountText=NULL,@Currency=NULL,@Reason=@Reason,@IdempotencyKey=@IdempotencyKey,
            @OriginalOperationId=@OriginalOperationId;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160033_FinancialReversalWriter'
)
BEGIN
    EXEC(N'
    GRANT EXECUTE ON OBJECT::[dbo].[RecordFinancialReversal] TO [VaultFinanceFinancialRuntime];
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160033_FinancialReversalWriter'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124160033_FinancialReversalWriter', N'10.0.15');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124162754_FinancialOpeningCorrectionWriter'
)
BEGIN
    EXEC(N'-- Frozen opening-correction increment. Previous migration resources remain unchanged.
    CREATE PROCEDURE [dbo].[ReadLockedFinancialOpening]
        @UserId uniqueidentifier,@AccountId uniqueidentifier,@Currency varchar(3),
        @Revision int OUTPUT,@OpeningOperationId uniqueidentifier OUTPUT,@OpeningAmount decimal(28,2) OUTPUT
    AS
    BEGIN
        SET NOCOUNT ON;
        IF @@TRANCOUNT=0 OR XACT_STATE()<>1
            THROW 51011, ''Opening validation requires the caller account lock and transaction.'', 1;
        SET @Revision=NULL; SET @OpeningOperationId=NULL; SET @OpeningAmount=NULL;
        SELECT TOP (1) @Revision=v.Revision,@OpeningOperationId=v.OpeningOperationId,
            @OpeningAmount=COALESCE(o.Amount,CONVERT(decimal(28,2),0))
        FROM dbo.FinancialOpeningVersions v
        LEFT JOIN dbo.FinancialOperations o ON o.UserId=v.UserId AND o.Id=v.OpeningOperationId
        WHERE v.UserId=@UserId AND v.AccountId=@AccountId AND v.Currency=@Currency
        ORDER BY v.Revision DESC;
        IF @Revision IS NULL
            THROW 51020, ''Initialized account has no current opening version.'', 1;

        -- PK plus predecessor FK/check enforce one contiguous chain. Validate its financial contents.
        -- These are account-scoped opening invariants, not a general reconciliation service.
        IF EXISTS (
            SELECT 1 FROM dbo.FinancialOpeningVersions v
            JOIN dbo.FinancialPostingBatches b ON b.UserId=v.UserId AND b.Id=v.BatchId
            LEFT JOIN dbo.FinancialOpeningVersions p
              ON p.UserId=v.UserId AND p.Currency=v.Currency AND p.AccountId=v.AccountId AND p.Revision=v.PreviousRevision
            LEFT JOIN dbo.FinancialOperations o ON o.UserId=v.UserId AND o.Id=v.OpeningOperationId
            LEFT JOIN dbo.FinancialOperations po ON po.UserId=p.UserId AND po.Id=p.OpeningOperationId
            LEFT JOIN dbo.FinancialOperations c ON c.UserId=p.UserId AND c.OriginalOperationId=p.OpeningOperationId
            WHERE v.UserId=@UserId AND v.AccountId=@AccountId AND v.Currency=@Currency
              AND (b.CommandType<>CASE WHEN v.Revision=1 THEN 1 ELSE 2 END
                OR (o.Id IS NOT NULL AND o.DestinationAccountId<>@AccountId)
                OR (v.Revision>1 AND COALESCE(o.Amount,0)=COALESCE(po.Amount,0))
                OR (p.OpeningOperationId IS NOT NULL AND (c.Id IS NULL OR c.BatchId<>v.BatchId))
                OR (SELECT COUNT_BIG(*) FROM dbo.FinancialOperations contents
                    WHERE contents.UserId=@UserId AND contents.BatchId=v.BatchId)
                    <>CASE WHEN v.OpeningOperationId IS NULL THEN 0 ELSE 1 END
                      +CASE WHEN p.OpeningOperationId IS NULL THEN 0 ELSE 1 END))
            THROW 51020, ''The opening version chain has inconsistent batch contents.'', 1;
        IF @OpeningOperationId IS NOT NULL AND EXISTS (
            SELECT 1 FROM dbo.FinancialOperations WHERE UserId=@UserId AND OriginalOperationId=@OpeningOperationId)
            THROW 51020, ''The current opening is already compensated outside its successor version.'', 1;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124162754_FinancialOpeningCorrectionWriter'
)
BEGIN
    EXEC(N'
    CREATE OR ALTER PROCEDURE [dbo].[ExecuteFinancialWrite]
        @CommandType int,
        @UserId uniqueidentifier,
        @AccountId uniqueidentifier,
        @AmountText nvarchar(max),
        @Currency nvarchar(max),
        @Reason nvarchar(max),
        @IdempotencyKey nvarchar(max),
        @DestinationAccountId uniqueidentifier=NULL,
        @OriginalOperationId uniqueidentifier=NULL,
        @ExpectedRevision int=NULL
    AS
    BEGIN
        SET NOCOUNT ON;
        SET XACT_ABORT ON;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT <> 0
            THROW 51011, ''The financial protocol cannot join an ambient transaction.'', 1;

        DECLARE @empty uniqueidentifier=''00000000-0000-0000-0000-000000000000'';
        DECLARE @amount decimal(28,2)=TRY_CONVERT(decimal(28,2),@AmountText);
        DECLARE @trim nvarchar(64)=NCHAR(9)+NCHAR(10)+NCHAR(11)+NCHAR(12)+NCHAR(13)+NCHAR(32)+NCHAR(133)+NCHAR(160)+NCHAR(5760)+NCHAR(8192)+NCHAR(8193)+NCHAR(8194)+NCHAR(8195)+NCHAR(8196)+NCHAR(8197)+NCHAR(8198)+NCHAR(8199)+NCHAR(8200)+NCHAR(8201)+NCHAR(8202)+NCHAR(8232)+NCHAR(8233)+NCHAR(8239)+NCHAR(8287)+NCHAR(12288);

        IF @CommandType IS NULL OR @CommandType NOT IN (1,2,3,4,5,6)
           OR @UserId IS NULL OR @UserId=@empty
           OR (@CommandType IN (1,2,6) AND @Reason IS NULL)
           OR (@Reason IS NOT NULL AND (DATALENGTH(@Reason) NOT BETWEEN 2 AND 400
               OR DATALENGTH(@Reason)<>DATALENGTH(TRIM(@trim FROM @Reason))))
           OR @IdempotencyKey IS NULL OR DATALENGTH(@IdempotencyKey) NOT BETWEEN 2 AND 256
            THROW 51010, ''Invalid financial protocol input.'', 1;
        IF (@CommandType=2 AND (@ExpectedRevision IS NULL OR @ExpectedRevision<1))
           OR (@CommandType<>2 AND @ExpectedRevision IS NOT NULL)
            THROW 51010, ''Invalid expected opening revision.'', 1;
        IF @CommandType=6
        BEGIN
            -- Reversal input cannot contain copied monetary effects or participants.
            IF @OriginalOperationId IS NULL OR @OriginalOperationId=@empty
               OR @AccountId IS NOT NULL OR @DestinationAccountId IS NOT NULL
               OR @AmountText IS NOT NULL OR @Currency IS NOT NULL
                THROW 51010, ''Invalid reversal protocol input.'', 1;
        END
        ELSE IF @OriginalOperationId IS NOT NULL OR @AccountId IS NULL OR @AccountId=@empty
           OR (@CommandType=5 AND (@DestinationAccountId IS NULL OR @DestinationAccountId=@empty OR @DestinationAccountId=@AccountId))
           OR (@CommandType<>5 AND @DestinationAccountId IS NOT NULL)
           OR @amount IS NULL OR @amount<0 OR (@CommandType NOT IN (1,2) AND @amount=0)
           OR @AmountText IS NULL OR DATALENGTH(@AmountText) NOT BETWEEN 8 AND 58
           OR DATALENGTH(CONVERT(nvarchar(40),@amount))<>DATALENGTH(@AmountText)
           OR CONVERT(nvarchar(40),@amount) COLLATE Latin1_General_100_BIN2<>@AmountText COLLATE Latin1_General_100_BIN2
           OR @Currency IS NULL OR DATALENGTH(@Currency)<>6
           OR @Currency COLLATE Latin1_General_100_BIN2 NOT IN (N''DOP'',N''USD'')
            THROW 51010, ''Invalid financial protocol input.'', 1;

        DECLARE @position int=1,@character int;
        WHILE @position<=DATALENGTH(@IdempotencyKey)/2
        BEGIN
            SET @character=UNICODE(SUBSTRING(@IdempotencyKey,@position,1));
            IF NOT (@character BETWEEN 48 AND 57 OR @character BETWEEN 65 AND 90
                 OR @character BETWEEN 97 AND 122 OR @character IN (45,95))
                THROW 51010, ''Invalid idempotency key.'', 1;
            SET @position+=1;
        END;
        IF NOT EXISTS (SELECT 1 FROM dbo.AspNetUsers WHERE Id=@UserId)
            THROW 51010, ''The trusted owner context is invalid.'', 1;

        DECLARE @key varchar(128)=CONVERT(varchar(128),@IdempotencyKey),@ccy varchar(3)=CONVERT(varchar(3),@Currency);
        DECLARE @header nvarchar(16)=CASE @CommandType WHEN 1 THEN N''VF-OPEN'' WHEN 2 THEN N''VF-CORRECT-OPEN'' WHEN 3 THEN N''VF-INCOME'' WHEN 4 THEN N''VF-EXPENSE'' WHEN 5 THEN N''VF-TRANSFER'' ELSE N''VF-REVERSE'' END;
        DECLARE @name varchar(32)=CASE @CommandType WHEN 1 THEN ''opening'' WHEN 2 THEN ''opening_correction'' WHEN 3 THEN ''income'' WHEN 4 THEN ''expense'' WHEN 5 THEN ''transfer'' ELSE ''reversal'' END;
        DECLARE @kind int=CASE @CommandType WHEN 1 THEN 1 WHEN 2 THEN 1 WHEN 3 THEN 2 WHEN 4 THEN 3 WHEN 5 THEN 4 ELSE 5 END;
        DECLARE @reasonTail nvarchar(max)=CASE WHEN @Reason IS NULL THEN N''-1:''
            ELSE CONVERT(nvarchar(10),DATALENGTH(@Reason)/2)+N'':''+@Reason END;
        -- Opening v1 bytes stay identical to InitialFinancialWriter. New types have distinct headers.
        DECLARE @canonical nvarchar(max)=@header+NCHAR(10)+N''1''+NCHAR(10)
            +LOWER(CONVERT(nvarchar(36),@AccountId))+NCHAR(10)
            +CASE WHEN @CommandType=5 THEN LOWER(CONVERT(nvarchar(36),@DestinationAccountId))+NCHAR(10) ELSE N'''' END
            +@AmountText+NCHAR(10)+@Currency+NCHAR(10)+@reasonTail;
        IF @CommandType=6
            SET @canonical=N''VF-REVERSE''+NCHAR(10)+N''1''+NCHAR(10)
                +LOWER(CONVERT(nvarchar(36),@OriginalOperationId))+NCHAR(10)+@reasonTail;
        IF @CommandType=2
            SET @canonical=N''VF-CORRECT-OPEN''+NCHAR(10)+N''1''+NCHAR(10)
                +LOWER(CONVERT(nvarchar(36),@AccountId))+NCHAR(10)
                +CONVERT(nvarchar(10),@ExpectedRevision)+NCHAR(10)+@AmountText+NCHAR(10)+@Currency+NCHAR(10)+@reasonTail;
        DECLARE @fingerprint char(64)=CONVERT(char(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@canonical)),2);
        DECLARE @resource nvarchar(255)=N''VF:''+CONVERT(nvarchar(10),@CommandType)+N'':''
            +CONVERT(nvarchar(36),@UserId)+N'':''
            +CONVERT(nvarchar(64),HASHBYTES(''SHA2_256'',CONVERT(varbinary(max),@IdempotencyKey)),2);
        DECLARE @code varchar(64),@receipt nvarchar(max),@existingHash char(64),@existingVersion int;
        DECLARE @outcome uniqueidentifier,@lockResult int;
        SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

        BEGIN TRY
            BEGIN TRANSACTION;
            EXEC @lockResult=sys.sp_getapplock @Resource=@resource,@LockMode=''Exclusive'',
                @LockOwner=''Transaction'',@LockTimeout=5000,@DbPrincipal=''public'';
            IF @lockResult<0
                THROW 51030, ''The financial request lock could not be acquired.'', 1;

            SELECT @outcome=Id,@existingHash=PayloadFingerprint,@existingVersion=FingerprintVersion,
                   @code=ResultCode,@receipt=ReceiptJson
            FROM dbo.FinancialRequestOutcomes
            WHERE UserId=@UserId AND CommandType=@CommandType AND IdempotencyKey=@key;
            IF @outcome IS NOT NULL
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM dbo.FinancialAuditEntries WHERE UserId=@UserId AND OutcomeId=@outcome)
                    THROW 51020, ''The stored result has incomplete audit history.'', 1;
                IF @existingVersion<>1 OR @existingHash COLLATE Latin1_General_100_BIN2<>@fingerprint COLLATE Latin1_General_100_BIN2
                BEGIN
                    SET @code=''idempotency.conflict'';
                    SET @receipt=N''{"receiptVersion":1,"failure":"idempotency.conflict"}'';
                END;
                COMMIT;
                SELECT @code AS ResultCode,@receipt AS ReceiptJson;
                RETURN;
            END;

            SET @code=NULL;
            DECLARE @originalKind int,@originalBatch uniqueidentifier;
            IF @CommandType=6
            BEGIN
                -- Originals are immutable. No retained original U lock precedes Account anchors.
                SELECT @originalKind=Kind,@originalBatch=BatchId,@ccy=Currency,@amount=Amount,
                    @AccountId=CASE WHEN Kind=3 THEN SourceAccountId ELSE DestinationAccountId END,
                    @DestinationAccountId=CASE WHEN Kind=4 THEN SourceAccountId ELSE NULL END
                FROM dbo.FinancialOperations WITH (FORCESEEK(PK_FinancialOperations(Id)))
                WHERE Id=@OriginalOperationId AND UserId=@UserId;
                IF @originalKind IS NULL SET @code=''operation.not_found'';
                ELSE IF @originalKind NOT IN (2,3,4) SET @code=''operation.not_reversible'';
                ELSE IF NOT EXISTS (
                    SELECT 1 FROM dbo.FinancialPostingBatches b
                    JOIN dbo.FinancialRequestOutcomes r ON r.UserId=b.UserId AND r.BatchId=b.Id
                        AND r.CommandType=b.CommandType AND r.OutcomeKind=1
                    JOIN dbo.FinancialAuditEntries a ON a.UserId=r.UserId AND a.OutcomeId=r.Id
                    WHERE b.Id=@originalBatch AND b.UserId=@UserId
                        AND b.CommandType=CASE @originalKind WHEN 2 THEN 3 WHEN 3 THEN 4 ELSE 5 END)
                    THROW 51020, ''The original operation has incomplete or incompatible confirmation history.'', 1;
            END;
            DECLARE @isPair bit=CASE WHEN @CommandType=5 OR (@CommandType=6 AND @originalKind=4) THEN 1 ELSE 0 END;
            DECLARE @accountCurrency varchar(3),@status int,@initialized bit,@balance decimal(28,2);
            DECLARE @destinationCurrency varchar(3),@destinationStatus int,@destinationInitialized bit,@destinationBalance decimal(28,2);
            IF @code IS NULL
            BEGIN
                EXEC dbo.AcquireFinancialAccountLocks @UserId,@AccountId,@DestinationAccountId;
                SELECT @accountCurrency=Currency,@status=Status
                FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id)))
                WHERE Id=@AccountId AND UserId=@UserId;
                IF @isPair=1
                    SELECT @destinationCurrency=Currency,@destinationStatus=Status
                    FROM dbo.Accounts WITH (UPDLOCK,HOLDLOCK,ROWLOCK,FORCESEEK(PK_Accounts(Id)))
                    WHERE Id=@DestinationAccountId AND UserId=@UserId;

                IF @CommandType=6
                BEGIN
                    IF @accountCurrency IS NULL OR (@isPair=1 AND @destinationCurrency IS NULL)
                       OR @accountCurrency<>@ccy OR (@isPair=1 AND @destinationCurrency<>@ccy)
                        THROW 51020, ''The immutable original participants are inconsistent.'', 1;
                    -- Contenders hold the same anchors before checking the unique original reference.
                    DECLARE @priorReversal uniqueidentifier,@priorBatch uniqueidentifier;
                    SELECT @priorReversal=Id,@priorBatch=BatchId FROM dbo.FinancialOperations
                    WHERE UserId=@UserId AND OriginalOperationId=@OriginalOperationId;
                    IF @priorReversal IS NOT NULL
                    BEGIN
                        IF NOT EXISTS (
                            SELECT 1 FROM dbo.FinancialPostingBatches b
                            JOIN dbo.FinancialRequestOutcomes r ON r.UserId=b.UserId AND r.BatchId=b.Id
                                AND r.CommandType=b.CommandType AND r.OutcomeKind=1
                            JOIN dbo.FinancialAuditEntries a ON a.UserId=r.UserId AND a.OutcomeId=r.Id
                            WHERE b.Id=@priorBatch AND b.UserId=@UserId)
                            THROW 51020, ''The existing reversal has incomplete confirmation history.'', 1;
                        SET @code=''reversal.already_reversed'';
                    END;
                END
                ELSE IF @accountCurrency IS NULL OR (@isPair=1 AND @destinationCurrency IS NULL) SET @code=''account.not_found'';
                ELSE IF (@status<>1 AND NOT (@CommandType=2 AND @amount=0)) OR (@isPair=1 AND @destinationStatus<>1) SET @code=''account.archived'';
                ELSE IF @accountCurrency<>@ccy OR (@isPair=1 AND @destinationCurrency<>@ccy) SET @code=''account.currency_mismatch'';

                IF @code IS NULL
                BEGIN
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                    IF @isPair=1
                        EXEC dbo.ReadLockedFinancialBalance @UserId,@DestinationAccountId,@ccy,@destinationInitialized OUTPUT,@destinationBalance OUTPUT;
                    IF @CommandType=6 AND (@initialized=0 OR (@isPair=1 AND @destinationInitialized=0))
                        THROW 51020, ''The original operation has an uninitialized participant.'', 1;
                    IF @CommandType=1 AND @initialized=1 SET @code=''opening.already_initialized'';
                    ELSE IF @CommandType<>1 AND (@initialized=0 OR (@isPair=1 AND @destinationInitialized=0)) SET @code=''account.uninitialized'';
                END;
            END;

            DECLARE @currentRevision int,@currentOpening uniqueidentifier,@currentAmount decimal(28,2);
            IF @CommandType=2 AND @code IS NULL
            BEGIN
                EXEC dbo.ReadLockedFinancialOpening @UserId,@AccountId,@ccy,@currentRevision OUTPUT,@currentOpening OUTPUT,@currentAmount OUTPUT;
                IF @currentRevision<>@ExpectedRevision SET @code=''opening.version_conflict'';
                ELSE IF @currentAmount=@amount SET @code=''opening.unchanged'';
                ELSE IF @currentRevision=2147483647 SET @code=''opening.revision_limit_exceeded'';
            END;

            DECLARE @recorded datetimeoffset(7)=TODATETIMEOFFSET(SYSUTCDATETIME(),''+00:00'');
            DECLARE @effective date=CONVERT(date,@recorded AT TIME ZONE ''SA Western Standard Time'');
            DECLARE @expected decimal(29,2),@destinationExpected decimal(29,2),@combinedBefore decimal(29,2);
            IF @code IS NULL
            BEGIN
                IF @CommandType=1 SET @expected=@amount;
                ELSE
                BEGIN
                    IF @balance IS NULL
                        THROW 51020, ''An initialized account has no valid balance.'', 1;
                    -- Two bounded decimal(28,2) operands produce exact decimal(29,2), never decimal(38,2) arithmetic.
                    -- Correction subtraction can be negative internally. Only the complete batch is bounded.
                    IF @CommandType=2 SET @expected=(@balance-@currentAmount)+@amount;
                    ELSE SET @expected=CASE WHEN @CommandType=3 OR (@CommandType=6 AND @originalKind=3) THEN @balance+@amount ELSE @balance-@amount END;
                    IF @isPair=1
                    BEGIN
                        IF @destinationBalance IS NULL
                            THROW 51020, ''An initialized destination has no valid balance.'', 1;
                        SET @destinationExpected=@destinationBalance+@amount;
                        SET @combinedBefore=@balance+@destinationBalance;
                        -- decimal(29,2) + decimal(29,2) stays exact in decimal(30,2).
                        IF @expected+@destinationExpected<>@combinedBefore
                            THROW 51020, ''Transfer conservation validation failed.'', 1;
                    END;
                    IF @expected<0 SET @code=''funds.insufficient'';
                    ELSE IF @expected>CONVERT(decimal(28,2),''99999999999999999999999999.99'')
                         OR (@isPair=1 AND @destinationExpected>CONVERT(decimal(28,2),''99999999999999999999999999.99''))
                        SET @code=''balance.limit_exceeded'';

                    DECLARE @lastUtc datetimeoffset(7),@lastDate date;
                    SELECT @lastUtc=MAX(b.RecordedAtUtc),@lastDate=MAX(b.EffectiveDate)
                    FROM dbo.FinancialPostingBatches b
                    JOIN (
                        SELECT BatchId FROM dbo.FinancialAccountMovements WHERE UserId=@UserId AND AccountId IN (@AccountId,@DestinationAccountId)
                        UNION
                        SELECT BatchId FROM dbo.FinancialOpeningVersions WHERE UserId=@UserId AND AccountId IN (@AccountId,@DestinationAccountId)
                    ) related ON related.BatchId=b.Id
                    WHERE b.UserId=@UserId;
                    IF @code IS NULL AND (@lastUtc>@recorded OR @lastDate>@effective)
                        THROW 51020, ''Financial recording time or accounting date regressed.'', 1;
                END;
            END;

            SET @outcome=NEWID();
            DECLARE @batch uniqueidentifier=NULL,@operation uniqueidentifier=NULL,@compensation uniqueidentifier=NULL,@outcomeKind int=2;
            IF @code IS NULL
            BEGIN
                SET @batch=NEWID();
                SET @outcomeKind=1;
                SET @code=CASE WHEN @CommandType=1 THEN ''opening.initialized'' WHEN @CommandType=2 THEN ''opening.corrected'' ELSE @name+''.posted'' END;
                INSERT INTO dbo.FinancialPostingBatches (Id,UserId,CommandType,RecordedAtUtc,EffectiveDate,AccountingTimeZone)
                VALUES (@batch,@UserId,@CommandType,@recorded,@effective,''America/Santo_Domingo'');

                -- No balance helper is invoked between compensation and replacement.
                IF @CommandType=2 AND @currentOpening IS NOT NULL
                BEGIN
                    SET @compensation=NEWID();
                    INSERT INTO dbo.FinancialOperations
                        (Id,UserId,BatchId,Kind,Currency,Amount,SourceAccountId,DestinationAccountId,OriginalOperationId,OriginalOperationKind,Reason)
                    VALUES (@compensation,@UserId,@batch,5,@ccy,NULL,NULL,NULL,@currentOpening,1,@Reason);
                END;
                IF @amount>0
                BEGIN
                    SET @operation=NEWID();
                    INSERT INTO dbo.FinancialOperations
                        (Id,UserId,BatchId,Kind,Currency,Amount,SourceAccountId,DestinationAccountId,
                         OriginalOperationId,OriginalOperationKind,Reason)
                    VALUES (@operation,@UserId,@batch,@kind,@ccy,CASE WHEN @CommandType=6 THEN NULL ELSE @amount END,
                        CASE WHEN @CommandType=6 THEN NULL WHEN @CommandType IN (4,5) THEN @AccountId ELSE NULL END,
                        CASE WHEN @CommandType=6 THEN NULL WHEN @CommandType=5 THEN @DestinationAccountId WHEN @CommandType=4 THEN NULL ELSE @AccountId END,
                        CASE WHEN @CommandType=6 THEN @OriginalOperationId ELSE NULL END,
                        CASE WHEN @CommandType=6 THEN @originalKind ELSE NULL END,@Reason);
                END;
                IF @CommandType=1
                BEGIN
                    INSERT INTO dbo.FinancialOpeningVersions
                        (UserId,Currency,AccountId,Revision,PreviousRevision,BatchId,OpeningOperationId,OpeningOperationKind,Reason)
                    VALUES (@UserId,@ccy,@AccountId,1,NULL,@batch,@operation,CASE WHEN @operation IS NULL THEN NULL ELSE 1 END,@Reason);
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        1 AS revision,@amount AS openingAmount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                END
                ELSE IF @CommandType=2
                BEGIN
                    INSERT INTO dbo.FinancialOpeningVersions
                        (UserId,Currency,AccountId,Revision,PreviousRevision,BatchId,OpeningOperationId,OpeningOperationKind,Reason)
                    VALUES (@UserId,@ccy,@AccountId,@currentRevision+1,@currentRevision,@batch,@operation,
                        CASE WHEN @operation IS NULL THEN NULL ELSE 1 END,@Reason);
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,
                        @currentRevision AS previousRevision,@currentRevision+1 AS revision,
                        @currentOpening AS previousOpeningOperationId,@compensation AS compensationOperationId,@operation AS openingOperationId,
                        @currentAmount AS previousOpeningAmount,@amount AS openingAmount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                END
                ELSE IF @CommandType=6
                    SET @receipt=(SELECT 1 AS receiptVersion,@OriginalOperationId AS originalOperationId,@originalKind AS originalOperationKind,
                        @batch AS batchId,@operation AS operationId,@kind AS kind,@amount AS amount,@ccy AS currency,
                        CASE WHEN @originalKind IN (2,4) THEN @AccountId ELSE NULL END AS debitAccountId,
                        CASE WHEN @originalKind=3 THEN @AccountId WHEN @originalKind=4 THEN @DestinationAccountId ELSE NULL END AS creditAccountId,
                        @recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                ELSE IF @CommandType=5
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS sourceAccountId,@DestinationAccountId AS destinationAccountId,
                        @batch AS batchId,@operation AS operationId,@kind AS kind,@amount AS amount,@ccy AS currency,
                        @recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
                ELSE
                    SET @receipt=(SELECT 1 AS receiptVersion,@AccountId AS accountId,@batch AS batchId,@operation AS operationId,
                        @kind AS kind,@amount AS amount,@ccy AS currency,@recorded AS recordedAtUtc,@effective AS effectiveDate
                        FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            END
            ELSE
                SET @receipt=(SELECT 1 AS receiptVersion,@code AS failure FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);

            INSERT INTO dbo.FinancialRequestOutcomes
                (Id,UserId,CommandType,IdempotencyKey,PayloadFingerprint,FingerprintVersion,OutcomeKind,BatchId,ResultCode,ReceiptJson,RecordedAtUtc)
            VALUES (@outcome,@UserId,@CommandType,@key,@fingerprint,1,@outcomeKind,@batch,@code,@receipt,@recorded);
            DECLARE @summary nvarchar(max);
            IF @CommandType=2
                SET @summary=(SELECT @AccountId AS accountId,@ExpectedRevision AS expectedRevision,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            ELSE IF @CommandType=6
                SET @summary=(SELECT @OriginalOperationId AS originalOperationId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            ELSE IF @CommandType=5
                SET @summary=(SELECT @AccountId AS sourceAccountId,@DestinationAccountId AS destinationAccountId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            ELSE
                SET @summary=(SELECT @AccountId AS accountId,@batch AS batchId
                    FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
            INSERT INTO dbo.FinancialAuditEntries (Id,UserId,OutcomeId,RecordedAtUtc,Action,SummaryJson)
            VALUES (NEWID(),@UserId,@outcome,@recorded,''financial.''+@name+CASE WHEN @outcomeKind=1 THEN ''.posted'' ELSE ''.rejected'' END,@summary);

            IF @outcomeKind=1
            BEGIN
                EXEC dbo.ReadLockedFinancialBalance @UserId,@AccountId,@ccy,@initialized OUTPUT,@balance OUTPUT;
                IF @initialized<>1 OR @balance IS NULL OR @balance<>@expected
                    THROW 51020, ''Financial final-batch validation failed.'', 1;
                IF @CommandType=2
                BEGIN
                    DECLARE @finalRevision int,@finalOpening uniqueidentifier,@finalAmount decimal(28,2);
                    EXEC dbo.ReadLockedFinancialOpening @UserId,@AccountId,@ccy,@finalRevision OUTPUT,@finalOpening OUTPUT,@finalAmount OUTPUT;
                    IF @finalRevision<>@currentRevision+1 OR @finalAmount<>@amount
                       OR (@finalOpening IS NULL AND @operation IS NOT NULL) OR (@finalOpening IS NOT NULL AND @operation IS NULL)
                       OR @finalOpening<>@operation
                        THROW 51020, ''Opening correction final-version validation failed.'', 1;
                END;
                IF @isPair=1
                BEGIN
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@DestinationAccountId,@ccy,@destinationInitialized OUTPUT,@destinationBalance OUTPUT;
                    IF @destinationInitialized<>1 OR @destinationBalance IS NULL OR @destinationBalance<>@destinationExpected
                        THROW 51020, ''Transfer destination final-batch validation failed.'', 1;
                    IF @balance+@destinationBalance<>@combinedBefore
                        THROW 51020, ''Transfer final conservation validation failed.'', 1;
                END;
            END;
            COMMIT;
            SELECT @code AS ResultCode,@receipt AS ReceiptJson;
        END TRY
        BEGIN CATCH
            IF XACT_STATE()<>0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124162754_FinancialOpeningCorrectionWriter'
)
BEGIN
    EXEC(N'
    CREATE PROCEDURE [dbo].[CorrectFinancialOpening]
        @UserId uniqueidentifier,@AccountId uniqueidentifier,@AmountText nvarchar(max),
        @Currency nvarchar(max),@ExpectedRevision int,@Reason nvarchar(max),@IdempotencyKey nvarchar(max)
    AS
    BEGIN
        SET NOCOUNT ON;
        EXEC dbo.ExecuteFinancialWrite @CommandType=2,@UserId=@UserId,@AccountId=@AccountId,
            @AmountText=@AmountText,@Currency=@Currency,@Reason=@Reason,@IdempotencyKey=@IdempotencyKey,
            @ExpectedRevision=@ExpectedRevision;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124162754_FinancialOpeningCorrectionWriter'
)
BEGIN
    EXEC(N'
    GRANT EXECUTE ON OBJECT::[dbo].[CorrectFinancialOpening] TO [VaultFinanceFinancialRuntime];
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124162754_FinancialOpeningCorrectionWriter'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124162754_FinancialOpeningCorrectionWriter', N'10.0.15');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124181610_FinancialJournalInspection'
)
BEGIN
    EXEC(N'-- Frozen read-only journal inspection. No writer or global isolation setting is changed.
    CREATE PROCEDURE [dbo].[CaptureFinancialJournalInspection]
        @UserId uniqueidentifier,@MaximumRows int=20000
    AS
    BEGIN
        SET NOCOUNT ON;
        -- Read validators can reject corrupt history without dooming this read-only capture.
        -- Unexpected SQL errors still roll back and invalidate the entire capture.
        SET XACT_ABORT OFF;
        SET LOCK_TIMEOUT 5000;
        IF @@TRANCOUNT<>0 OR @UserId IS NULL OR @UserId=''00000000-0000-0000-0000-000000000000''
           OR @MaximumRows IS NULL OR @MaximumRows NOT BETWEEN 1 AND 20000
            THROW 51010, ''Invalid diagnostic capture context.'', 1;
        SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
        BEGIN TRY
            BEGIN TRANSACTION;
            DECLARE @discard bigint;
            -- Acquire actual retained OBJECT S locks before exporting ANY payload.
            -- Early counts only acquire locks; they are not treated as one coherent snapshot.
            SELECT @discard=COUNT_BIG(*) FROM dbo.Accounts WITH (TABLOCK,HOLDLOCK) WHERE UserId=@UserId;
            SELECT @discard=COUNT_BIG(*) FROM dbo.FinancialPostingBatches WITH (TABLOCK,HOLDLOCK) WHERE UserId=@UserId;
            SELECT @discard=COUNT_BIG(*) FROM dbo.FinancialOperations WITH (TABLOCK,HOLDLOCK) WHERE UserId=@UserId;
            SELECT @discard=COUNT_BIG(*) FROM dbo.FinancialOpeningVersions WITH (TABLOCK,HOLDLOCK) WHERE UserId=@UserId;
            SELECT @discard=COUNT_BIG(*) FROM dbo.FinancialRequestOutcomes WITH (TABLOCK,HOLDLOCK) WHERE UserId=@UserId;
            SELECT @discard=COUNT_BIG(*) FROM dbo.FinancialAuditEntries WITH (TABLOCK,HOLDLOCK) WHERE UserId=@UserId;

            DECLARE @inspection uniqueidentifier=NEWID(),@captured datetimeoffset(7)=TODATETIMEOFFSET(SYSUTCDATETIME(),''+00:00'');
            DECLARE @rows bigint=(SELECT COUNT_BIG(*) FROM dbo.Accounts WHERE UserId=@UserId)*2
                +(SELECT COUNT_BIG(*) FROM dbo.FinancialPostingBatches WHERE UserId=@UserId)
                +(SELECT COUNT_BIG(*) FROM dbo.FinancialOperations WHERE UserId=@UserId)
                +(SELECT COUNT_BIG(*) FROM dbo.FinancialOpeningVersions WHERE UserId=@UserId)
                +(SELECT COUNT_BIG(*) FROM dbo.FinancialRequestOutcomes WHERE UserId=@UserId)
                +(SELECT COUNT_BIG(*) FROM dbo.FinancialAuditEntries WHERE UserId=@UserId)
                +(SELECT COUNT_BIG(*) FROM dbo.FinancialAccountMovements WHERE UserId=@UserId);
            IF @rows>@MaximumRows THROW 51040, ''Diagnostic capture exceeds the bounded inspection size.'', 1;
            SELECT @inspection AS InspectionId,@UserId AS OwnerId,@captured AS CapturedAtUtc,
                CONVERT(varchar(32),''shared-table-locks-v1'') AS ConsistencyMode,@rows AS [RowCount];

            SELECT Id,UserId,Currency,Status FROM dbo.Accounts WHERE UserId=@UserId ORDER BY Id;
            SELECT Id,UserId,Sequence,CommandType,RecordedAtUtc,EffectiveDate,AccountingTimeZone FROM dbo.FinancialPostingBatches WHERE UserId=@UserId ORDER BY Sequence;
            SELECT Id,UserId,BatchId,Kind,Currency,Amount,SourceAccountId,DestinationAccountId,OriginalOperationId,OriginalOperationKind,Reason FROM dbo.FinancialOperations WHERE UserId=@UserId ORDER BY Id;
            SELECT UserId,Currency,AccountId,Revision,PreviousRevision,BatchId,OpeningOperationId,OpeningOperationKind,Reason FROM dbo.FinancialOpeningVersions WHERE UserId=@UserId ORDER BY AccountId,Revision;
            SELECT Id,UserId,CommandType,IdempotencyKey,PayloadFingerprint,FingerprintVersion,OutcomeKind,BatchId,ResultCode,ReceiptJson,RecordedAtUtc FROM dbo.FinancialRequestOutcomes WHERE UserId=@UserId ORDER BY Id;
            SELECT Id,UserId,OutcomeId,RecordedAtUtc,Action,SummaryJson FROM dbo.FinancialAuditEntries WHERE UserId=@UserId ORDER BY Id;
            SELECT OperationId,UserId,AccountId,Currency,BatchId,BatchSequence,RecordedAtUtc,EffectiveDate,Kind,SignedAmount FROM dbo.FinancialAccountMovements WHERE UserId=@UserId ORDER BY OperationId,AccountId;

            DECLARE @account uniqueidentifier,@currency varchar(3),@initialized bit,@balance decimal(28,2);
            DECLARE normal_balances CURSOR LOCAL FAST_FORWARD FOR SELECT Id,Currency FROM dbo.Accounts WHERE UserId=@UserId ORDER BY Id;
            OPEN normal_balances; FETCH NEXT FROM normal_balances INTO @account,@currency;
            WHILE @@FETCH_STATUS=0
            BEGIN
                SET @initialized=NULL; SET @balance=NULL;
                BEGIN TRY
                    -- This is the unchanged usual balance validator, not the independent reconstruction.
                    -- The six retained table S locks exclude all relevant DML more broadly than its account anchor.
                    EXEC dbo.ReadLockedFinancialBalance @UserId,@account,@currency,@initialized OUTPUT,@balance OUTPUT;
                    SELECT @account AS AccountId,@currency AS Currency,@initialized AS IsInitialized,@balance AS Amount,
                        CONVERT(varchar(64),NULL) AS FailureCode;
                END TRY
                BEGIN CATCH
                    IF XACT_STATE()<>1 OR ERROR_NUMBER() NOT IN (51020,8115) THROW;
                    SELECT @account AS AccountId,@currency AS Currency,CONVERT(bit,NULL) AS IsInitialized,
                        CONVERT(decimal(28,2),NULL) AS Amount,CONVERT(varchar(64),''journal.inconsistent'') AS FailureCode;
                END CATCH;
                FETCH NEXT FROM normal_balances INTO @account,@currency;
            END;
            CLOSE normal_balances; DEALLOCATE normal_balances;
            COMMIT;
            -- A partial result stream is never a successful snapshot. The adapter requires and drains this marker.
            SELECT @inspection AS InspectionId,@UserId AS OwnerId,CONVERT(bit,1) AS IsComplete,@rows AS [RowCount];
        END TRY
        BEGIN CATCH
            IF XACT_STATE()<>0 ROLLBACK;
            THROW;
        END CATCH;
    END;
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124181610_FinancialJournalInspection'
)
BEGIN
    EXEC(N'
    CREATE ROLE [VaultFinanceJournalDiagnostics] AUTHORIZATION [dbo];
    GRANT EXECUTE ON OBJECT::dbo.CaptureFinancialJournalInspection TO [VaultFinanceJournalDiagnostics];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.Accounts TO [VaultFinanceJournalDiagnostics];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.FinancialPostingBatches TO [VaultFinanceJournalDiagnostics];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.FinancialOperations TO [VaultFinanceJournalDiagnostics];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.FinancialOpeningVersions TO [VaultFinanceJournalDiagnostics];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.FinancialRequestOutcomes TO [VaultFinanceJournalDiagnostics];
    DENY SELECT, INSERT, UPDATE, DELETE ON OBJECT::dbo.FinancialAuditEntries TO [VaultFinanceJournalDiagnostics];
    DENY SELECT ON OBJECT::dbo.FinancialAccountMovements TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.InitializeFinancialOpening TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.RecordFinancialIncome TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.RecordFinancialExpense TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.RecordFinancialTransfer TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.RecordFinancialReversal TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.CorrectFinancialOpening TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.ExecuteFinancialWrite TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.AcquireFinancialAccountLocks TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.ReadLockedFinancialOpening TO [VaultFinanceJournalDiagnostics];
    DENY EXECUTE ON OBJECT::dbo.ReadLockedFinancialBalance TO [VaultFinanceJournalDiagnostics];
    ');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124181610_FinancialJournalInspection'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124181610_FinancialJournalInspection', N'10.0.15');
END;

COMMIT;
GO

