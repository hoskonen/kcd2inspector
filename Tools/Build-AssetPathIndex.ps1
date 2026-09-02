param(
    [string]$SourceRoot = "F:\Modding\KCD2-PAKS",
    [string]$OutputPath = "E:\SteamLibrary\steamapps\common\KingdomComeDeliverance2\Mods\entityinspector\asset_index\kcd2_asset_paths.tsv",
    [string]$ModelCatalogPath = "E:\SteamLibrary\steamapps\common\KingdomComeDeliverance2\Mods\entityinspector\asset_index\kcd2_model_catalog.tsv",
    [string]$ModelListPath = "E:\SteamLibrary\steamapps\common\KingdomComeDeliverance2\Mods\entityinspector\asset_index\kcd2_model_paths.txt",
    [string]$MaterialListPath = "E:\SteamLibrary\steamapps\common\KingdomComeDeliverance2\Mods\entityinspector\asset_index\kcd2_material_paths.txt",
    [string[]]$TextExtensions = @(".xml", ".lua", ".tbl", ".cfg", ".json"),
    [string[]]$FileExtensions = @(".cgf", ".cga", ".chr", ".skin", ".mtl", ".cgfm"),
    [int]$MaxContextLength = 160
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Convert-ToVirtualPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $text = $Path.Trim()
    $text = $text.Trim('"', "'", ' ', "`t")
    $text = $text -replace '\\', '/'
    $text = $text -replace '^Data/', ''
    return $text
}

function Get-AssetType {
    param([string]$Path, [string]$Attribute)
    $lowerPath = $Path.ToLowerInvariant()
    $lowerAttr = if ($Attribute) { $Attribute.ToLowerInvariant() } else { "" }

    if ($lowerPath -match '\.(cgf|cga|chr|skin)$') { return "model" }
    if ($lowerPath -match '\.mtl$') { return "material" }
    if ($lowerPath -match '\.(dds|tif|tiff|png)$') { return "texture" }
    if ($lowerAttr -in @("prefab", "geometry", "object_model", "model", "filemodel", "filemodelpath", "smodel")) { return "model" }
    if ($lowerAttr -eq "material") { return "material" }
    if ($lowerAttr -match 'texture') { return "texture" }
    if ($lowerPath -match '^(objects|materials|textures)/') { return "asset-ref" }
    return "reference"
}

function Test-AssetValue {
    param([string]$Value, [string]$Attribute)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    $value = Convert-ToVirtualPath $Value
    $lower = $value.ToLowerInvariant()
    $attr = if ($Attribute) { $Attribute.ToLowerInvariant() } else { "" }

    if ($lower -match '\.(cgf|cga|chr|skin|mtl|cgfm|dds|tif|tiff|png)$') { return $true }
    if ($lower -match '^(objects|materials|textures)/') { return $true }
    if ($attr -in @("prefab", "geometry", "object_model", "model", "material", "texture", "filemodel", "filemodelpath", "smodel")) { return $true }
    return $false
}

