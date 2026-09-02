param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Terms,

    [string]$CatalogPath = "E:\SteamLibrary\steamapps\common\KingdomComeDeliverance2\Mods\entityinspector\asset_index\kcd2_model_catalog.tsv",
    [int]$Limit = 40,
    [switch]$Details,
    [switch]$Xml,
    [switch]$Source,
    [switch]$Exact,
    [switch]$NoLod
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Join-SearchTerms {
    param([string[]]$Values)
    if ($null -eq $Values -or $Values.Count -eq 0) { return "" }
    return (($Values | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join " ").Trim()
}

function Shorten {
    param(
        [string]$Value,
        [int]$Max = 140
    )
    if ([string]::IsNullOrWhiteSpace($Value)) { return "" }
    if ($Value.Length -le $Max) { return $Value }
    return $Value.Substring(0, [Math]::Max(0, $Max - 3)) + "..."
}


function Normalize-PreviewCommand {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return "" }
    return $Value.Trim() -replace '^#\s*', ''
}
function Test-RowMatch {
    param(
        [pscustomobject]$Row,
        [string]$Pattern,
        [bool]$UseExact
    )

    if ([string]::IsNullOrWhiteSpace($Pattern)) { return $true }

    $haystack = @(
        $Row.modelPath,
        $Row.itemModelPath,
        $Row.bestMaterialPath,
        $Row.baseName,
        $Row.folder,
        $Row.exampleSource,
        $Row.itemXmlSnippet
    ) -join "`n"

    if ($UseExact) {
        return $haystack.IndexOf($Pattern, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
    }

    return $haystack -match $Pattern
}

if (-not (Test-Path -LiteralPath $CatalogPath)) {
    throw "Catalog not found: $CatalogPath. Run Tools\Build-AssetPathIndex.ps1 first."
}

$query = Join-SearchTerms $Terms
if ([string]::IsNullOrWhiteSpace($query)) {
    Write-Host "Usage: .\Tools\Search-ModelCatalog.ps1 <term-or-regex> [-Limit 40] [-Details] [-Xml] [-Source] [-Exact] [-NoLod]"
    Write-Host "Example: .\Tools\Search-ModelCatalog.ps1 firewood -Limit 20"
    Write-Host "Example: .\Tools\Search-ModelCatalog.ps1 wooden_scoop -Xml -Source"
    exit 0
}

$pattern = if ($Exact) { $query } else { "(?i)$query" }
$rows = Import-Csv -LiteralPath $CatalogPath -Delimiter "`t"
$results = New-Object System.Collections.Generic.List[object]

foreach ($row in $rows) {
    if ($NoLod -and $row.modelPath -match '(?i)_lod\d+\.(cgf|cga|chr|skin)$') { continue }
    if (Test-RowMatch -Row $row -Pattern $pattern -UseExact:$Exact) {
        $results.Add($row) | Out-Null
        if ($results.Count -ge $Limit) { break }
    }
}

Write-Host "query=$query hitsShown=$($results.Count) limit=$Limit"
if ($results.Count -eq 0) { exit 0 }

$index = 0
foreach ($row in $results) {
    $index += 1
    Write-Host ""
    Write-Host ("[{0}] {1}" -f $index, $row.baseName)
    Write-Host ("    {0}" -f (Shorten (Normalize-PreviewCommand $row.previewCommand) 240))

    if ($Details) {
        Write-Host ("    model={0}" -f (Shorten $row.modelPath 180))
        if (-not [string]::IsNullOrWhiteSpace($row.bestMaterialPath)) {
            Write-Host ("    material={0} ({1})" -f (Shorten $row.bestMaterialPath 160), $row.materialMatch)
        }
        else {
            Write-Host ("    material=<none> ({0})" -f $row.materialMatch)
        }
    }

    if ($Xml) {
        Write-Host ("    itemXml={0}" -f (Shorten $row.itemXmlSnippet 240))
    }

    if ($Source) {
        Write-Host ("    source={0} sourceCount={1}" -f (Shorten $row.exampleSource 170), $row.sourceCount)
    }
}