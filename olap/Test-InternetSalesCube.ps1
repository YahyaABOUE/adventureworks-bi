param([string]$AnalysisServer = 'localhost\SSAS2022', [string]$SqlServer = 'localhost')
$ErrorActionPreference = 'Stop'
$assembly = Get-ChildItem "$env:windir/Microsoft.NET/assembly/GAC_MSIL/Microsoft.AnalysisServices.AdomdClient" -Recurse -Filter Microsoft.AnalysisServices.AdomdClient.dll | Select-Object -First 1
if (!$assembly) { throw 'Microsoft.AnalysisServices.AdomdClient is required.' }
[void][Reflection.Assembly]::LoadFrom($assembly.FullName)

$sql = [System.Data.SqlClient.SqlConnection]::new("Server=$SqlServer;Initial Catalog=AdventureWorksDW2017;Integrated Security=True;Connect Timeout=8")
$ssas = [Microsoft.AnalysisServices.AdomdClient.AdomdConnection]::new("Data Source=$AnalysisServer;Initial Catalog=MiniProjetBIA;Integrated Security=SSPI")
try {
    $sql.Open()
    $sqlCommand = $sql.CreateCommand()
    $sqlCommand.CommandText = Get-Content (Join-Path $PSScriptRoot 'InternetSales_Check.sql') -Raw
    $expected = @{}
    $reader = $sqlCommand.ExecuteReader()
    try {
        while ($reader.Read()) {
            $expected[[string]$reader.GetValue(0)] = @($reader.GetValue(1),$reader.GetValue(2),$reader.GetValue(3))
        }
    } finally { $reader.Dispose(); $sqlCommand.Dispose() }

    $ssas.Open()
    $command = $ssas.CreateCommand()
    $command.CommandText = Get-Content (Join-Path $PSScriptRoot 'InternetSales.mdx') -Raw
    $cells = $command.ExecuteCellSet()
    $observed = @{}
    $results = for ($row = 0; $row -lt $cells.Axes[1].Positions.Count; $row++) {
        $position = $cells.Axes[1].Positions[$row]
        $year = $position.Members[0].Caption
        if (!$expected.ContainsKey($year) -or $observed.ContainsKey($year)) { throw "Unexpected year $year in cube." }
        $observed[$year] = $true
        $values = foreach ($measure in 0..2) {
            $value = $cells.Cells.get_Item([int]$measure, [int]$row).Value
            $sqlValue = $expected[$year][$measure]
            if ($null -eq $value -or [math]::Abs([decimal]$value - [decimal]$sqlValue) -gt 0.0001) {
                $measureName = $cells.Axes[0].Positions[$measure].Members[0].Caption
                $cubeValue = if ($null -eq $value) { 'NULL' } else { $value }
                throw "Mismatch for $year, ${measureName}. SQL=$sqlValue, cube=$cubeValue."
            }
            $value
        }
        [pscustomobject]@{CalendarYear=$year; SalesAmount=$values[0]; OrderQuantity=$values[1]; DiscountAmount=$values[2]}
    }
    if (!$expected.Count -or $expected.Count -ne $observed.Count) { throw 'The SQL and cube year counts differ, or there are no rows.' }
    $output = Join-Path $PSScriptRoot '../results/local_cube.csv'
    $results | Sort-Object CalendarYear | Export-Csv -LiteralPath $output -NoTypeInformation -Encoding UTF8
    $results | Sort-Object CalendarYear | Format-Table -AutoSize
    "PASS: $($observed.Count) years reconciled against SQL."
} finally {
    $ssas.Dispose()
    $sql.Dispose()
}


