USE sample_dwh;
GO
SET NOCOUNT ON;
IF (SELECT COUNT(*) FROM dbo.Customers WHERE CurrentFlag=1)<>18484 OR
(SELECT COUNT(*) FROM dbo.Products)<>397 OR (SELECT COUNT(*) FROM dbo.Dates)<>3652 OR
(SELECT COUNT(*) FROM dbo.InternetSales)<>60398 THROW 51030,'Warehouse count mismatch',1;
IF (SELECT COUNT(*) FROM AdventureWorksDW2017.dbo.NewFactCurrencyRate)<>13532 OR EXISTS(
 SELECT 1 FROM dbo.FactCurrencyRate a LEFT JOIN AdventureWorksDW2017.dbo.NewFactCurrencyRate b ON a.CurrencyKey=b.CurrencyKey AND a.DateKey=b.DateKey
 WHERE b.CurrencyKey IS NULL OR b.AverageRate IS NULL OR b.EndOfDayRate IS NULL OR CAST(a.AverageRate AS real)<>CAST(b.AverageRate AS real) OR CAST(a.EndOfDayRate AS real)<>CAST(b.EndOfDayRate AS real)
) OR (SELECT COUNT(*) FROM dbo.FactCurrencyRate)<>13532 OR EXISTS(SELECT 1 FROM stg.CurrencyRejects)
 THROW 51031,'Currency reconciliation failed',1;
IF EXISTS(
 SELECT s.SalesOrderNumber COLLATE DATABASE_DEFAULT,s.SalesOrderLineNumber,c.CustomerAlternateKey COLLATE DATABASE_DEFAULT,s.ProductKey,s.OrderDateKey,s.OrderQuantity,s.SalesAmount,s.UnitPrice,s.DiscountAmount
 FROM AdventureWorksDW2017.dbo.FactInternetSales s JOIN AdventureWorksDW2017.dbo.DimCustomer c ON c.CustomerKey=s.CustomerKey
 EXCEPT
 SELECT f.SalesOrderNumber,f.SalesOrderLineNumber,d.CustomerKey,f.ProductKey,f.DateKey,f.OrderQuantity,f.SalesAmount,f.UnitPrice,f.DiscountAmount
 FROM dbo.InternetSales f JOIN dbo.Customers d ON d.CustomerDwKey=f.CustomerDwKey
) THROW 51032,'Missing or incorrect fact',1;
SELECT 'PASS: 60398 sales lines and 13532 currency rates reconciled' Result;
SELECT (SELECT COUNT(*) FROM dbo.Customers WHERE CurrentFlag=1) Customers,(SELECT COUNT(*) FROM dbo.Products) Products,(SELECT COUNT(*) FROM dbo.Dates) Dates,COUNT(*) SalesLines,SUM(OrderQuantity) Units,SUM(SalesAmount) SalesAmount FROM dbo.InternetSales;
SELECT name,state_desc FROM sys.databases WHERE name IN ('AdventureWorks2017','AdventureWorksDW2017','sample_dwh');
USE AdventureWorksDW2017;
GO
SELECT DISTINCT OBJECT_NAME(parent_object_id) FactTable,OBJECT_NAME(referenced_object_id) Dimension FROM sys.foreign_keys WHERE OBJECT_NAME(parent_object_id) IN ('FactInternetSales','FactResellerSales','DimProduct','DimProductSubcategory','DimCustomer') ORDER BY 1,2;
