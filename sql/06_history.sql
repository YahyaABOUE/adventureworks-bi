USE sample_dwh;
GO
CREATE OR ALTER PROCEDURE dbo.ApplyCustomerChangeBIA @CustomerKey nvarchar(15), @Action int, @PackageStart datetime
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 BEGIN TRAN;
 DECLARE @t datetime2(3)=CONVERT(datetime2(3),(@PackageStart AT TIME ZONE 'Morocco Standard Time') AT TIME ZONE 'UTC');
 IF @Action=5
 BEGIN
   IF NOT EXISTS(SELECT 1 FROM stg.CustomerInformation) THROW 51001,'Empty snapshot',1;
   UPDATE dbo.Customers SET ValidTo=@t,CurrentFlag=0 WHERE CustomerKey=@CustomerKey AND CurrentFlag=1
   AND NOT EXISTS(SELECT 1 FROM stg.CustomerInformation WHERE CustomerAlternateKey=@CustomerKey);
 END
 ELSE
 BEGIN
   IF (SELECT COUNT(*) FROM stg.CustomerInformation WHERE CustomerAlternateKey=@CustomerKey)<>1 THROW 51002,'Invalid business key',1;
   IF @Action=2
    UPDATE d SET FullName=s.FullName, EmailAddress=s.EmailAddress, Education=s.EnglishEducation, Occupation=s.EnglishOccupation, City=s.City, StateProvince=s.StateProvinceName
    FROM dbo.Customers d JOIN stg.CustomerInformation s ON d.CustomerKey=s.CustomerAlternateKey
    WHERE d.CustomerKey=@CustomerKey AND d.CurrentFlag=1;
   IF @Action=3
    UPDATE dbo.Customers SET ValidTo=@t,CurrentFlag=0 WHERE CustomerKey=@CustomerKey AND CurrentFlag=1;
   IF @Action IN (1,3)
    INSERT dbo.Customers(CustomerKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,Education,Occupation,City,StateProvince,CountryRegion,Age,CurrentFlag,ValidFrom)
    SELECT CustomerAlternateKey,FullName,EmailAddress,BirthDate,MaritalStatus,Gender,EnglishEducation,EnglishOccupation,City,StateProvinceName,EnglishCountryRegionName,
      DATEDIFF(year,BirthDate,@t)-CASE WHEN DATEADD(year,DATEDIFF(year,BirthDate,@t),BirthDate)>@t THEN 1 ELSE 0 END,1,@t
    FROM stg.CustomerInformation WHERE CustomerAlternateKey=@CustomerKey;
 END
 COMMIT;
END;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('stg.CustomerInformation') AND name='IX_business')
 CREATE UNIQUE INDEX IX_business ON stg.CustomerInformation(CustomerAlternateKey);
GO
