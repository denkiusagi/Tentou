# Copies Kaishi 1.5k notes into a new Tentou deck while leaving the source
# notes/cards untouched. Scheduler state is copied to the new cards; revlog
# entries remain attached to the original cards.
#
# Examples:
#   .\convert-kaishi.ps1 -Mode DryRun
#   .\convert-kaishi.ps1 -SourceDeck "Kaishi 1.5k" -Mode DryRun
#   .\convert-kaishi.ps1 -Mode Canary
#   .\convert-kaishi.ps1 -Mode Full
#   .\convert-kaishi.ps1 -Mode Verify
#   .\convert-kaishi.ps1 -Mode Rollback -TargetDeck "My Kaishi - Tentou"
#
# If -SourceDeck is omitted, the script searches for notes using -SourceModel
# and auto-detects the deck when they all live in one deck. If -TargetDeck is
# omitted, it defaults to "<SourceDeck> - Tentou".

[CmdletBinding()]
param(
[ValidateSet('DryRun', 'Canary', 'Full', 'Verify', 'Rollback')]
    [string]$Mode = 'DryRun',
    [string]$SourceDeck = '',
    [string]$SourceModel = 'Kaishi 1.5k',
    [string]$TargetDeck = '',
    [string]$TargetModel = 'Tentou',
    [string]$SourceLabel = '',
    [string]$BackupDirectory = (Join-Path $PSScriptRoot '..\backups'),
    [int]$BatchSize = 50,
    [long[]]$ExcludeNoteIds = @(),
    [long[]]$CanaryNoteIds = @(),
    [int]$CanaryCount = 4,
    [string]$AnkiConnectUrl = 'http://127.0.0.1:8765',
    [string]$AnkiConnectApiKey = ''
)

$ErrorActionPreference = 'Stop'
$ankiConnectUrl = $AnkiConnectUrl
$copyTag = 'kaishi_full_copy'

