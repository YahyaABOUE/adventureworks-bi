param(
    [string]$SqlServer = 'localhost',
    [string]$AnalysisServer = 'localhost\SSAS2022',
    [switch]$Deploy,
    [switch]$ProcessExisting,
    [switch]$RepairQuantity
)
$ErrorActionPreference = 'Stop'
foreach ($name in 'Microsoft.AnalysisServices.Core', 'Microsoft.AnalysisServices') {
    $dll = Get-ChildItem "$env:windir/Microsoft.NET/assembly/GAC_MSIL/$name" -Recurse -Filter "$name.dll" |
        Select-Object -First 1
    if (!$dll) { throw "Missing Analysis Management Objects assembly: $name" }
    [void][Reflection.Assembly]::LoadFrom($dll.FullName)
}

if ($ProcessExisting -or $RepairQuantity) {
    $server = New-Object Microsoft.AnalysisServices.Server
    try {
        $server.Connect($AnalysisServer)
        $existing = $server.Databases.Find('MiniProjetBIA')
        if (!$existing) { throw 'MiniProjetBIA is missing. Run with -Deploy first.' }
        if ($RepairQuantity) {
            $existingView = $existing.DataSourceViews['AdventureWorksDW']
            $sales = $existingView.Schema.Tables['FactInternetSales']
            $sales.ExtendedProperties['QueryDefinition'] = ([string]$sales.ExtendedProperties['QueryDefinition']).Replace('f.OrderQuantity,', 'CAST(f.OrderQuantity AS int) AS OrderQuantity,')
            $sales.Columns['OrderQuantity'].DataType = [int]
            $existingView.Update()
            $existingCube = $existing.Cubes['InternetSalesCube']
            $quantity = $existingCube.MeasureGroups['Internet Sales'].Measures['Order Quantity']
            $quantity.Source.DataType = 'Integer'
            $quantity.DataType = 'Integer'
            $existingCube.Update([Microsoft.AnalysisServices.UpdateOptions]::ExpandFull)
        }
        $existing.Process([Microsoft.AnalysisServices.ProcessType]::ProcessFull)
        "Catalog $($existing.Name) processed on $AnalysisServer"
    } finally { $server.Dispose() }
    return
}

$database = New-Object Microsoft.AnalysisServices.Database
$database.ID = $database.Name = 'MiniProjetBIA'
$source = New-Object Microsoft.AnalysisServices.RelationalDataSource
$source.ID = $source.Name = 'AdventureWorksDW2017'
$source.ConnectionString = "Provider=MSOLEDBSQL;Data Source=$SqlServer;Initial Catalog=AdventureWorksDW2017;Integrated Security=SSPI;TrustServerCertificate=True;"
$source.ImpersonationInfo = New-Object Microsoft.AnalysisServices.ImpersonationInfo
$source.ImpersonationInfo.ImpersonationMode = 'ImpersonateServiceAccount'
[void]$database.DataSources.Add($source)

$view = New-Object Microsoft.AnalysisServices.DataSourceView
$view.ID = $view.Name = 'AdventureWorksDW'
$view.DataSourceID = $source.ID
$view.Schema = New-Object System.Data.DataSet 'AdventureWorksDW'
[void]$database.DataSourceViews.Add($view)

function Add-Table($Name, $Query, $Columns, $PrimaryKey) {
    $table = $view.Schema.Tables.Add($Name)
    $table.ExtendedProperties['FriendlyName'] = $Name
    if ($Query) {
        $table.ExtendedProperties['QueryDefinition'] = $Query
        $table.ExtendedProperties['TableType'] = 'View'
    } else {
        $table.ExtendedProperties['DbSchemaName'] = 'dbo'
        $table.ExtendedProperties['DbTableName'] = $Name
        $table.ExtendedProperties['TableType'] = 'Table'
    }
    foreach ($column in $Columns.GetEnumerator()) {
        [void]$table.Columns.Add($column.Key, [type]$column.Value)
    }
    $table.PrimaryKey = [System.Data.DataColumn[]]@($PrimaryKey | ForEach-Object { $table.Columns[$_] })
}

Add-Table DimDate @"
SELECT DateKey, FullDateAlternateKey, EnglishMonthName, MonthNumberOfYear,
       CalendarQuarter, CalendarYear, CalendarSemester,
       CONCAT(CalendarYear, ' H', CalendarSemester) AS SemesterCaption,
       CONCAT(CalendarYear, ' Q', CalendarQuarter) AS QuarterCaption
FROM dbo.DimDate
"@ ([ordered]@{
    DateKey='int'; FullDateAlternateKey='datetime'; EnglishMonthName='string'
    MonthNumberOfYear='byte'; CalendarQuarter='byte'; CalendarYear='int16'; CalendarSemester='byte'
    SemesterCaption='string'; QuarterCaption='string'
}) DateKey
Add-Table DimGeography $null ([ordered]@{
    GeographyKey='int'; City='string'; StateProvinceName='string'; EnglishCountryRegionName='string'
}) GeographyKey
Add-Table DimCustomer @"
SELECT c.CustomerKey, c.GeographyKey,
       CONCAT(c.FirstName, ' ', c.LastName) AS FullName, c.Gender, c.MaritalStatus,
       g.City, g.StateProvinceName, g.EnglishCountryRegionName
