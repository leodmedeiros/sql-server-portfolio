:ON ERROR EXIT
USE [PortfolioSalesLab];
GO
SET NOCOUNT ON;
IF DB_NAME() <> N'PortfolioSalesLab'
   OR ISNULL(CONVERT(nvarchar(100), (SELECT value FROM sys.extended_properties
       WHERE class = 0 AND name = N'PortfolioLab')), N'') <> N'synthetic-sales-v1'
    THROW 51000, 'This script requires the dedicated synthetic PortfolioSalesLab database.', 1;

IF (SELECT COUNT_BIG(*) FROM dbo.SalesOrder) <> 1000000
    THROW 51000, 'Unexpected seed row count.', 1;

SELECT SalesChannel, COUNT_BIG(*) AS PaidOrders, SUM(NetAmount) AS NetSales
INTO #Baseline
FROM dbo.SalesOrder
WHERE YEAR(OrderDate) = 2025 AND MONTH(OrderDate) = 7 AND OrderStatus = 'P'
GROUP BY SalesChannel;

SELECT SalesChannel, COUNT_BIG(*) AS PaidOrders, SUM(NetAmount) AS NetSales
INTO #RangeQuery
FROM dbo.SalesOrder
WHERE OrderDate >= CONVERT(datetime2(0), '20250701')
  AND OrderDate < CONVERT(datetime2(0), '20250801') AND OrderStatus = 'P'
GROUP BY SalesChannel;

IF EXISTS (SELECT * FROM #Baseline EXCEPT SELECT * FROM #RangeQuery)
   OR EXISTS (SELECT * FROM #RangeQuery EXCEPT SELECT * FROM #Baseline)
    THROW 51000, 'Baseline and range query disagree.', 1;

-- Independent expected aggregates are supplied by tests/reference_oracle.py.
CREATE TABLE #Expected (SalesChannel varchar(8), PaidOrders bigint, NetSales decimal(38,2));
INSERT #Expected VALUES ('Partner',12786,6398350.38), ('Store',12787,6397734.96), ('Web',12787,6399090.76);
IF EXISTS (SELECT * FROM #RangeQuery EXCEPT SELECT * FROM #Expected)
   OR EXISTS (SELECT * FROM #Expected EXCEPT SELECT * FROM #RangeQuery)
    THROW 51000, 'SQL results differ from the independent data specification.', 1;
SELECT * FROM #RangeQuery ORDER BY SalesChannel;

-- Explicitly test month boundaries, excluded status, duplicate timestamps and empty months.
CREATE TABLE #BoundaryOrders
(
    OrderDate datetime2(0) NOT NULL,
    OrderStatus char(1) NOT NULL,
    NetAmount decimal(12,2) NOT NULL
);
INSERT #BoundaryOrders VALUES
('20250630 23:59:59','P',1.00),
('20250701 00:00:00','P',2.00),
('20250701 00:00:00','P',3.00),
('20250731 23:59:59','P',4.00),
('20250801 00:00:00','P',5.00),
('20250715 12:00:00','X',100.00);
DECLARE @BoundaryCount bigint, @BoundarySales decimal(38,2);
SELECT @BoundaryCount = COUNT_BIG(*), @BoundarySales = SUM(NetAmount)
FROM #BoundaryOrders
WHERE OrderDate >= CONVERT(datetime2(0), '20250701')
  AND OrderDate < CONVERT(datetime2(0), '20250801') AND OrderStatus = 'P';
IF @BoundaryCount <> 3 OR @BoundarySales <> 9.00
    THROW 51000, 'Range boundary or status semantics failed.', 1;

IF EXISTS (SELECT 1 FROM #BoundaryOrders
           WHERE OrderDate >= CONVERT(datetime2(0), '20250901')
             AND OrderDate < CONVERT(datetime2(0), '20251001') AND OrderStatus = 'P')
    THROW 51000, 'Empty-month fixture failed.', 1;
PRINT 'PASS: seed count, aggregate equivalence, date boundaries, status and empty month.';
DROP TABLE #Baseline, #RangeQuery, #Expected, #BoundaryOrders;
GO