function Invoke-AnkiConnect {
    param(
        [string]$Action,
        [hashtable]$Params = @{}
    )

    $payload = @{ action = $Action; version = 6; params = $Params }
    if ($AnkiConnectApiKey) {
        $payload.key = $AnkiConnectApiKey
    }
    $json = ConvertTo-Json -InputObject $payload -Depth 50 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $response = Invoke-RestMethod -Uri $ankiConnectUrl -Method Post `
        -ContentType 'application/json; charset=utf-8' -Body $bytes -TimeoutSec 120
    if ($response.error) {
        throw "AnkiConnect error ($Action): $($response.error)"
    }
    return $response.result
}

function Get-NotesInfo {
    param([long[]]$NoteIds)

    $items = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $NoteIds.Count; $i += 200) {
        $end = [Math]::Min($i + 199, $NoteIds.Count - 1)
        $batch = @($NoteIds[$i..$end])
        foreach ($item in @(Invoke-AnkiConnect 'notesInfo' @{ notes = $batch })) {
            if ($null -ne $item) { $items.Add($item) }
        }
    }
    return $items.ToArray()
}

function Get-CardsInfo {
    param([long[]]$CardIds)

    $items = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $CardIds.Count; $i += 200) {
        $end = [Math]::Min($i + 199, $CardIds.Count - 1)
        $batch = @($CardIds[$i..$end])
        foreach ($item in @(Invoke-AnkiConnect 'cardsInfo' @{ cards = $batch })) {
            if ($null -ne $item) { $items.Add($item) }
        }
    }
    return $items.ToArray()
}

function Convert-KatakanaToHiragana {
    param([string]$Value)

    $builder = [System.Text.StringBuilder]::new()
    foreach ($character in $Value.ToCharArray()) {
        $code = [int][char]$character
        if ($code -ge 0x30A1 -and $code -le 0x30F6) {
            [void]$builder.Append([char]($code - 0x60))
        } else {
            [void]$builder.Append($character)
        }
    }
    return $builder.ToString()
}

function Get-KanaCharacters {
    param([string]$Value)

    $result = [System.Collections.Generic.List[string]]::new()
    foreach ($match in [regex]::Matches($Value, '[\u3041-\u3096\u30A1-\u30FAー]')) {
        $result.Add($match.Value)
    }
    return $result.ToArray()
}

function Get-PitchReadingAndPosition {
    param(
        [string]$PitchHtml,
        [string]$FallbackReading
    )

    if (-not $PitchHtml.Trim()) {
        return [pscustomobject]@{ WordPitch = ''; Position = $null; Reading = '' }
    }

    # Kaishi's AJT graph separates alternate accent patterns with the middle dot.
    # Use the first variant for Tentou's graph; the complete original markup is
    # also retained in the Notes field below.
    $separator = $PitchHtml.IndexOf('・')
    $firstVariant = if ($separator -ge 0) { $PitchHtml.Substring(0, $separator) } else { $PitchHtml }
    $visible = [System.Net.WebUtility]::HtmlDecode([regex]::Replace($firstVariant, '<[^>]*>', ''))

    $bracketPosition = [regex]::Match($visible, '\[(\d+)\]')
    if ($bracketPosition.Success) {
        $position = [int]$bracketPosition.Groups[1].Value
    } else {
        $drop = [regex]::Match($firstVariant, 'border-right-style\s*:\s*solid', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($drop.Success) {
            $prefix = $firstVariant.Substring(0, $drop.Index)
            $prefixText = [System.Net.WebUtility]::HtmlDecode([regex]::Replace($prefix, '<[^>]*>', ''))
            $moras = 0
            foreach ($character in (Get-KanaCharacters $prefixText)) {
                if ($character -notmatch '[ャュョゃゅょ]') { $moras++ }
            }
            $position = $moras
        } else {
            $position = 0
        }
    }

    $readingParts = Get-KanaCharacters $visible
    $reading = Convert-KatakanaToHiragana ($readingParts -join '')
    if (-not $reading) {
        $plainFallback = [regex]::Replace($FallbackReading, '\[[^\]]*\]', '')
        $reading = (($plainFallback -split '[・、/／\s]', 2)[0]).Trim()
    }

    if ($reading) {
        $readingMoras = 0
        foreach ($character in (Get-KanaCharacters $reading)) {
            if ($character -notmatch '[ャュョゃゅょ]') { $readingMoras++ }
        }
        if ($position -gt $readingMoras) {
            throw "Pitch position $position exceeds reading length for '$FallbackReading' (first pitch variant '$visible')."
        }
        $wordPitch = '{0}[{1}]' -f $reading, $position
    } else {
        $wordPitch = '[{0}]' -f $position
    }

    return [pscustomobject]@{
        WordPitch = $wordPitch
        Position = $position
        Reading = $reading
    }
}

function New-KaishiNotesField {
    param($Fields)

    $sections = [System.Collections.Generic.List[string]]::new()
    $sentenceMeaning = [string]$Fields.'Sentence Meaning'.value
    $kaishiNotes = [string]$Fields.Notes.value
    $pitchNotes = [string]$Fields.'Pitch Accent Notes'.value
    $pitchOriginal = [string]$Fields.'Pitch Accent'.value

    if ($sentenceMeaning.Trim()) {
        $sections.Add('<div class="kaishi-extra-section"><strong>Sentence meaning:</strong><br>' + $sentenceMeaning + '</div>')
    }
    if ($kaishiNotes.Trim()) {
        $sections.Add('<div class="kaishi-extra-section"><strong>Kaishi note:</strong><br>' + $kaishiNotes + '</div>')
    }
    if ($pitchNotes.Trim()) {
        $sections.Add('<div class="kaishi-extra-section"><strong>Pitch-accent notes:</strong><br>' + $pitchNotes + '</div>')
    }
    if ($pitchOriginal.Trim()) {
        $sections.Add('<details class="kaishi-original-pitch"><summary>Original Kaishi pitch graph</summary><div class="kaishi-pitch-original-graph">' + $pitchOriginal + '</div></details>')
    }

    return ($sections -join "`n")
}

