param([switch]$Update)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$url='http://localhost:8181/ReportServer'
$svc=New-WebServiceProxy -Uri "$url/ReportService2010.asmx?wsdl" -UseDefaultCredential -Namespace BiaSSRS
$folder='/MiniProjetBIA'
if(!($svc.ListChildren('/',$false) | Where-Object Path -eq $folder)){[void]$svc.CreateFolder('MiniProjetBIA','/',$null)}
$items=$svc.ListChildren($folder,$false)
if($Update -or !($items | Where-Object Name -eq 'Cube')){
 $def=New-Object BiaSSRS.DataSourceDefinition
 $def.Extension='OLEDB-MD'
 $def.ConnectString='Data Source=localhost\SSAS2022;Initial Catalog=MiniProjetBIA'
 $def.CredentialRetrieval='Integrated'
 $def.Enabled=$true
 $def.EnabledSpecified=$true
 [void]$svc.CreateDataSource('Cube',$folder,$Update.IsPresent,$def,$null)
}
if($Update -or !($items | Where-Object Name -eq 'InternetSales')){
 $warnings=$null
 $bytes=[IO.File]::ReadAllBytes("$PSScriptRoot\SSDT\Reporting\InternetSales.rdl")
 [void]$svc.CreateCatalogItem('Report','InternetSales',$folder,$Update.IsPresent,$bytes,$null,[ref]$warnings)
 foreach($w in $warnings){$w.Message}
 $link=New-Object BiaSSRS.DataSourceReference
 $link.Reference="$folder/Cube"
 $source=New-Object BiaSSRS.DataSource
 $source.Name='Cube'
 $source.Item=$link
 $svc.SetItemDataSources("$folder/InternetSales",@($source))
}
$svc.ListChildren($folder,$false) | Select-Object Path,TypeName | Format-Table
$svc.GetItemDataSources("$folder/InternetSales")[0].Item.Reference
$dest="$PSScriptRoot\results\InternetSales.pdf"
Invoke-WebRequest -UseDefaultCredentials -UseBasicParsing -Uri "${url}?/MiniProjetBIA/InternetSales&rs:Command=Render&rs:Format=PDF" -OutFile $dest
if([Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($dest),0,4) -ne '%PDF'){throw 'Invalid PDF response'}
Get-Item $dest | Select-Object Name,Length