function Get-RelativeSource {
    param([string]$FullName, [string]$Root)
    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    $fileFull = [System.IO.Path]::GetFullPath($FullName)
    if ($fileFull.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $fileFull.Substring($rootFull.Length).TrimStart('\', '/') -replace '\\', '/'
    }
    return $FullName -replace '\\', '/'
}

function Escape-Tsv {
    param($Value)
    if ($null -eq $Value) { return "" }
    $text = [string]$Value
    $text = $text -replace "`0", ""
    $text = $text -replace "`t", " "
    $text = $text -replace "`r?`n", " "
    $text = $text -replace '[\x00-\x08\x0B\x0C\x0E-\x1F]', ''
    return $text
}

function New-Row {
    param(
        [string]$Kind,
        [string]$AssetType,
        [string]$AssetPath,
        [string]$Source,
        [string]$Attribute,
        [string]$ObjectName,
        [string]$ObjectType,
        [string]$Context
    )
    [pscustomobject]@{
        kind = $Kind
        assetType = $AssetType
        assetPath = $AssetPath
        source = $Source
        attribute = $Attribute
        objectName = $ObjectName
        objectType = $ObjectType
        context = $Context
    }
}

if (-not (Test-Path -LiteralPath $SourceRoot)) {
    throw "SourceRoot not found: $SourceRoot"
}

$rows = New-Object System.Collections.Generic.List[object]
$seen = New-Object 'System.Collections.Generic.HashSet[string]'

$fileExtSet = @{}
foreach ($ext in $FileExtensions) { $fileExtSet[$ext.ToLowerInvariant()] = $true }
$textExtSet = @{}
foreach ($ext in $TextExtensions) { $textExtSet[$ext.ToLowerInvariant()] = $true }

Write-Host "Indexing physical asset files under $SourceRoot"
Get-ChildItem -LiteralPath $SourceRoot -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
    $ext = $_.Extension.ToLowerInvariant()
    if (-not $fileExtSet.ContainsKey($ext)) { return }

    $relative = Get-RelativeSource $_.FullName $SourceRoot
    $assetPath = Convert-ToVirtualPath $relative
    $assetType = Get-AssetType $assetPath $null
    $key = "file`t$assetPath`t$relative"
    if ($seen.Add($key)) {
        $rows.Add((New-Row "file" $assetType $assetPath $relative "" "" "" "physical-file")) | Out-Null
    }
}

$attributeRegex = [regex]'(?i)([A-Za-z_][A-Za-z0-9_:-]*)\s*=\s*"([^"]+)"'
$objectNameRegex = [regex]'(?i)\bName\s*=\s*"([^"]+)"'
$objectTypeRegex = [regex]'(?i)\bType\s*=\s*"([^"]+)"'
$freePathRegex = [regex]'(?i)(?:Data/)?(?:Objects|Materials|Textures)/[^\s"''<>]+(?:\.cgf|\.cga|\.chr|\.skin|\.mtl|\.cgfm|\.dds|\.tif|\.tiff|\.png)?'

Write-Host "Indexing asset references in text files under $SourceRoot"
Get-ChildItem -LiteralPath $SourceRoot -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
    $ext = $_.Extension.ToLowerInvariant()
    if (-not $textExtSet.ContainsKey($ext)) { return }

    $source = Get-RelativeSource $_.FullName $SourceRoot
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadLines($_.FullName)) {
        $lineNo += 1
        if ($line -notmatch '(?i)(\.cgf|\.cga|\.chr|\.skin|\.mtl|\.cgfm|\.dds|\.tif|objects/|objects\\|materials/|textures/)') { continue }

        $objectName = ""
        $objectType = ""
        $nameMatch = $objectNameRegex.Match($line)
        if ($nameMatch.Success) { $objectName = $nameMatch.Groups[1].Value }
        $typeMatch = $objectTypeRegex.Match($line)
        if ($typeMatch.Success) { $objectType = $typeMatch.Groups[1].Value }

        $context = $line.Trim()
        if ($context.Length -gt $MaxContextLength) { $context = $context.Substring(0, $MaxContextLength) }

        foreach ($match in $attributeRegex.Matches($line)) {
            $attribute = $match.Groups[1].Value
            $value = $match.Groups[2].Value
            if (-not (Test-AssetValue $value $attribute)) { continue }
            $assetPath = Convert-ToVirtualPath $value
            $assetType = Get-AssetType $assetPath $attribute
            $sourceAtLine = "${source}:$lineNo"
            $key = "attr`t$assetPath`t$sourceAtLine`t$attribute`t$objectName`t$objectType"
            if ($seen.Add($key)) {
                $rows.Add((New-Row "attribute-ref" $assetType $assetPath $sourceAtLine $attribute $objectName $objectType $context)) | Out-Null
            }
        }

        foreach ($match in $freePathRegex.Matches($line)) {
            $assetPath = Convert-ToVirtualPath $match.Value
            if ([string]::IsNullOrWhiteSpace($assetPath)) { continue }
            $assetType = Get-AssetType $assetPath ""
            $sourceAtLine = "${source}:$lineNo"
            $key = "free`t$assetPath`t$sourceAtLine`t$objectName`t$objectType"
            if ($seen.Add($key)) {
                $rows.Add((New-Row "free-ref" $assetType $assetPath $sourceAtLine "" $objectName $objectType $context)) | Out-Null
            }
        }
    }
}

