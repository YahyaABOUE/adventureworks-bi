param([switch]$FreshTest)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$dtexec="$env:ProgramFiles\Microsoft SQL Server\160\DTS\Binn\DTExec.exe"
function Invoke-SqlLab([string]$statement){
 sqlcmd -S localhost -E -b -I -W -s "|" -Q $statement
 if($LASTEXITCODE){throw 'SQL verification failed'}
}
function Invoke-Flow([string]$filename,[string]$db='sample_dwh'){
 $file=(Resolve-Path "SSDT\Integration\$filename.dtsx").Path
 $x=[IO.File]::ReadAllText($file)
 $folder=(Resolve-Path 'data\Sample Data').Path
 if($filename -match 'Currency'){
   $old=([xml]$x).SelectSingleNode("//*[local-name()='Variable' and @*[local-name()='ObjectName']='InputFolder']/*[local-name()='VariableValue']").InnerText
   $x=$x.Replace([Security.SecurityElement]::Escape($old),[Security.SecurityElement]::Escape($folder))
 }
 $x=$x.Replace('Initial Catalog=sample_dwh;', "Initial Catalog=$db;")
 $tmp=Join-Path $env:TEMP (([guid]::NewGuid().ToString())+'.dtsx')
 try{
   [IO.File]::WriteAllText($tmp,$x,[Text.Encoding]::UTF8)
   $log=& $dtexec /FILE $tmp /REPORTING E
   if($LASTEXITCODE){$log;throw "$filename failed"}
   "$filename  DTSER_SUCCESS (0)"
 }finally{if(Test-Path $tmp){Remove-Item -LiteralPath $tmp}}
}
foreach($f in 'Lab1_LoadCurrencySingle','Lab1_LoadCurrencySingle','Lab1_LoadCurrencyBatch'){
 Invoke-Flow $f
 Invoke-SqlLab "USE AdventureWorksDW2017; SET NOCOUNT ON; SELECT COUNT(*) AS Loaded,SUM(IIF(d.CurrencyAlternateKey='VEB',1,0)) AS VEB FROM dbo.NewFactCurrencyRate f JOIN dbo.DimCurrency d ON d.CurrencyKey=f.CurrencyKey"
}
if($FreshTest){
 $db='BIA_Validation_'+[guid]::NewGuid().ToString('N').Substring(0,10)
 Invoke-SqlLab "CREATE DATABASE [$db]"
 try{
  foreach($f in '01_schema','02_etl'){
    $txt=[IO.File]::ReadAllText((Resolve-Path "sql\$f.sql").Path).Replace('sample_dwh',$db)
    foreach($batch in ($txt -split '(?im)^\s*GO\s*$')){
     if($batch.Trim()){sqlcmd -I -b -S localhost -d $db -E -Q $batch; if($LASTEXITCODE){throw "Schema setup failed"}}
    }
  }
  foreach($run in 1,2){
   Invoke-Flow 'load_by_SSIS' $db
   Invoke-SqlLab "USE [$db]; SET NOCOUNT ON; SELECT (SELECT COUNT(*) FROM Customers) Customers,(SELECT COUNT(*) FROM Products) Products,(SELECT COUNT(*) FROM Dates) Dates,COUNT(*) Sales,SUM(SalesAmount) Revenue FROM InternetSales; IF (SELECT COUNT(*) FROM InternetSales)<>60398 THROW 51000,'Sales mismatch',1;"
  }
 } finally {if($db -match '^BIA_Validation_[a-f0-9]{10}$'){Invoke-SqlLab "DROP DATABASE [$db]"}}
}
sqlcmd -S localhost -E -I -b -W -s "|" -i sql\07_check.sql
if($LASTEXITCODE){throw 'Audit failed'}
