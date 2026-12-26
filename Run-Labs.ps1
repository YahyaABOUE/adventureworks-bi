# For a fresh, dedicated lab instance with both sample databases restored.
param([switch]$Publish)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
function Invoke-LabSQL($file) {
 sqlcmd -S localhost -I -E -b -W -s "|" -i "sql\$file.sql" -o "results\$file.txt"
 if($LASTEXITCODE){throw "SQL failed: $file"}
}
sqlcmd -S localhost -E -b -Q "IF DB_ID('sample_dwh') IS NOT NULL THROW 51000,'Existing sample_dwh preserved. Use Validate.ps1 instead.',1;"
if($LASTEXITCODE){throw 'Stopped before loading'}
foreach($f in '01_schema','02_etl','02b_stage','06_history','Lab1_TransactionalSales'){Invoke-LabSQL $f}
foreach($name in 'load_by_SSIS','SCD_Customers'){
 & "$env:ProgramFiles\Microsoft SQL Server\160\DTS\Binn\DTExec.exe" /FILE "SSDT\Integration\$name.dtsx" /REPORTING E
 if($LASTEXITCODE){throw "$name failed"}
}
foreach($f in '00b_currency_batch','03_load_and_checks','04_test_scd'){Invoke-LabSQL $f}
& .\Validate.ps1
& .\Test-History.ps1
Invoke-LabSQL 05_cube_access
& .\olap\Build-InternetSalesCube.ps1 -AnalysisServer 'localhost\SSAS2022' -Deploy
& .\olap\Test-InternetSalesCube.ps1 -AnalysisServer 'localhost\SSAS2022'
& .\Browse.ps1
if($Publish){& .\Publish.ps1}
