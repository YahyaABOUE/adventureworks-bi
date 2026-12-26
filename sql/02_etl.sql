USE sample_dwh;
GO
CREATE OR ALTER PROCEDURE stg.RefreshCustomers
AS
BEGIN
 SET NOCOUNT ON;
 SELECT c.CustomerAlternateKey COLLATE DATABASE_DEFAULT AS CustomerKey,
        CONCAT_WS(N' ',c.FirstName,c.LastName) COLLATE DATABASE_DEFAULT AS FullName, c.EmailAddress COLLATE DATABASE_DEFAULT AS EmailAddress,
        CAST(c.BirthDate AS date) AS BirthDate, c.MaritalStatus COLLATE DATABASE_DEFAULT AS MaritalStatus, c.Gender COLLATE DATABASE_DEFAULT AS Gender,
        c.EnglishEducation COLLATE DATABASE_DEFAULT AS Education, c.EnglishOccupation COLLATE DATABASE_DEFAULT AS Occupation,
        g.City COLLATE DATABASE_DEFAULT AS City, g.StateProvinceName COLLATE DATABASE_DEFAULT AS StateProvince, g.EnglishCountryRegionName COLLATE DATABASE_DEFAULT AS CountryRegion
 INTO #Snapshot
 FROM AdventureWorksDW2017.dbo.DimCustomer c
 LEFT JOIN AdventureWorksDW2017.dbo.DimGeography g ON g.GeographyKey=c.GeographyKey;
 IF OBJECT_ID(N'stg.CustomerSnapshot',N'U') IS NULL
   SELECT TOP (0) * INTO stg.CustomerSnapshot FROM #Snapshot;
 SET XACT_ABORT ON;
 BEGIN TRAN;
 DELETE FROM stg.CustomerSnapshot;
 INSERT stg.CustomerSnapshot (CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,Education,Occupation,City,StateProvince,CountryRegion) SELECT CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,Education,Occupation,City,StateProvince,CountryRegion FROM #Snapshot;
 COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.LoadCustomers
 @At datetime2(3)=NULL, @FullSnapshot bit=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET @At=COALESCE(@At,SYSUTCDATETIME());
 BEGIN TRAN;
 DECLARE @Lock int;
 EXEC @Lock = sp_getapplock @Resource=N'sample_dwh.LoadCustomers',@LockMode='Exclusive',@LockOwner='Transaction';
 IF @Lock<0 THROW 50000,N'Could not acquire the customer load lock.',1;
 SELECT BirthDate, CustomerKey COLLATE DATABASE_DEFAULT AS CustomerKey,
        FullName COLLATE DATABASE_DEFAULT AS FullName,
        EmailAddress COLLATE DATABASE_DEFAULT AS EmailAddress,
        MaritalStatus COLLATE DATABASE_DEFAULT AS MaritalStatus,
        Gender COLLATE DATABASE_DEFAULT AS Gender,
        Education COLLATE DATABASE_DEFAULT AS Education,
        Occupation COLLATE DATABASE_DEFAULT AS Occupation,
        City COLLATE DATABASE_DEFAULT AS City,
        StateProvince COLLATE DATABASE_DEFAULT AS StateProvince,
        CountryRegion COLLATE DATABASE_DEFAULT AS CountryRegion
 INTO #Source FROM stg.CustomerSnapshot WITH (HOLDLOCK);
 CREATE UNIQUE CLUSTERED INDEX IX_Source ON #Source(CustomerKey);
 IF @FullSnapshot=1 AND NOT EXISTS (SELECT 1 FROM #Source)
   THROW 50001,N'Cannot expire customers using an empty snapshot.',1;
 IF EXISTS (
  SELECT 1 FROM dbo.Customers d JOIN #Source s ON s.CustomerKey=d.CustomerKey
  WHERE d.CurrentFlag=1 AND EXISTS (SELECT s.BirthDate,s.Gender EXCEPT SELECT d.BirthDate,d.Gender)
 ) THROW 50002,N'Fixed attribute BirthDate or Gender has changed.',1;
 SELECT d.CustomerDwKey INTO #Expire FROM dbo.Customers d
 LEFT JOIN #Source s ON s.CustomerKey=d.CustomerKey
 WHERE d.CurrentFlag=1 AND ((s.CustomerKey IS NULL AND @FullSnapshot=1)
    OR (s.CustomerKey IS NOT NULL AND EXISTS
        (SELECT s.MaritalStatus,s.CountryRegion EXCEPT SELECT d.MaritalStatus,d.CountryRegion)));
 IF EXISTS (SELECT 1 FROM dbo.Customers d JOIN #Expire x ON x.CustomerDwKey=d.CustomerDwKey WHERE d.ValidFrom>=@At)
   THROW 50003,N'Close time must follow the current version start.',1;
 UPDATE d SET CurrentFlag=0,ValidTo=@At FROM dbo.Customers d JOIN #Expire x ON x.CustomerDwKey=d.CustomerDwKey;
 DECLARE @Expired int=@@ROWCOUNT;
 UPDATE d SET FullName=s.FullName,EmailAddress=s.EmailAddress,Education=s.Education,Occupation=s.Occupation,
  City=s.City,StateProvince=s.StateProvince
 FROM dbo.Customers d JOIN #Source s ON s.CustomerKey=d.CustomerKey
 WHERE d.CurrentFlag=1 AND EXISTS (SELECT s.FullName,s.EmailAddress,s.Education,s.Occupation,s.City,s.StateProvince
                                   EXCEPT SELECT d.FullName,d.EmailAddress,d.Education,d.Occupation,d.City,d.StateProvince);
 DECLARE @Updated int=@@ROWCOUNT;
 INSERT dbo.Customers(CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,Education,Occupation,
  City,StateProvince,CountryRegion,Age,CurrentFlag,ValidFrom,ValidTo)
 SELECT s.CustomerKey,s.FullName,s.EmailAddress,s.BirthDate,s.MaritalStatus,s.Gender,s.Education,s.Occupation,
  s.City,s.StateProvince,s.CountryRegion,
  DATEDIFF(year,s.BirthDate,CAST(@At AS date)) -
  CASE WHEN DATEADD(year,DATEDIFF(year,s.BirthDate,CAST(@At AS date)),s.BirthDate)>CAST(@At AS date) THEN 1 ELSE 0 END,
  1, CASE WHEN EXISTS (SELECT 1 FROM dbo.Customers h WHERE h.CustomerKey=s.CustomerKey)
          THEN @At ELSE CONVERT(datetime2(3),'19000101') END, NULL
 FROM #Source s WHERE NOT EXISTS (SELECT 1 FROM dbo.Customers d WHERE d.CustomerKey=s.CustomerKey AND d.CurrentFlag=1);
 DECLARE @Inserted int=@@ROWCOUNT;
 COMMIT;
 SELECT @Inserted AS Inserted,@Updated AS UpdatedType1,@Expired AS Expired;
END;
GO
CREATE OR ALTER PROCEDURE dbo.LoadProducts
AS
BEGIN
 SET XACT_ABORT ON;
 MERGE dbo.Products WITH (HOLDLOCK) AS d
 USING (SELECT p.ProductKey,p.EnglishProductName COLLATE DATABASE_DEFAULT AS ProductName,p.Color COLLATE DATABASE_DEFAULT AS Color,p.Size COLLATE DATABASE_DEFAULT AS Size,
        s.EnglishProductSubcategoryName COLLATE DATABASE_DEFAULT AS SubcategoryName,c.EnglishProductCategoryName COLLATE DATABASE_DEFAULT AS CategoryName
        FROM AdventureWorksDW2017.dbo.DimProduct p
        INNER JOIN AdventureWorksDW2017.dbo.DimProductSubcategory s ON p.ProductSubcategoryKey=s.ProductSubcategoryKey
        INNER JOIN AdventureWorksDW2017.dbo.DimProductCategory c ON s.ProductCategoryKey=c.ProductCategoryKey) AS v
 ON d.ProductKey=v.ProductKey
 WHEN MATCHED AND EXISTS (SELECT v.ProductName,v.Color,v.Size,v.SubcategoryName,v.CategoryName
                          EXCEPT SELECT d.ProductName,d.Color,d.Size,d.SubcategoryName,d.CategoryName)
 THEN UPDATE SET ProductName=v.ProductName,Color=v.Color,Size=v.Size,SubcategoryName=v.SubcategoryName,CategoryName=v.CategoryName
 WHEN NOT MATCHED THEN INSERT VALUES(v.ProductKey,v.ProductName,v.Color,v.Size,v.SubcategoryName,v.CategoryName);
END;
GO
CREATE OR ALTER PROCEDURE dbo.LoadDates
AS
BEGIN
 SET XACT_ABORT ON;
 INSERT dbo.Dates(DateKey,FullDate,MonthNumberName,CalendarQuarter,CalendarYear,CalendarSemester)
 SELECT d.DateKey,d.FullDateAlternateKey,SUBSTRING(CONVERT(char(8),d.FullDateAlternateKey,112),5,2)
   +N' '+LEFT(d.EnglishMonthName,9),d.CalendarQuarter,d.CalendarYear,d.CalendarSemester
 FROM AdventureWorksDW2017.dbo.DimDate d
 WHERE NOT EXISTS (SELECT 1 FROM dbo.Dates v WITH (UPDLOCK,HOLDLOCK) WHERE v.DateKey=d.DateKey);
END;
GO
CREATE OR ALTER PROCEDURE dbo.LoadSales
AS
BEGIN
 SET XACT_ABORT ON;
 SELECT f.SalesOrderNumber COLLATE DATABASE_DEFAULT AS SalesOrderNumber,f.SalesOrderLineNumber,c.CustomerAlternateKey COLLATE DATABASE_DEFAULT AS CustomerKey,
        f.ProductKey,f.OrderDateKey AS DateKey,f.OrderQuantity,f.SalesAmount,f.UnitPrice,f.DiscountAmount,
        COALESCE(f.OrderDate, d.FullDate) AS OrderAt
 INTO #Sales FROM AdventureWorksDW2017.dbo.FactInternetSales f
 JOIN AdventureWorksDW2017.dbo.DimCustomer c ON c.CustomerKey=f.CustomerKey
 JOIN dbo.Dates d ON d.DateKey=f.OrderDateKey;
 IF (SELECT COUNT_BIG(*) FROM #Sales)<>(SELECT COUNT_BIG(*) FROM AdventureWorksDW2017.dbo.FactInternetSales)
  THROW 50004,N'A sale is missing a source customer or date.',1;
 BEGIN TRAN;
 INSERT dbo.InternetSales(SalesOrderNumber,SalesOrderLineNumber,CustomerDwKey,ProductKey,DateKey,OrderQuantity,SalesAmount,UnitPrice,DiscountAmount)
 SELECT s.SalesOrderNumber,s.SalesOrderLineNumber,d.CustomerDwKey,s.ProductKey,s.DateKey,s.OrderQuantity,s.SalesAmount,s.UnitPrice,s.DiscountAmount
 FROM #Sales s JOIN dbo.Customers d ON d.CustomerKey=s.CustomerKey AND s.OrderAt>=d.ValidFrom AND (d.ValidTo IS NULL OR s.OrderAt<d.ValidTo)
 WHERE NOT EXISTS (SELECT 1 FROM dbo.InternetSales f WITH (UPDLOCK,HOLDLOCK)
                   WHERE f.SalesOrderNumber=s.SalesOrderNumber AND f.SalesOrderLineNumber=s.SalesOrderLineNumber);
 IF EXISTS (SELECT 1 FROM #Sales s WHERE NOT EXISTS
            (SELECT 1 FROM dbo.InternetSales f WHERE f.SalesOrderNumber=s.SalesOrderNumber AND f.SalesOrderLineNumber=s.SalesOrderLineNumber))
  THROW 50005,N'A sale could not be mapped to a valid customer version.',1;
 COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.LoadCurrencyRates
AS
BEGIN
 SET XACT_ABORT ON;
 BEGIN TRAN;
 DELETE FROM stg.CurrencyRejects;
 SELECT s.*, c.CurrencyKey,d.DateKey INTO #Mapped FROM stg.CurrencyRates s WITH (HOLDLOCK)
 LEFT JOIN AdventureWorksDW2017.dbo.DimCurrency c ON c.CurrencyAlternateKey COLLATE DATABASE_DEFAULT=s.CurrencyCode
 LEFT JOIN AdventureWorksDW2017.dbo.DimDate d ON d.FullDateAlternateKey=s.CurrencyDate;
 INSERT stg.CurrencyRejects SELECT SourceFile,SourceLine,
   CASE WHEN CurrencyKey IS NULL THEN N'Unknown currency' ELSE N'Unknown date' END
 FROM #Mapped WHERE CurrencyKey IS NULL OR DateKey IS NULL;
 ;WITH ranked AS (
  SELECT *,ROW_NUMBER() OVER(PARTITION BY CurrencyKey,DateKey ORDER BY SourceFile,SourceLine) AS rn
  FROM #Mapped WHERE CurrencyKey IS NOT NULL AND DateKey IS NOT NULL
 )
 INSERT stg.CurrencyRejects SELECT SourceFile,SourceLine,N'Duplicate currency/date' FROM ranked WHERE rn>1;
 MERGE dbo.FactCurrencyRate WITH (HOLDLOCK) AS d USING (
  SELECT m.* FROM #Mapped m WHERE NOT EXISTS (
    SELECT 1 FROM stg.CurrencyRejects r WHERE r.SourceFile=m.SourceFile AND r.SourceLine=m.SourceLine
  )
 ) AS s ON d.CurrencyKey=s.CurrencyKey AND d.DateKey=s.DateKey
 WHEN MATCHED AND EXISTS(SELECT s.AverageRate,s.EndOfDayRate,s.SourceFile EXCEPT SELECT d.AverageRate,d.EndOfDayRate,d.SourceFile)
 THEN UPDATE SET AverageRate=s.AverageRate,EndOfDayRate=s.EndOfDayRate,SourceFile=s.SourceFile
 WHEN NOT MATCHED THEN INSERT(CurrencyKey,DateKey,AverageRate,EndOfDayRate,SourceFile)
 VALUES(s.CurrencyKey,s.DateKey,s.AverageRate,s.EndOfDayRate,s.SourceFile);
 COMMIT;
END;
GO