$rows = $rows | Sort-Object assetType, assetPath, kind, source, attribute
$outputDir = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outputDir)) {
    New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
}

$header = "kind`tassetType`tassetPath`tsource`tattribute`tobjectName`tobjectType`tcontext"
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add($header) | Out-Null
foreach ($row in $rows) {
    $columns = @(
        (Escape-Tsv $row.kind),
        (Escape-Tsv $row.assetType),
        (Escape-Tsv $row.assetPath),
        (Escape-Tsv $row.source),
        (Escape-Tsv $row.attribute),
        (Escape-Tsv $row.objectName),
        (Escape-Tsv $row.objectType),
        (Escape-Tsv $row.context)
    )
    $lines.Add(($columns -join "`t")) | Out-Null
}
[System.IO.File]::WriteAllLines($OutputPath, $lines, [System.Text.Encoding]::UTF8)

Write-Host "Wrote $($rows.Count) rows to $OutputPath"
function Remove-ObjectsPrefix {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    return ($Path -replace '\\', '/') -replace '^(?i)objects/', ''
}

function Normalize-LookupPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    return (($Path -replace '\\', '/').Trim()).ToLowerInvariant()
}

function Get-DirectoryPath {
    param([string]$Path)
    $text = $Path -replace '\\', '/'
    $idx = $text.LastIndexOf('/')
    if ($idx -lt 0) { return "" }
    return $text.Substring(0, $idx)
}

function Get-BaseNameNoLod {
    param([string]$Path)
    $leaf = [System.IO.Path]::GetFileNameWithoutExtension(($Path -replace '\\', '/'))
    return $leaf -replace '(_lod\d+)$', ''
}

function Quote-CommandArg {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return "" }
    if ($Value -match '\s') { return '"' + ($Value -replace '"', '\"') + '"' }
    return $Value
}

