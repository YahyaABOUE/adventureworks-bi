-- Lab 2 A.1. Execute in SSMS. Temporary destination keeps the final warehouse intact.
USE sample_dwh;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SELECT TOP(0) CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,
       Education,Occupation,City,StateProvince,CountryRegion
INTO #Customers
FROM dbo.Customers;
INSERT INTO #Customers
(CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,
 Education,Occupation,City,StateProvince,CountryRegion)
SELECT c.CustomerAlternateKey,COALESCE(c.FirstName + ' ','') + COALESCE(c.LastName,''),
       c.EmailAddress,c.BirthDate,c.MaritalStatus,c.Gender,c.EnglishEducation,c.EnglishOccupation,
       g.City,g.StateProvinceName,g.EnglishCountryRegionName
FROM AdventureWorksDW2017.dbo.DimCustomer c
JOIN AdventureWorksDW2017.dbo.DimGeography g ON c.GeographyKey=g.GeographyKey;
SELECT COUNT(*) AS Inserted, COUNT(DISTINCT CustomerKey) AS BusinessKeys FROM #Customers;
IF EXISTS (SELECT * FROM #Customers EXCEPT SELECT CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,Education,Occupation,City,StateProvince,CountryRegion FROM dbo.Customers WHERE CurrentFlag=1)
 THROW 51120,'The SSMS projection differs from the current dimension.',1;
DROP TABLE #Customers;
GO
