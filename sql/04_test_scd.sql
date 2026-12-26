USE sample_dwh;
GO
-- Use after loading the sample. Every mutation is rolled back.
SET XACT_ABORT ON;
BEGIN TRY
 BEGIN TRAN;
 DECLARE @Type1Key nvarchar(15), @Type2Key nvarchar(15), @DeleteKey nvarchar(15), @Original int, @At datetime2(3);
 SELECT @At=DATEADD(second,1,SYSUTCDATETIME());
 ;WITH Ranked AS (
    SELECT CustomerKey, ROW_NUMBER() OVER (ORDER BY CustomerKey) AS rn FROM stg.CustomerSnapshot
 )
 SELECT @Type1Key=MAX(CASE WHEN rn=1 THEN CustomerKey END),
        @Type2Key=MAX(CASE WHEN rn=2 THEN CustomerKey END),
        @DeleteKey=MAX(CASE WHEN rn=3 THEN CustomerKey END)
 FROM Ranked WHERE rn<=3;
 IF @DeleteKey IS NULL THROW 50020,N'Load at least three customers first.',1;
 SELECT @Original=CustomerDwKey FROM dbo.Customers WHERE CustomerKey=@Type1Key AND CurrentFlag=1;
 UPDATE stg.CustomerSnapshot SET EmailAddress=N'test@example.invalid' WHERE CustomerKey=@Type1Key;
 UPDATE stg.CustomerSnapshot SET MaritalStatus=CASE WHEN MaritalStatus=N'M' THEN N'S' ELSE N'M' END
 WHERE CustomerKey=@Type2Key;
 DELETE FROM stg.CustomerSnapshot WHERE CustomerKey=@DeleteKey;
 EXEC dbo.LoadCustomers @At=@At,@FullSnapshot=1;
 IF NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerDwKey=@Original AND EmailAddress=N'test@example.invalid' AND CurrentFlag=1)
   THROW 50021,N'Type 1 update must preserve the warehouse key.',1;
 IF NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerKey=@Type2Key AND ValidTo=@At AND CurrentFlag=0)
    OR NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerKey=@Type2Key AND ValidFrom=@At AND CurrentFlag=1)
   THROW 50022,N'Type 2 update must close and insert a version.',1;
 IF EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerKey=@DeleteKey AND CurrentFlag=1)
    OR NOT EXISTS (SELECT 1 FROM dbo.Customers WHERE CustomerKey=@DeleteKey AND ValidTo=@At AND CurrentFlag=0)
   THROW 50023,N'Deletion must retire, and retain, the dimension version.',1;
 SELECT CustomerKey,CustomerDwKey,CurrentFlag,ValidFrom,ValidTo,MaritalStatus
 FROM dbo.Customers WHERE CustomerKey IN (@Type1Key,@Type2Key,@DeleteKey) ORDER BY CustomerKey,ValidFrom;
 ROLLBACK;
 SELECT N'PASS: Type 1, Type 2, and deletion. Test changes rolled back.' AS Result;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK;
 THROW;
END CATCH;
GO