FROM dbo.DimCustomer AS c
JOIN dbo.DimGeography AS g ON c.GeographyKey = g.GeographyKey
"@ ([ordered]@{
    CustomerKey='int'; GeographyKey='int'; FullName='string'; Gender='string'; MaritalStatus='string'
    City='string'; StateProvinceName='string'; EnglishCountryRegionName='string'
}) CustomerKey
Add-Table DimProduct $null ([ordered]@{
    ProductKey='int'; EnglishProductName='string'; Color='string'; Size='string'
}) ProductKey
Add-Table FactInternetSales @"
SELECT f.SalesOrderNumber, f.SalesOrderLineNumber, f.OrderDateKey, f.CustomerKey,
       c.GeographyKey, f.ProductKey, f.SalesAmount, CAST(f.OrderQuantity AS int) AS OrderQuantity, f.DiscountAmount
FROM dbo.FactInternetSales AS f
JOIN dbo.DimCustomer AS c ON c.CustomerKey = f.CustomerKey
"@ ([ordered]@{
    SalesOrderNumber='string'; SalesOrderLineNumber='byte'; OrderDateKey='int'
    CustomerKey='int'; GeographyKey='int'; ProductKey='int'; SalesAmount='decimal'
    OrderQuantity='int'; DiscountAmount='decimal'
}) @('SalesOrderNumber','SalesOrderLineNumber')

function Add-Relation($ParentTable, $ParentColumn, $ChildTable, $ChildColumn) {
    [void]$view.Schema.Relations.Add(
        "${ParentTable}_${ChildTable}", $view.Schema.Tables[$ParentTable].Columns[$ParentColumn],
        $view.Schema.Tables[$ChildTable].Columns[$ChildColumn], $false
    )
}
Add-Relation DimGeography GeographyKey DimCustomer GeographyKey
Add-Relation DimDate DateKey FactInternetSales OrderDateKey
Add-Relation DimCustomer CustomerKey FactInternetSales CustomerKey
Add-Relation DimProduct ProductKey FactInternetSales ProductKey
Add-Relation DimGeography GeographyKey FactInternetSales GeographyKey

function Column($Table, $Name) {
    $type = switch ($view.Schema.Tables[$Table].Columns[$Name].DataType.Name) {
        String { 'WChar' }
        Int16 { 'SmallInt' }
        Int32 { 'Integer' }
        Byte { 'UnsignedTinyInt' }
        Decimal { 'Currency' }
        DateTime { 'Date' }
    }
    $item = [Microsoft.AnalysisServices.DataItem]::new([string]$Table, [string]$Name, [System.Data.OleDb.OleDbType]$type)
    if ($type -eq 'WChar') { $item.DataSize = 100 }
    $item
}
function Add-Dimension($Name) {
    $dimension = $database.Dimensions.Add($Name, $Name)
    $dimension.Source = New-Object Microsoft.AnalysisServices.DataSourceViewBinding $view.ID
    $dimension
}
function Add-Attribute($Dimension, $Table, $Name, $Keys, $Caption, $Type, [switch]$Key) {
    $attribute = $Dimension.Attributes.Add($Name, $Name)
    foreach ($column in $Keys) { [void]$attribute.KeyColumns.Add((Column $Table $column)) }
    if ($Caption) { $attribute.NameColumn = Column $Table $Caption }
    if ($Type) { $attribute.Type = $Type }
    if ($Key) { $attribute.Usage = 'Key' }
    $attribute
}
function Add-Hierarchy($Dimension, $Name, $Levels) {
    $hierarchy = $Dimension.Hierarchies.Add($Name, $Name)
    foreach ($attribute in $Levels) {
        $level = $hierarchy.Levels.Add($attribute, $attribute)
        $level.SourceAttributeID = $attribute
    }
}

$date = Add-Dimension Date
$date.Type = 'Time'
$dateKey = Add-Attribute $date DimDate 'Date Key' DateKey $null $null -Key
$year = Add-Attribute $date DimDate 'Calendar Year' CalendarYear $null Years
$semester = Add-Attribute $date DimDate 'Calendar Semester' @('CalendarYear','CalendarSemester') SemesterCaption HalfYears
$quarter = Add-Attribute $date DimDate 'Calendar Quarter' @('CalendarYear','CalendarQuarter') QuarterCaption Quarters
$month = Add-Attribute $date DimDate 'English Month Name' @('CalendarYear','MonthNumberOfYear') EnglishMonthName Months
$day = Add-Attribute $date DimDate 'Full Date' FullDateAlternateKey $null Date
[void]$dateKey.AttributeRelationships.Add($day.ID)
[void]$day.AttributeRelationships.Add($month.ID)
[void]$month.AttributeRelationships.Add($quarter.ID)
[void]$quarter.AttributeRelationships.Add($semester.ID)
[void]$semester.AttributeRelationships.Add($year.ID)
Add-Hierarchy $date Calendar @($year.ID,$semester.ID,$quarter.ID,$month.ID,$day.ID)

