SET NOCOUNT ON;
USE AdventureWorksDW2017;

SELECT d.CalendarYear,
       SUM(f.SalesAmount) AS [Sales Amount],
       SUM(CONVERT(bigint,f.OrderQuantity)) AS [Order Quantity],
       SUM(f.DiscountAmount) AS [Discount Amount]
FROM dbo.FactInternetSales AS f
JOIN dbo.DimDate AS d ON d.DateKey = f.OrderDateKey
GROUP BY d.CalendarYear
ORDER BY d.CalendarYear;