function Build-ModelCatalog {
    param(
        [object[]]$Rows,
        [string]$CatalogPath,
        [string]$ModelsPath,
        [string]$MaterialsPath
    )

    $modelPaths = $Rows |
        Where-Object { $_.assetType -eq 'model' -and $_.assetPath -match '(?i)\.(cgf|cga|chr|skin)$' } |
        Select-Object -ExpandProperty assetPath -Unique |
        Sort-Object
    $materialPaths = $Rows |
        Where-Object { $_.assetType -eq 'material' -and $_.assetPath -match '(?i)\.mtl$' } |
        Select-Object -ExpandProperty assetPath -Unique |
        Sort-Object

    [System.IO.File]::WriteAllLines($ModelsPath, [string[]]$modelPaths, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllLines($MaterialsPath, [string[]]$materialPaths, [System.Text.Encoding]::UTF8)

    $materialsByFull = @{}
    $materialsByFolderBase = @{}
    foreach ($material in $materialPaths) {
        $normalized = Normalize-LookupPath $material
        $materialsByFull[$normalized] = $material
        $folder = Normalize-LookupPath (Get-DirectoryPath $material)
        $base = (Get-BaseNameNoLod $material).ToLowerInvariant()
        $materialsByFolderBase["$folder`t$base"] = $material
    }

    $cgfmSet = @{}
    foreach ($row in $Rows) {
        if ($row.assetPath -match '(?i)\.cgfm$') {
            $cgfmSet[(Normalize-LookupPath ($row.assetPath -replace '(?i)\.cgfm$', ''))] = $true
        }
    }

    $sourceByModel = @{}
    foreach ($row in $Rows) {
        if ($row.assetType -eq 'model' -and $row.assetPath -match '(?i)\.(cgf|cga|chr|skin)$') {
            $key = Normalize-LookupPath $row.assetPath
            if (-not $sourceByModel.ContainsKey($key)) {
                $sourceByModel[$key] = New-Object System.Collections.Generic.List[object]
            }
            $sourceByModel[$key].Add($row) | Out-Null
        }
    }

    $catalogLines = New-Object System.Collections.Generic.List[string]
    $catalogLines.Add("modelPath`titemModelPath`tbestMaterialPath`tmaterialMatch`thasCgfm`tbaseName`tfolder`tsourceCount`texampleSource`tpreviewCommand`titemXmlSnippet") | Out-Null

    foreach ($model in $modelPaths) {
        $folder = Get-DirectoryPath $model
        $base = Get-BaseNameNoLod $model
        $folderKey = Normalize-LookupPath $folder
        $baseKey = $base.ToLowerInvariant()
        $sameFolderSameBase = "$folderKey`t$baseKey"
        $bestMaterial = ""
        $materialMatch = "none"

        if ($materialsByFolderBase.ContainsKey($sameFolderSameBase)) {
            $bestMaterial = $materialsByFolderBase[$sameFolderSameBase]
            $materialMatch = "same-folder-same-name"
        }
        elseif ($base -match '(.+?)_[a-z]$') {
            $shortBase = $Matches[1].ToLowerInvariant()
            $shortKey = "$folderKey`t$shortBase"
            if ($materialsByFolderBase.ContainsKey($shortKey)) {
                $bestMaterial = $materialsByFolderBase[$shortKey]
                $materialMatch = "same-folder-short-base"
            }
        }

        $modelNoExt = Normalize-LookupPath ($model -replace '(?i)\.(cgf|cga|chr|skin)$', '')
        $hasCgfm = $cgfmSet.ContainsKey($modelNoExt)
        $modelKey = Normalize-LookupPath $model
        $sources = if ($sourceByModel.ContainsKey($modelKey)) { $sourceByModel[$modelKey] } else { @() }
        $exampleSource = ""
        if ($sources.Count -gt 0) { $exampleSource = $sources[0].source }

        $itemModelPath = Remove-ObjectsPrefix $model
        $previewCommand = "ki_preview_model " + (Quote-CommandArg $model)
        if (-not [string]::IsNullOrWhiteSpace($bestMaterial)) {
            $previewCommand += " " + (Quote-CommandArg $bestMaterial)
        }

        $itemXmlSnippet = 'Model="' + $itemModelPath + '"'
        if (-not [string]::IsNullOrWhiteSpace($bestMaterial)) {
            $itemXmlSnippet += ' Material="' + $bestMaterial + '"'
        }

        $catalogLines.Add((@(
            (Escape-Tsv $model),
            (Escape-Tsv $itemModelPath),
            (Escape-Tsv $bestMaterial),
            (Escape-Tsv $materialMatch),
            (Escape-Tsv $hasCgfm),
            (Escape-Tsv $base),
            (Escape-Tsv $folder),
            (Escape-Tsv $sources.Count),
            (Escape-Tsv $exampleSource),
            (Escape-Tsv $previewCommand),
            (Escape-Tsv $itemXmlSnippet)
        ) -join "`t")) | Out-Null
    }

    [System.IO.File]::WriteAllLines($CatalogPath, $catalogLines, [System.Text.Encoding]::UTF8)
    Write-Host "Wrote $($modelPaths.Count) model paths to $ModelsPath"
    Write-Host "Wrote $($materialPaths.Count) material paths to $MaterialsPath"
    Write-Host "Wrote $($modelPaths.Count) catalog rows to $CatalogPath"
}

Build-ModelCatalog -Rows $rows -CatalogPath $ModelCatalogPath -ModelsPath $ModelListPath -MaterialsPath $MaterialListPath
