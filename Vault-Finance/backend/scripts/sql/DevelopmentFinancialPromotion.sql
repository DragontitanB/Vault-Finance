-- SQLCMD wrapper for a SEPARATE, explicitly authorized execution. NOT executed during preparation.
-- Run sqlcmd from Vault-Finance as documented. Keep TLS options identical to the approved connection.
:On Error exit
:r backend/scripts/sql/DevelopmentFinancialPromotion.Preflight.sql
GO
-- Session options required by filtered indexes and captured module metadata; no global setting changes.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;
GO
-- The guard above MUST pass. Do not execute the generated file independently in SSMS with continue-on-error.
:r backend/scripts/sql/DevelopmentFinancialPromotion.generated.sql
GO
:r backend/scripts/sql/DevelopmentFinancialPromotion.Postflight.sql
