/*********************/
/* Creating the staging area's table Customerinformation */
/*********************/

USE sample_dwh;

-- Create a staging table for CustomerInformation (we will use as source to our customers dimension)
-- The staging table will be created in a different schema in the same database sample_dwh

create schema stg AUTHORIZATION dbo;

IF OBJECT_ID('stg.CustomerInformation','U') IS NOT NULL
  DROP TABLE stg.CustomerInformation;
GO


CREATE table stg.CustomerInformation 
(
  [CustomerKey] [int]  NOT NULL,
  [GeographyKey] [int] NULL,
  [CustomerAlternateKey] [nvarchar](15) NOT NULL,
  [Title] [nvarchar](8) NULL,
  [FirstName] [nvarchar](50) NULL,
  [MiddleName] [nvarchar](50) NULL,
  [LastName] [nvarchar](50) NULL,
  [NameStyle] [bit] NULL,
  [BirthDate] [date] NULL,
  [MaritalStatus] [nchar](1) NULL,
  [Suffix] [nvarchar](10) NULL,
  [Gender] [nvarchar](1) NULL,
  [EmailAddress] [nvarchar](50) NULL,
  [YearlyIncome] [money] NULL,
  [TotalChildren] [tinyint] NULL,
  [NumberChildrenAtHome] [tinyint] NULL,
  [EnglishEducation] [nvarchar](40) NULL,
  [SpanishEducation] [nvarchar](40) NULL,
  [FrenchEducation] [nvarchar](40) NULL,
  [EnglishOccupation] [nvarchar](100) NULL,
  [SpanishOccupation] [nvarchar](100) NULL,
  [FrenchOccupation] [nvarchar](100) NULL,
  [HouseOwnerFlag] [nchar](1) NULL,
  [NumberCarsOwned] [tinyint] NULL,
  [AddressLine1] [nvarchar](120) NULL,
  [AddressLine2] [nvarchar](120) NULL,
  [Phone] [nvarchar](20) NULL,
  [DateFirstPurchase] [date] NULL,
  [CommuteDistance] [nvarchar](15) NULL,
 CONSTRAINT [PK_DimCustomer_CustomerKey] PRIMARY KEY ([CustomerKey])) 


-- Load data into our staging table CustomerInformation

INSERT INTO stg.CustomerInformation
SELECT * FROM AdventureWorksDW2017.dbo.DimCustomer
 
ALTER TABLE stg.CustomerInformation
 add
  [City] [nvarchar](30) NULL,
  [StateProvinceName] [nvarchar](50) NULL,
  [EnglishCountryRegionName] [nvarchar](50) NULL

UPDATE stg.CustomerInformation
SET 
 City = g.City, 
 [StateProvinceName] = g.StateProvinceName, 
 [EnglishCountryRegionName] = g.EnglishCountryRegionName
FROM 
 (SELECT GeographyKey, City, StateProvinceName, EnglishCountryRegionName 
FROM AdventureWorksDW2017.dbo.DimGeography)  AS g
WHERE g.GeographyKey = stg.CustomerInformation.GeographyKey

 
ALTER TABLE  stg.CustomerInformation
ADD
[FullName] as [Firstname] + ' ' + [LastName]

select * from stg.CustomerInformation
 


