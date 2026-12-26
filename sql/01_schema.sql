SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
USE master;
GO
IF DB_ID(N'sample_dwh') IS NULL CREATE DATABASE sample_dwh;
GO
ALTER DATABASE sample_dwh SET RECOVERY SIMPLE;
GO
USE sample_dwh;
GO
IF SCHEMA_ID(N'stg') IS NULL EXEC(N'CREATE SCHEMA stg AUTHORIZATION dbo');
GO
IF OBJECT_ID(N'dbo.Customers',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.Customers (
  CustomerDwKey int IDENTITY(1,1) NOT NULL PRIMARY KEY,
  CustomerKey nvarchar(15) NOT NULL, FullName nvarchar(120) NOT NULL,
  EmailAddress nvarchar(100), BirthDate date, MaritalStatus nchar(1), Gender nchar(1),
  Education nvarchar(40), Occupation nvarchar(100), City nvarchar(30),
  StateProvince nvarchar(50), CountryRegion nvarchar(50), Age smallint,
  CurrentFlag bit NOT NULL, ValidFrom datetime2(3) NOT NULL, ValidTo datetime2(3),
  CONSTRAINT CK_Customers_Validity CHECK ((CurrentFlag=1 AND ValidTo IS NULL)
    OR (CurrentFlag=0 AND ValidTo IS NOT NULL AND ValidTo>ValidFrom))
 );
END;
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Customers') AND name=N'UX_Customers_Current')
 CREATE UNIQUE INDEX UX_Customers_Current ON dbo.Customers(CustomerKey) WHERE CurrentFlag=1;
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.Customers') AND name=N'UX_Customers_Versions')
 CREATE UNIQUE INDEX UX_Customers_Versions ON dbo.Customers(CustomerKey,ValidFrom);
IF OBJECT_ID(N'dbo.Products',N'U') IS NULL
 CREATE TABLE dbo.Products (
  ProductKey int NOT NULL PRIMARY KEY, ProductName nvarchar(100) NOT NULL,
  Color nvarchar(20), Size nvarchar(10), SubcategoryName nvarchar(50), CategoryName nvarchar(50)
 );
IF OBJECT_ID(N'dbo.Dates',N'U') IS NULL
 CREATE TABLE dbo.Dates (
  DateKey int NOT NULL PRIMARY KEY, FullDate date NOT NULL UNIQUE,
  MonthNumberName nvarchar(20) NOT NULL, CalendarQuarter tinyint NOT NULL,
  CalendarYear smallint NOT NULL, CalendarSemester tinyint NOT NULL
 );
IF OBJECT_ID(N'dbo.InternetSales',N'U') IS NULL
 CREATE TABLE dbo.InternetSales (
  SalesOrderNumber nvarchar(20) NOT NULL, SalesOrderLineNumber tinyint NOT NULL,
  CustomerDwKey int NOT NULL REFERENCES dbo.Customers(CustomerDwKey),
  ProductKey int NOT NULL REFERENCES dbo.Products(ProductKey),
  DateKey int NOT NULL REFERENCES dbo.Dates(DateKey),
  OrderQuantity smallint NOT NULL, SalesAmount money NOT NULL,
  UnitPrice money NOT NULL, DiscountAmount money NOT NULL,
  PRIMARY KEY (SalesOrderNumber, SalesOrderLineNumber)
 );
IF OBJECT_ID(N'dbo.FactCurrencyRate',N'U') IS NULL
 CREATE TABLE dbo.FactCurrencyRate (
  CurrencyKey int NOT NULL, DateKey int NOT NULL,
  AverageRate float NOT NULL, EndOfDayRate float NOT NULL, SourceFile nvarchar(100) NOT NULL,
  PRIMARY KEY (CurrencyKey,DateKey)
 );
IF OBJECT_ID(N'stg.CurrencyRates',N'U') IS NULL
 CREATE TABLE stg.CurrencyRates (
  SourceFile nvarchar(100) NOT NULL, SourceLine int NOT NULL, CurrencyCode nchar(3) NOT NULL,
  CurrencyDate date NOT NULL, AverageRate float NOT NULL, EndOfDayRate float NOT NULL,
  PRIMARY KEY (SourceFile,SourceLine)
 );
IF OBJECT_ID(N'stg.CurrencyRejects',N'U') IS NULL
 CREATE TABLE stg.CurrencyRejects (
  SourceFile nvarchar(100) NOT NULL, SourceLine int NOT NULL, Reason nvarchar(50) NOT NULL,
  PRIMARY KEY (SourceFile,SourceLine)
 );
GO

