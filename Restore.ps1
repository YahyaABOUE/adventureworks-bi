param([string]$BackupDir="$PSScriptRoot\..")
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
foreach($db in 'AdventureWorks2017','AdventureWorksDW2017'){
 $bak=Join-Path $BackupDir "$db.bak"
 if(!(Test-Path $bak)){$bak=Join-Path $BackupDir "reprise\$db.bak"}
 $bak=(Resolve-Path $bak).Path.Replace("'","''")
 $stmt=@"
SET NOCOUNT ON;
IF DB_ID(N'$db') IS NULL BEGIN
 DECLARE @mdf nvarchar(4000)=CONVERT(nvarchar(3800),SERVERPROPERTY('InstanceDefaultDataPath'))+N'$db.mdf',
 @ldf nvarchar(4000)=CONVERT(nvarchar(3800),SERVERPROPERTY('InstanceDefaultLogPath'))+N'$($db)_log.ldf';
 RESTORE DATABASE [$db] FROM DISK=N'$bak' WITH MOVE '$db' TO @mdf, MOVE '$($db)_log' TO @ldf, RECOVERY;
END;
SELECT name,state_desc FROM sys.databases WHERE name=N'$db';
"@
 sqlcmd -S localhost -E -b -W -Q $stmt
 if($LASTEXITCODE){throw "Restore $db"}
}
