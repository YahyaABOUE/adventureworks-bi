$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
# Isolated tables, derived from the live dimension and staging schema.
$name='test_'+[Guid]::NewGuid().ToString('N').Substring(0,10)
function Invoke-TestQuery([string]$statement){
 sqlcmd -I -S localhost -d sample_dwh -E -b -W -s "|" -Q $statement
 if($LASTEXITCODE){throw 'SQL test assertion failed'}
}
Invoke-TestQuery "CREATE SCHEMA $name"
try {
 Invoke-TestQuery @"
 SET NOCOUNT ON;
 SELECT TOP (6) * INTO $name.CustomerInformation FROM stg.CustomerInformation ORDER BY CustomerAlternateKey;
 SELECT TOP (5) * INTO $name.Customers FROM dbo.Customers WHERE CurrentFlag=1 ORDER BY CustomerKey;
 CREATE UNIQUE INDEX IX_business ON $name.CustomerInformation(CustomerAlternateKey);
 SELECT CustomerKey,CustomerDwKey,ROW_NUMBER() OVER(ORDER BY CustomerKey) rn INTO $name.keys_before FROM $name.Customers;
 UPDATE s SET EmailAddress='test@bia.invalid' FROM $name.CustomerInformation s JOIN $name.keys_before b ON b.CustomerKey=s.CustomerAlternateKey WHERE rn=1;
 UPDATE s SET MaritalStatus=IIF(MaritalStatus='S','M','S') FROM $name.CustomerInformation s JOIN $name.keys_before b ON b.CustomerKey=s.CustomerAlternateKey WHERE rn=2;
 UPDATE s SET EnglishCountryRegionName='Maroc' FROM $name.CustomerInformation s JOIN $name.keys_before b ON b.CustomerKey=s.CustomerAlternateKey WHERE rn=3;
 DELETE FROM $name.CustomerInformation WHERE CustomerAlternateKey IN (SELECT CustomerKey FROM $name.keys_before WHERE rn=4);
"@
 $proc=(Get-Content sql\06_history.sql -Raw -Encoding UTF8).Split([string[]]@("`nGO"),[StringSplitOptions]::None)[1].Replace('dbo.',"$name.").Replace('stg.',"$name.")
 Invoke-TestQuery $proc
 $path="results\$name.dtsx"
 (Get-Content SSDT\Integration\SCD_Customers.dtsx -Raw -Encoding UTF8).Replace('dbo.',"$name.").Replace('stg.',"$name.") | Set-Content $path -Encoding UTF8
 foreach($pass in 1,2) {
 & "$env:ProgramFiles\Microsoft SQL Server\160\DTS\Binn\DTExec.exe" /FILE $path /REPORTING E
 if($LASTEXITCODE){throw 'SSIS execution failed'}
 Invoke-TestQuery @"
 SET NOCOUNT ON;
 SELECT k.rn,d.CustomerKey,d.CustomerDwKey,d.CurrentFlag,d.ValidFrom,d.ValidTo,d.MaritalStatus,d.CountryRegion,IIF(d.EmailAddress='test@bia.invalid',1,0) EmailChanged
 FROM $name.Customers d LEFT JOIN $name.keys_before k ON k.CustomerKey=d.CustomerKey ORDER BY d.CustomerKey,d.ValidFrom;
 IF (SELECT COUNT(*) FROM $name.Customers)<>8 OR (SELECT COUNT(*) FROM $name.Customers WHERE CurrentFlag=1)<>5 THROW 51011,'Counts',1;
 IF NOT EXISTS(SELECT 1 FROM $name.Customers d JOIN $name.keys_before b ON d.CustomerDwKey=b.CustomerDwKey WHERE rn=1 AND EmailAddress='test@bia.invalid' AND CurrentFlag=1) THROW 51012,'Type 1',1;
 IF (SELECT COUNT(*) FROM $name.Customers d JOIN $name.keys_before b ON d.CustomerDwKey=b.CustomerDwKey JOIN $name.Customers n ON n.CustomerKey=d.CustomerKey AND d.ValidTo=n.ValidFrom JOIN $name.CustomerInformation s ON s.CustomerAlternateKey=d.CustomerKey WHERE rn IN(2,3) AND d.CurrentFlag=0 AND n.CurrentFlag=1 AND n.MaritalStatus=s.MaritalStatus AND n.CountryRegion=s.EnglishCountryRegionName)<>2 THROW 51013,'Type 2',1;
 IF NOT EXISTS(SELECT 1 FROM $name.Customers d JOIN $name.keys_before b ON d.CustomerDwKey=b.CustomerDwKey WHERE rn=4 AND CurrentFlag=0 AND ValidTo IS NOT NULL) THROW 51014,'Delete',1;
 IF EXISTS(SELECT CustomerAlternateKey FROM $name.CustomerInformation EXCEPT SELECT CustomerKey FROM $name.Customers WHERE CurrentFlag=1) THROW 51015,'Missing',1;
 IF (SELECT COUNT(DISTINCT ValidTo) FROM $name.Customers WHERE CurrentFlag=0)<>1 THROW 51018,'Inconsistent start time',1;
 SELECT 'PASS $pass : new, unchanged, Type 1, two Type 2, deletion' AS Result;
"@
 }
} finally {
 Invoke-TestQuery "DROP PROCEDURE IF EXISTS $name.ApplyCustomerChangeBIA; DROP TABLE IF EXISTS $name.Customers,$name.keys_before,$name.CustomerInformation; DROP SCHEMA $name;"
 if($path -and (Test-Path -LiteralPath $path)){Remove-Item -LiteralPath $path}
}
