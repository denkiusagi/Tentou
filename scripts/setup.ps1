# Creates (or updates) the "Tentou" note type in Anki via AnkiConnect.
# Requires: Anki running with the AnkiConnect add-on enabled.

param(
    [string]$AnkiConnectUrl = 'http://127.0.0.1:8765',
    [string]$AnkiConnectApiKey = '',
    [string]$ModelName = 'Tentou'
)

$ErrorActionPreference = 'Stop'

$ankiConnectUrl = $AnkiConnectUrl
$modelName = $ModelName
$templateName = 'Mining Card'

$fields = @(
    'Word',
    'WordReading',
    'WordPitch',
    'Sentence',
    'Definition',
    'AudioDict',
    'AudioSource',
    'Picture',
    'Frequency',
    'Source',
    'Notes'
)

$front = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\front.html')
$back  = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\back.html')
$css   = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\style.css')
$kanjiHover = Join-Path $PSScriptRoot '..\_miningKanjiHover.js'
$kanjiData = Join-Path $PSScriptRoot '..\_kanjiData.js'
$mediaFiles = @(
    @{ Path = $kanjiHover; Name = '_miningKanjiHover.js' },
    @{ Path = $kanjiData; Name = '_kanjiData.js' }
)
$fontDirectory = Join-Path $PSScriptRoot '..\fonts'
$fontFiles = @(
    '_NotoSansJP-VF.ttf',
    '_NotoSerifJP-VF.ttf',
    '_KanjiStrokeOrders_v4.005.ttf'
)

function Invoke-AnkiConnect {
    param(
        [hashtable]$Payload,
        [string]$WhatFor
    )
    if ($AnkiConnectApiKey) {
        $Payload.key = $AnkiConnectApiKey
    }
    $json = $Payload | ConvertTo-Json -Depth 8
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $response = Invoke-RestMethod -Uri $ankiConnectUrl -Method Post `
        -ContentType 'application/json; charset=utf-8' -Body $bytes
    if ($response.error) {
        throw "AnkiConnect error ($WhatFor): $($response.error)"
    }
    return $response.result
}

# ping AnkiConnect
$modelNames = Invoke-AnkiConnect -Payload @{ action = 'modelNames'; version = 6 } -WhatFor 'modelNames'

if ($modelNames -contains $modelName) {
    Write-Host "Note type '$modelName' already exists - ensuring fields, then updating styling + templates."

    $existingFields = Invoke-AnkiConnect -Payload @{
        action = 'modelFieldNames'
        version = 6
        params = @{ modelName = $modelName }
    } -WhatFor 'modelFieldNames'

    foreach ($field in $fields) {
        if ($existingFields -notcontains $field) {
            Invoke-AnkiConnect -Payload @{
                action = 'modelFieldAdd'
                version = 6
                params = @{ modelName = $modelName; fieldName = $field }
            } -WhatFor "modelFieldAdd ($field)"
            Write-Host "Added missing field: $field"
        }
    }

    Invoke-AnkiConnect -Payload @{
        action = 'updateModelStyling'
        version = 6
        params = @{ model = @{ name = $modelName; css = $css } }
    } -WhatFor 'updateModelStyling'

    Invoke-AnkiConnect -Payload @{
        action = 'updateModelTemplates'
        version = 6
        params = @{ model = @{
            name = $modelName
            templates = @{
                $templateName = @{ Front = $front; Back = $back }
            }
        } }
    } -WhatFor 'updateModelTemplates'

    Write-Host "Updated '$modelName'."
}
else {
    Write-Host "Creating note type '$modelName'..."

    $result = Invoke-AnkiConnect -Payload @{
        action = 'createModel'
        version = 6
        params = @{
            modelName = $modelName
            inOrderFields = $fields
            css = $css
            isCloze = $false
            cardTemplates = @(@{
                Name = $templateName
                Front = $front
                Back = $back
            })
        }
    } -WhatFor 'createModel'

    Write-Host "Created note type: $($result.name) (id $($result.id))."
}

# store the kanji hover script + dataset so the back template can load them
foreach ($mediaFile in $mediaFiles) {
    if (-not (Test-Path -LiteralPath $mediaFile.Path -PathType Leaf)) {
        throw "Required media file not found: $($mediaFile.Path)"
    }

    $bytes = [System.IO.File]::ReadAllBytes($mediaFile.Path)
    $b64 = [System.Convert]::ToBase64String($bytes)
    $null = Invoke-AnkiConnect -Payload @{
        action = 'storeMediaFile'
        version = 6
        params = @{ filename = $mediaFile.Name; data = $b64 }
    } -WhatFor "storeMediaFile ($($mediaFile.Name))"
    Write-Host "Stored media file: $($mediaFile.Name)"
}

# store the local fonts in collection.media so Anki can load them offline
foreach ($fontFile in $fontFiles) {
    $fontPath = Join-Path $fontDirectory $fontFile
    if (-not (Test-Path -LiteralPath $fontPath -PathType Leaf)) {
        throw "Required font file not found: $fontPath"
    }

    $existingMedia = Invoke-AnkiConnect -Payload @{
        action = 'getMediaFilesNames'
        version = 6
        params = @{ pattern = $fontFile }
    } -WhatFor "getMediaFilesNames ($fontFile)"
    if ($existingMedia -contains $fontFile) {
        Write-Host "Font already stored in Anki media: $fontFile"
        continue
    }

    $bytes = [System.IO.File]::ReadAllBytes($fontPath)
    $b64 = [System.Convert]::ToBase64String($bytes)
    $null = Invoke-AnkiConnect -Payload @{
        action = 'storeMediaFile'
        version = 6
        params = @{ filename = $fontFile; data = $b64 }
    } -WhatFor "storeMediaFile ($fontFile)"
    Write-Host "Stored font media file: $fontFile"
}

Write-Host 'Done.'