$customer = Add-Dimension Customer
$customerKey = Add-Attribute $customer DimCustomer 'Customer Key' CustomerKey FullName $null -Key
foreach ($entry in ([ordered]@{Gender='Gender'; 'Marital Status'='MaritalStatus'}).GetEnumerator()) {
    $attribute = Add-Attribute $customer DimCustomer $entry.Key $entry.Value $null $null
    [void]$customerKey.AttributeRelationships.Add($attribute.ID)
}
$geography = Add-Dimension Geography
$geographyKey = Add-Attribute $geography DimGeography 'Geography Key' GeographyKey City $null -Key
foreach ($entry in @(@($customer,$customerKey,'DimCustomer'),@($geography,$geographyKey,'DimGeography'))) {
    $dimension, $key, $table = $entry
    $country = Add-Attribute $dimension $table Country EnglishCountryRegionName $null $null
    $state = Add-Attribute $dimension $table 'State Province' @('EnglishCountryRegionName','StateProvinceName') StateProvinceName $null
    $city = Add-Attribute $dimension $table City @('EnglishCountryRegionName','StateProvinceName','City') City $null
    [void]$key.AttributeRelationships.Add($city.ID)
    [void]$city.AttributeRelationships.Add($state.ID)
    [void]$state.AttributeRelationships.Add($country.ID)
    Add-Hierarchy $dimension Location @($country.ID,$state.ID,$city.ID)
}

$product = Add-Dimension Product
$productKey = Add-Attribute $product DimProduct 'Product Key' ProductKey EnglishProductName $null -Key
foreach ($name in 'Color','Size') {
    $attribute = Add-Attribute $product DimProduct $name $name $null $null
    [void]$productKey.AttributeRelationships.Add($attribute.ID)
}
$cube = $database.Cubes.Add('InternetSalesCube', 'InternetSalesCube')
$cube.Source = New-Object Microsoft.AnalysisServices.DataSourceViewBinding $view.ID
$group = $cube.MeasureGroups.Add('Internet Sales', 'Internet Sales')
foreach ($entry in @(
    @($date,$dateKey,'OrderDateKey'), @($customer,$customerKey,'CustomerKey'),
    @($geography,$geographyKey,'GeographyKey'), @($product,$productKey,'ProductKey')
)) {
    $dimension, $key, $foreignKey = $entry
    $cubeDimension = $cube.Dimensions.Add($dimension.ID)
    $mapping = New-Object Microsoft.AnalysisServices.RegularMeasureGroupDimension $cubeDimension.ID
    [void]$group.Dimensions.Add($mapping)
    $granularity = $mapping.Attributes.Add($key.ID)
    $granularity.Type = 'Granularity'
    [void]$granularity.KeyColumns.Add((Column FactInternetSales $foreignKey))
}
foreach ($entry in ([ordered]@{
    'Sales Amount'='SalesAmount'; 'Order Quantity'='OrderQuantity'; 'Discount Amount'='DiscountAmount'
}).GetEnumerator()) {
    $measure = $group.Measures.Add($entry.Key, $entry.Key)
    $measure.AggregateFunction = 'Sum'
    $measure.Source = Column FactInternetSales $entry.Value
    if ($entry.Value -eq 'OrderQuantity') { $measure.DataType = 'Integer' }
    $measure.FormatString = if ($entry.Value -eq 'OrderQuantity') { '#,##0' } else { '#,##0.00' }
}
$partition = $group.Partitions.Add('Sales', 'Sales')
$partition.Source = New-Object Microsoft.AnalysisServices.DsvTableBinding $view.ID, 'FactInternetSales'
$partition.StorageMode = 'Molap'
$mdx = $cube.MdxScripts.Add('MdxScript', 'MdxScript')
[void]$mdx.Commands.Add((New-Object Microsoft.AnalysisServices.Command 'CALCULATE;'))

$path = Join-Path $PSScriptRoot 'LocalCube.xmla'
$settings = New-Object System.Xml.XmlWriterSettings
$settings.Indent = $true
$writer = [Xml.XmlWriter]::Create($path, $settings)
try { (New-Object Microsoft.AnalysisServices.Scripter).ScriptCreate([Microsoft.AnalysisServices.MajorObject[]]@($database), $writer, $false) }
finally { $writer.Dispose() }
"Cube definition written to $path"

if ($Deploy) {
    $server = New-Object Microsoft.AnalysisServices.Server
    try {
        $server.Connect($AnalysisServer)
        if ($server.Databases.Contains($database.ID)) {
            throw "The catalog $($database.ID) already exists. Deploy to a clean instance or remove the existing catalog after backing it up."
        }
        [void]$server.Databases.Add($database)
        $database.Update([Microsoft.AnalysisServices.UpdateOptions]::ExpandFull)
        $database.Process([Microsoft.AnalysisServices.ProcessType]::ProcessFull)
        "Catalog $($database.Name) deployed and processed on $AnalysisServer"
    } finally { $server.Dispose() }
}







