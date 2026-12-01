:ON ERROR EXIT
USE [PortfolioSalesLab];
GO
SET NOCOUNT ON;
IF DB_NAME() <> N'PortfolioSalesLab'
   OR ISNULL(CONVERT(nvarchar(100), (SELECT value FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab')), N'') <> N'synthetic-sales-v1'
    THROW 51000, 'This script requires the dedicated synthetic PortfolioSalesLab database.', 1;

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SELECT SalesChannel, COUNT_BIG(*) AS PaidOrders, SUM(NetAmount) AS NetSales
FROM dbo.SalesOrder
WHERE YEAR(OrderDate) = 2025
  AND MONTH(OrderDate) = 7
  AND OrderStatus = 'P'
GROUP BY SalesChannel
ORDER BY SalesChannel;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO
