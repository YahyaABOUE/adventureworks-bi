USE sample_dwh;
GO
SET XACT_ABORT ON;
EXEC stg.RefreshCustomers;
EXEC dbo.LoadCustomers @FullSnapshot=1;
EXEC dbo.LoadProducts;
EXEC dbo.LoadDates;
EXEC dbo.LoadSales;
EXEC dbo.LoadCurrencyRates;
SELECT 'Customers' AS Entity,COUNT_BIG(*) AS [RowCount] FROM dbo.Customers WHERE CurrentFlag=1
UNION ALL SELECT 'Products',COUNT_BIG(*) FROM dbo.Products
UNION ALL SELECT 'Dates',COUNT_BIG(*) FROM dbo.Dates
UNION ALL SELECT 'InternetSales',COUNT_BIG(*) FROM dbo.InternetSales
UNION ALL SELECT 'FactCurrencyRate',COUNT_BIG(*) FROM dbo.FactCurrencyRate
UNION ALL SELECT 'CurrencyRejects',COUNT_BIG(*) FROM stg.CurrencyRejects;
SELECT YEAR(t.FullDate) AS SalesYear,p.CategoryName,SUM(s.SalesAmount) AS SalesAmount,
 SUM(CONVERT(bigint,s.OrderQuantity)) AS Units
FROM dbo.InternetSales s JOIN dbo.Dates t ON t.DateKey=s.DateKey
JOIN dbo.Products p ON p.ProductKey=s.ProductKey
GROUP BY YEAR(t.FullDate),p.CategoryName ORDER BY SalesYear,p.CategoryName;
GO


-- Reconcile the three additive MDX measures at calendar-year grain.
SELECT d.CalendarYear,SUM(s.SalesAmount) AS SalesAmount,
 SUM(CONVERT(bigint,s.OrderQuantity)) AS OrderQuantity,SUM(s.DiscountAmount) AS DiscountAmount
FROM dbo.InternetSales s JOIN dbo.Dates d ON d.DateKey=s.DateKey
GROUP BY d.CalendarYear ORDER BY d.CalendarYear;
GO
