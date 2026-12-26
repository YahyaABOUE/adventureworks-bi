$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$dll=Get-ChildItem "$env:windir/Microsoft.NET/assembly/GAC_MSIL/Microsoft.AnalysisServices.AdomdClient" -Recurse -Filter Microsoft.AnalysisServices.AdomdClient.dll | Select-Object -First 1
[void][Reflection.Assembly]::LoadFrom($dll.FullName)
$c=[Microsoft.AnalysisServices.AdomdClient.AdomdConnection]::new("Data Source=localhost\SSAS2022;Initial Catalog=MiniProjetBIA;Integrated Security=SSPI")
try{
 $c.Open()
 $q=$c.CreateCommand()
 $q.CommandText=Get-Content olap\Products.mdx -Raw
 $data=$q.ExecuteCellSet()
 for($i=0;$i -lt $data.Axes[1].Positions.Count;$i++){
   "$($data.Axes[1].Positions[$i].Members[0].Caption)|$($data.Cells.get_Item(0,[int]$i).Value)|$($data.Cells.get_Item(1,[int]$i).Value)"
 }
}finally{$c.Dispose()}
