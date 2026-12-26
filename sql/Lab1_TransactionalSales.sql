USE AdventureWorks2017;
GO

-- Units sold by sales territory in the normalized transactional schema.
SELECT t.[Group] AS TerritoryGroup,
       t.CountryRegionCode,
       t.Name AS TerritoryName,
       SUM(CONVERT(bigint,d.OrderQty)) AS UnitsSold
FROM Sales.SalesOrderHeader AS h
JOIN Sales.SalesOrderDetail AS d ON d.SalesOrderID=h.SalesOrderID
JOIN Sales.SalesTerritory AS t ON t.TerritoryID=h.TerritoryID
GROUP BY t.TerritoryID,t.[Group],t.CountryRegionCode,t.Name
ORDER BY t.[Group],t.CountryRegionCode,t.Name;

-- Units sold by territory, order year and customer for a chosen product subset.
DECLARE @Category nvarchar(50)=N'Bikes';
SELECT t.Name AS TerritoryName,
       YEAR(h.OrderDate) AS OrderYear,
       c.CustomerID,
       SUM(CONVERT(bigint,d.OrderQty)) AS UnitsSold
FROM Sales.SalesOrderHeader AS h
JOIN Sales.SalesOrderDetail AS d ON d.SalesOrderID=h.SalesOrderID
JOIN Sales.SalesTerritory AS t ON t.TerritoryID=h.TerritoryID
JOIN Sales.Customer AS c ON c.CustomerID=h.CustomerID
JOIN Production.Product AS p ON p.ProductID=d.ProductID
JOIN Production.ProductSubcategory AS s ON s.ProductSubcategoryID=p.ProductSubcategoryID
JOIN Production.ProductCategory AS g ON g.ProductCategoryID=s.ProductCategoryID
WHERE g.Name=@Category
GROUP BY t.TerritoryID,t.Name,YEAR(h.OrderDate),c.CustomerID
ORDER BY t.Name,OrderYear,c.CustomerID;
