:ON ERROR EXIT
USE [master];
GO
IF CONVERT(int, SERVERPROPERTY('ProductMajorVersion')) < 15
    THROW 51000, 'SQL Server 2019 or later is required.', 1;
IF DB_ID(N'PortfolioSalesLab') IS NOT NULL
    THROW 51000, 'PortfolioSalesLab already exists. Inspect it; this script never replaces a database.', 1;
CREATE DATABASE [PortfolioSalesLab];
GO
USE [PortfolioSalesLab];
GO
EXEC sys.sp_addextendedproperty
    @name = N'PortfolioLab', @value = N'synthetic-sales-v1';
GO
