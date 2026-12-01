:ON ERROR EXIT
USE [PortfolioSalesLab];
GO
SET NOCOUNT ON;
IF DB_NAME() <> N'PortfolioSalesLab'
   OR ISNULL(CONVERT(nvarchar(100), (SELECT value FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab')), N'') <> N'synthetic-sales-v1'
    THROW 51000, 'This script requires the dedicated synthetic PortfolioSalesLab database.', 1;

SET XACT_ABORT ON;
IF OBJECT_ID(N'dbo.SalesOrder', N'U') IS NOT NULL
    THROW 51000, 'SalesOrder already exists. Seed is create-once, not destructive.', 1;

BEGIN TRANSACTION;
CREATE TABLE dbo.SalesOrder
(
    SalesOrderId int NOT NULL CONSTRAINT PK_SalesOrder PRIMARY KEY CLUSTERED,
    OrderDate datetime2(0) NOT NULL,
    SalesChannel varchar(8) NOT NULL,
    OrderStatus char(1) NOT NULL,
    NetAmount decimal(12,2) NOT NULL,
    OrderNotes char(200) NOT NULL,
    CONSTRAINT CK_SalesOrder_Status CHECK (OrderStatus IN ('P', 'X')),
    CONSTRAINT CK_SalesOrder_Amount CHECK (NetAmount >= 0)
);

-- Six explicit digits produce exactly IDs 1..1,000,000 without system tables or randomness.
;WITH Digit AS
(
    SELECT d FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS digits(d)
), Numbers AS
(
    SELECT 1 + a.d + 10*b.d + 100*c.d + 1000*d.d + 10000*e.d + 100000*f.d AS n
    FROM Digit a CROSS JOIN Digit b CROSS JOIN Digit c
    CROSS JOIN Digit d CROSS JOIN Digit e CROSS JOIN Digit f
)
INSERT dbo.SalesOrder (SalesOrderId, OrderDate, SalesChannel, OrderStatus, NetAmount, OrderNotes)
SELECT n,
       DATEADD(second, n % 86400, DATEADD(day, (n-1) % 730, CONVERT(datetime2(0), '20240101', 112))),
       CASE n % 3 WHEN 0 THEN 'Web' WHEN 1 THEN 'Partner' ELSE 'Store' END,
       CASE WHEN n % 10 = 0 THEN 'X' ELSE 'P' END,
       CONVERT(decimal(12,2), (1000 + n % 99000) / 100.0),
       CONVERT(char(200), 'Synthetic order for query tuning practice')
FROM Numbers;
COMMIT TRANSACTION;

UPDATE STATISTICS dbo.SalesOrder WITH FULLSCAN;
SELECT COUNT_BIG(*) AS SeedRows, MIN(OrderDate) AS FirstOrder, MAX(OrderDate) AS LastOrder
FROM dbo.SalesOrder;
GO