function New-ConversionRecord {
    param($SourceNote)

    $sourceFields = $SourceNote.fields
    $word = [string]$sourceFields.Word.value
    $wordReading = [string]$sourceFields.'Word Furigana'.value
    if (-not $wordReading.Trim()) { $wordReading = [string]$sourceFields.'Word Reading'.value }
    if (-not $wordReading.Trim()) { $wordReading = $word }

    $sentence = [string]$sourceFields.'Sentence Furigana'.value
    if (-not $sentence.Trim()) { $sentence = [string]$sourceFields.Sentence.value }

    $pitch = Get-PitchReadingAndPosition `
        -PitchHtml ([string]$sourceFields.'Pitch Accent'.value) `
        -FallbackReading ([string]$sourceFields.'Word Reading'.value)
    $sourceId = [long]$SourceNote.noteId

    $targetFields = @{
        Word        = $word
        WordReading = $wordReading
        WordPitch   = $pitch.WordPitch
        Sentence    = $sentence
        Definition  = [string]$sourceFields.'Word Meaning'.value
        AudioDict   = [string]$sourceFields.'Word Audio'.value
        AudioSource = [string]$sourceFields.'Sentence Audio'.value
        Picture     = [string]$sourceFields.Picture.value
        Frequency   = [string]$sourceFields.Frequency.value
        Source      = $SourceLabel
        Notes       = New-KaishiNotesField $sourceFields
    }

    $tags = @($SourceNote.tags | ForEach-Object { [string]$_ }) + @(
        $copyTag,
        ('kaishi_sourceid_{0}' -f $sourceId)
    )
    $noteSpec = @{
        deckName  = $TargetDeck
        modelName = $TargetModel
        fields    = $targetFields
        tags      = @($tags | Select-Object -Unique)
        options   = @{ allowDuplicate = $true }
    }

    return [pscustomobject]@{
        SourceId = $sourceId
        SourceNote = $SourceNote
        Fields = $targetFields
        NoteSpec = $noteSpec
        PitchPosition = $pitch.Position
        PitchReading = $pitch.Reading
    }
}

