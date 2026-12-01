:ON ERROR EXIT
USE [PortfolioSalesLab];
GO
SET NOCOUNT ON;
IF DB_NAME() <> N'PortfolioSalesLab'
   OR ISNULL(CONVERT(nvarchar(100), (SELECT value FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab')), N'') <> N'synthetic-sales-v1'
    THROW 51000, 'This script requires the dedicated synthetic PortfolioSalesLab database.', 1;

IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.SalesOrder')
           AND name = N'IX_SalesOrder_OrderDate')
    THROW 51000, 'The lab index already exists. Continue with post-index measurements.', 1;
CREATE NONCLUSTERED INDEX IX_SalesOrder_OrderDate
ON dbo.SalesOrder (OrderDate)
INCLUDE (OrderStatus, SalesChannel, NetAmount);
UPDATE STATISTICS dbo.SalesOrder WITH FULLSCAN;
GO
