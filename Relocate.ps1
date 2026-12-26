# Run once after moving this directory, before opening the solution.
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$folder=(Resolve-Path 'data\Sample Data').Path
foreach($package in Get-ChildItem 'SSDT\Integration\Lab1_*.dtsx'){
 $xml=[IO.File]::ReadAllText($package.FullName)
 $old=([xml]$xml).SelectSingleNode("//*[local-name()='Variable' and @*[local-name()='ObjectName']='InputFolder']/*[local-name()='VariableValue']").InnerText
 if(!$old){throw "Missing InputFolder"}
 $updated=$xml.Replace([Security.SecurityElement]::Escape($old),[Security.SecurityElement]::Escape($folder))
 [void]([xml]$updated)
 [IO.File]::WriteAllText($package.FullName,$updated,[Text.Encoding]::UTF8)
}
"Input folder: $folder"