function Resolve-SourceDeck {
    $query = 'note:"{0}"' -f $SourceModel
    $noteIds = @(Invoke-AnkiConnect 'findNotes' @{ query = $query } | ForEach-Object { [long]$_ })
    if ($noteIds.Count -eq 0) {
        throw "No notes found with note type '$SourceModel'. Check -SourceModel or pass -SourceDeck."
    }

    $notes = @(Get-NotesInfo -NoteIds $noteIds)
    $cardIds = @($notes | ForEach-Object { $_.cards } | ForEach-Object { [long]$_ })
    $cards = @(Get-CardsInfo -CardIds $cardIds)
    $decks = @($cards | ForEach-Object { [string]$_.deckName } | Where-Object { $_ } | Sort-Object -Unique)
    if ($decks.Count -eq 0) {
        throw "Could not determine a deck for note type '$SourceModel'."
    }
    if ($decks.Count -gt 1) {
        throw "Notes of type '$SourceModel' are in multiple decks: $($decks -join ', '). Pass -SourceDeck `"<deck name>`"."
    }
    return $decks[0]
}

function Select-CanaryRecords {
    param(
        [object[]]$Records,
        [hashtable]$SourceCardByNote,
        [long[]]$RequestedIds,
        [int]$Count
    )

    if ($RequestedIds.Count -gt 0) {
        $byId = @{}
        foreach ($record in $Records) { $byId[[string]$record.SourceId] = $record }
        $selected = [System.Collections.Generic.List[object]]::new()
        $missing = [System.Collections.Generic.List[long]]::new()
        foreach ($id in $RequestedIds) {
            $key = [string][long]$id
            if ($byId.ContainsKey($key)) {
                $selected.Add($byId[$key])
            } else {
                $missing.Add([long]$id)
            }
        }
        if ($missing.Count -gt 0) {
            throw "Canary note ID(s) not found in the source deck: $($missing -join ', ')."
        }
        return $selected.ToArray()
    }

    if ($Count -lt 1) { throw 'CanaryCount must be at least 1.' }
    if ($Records.Count -eq 0) { return @() }

    $selected = [System.Collections.Generic.List[object]]::new()
    $selectedIds = @{}
    $addRecord = {
        param($record)
        $key = [string]$record.SourceId
        if (-not $selectedIds.ContainsKey($key)) {
            $selectedIds[$key] = $true
            $selected.Add($record)
        }
    }

    $seenStates = @{}
    foreach ($record in $Records) {
        if ($selected.Count -ge $Count) { break }
        $card = $SourceCardByNote[[string]$record.SourceId]
        $key = 'state:{0}/{1}' -f $card.type, $card.queue
        if (-not $seenStates.ContainsKey($key)) {
            $seenStates[$key] = $true
            & $addRecord $record
        }
    }

    $seenPitch = @{}
    foreach ($record in $Records) {
        if ($selected.Count -ge $Count) { break }
        $key = 'pitch:{0}:{1}' -f $record.PitchReading, $record.PitchPosition
        if (-not $seenPitch.ContainsKey($key)) {
            $seenPitch[$key] = $true
            & $addRecord $record
        }
    }

    $seenAlternatePitch = $false
    foreach ($record in $Records) {
        if ($selected.Count -ge $Count) { break }
        if (-not $seenAlternatePitch -and ([string]$record.SourceNote.fields.'Pitch Accent'.value) -match '・') {
            $seenAlternatePitch = $true
            & $addRecord $record
        }
    }

    foreach ($record in $Records) {
        if ($selected.Count -ge $Count) { break }
        & $addRecord $record
    }
    return $selected.ToArray()
}

function Get-SourceData {
    $query = 'deck:"{0}" note:"{1}"' -f $SourceDeck, $SourceModel
    $sourceIds = @(Invoke-AnkiConnect 'findNotes' @{ query = $query } | ForEach-Object { [long]$_ })
    if ($sourceIds.Count -eq 0) {
        throw "No notes found for '$SourceModel' in '$SourceDeck'. Check -SourceDeck/-SourceModel, or omit -SourceDeck to auto-detect."
    }

    $allNotes = @(Get-NotesInfo -NoteIds $sourceIds)
    $records = [System.Collections.Generic.List[object]]::new()
    $excluded = [System.Collections.Generic.List[object]]::new()
    foreach ($note in $allNotes) {
        if ($note.modelName -ne $SourceModel) {
            throw "Note $($note.noteId) uses '$($note.modelName)', expected '$SourceModel'."
        }
        $word = [string]$note.fields.Word.value
        if (($ExcludeNoteIds -contains [long]$note.noteId) -or $word -like 'Welcome to Kaishi 1.5k*') {
            $excluded.Add($note)
            continue
        }
        if (@($note.cards).Count -ne 1) {
            throw "Expected one source card for note $($note.noteId) ('$word'); found $(@($note.cards).Count)."
        }
        $records.Add((New-ConversionRecord $note))
    }

    $cardIds = @($allNotes | ForEach-Object { $_.cards } | ForEach-Object { [long]$_ })
    $cardInfo = @(Get-CardsInfo -CardIds $cardIds)
    $cardByNote = @{}
    foreach ($card in $cardInfo) {
        if ([long]$card.odid -ne 0 -or [long]$card.odue -ne 0) {
            throw "Card $($card.cardId) is in a filtered-deck state; refusing to copy progress automatically."
        }
        $cardByNote[[string]$card.note] = $card
    }

    return [pscustomobject]@{
        SourceIds = $sourceIds
        AllNotes = $allNotes
        Records = $records.ToArray()
        Excluded = $excluded.ToArray()
        Cards = $cardInfo
        CardByNote = $cardByNote
    }
}

function Ensure-TargetDeck {
    $deckNames = @(Invoke-AnkiConnect 'deckNames')
    if ($deckNames -notcontains $TargetDeck) {
        Invoke-AnkiConnect 'createDeck' @{ deck = $TargetDeck } | Out-Null
        Write-Host "Created target deck: $TargetDeck"
    }
}

function Get-ExistingTargetMap {
    $query = 'deck:"{0}" tag:{1}' -f $TargetDeck, $copyTag
    $ids = @(Invoke-AnkiConnect 'findNotes' @{ query = $query } | ForEach-Object { [long]$_ })
    $map = @{}
    if ($ids.Count -eq 0) { return $map }

    foreach ($note in (Get-NotesInfo -NoteIds $ids)) {
        foreach ($tag in $note.tags) {
            if ([string]$tag -match '^kaishi_sourceid_(\d+)$') {
                $map[$Matches[1]] = [long]$note.noteId
                break
            }
        }
    }
    return $map
}

function Copy-SchedulerState {
    param(
        $SourceCard,
        [long]$TargetCardId
    )

    # New cards have no study progress to copy. Their new-card queue/order is
    # assigned naturally in the target deck. Learning/review/suspended cards do.
    if ([int]$SourceCard.type -eq 0 -and [int]$SourceCard.queue -ne -1) { return }

    $keys = @('type', 'queue', 'due', 'ivl', 'factor', 'reps', 'lapses', 'left')
    $values = @(
        [int]$SourceCard.type,
        [int]$SourceCard.queue,
        [long]$SourceCard.due,
        [long]$SourceCard.interval,
        [int]$SourceCard.factor,
        [int]$SourceCard.reps,
        [int]$SourceCard.lapses,
        [int]$SourceCard.left
    )
    $result = @(Invoke-AnkiConnect 'setSpecificValueOfCard' @{
        card = $TargetCardId
        keys = $keys
        newValues = $values
        warning_check = $true
    })
    if ($result.Count -eq 0 -or $result[0] -ne $true) {
        throw "Could not copy scheduler state from card $($SourceCard.cardId) to ${TargetCardId}: $($result -join '; ')"
    }
}

function Ensure-Copies {
    param(
        [object[]]$Records,
        [hashtable]$TargetMap,
        [hashtable]$SourceCardByNote
    )

    $toAdd = [System.Collections.Generic.List[object]]::new()
    foreach ($record in $Records) {
        $sourceKey = [string]$record.SourceId
        if ($TargetMap.ContainsKey($sourceKey)) {
            Invoke-AnkiConnect 'updateNoteFields' @{ note = @{
                id = [long]$TargetMap[$sourceKey]
                fields = $record.Fields
            } } | Out-Null
        } else {
            $toAdd.Add($record)
        }
    }

    for ($i = 0; $i -lt $toAdd.Count; $i += $BatchSize) {
        $end = [Math]::Min($i + $BatchSize - 1, $toAdd.Count - 1)
        $batchRecords = @($toAdd.GetRange($i, $end - $i + 1))
        $specs = @($batchRecords | ForEach-Object { $_.NoteSpec })
        $newIds = @(Invoke-AnkiConnect 'addNotes' @{ notes = $specs } | ForEach-Object { if ($null -ne $_) { [long]$_ } })
        if ($newIds.Count -ne $batchRecords.Count) {
            throw "Anki added $($newIds.Count) of $($batchRecords.Count) notes in a batch."
        }
        for ($j = 0; $j -lt $batchRecords.Count; $j++) {
            $TargetMap[[string]$batchRecords[$j].SourceId] = $newIds[$j]
        }
        Write-Host "Added $($i + $batchRecords.Count)/$($toAdd.Count) notes in this group."
    }

    $targetNoteIds = @($Records | ForEach-Object { [long]$TargetMap[[string]$_.SourceId] })
    $targetInfo = @(Get-NotesInfo -NoteIds $targetNoteIds)
    $targetById = @{}
    foreach ($note in $targetInfo) { $targetById[[string]$note.noteId] = $note }

    foreach ($record in $Records) {
        $sourceKey = [string]$record.SourceId
        $targetNote = $targetById[[string]$TargetMap[$sourceKey]]
        if ($null -eq $targetNote -or @($targetNote.cards).Count -ne 1) {
            throw "Target note/card missing for source note $sourceKey."
        }
        $sourceCard = $SourceCardByNote[$sourceKey]
        if ($null -eq $sourceCard) { throw "Source card missing for note $sourceKey." }
        Copy-SchedulerState -SourceCard $sourceCard -TargetCardId ([long]$targetNote.cards[0])
    }
}

function Assert-RecordMatches {
    param(
        $Record,
        $TargetNote,
        $SourceCard,
        $TargetCard
    )

    if ($TargetNote.modelName -ne $TargetModel) { throw "Wrong model for '$($Record.Fields.Word)': $($TargetNote.modelName)" }
    $fieldNames = @('Word', 'WordReading', 'WordPitch', 'Sentence', 'Definition', 'AudioDict', 'AudioSource', 'Picture', 'Frequency', 'Source', 'Notes')
    foreach ($fieldName in $fieldNames) {
        if ([string]$TargetNote.fields.$fieldName.value -cne [string]$Record.Fields[$fieldName]) {
            throw "Field '$fieldName' mismatch on '$($Record.Fields.Word)'."
        }
    }

    if ([int]$SourceCard.type -eq 0 -and [int]$SourceCard.queue -ne -1) {
        if ([int]$TargetCard.type -ne 0 -or [int]$TargetCard.queue -ne 0) {
            throw "New-card state mismatch on '$($Record.Fields.Word)'."
        }
        return
    }

    $comparisons = @(
        @('type', 'type'), @('queue', 'queue'), @('due', 'due'),
        @('interval', 'interval'), @('factor', 'factor'), @('reps', 'reps'),
        @('lapses', 'lapses'), @('left', 'left')
    )
    foreach ($comparison in $comparisons) {
        $property = $comparison[0]
        if ([string]$SourceCard.$property -cne [string]$TargetCard.$property) {
            throw "Scheduler '$property' mismatch on '$($Record.Fields.Word)': source=$($SourceCard.$property), target=$($TargetCard.$property)."
        }
    }
}

function Verify-Records {
    param(
        [object[]]$Records,
        [hashtable]$TargetMap,
        [hashtable]$SourceCardByNote
    )

    $targetIds = @($Records | ForEach-Object { [long]$TargetMap[[string]$_.SourceId] })
    $targetNotes = @(Get-NotesInfo -NoteIds $targetIds)
    $targetById = @{}
    foreach ($note in $targetNotes) { $targetById[[string]$note.noteId] = $note }

    $targetCards = @($targetNotes | ForEach-Object { $_.cards } | ForEach-Object { [long]$_ })
    $cardInfos = @(Get-CardsInfo -CardIds $targetCards)
    $cardById = @{}
    foreach ($card in $cardInfos) { $cardById[[string]$card.cardId] = $card }

    foreach ($record in $Records) {
        $targetNote = $targetById[[string]$TargetMap[[string]$record.SourceId]]
        $targetCard = $cardById[[string]$targetNote.cards[0]]
        if ($targetCard.deckName -ne $TargetDeck) {
            throw "Target card for '$($record.Fields.Word)' is in '$($targetCard.deckName)'."
        }
        $sourceCard = $SourceCardByNote[[string]$record.SourceId]
        Assert-RecordMatches -Record $record -TargetNote $targetNote -SourceCard $sourceCard -TargetCard $targetCard
    }
    return [pscustomobject]@{ Notes = $targetNotes; Cards = $cardInfos }
}

function Assert-MediaAvailable {
    param([object[]]$Notes)

    $storedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($name in @(Invoke-AnkiConnect 'getMediaFilesNames' @{ pattern = '*' })) {
        [void]$storedNames.Add([string]$name)
    }

    $referencedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($note in $Notes) {
        foreach ($fieldName in @('AudioDict', 'AudioSource', 'Picture')) {
            $value = [string]$note.fields.$fieldName.value
            foreach ($match in [regex]::Matches($value, '\[sound:([^\]]+)\]')) {
                [void]$referencedNames.Add($match.Groups[1].Value)
            }
            if ($fieldName -eq 'Picture') {
                foreach ($match in [regex]::Matches($value, 'src="([^"]+)"')) {
                    [void]$referencedNames.Add($match.Groups[1].Value)
                }
            }
        }
    }

    $missing = @($referencedNames | Where-Object { -not $storedNames.Contains($_) })
    if ($missing.Count -gt 0) {
        throw "Missing media files: $($missing -join ', ')"
    }
    Write-Host "Media verified: $($referencedNames.Count) referenced files, none missing."
}

function Assert-SourceUnchanged {
    param($SourceData)

    $noteIds = @($SourceData.AllNotes | ForEach-Object { [long]$_.noteId })
    $notesAfter = @(Get-NotesInfo -NoteIds $noteIds)
    if ($notesAfter.Count -ne $SourceData.AllNotes.Count) {
        throw 'Original Kaishi note count changed during the copy.'
    }
    $notesById = @{}
    foreach ($note in $notesAfter) { $notesById[[string]$note.noteId] = $note }
    foreach ($before in $SourceData.AllNotes) {
        $after = $notesById[[string]$before.noteId]
        if ($null -eq $after -or $after.modelName -ne $SourceModel) {
            throw "Original Kaishi note $($before.noteId) changed note type or disappeared."
        }
        foreach ($property in $before.fields.PSObject.Properties) {
            $afterField = $after.fields.PSObject.Properties[$property.Name]
            if ($null -eq $afterField -or [string]$property.Value.value -cne [string]$afterField.Value.value) {
                throw "Original Kaishi field '$($property.Name)' changed on note $($before.noteId)."
            }
        }
    }

    $cardIds = @($SourceData.Cards | ForEach-Object { [long]$_.cardId })
    $cardsAfter = @(Get-CardsInfo -CardIds $cardIds)
    if ($cardsAfter.Count -ne $SourceData.Cards.Count) {
        throw 'Original Kaishi card count changed during the copy.'
    }
    $cardsById = @{}
    foreach ($card in $cardsAfter) { $cardsById[[string]$card.cardId] = $card }
    foreach ($before in $SourceData.Cards) {
        $after = $cardsById[[string]$before.cardId]
        foreach ($propertyName in @('type', 'queue', 'due', 'interval', 'factor', 'reps', 'lapses', 'left')) {
            if ([string]$before.$propertyName -cne [string]$after.$propertyName) {
                throw "Original Kaishi card $($before.cardId) scheduler property '$propertyName' changed."
            }
        }
    }
    Write-Host "Original Kaishi notes, cards, and scheduler state verified unchanged."
}

function Save-SourceBackup {
    param($SourceData)

    if (-not (Test-Path -LiteralPath $BackupDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $BackupDirectory | Out-Null
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $packagePath = Join-Path $BackupDirectory "kaishi-pre-copy-$stamp.apkg"
    $snapshotPath = Join-Path $BackupDirectory "kaishi-pre-copy-$stamp.json"

    $exported = Invoke-AnkiConnect 'exportPackage' @{
        deck = $SourceDeck
        path = $packagePath
        includeSched = $true
    }
    if (-not $exported) { throw "Could not export source deck to '$packagePath'." }

    $snapshot = @{
        createdAt = (Get-Date).ToString('o')
        sourceDeck = $SourceDeck
        sourceModel = $SourceModel
        targetDeck = $TargetDeck
        targetModel = $TargetModel
        excludedNoteIds = @($SourceData.Excluded | ForEach-Object { [long]$_.noteId })
        notes = $SourceData.AllNotes
        cards = $SourceData.Cards
    }
    $snapshotJson = ConvertTo-Json -InputObject $snapshot -Depth 60
    [System.IO.File]::WriteAllText($snapshotPath, $snapshotJson, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Scheduling backup: $packagePath"
    Write-Host "Field/scheduling snapshot: $snapshotPath"
}

function Remove-CopiedNotes {
    $query = 'deck:"{0}" tag:{1}' -f $TargetDeck, $copyTag
    $ids = @(Invoke-AnkiConnect 'findNotes' @{ query = $query } | ForEach-Object { [long]$_ })
    if ($ids.Count -eq 0) {
        Write-Host "No copied Kaishi notes found in '$TargetDeck'."
        return
    }
    Invoke-AnkiConnect 'deleteNotes' @{ notes = $ids } | Out-Null
    Write-Host "Deleted $($ids.Count) copied notes from '$TargetDeck'. Original Kaishi notes were not touched."
}

if ([string]::IsNullOrWhiteSpace($SourceLabel)) {
    $SourceLabel = $SourceModel
}

if (-not $SourceDeck -and -not ($Mode -eq 'Rollback' -and $TargetDeck)) {
    $SourceDeck = Resolve-SourceDeck
    Write-Host "Auto-detected source deck: $SourceDeck"
}

if (-not $TargetDeck) {
    if (-not $SourceDeck) {
        throw 'Pass -TargetDeck or -SourceDeck when using Rollback.'
    }
    $TargetDeck = "$SourceDeck - Tentou"
}

if ($Mode -eq 'Rollback') {
    Remove-CopiedNotes
    return
}

Write-Host "Source deck: $SourceDeck"
Write-Host "Target deck: $TargetDeck"

$targetFields = @(Invoke-AnkiConnect 'modelFieldNames' @{ modelName = $TargetModel })
if ($targetFields -notcontains 'Notes') {
    throw "'$TargetModel' has no Notes field. Run .\setup.ps1 first."
}

$sourceData = Get-SourceData
$sourceCardByNote = $sourceData.CardByNote

Write-Host "Kaishi notes found: $($sourceData.AllNotes.Count)"
Write-Host "Notes to copy: $($sourceData.Records.Count); excluded welcome note(s): $($sourceData.Excluded.Count)"
Write-Host "Source cards: $($sourceData.Cards.Count)"

if ($Mode -eq 'DryRun') {
    $pitchCount = @($sourceData.Records | Where-Object { $_.Fields.WordPitch }).Count
    $multiPitchCount = @($sourceData.Records | Where-Object { ([string]$_.SourceNote.fields.'Pitch Accent'.value) -match '・' }).Count
    Write-Host "Cards with a convertible pitch reading: $pitchCount"
    Write-Host "Cards with alternate pitch variants retained in Notes: $multiPitchCount"
    Write-Host 'Sample mappings:'
    foreach ($record in @($sourceData.Records | Select-Object -First 8)) {
        Write-Host ("  {0} -> {1}; pitch={2}; notes chars={3}" -f $record.SourceNote.fields.Word.value, $TargetModel, $record.Fields.WordPitch, $record.Fields.Notes.Length)
    }
    return
}

if ($Mode -eq 'Verify') {
    $targetMap = Get-ExistingTargetMap
    if ($targetMap.Count -ne $sourceData.Records.Count) {
        throw "Expected $($sourceData.Records.Count) copied notes, found $($targetMap.Count)."
    }
    $verification = Verify-Records -Records $sourceData.Records -TargetMap $targetMap -SourceCardByNote $sourceCardByNote
    Assert-MediaAvailable -Notes $verification.Notes
    Assert-SourceUnchanged -SourceData $sourceData
    Write-Host "Verified $($verification.Notes.Count) copies in '$TargetDeck'; source deck remains unchanged."
    return
}

Ensure-TargetDeck
$targetMap = Get-ExistingTargetMap

if ($Mode -eq 'Full') {
    Save-SourceBackup $sourceData
}

$canaryRecords = @(Select-CanaryRecords -Records $sourceData.Records -SourceCardByNote $sourceCardByNote -RequestedIds $CanaryNoteIds -Count $CanaryCount)
if ($canaryRecords.Count -eq 0) {
    throw 'No canary notes are available for conversion.'
}

Write-Host "Preparing canary copies: $($canaryRecords.Count) sample note(s)."
Ensure-Copies -Records $canaryRecords -TargetMap $targetMap -SourceCardByNote $sourceCardByNote
$null = Verify-Records -Records $canaryRecords -TargetMap $targetMap -SourceCardByNote $sourceCardByNote
Write-Host 'Canary passed: mapped fields and scheduler states match.'

if ($Mode -eq 'Canary') { return }

$canarySet = @{}
foreach ($record in $canaryRecords) { $canarySet[[string]$record.SourceId] = $true }
$remaining = @($sourceData.Records | Where-Object { -not $canarySet.ContainsKey([string]$_.SourceId) })
Ensure-Copies -Records $remaining -TargetMap $targetMap -SourceCardByNote $sourceCardByNote

$verification = Verify-Records -Records $sourceData.Records -TargetMap $targetMap -SourceCardByNote $sourceCardByNote
Assert-MediaAvailable -Notes $verification.Notes
Assert-SourceUnchanged -SourceData $sourceData
$sourceDeckCards = @(Invoke-AnkiConnect 'findCards' @{ query = 'deck:"{0}"' -f $SourceDeck })
$sourceDeckNotes = @(Invoke-AnkiConnect 'findNotes' @{ query = 'deck:"{0}" note:"{1}"' -f $SourceDeck, $SourceModel })
if ($sourceDeckCards.Count -ne $sourceData.Cards.Count -or $sourceDeckNotes.Count -ne $sourceData.AllNotes.Count) {
    throw 'Original deck count changed unexpectedly; copied notes remain tagged for rollback.'
}

$stateCounts = @{}
foreach ($card in $verification.Cards) {
    $key = '{0}/{1}' -f $card.type, $card.queue
    $stateCounts[$key] = 1 + [int]$stateCounts[$key]
}
Write-Host "Conversion complete: $($verification.Notes.Count) Tentou notes / $($verification.Cards.Count) cards in '$TargetDeck'."
Write-Host ("Copied scheduler states (type/queue): {0}" -f (($stateCounts.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', '))
Write-Host "Original Kaishi deck remains intact: $($sourceDeckNotes.Count) notes / $($sourceDeckCards.Count) cards."
Write-Host "Rollback command: .\convert-kaishi.ps1 -Mode Rollback"
