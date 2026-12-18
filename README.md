<h1>
  Tentou Anki Template <img src="blob/readme/tentoumushi4.png" width="49" height="46" align="center" />
</h1>

![showcase](blob/readme/tentou_example.gif)

A hand-written Anki note type for Japanese sentence mining with **asbplayer**,
**Game Sentence Miner (GSM)**, **Yomitan**, and **JL**. Mining tools push fields
via AnkiConnect; Tentou renders the card.

## Overview

- **Front:** target word. Hover (desktop) or tap (mobile) reveals the sentence,
  with the target word highlighted.
- **Back:** sentence with furigana on hover/tap, word block with furigana and a
  visual pitch-accent graph (heiban blue, atamadaka red, nakadaka orange, odaka
  green), screenshot, definition, source/frequency footer, and optional `Notes`.
- **Audio:** click the word/sentence on desktop, or double-tap on mobile.
- **Kanji hover/tap:** meaning, on/kun readings, and stroke-order diagram. Uses
  the bundled `_kanjiData.js` dataset; falls back to kanjiapi.dev if a kanji is
  missing.
- **Offline-ready:** fonts and kanji data are bundled (all included in the release
  `.apkg`).
- **Pitch format:** `WordPitch` accepts `[n]` or `reading[n]` (e.g. `おれ[0]`);
  the latter drives the pitch graph while `WordReading` drives furigana. Without
  `[n]`, `WordPitch` renders as plain text.

## Install

1. Download the latest **`.apkg`** from this repository's GitHub **Releases** page.
2. Import it into Anki:
   - **Anki Desktop:** File → Import
   - **AnkiDroid / AnkiMobile:** open the downloaded `.apkg`
3. The package installs the `Tentou` note type, fonts, kanji dataset, and tooltip
   script. The sample card (if included) can be deleted afterward; the note type
   remains available.

No AnkiConnect or PowerShell is required to install the note type from a release.
AnkiConnect is only needed by the mining tools and the optional development
scripts below.

### Requirements

- Anki (desktop or mobile) to use the `.apkg`
- **AnkiConnect** for asbplayer/GSM/Yomitan/JL to add cards via AnkiConnect
- **PowerShell 7+** (`pwsh`) only for optional scripts in `scripts/`

### Field mapping

**asbplayer**

| asbplayer setting | Field |
| --- | --- |
| Sentence Field | `Sentence` |
| Definition Field | `Definition` |
| Word Field | `Word` |
| Audio Field | `AudioSource` |
| Image Field | `Picture` |
| Source Field | `Source` |

Add asbplayer's origin to AnkiConnect's `webCorsOriginList`.

**GSM:** point audio and screenshot fields at `AudioSource` and `Picture`.

**Yomitan / JL**

| Yomitan setting | Field |
| --- | --- |
| Word / Expression | `Word` |
| Reading | `WordReading` |
| Pitch Accent | `WordPitch` |
| Gloss / Definition | `Definition` |
| Audio | `AudioDict` |
| Frequency | `Frequency` |
| Sentence | `Sentence` |
| Picture | `Picture` |

> **Furigana:** `WordReading` must use `{furigana-plain}` and `Sentence` must
> use `{sentence-furigana-plain}`. The base before `[` must be only the kanji
> covered by the reading; keep kana/plain text outside brackets and separated by
> whitespace when needed (e.g. `なんか 梟[ふくろう]`, not `なんか梟[ふくろう]`).

## Fields

| Field | Purpose | Filled by |
| --- | --- | --- |
| `Word` | Target word / expression (front) | Yomitan / JL / asbplayer |
| `WordReading` | Kana reading (furigana) | Yomitan `Reading` |
| `WordPitch` | Pitch reading/position, e.g. `おれ[0]` | Yomitan `Pitch Accent` / JL |
| `Sentence` | Sentence containing the word | asbplayer / GSM / Yomitan |
| `Definition` | Gloss / definition | asbplayer / Yomitan |
| `AudioDict` | Word audio | Yomitan / GSM |
| `AudioSource` | Sentence audio | asbplayer / GSM |
| `Picture` | Screenshot / GIF | GSM / asbplayer |
| `Frequency` | Frequency rank | Yomitan |
| `Source` | Source label (e.g. `anime_SX_EX`) | asbplayer / GSM |
| `Notes` | Optional extra info; shown after a line break when populated | Kaishi conversion / any tool |

## Optional: Jitendex-free definitions

Jitendex `{glossary}` output is heavily inline-styled. For clean, styleable
markup:

1. In Yomitan, open **Settings → Anki → Configure Anki card format…**.
2. Add the contents of `glossary-stripped.handlebars` near the bottom of
   your existing card format template, just before the final
   `{{~> (lookup . "marker") ~}}` line. Do not replace the whole template.
3. Set the `Definition` marker to `{glossary-stripped}`.
4. Save.

The card's `tidyDefinition` logic strips remaining inline styles, numbers senses
with circled numbers, turns "See also" references into expandable `<details>`,
and hides noisy sections. Existing rich-format notes work too. Styling lives in
`style.css` under `/* ------- definition ------- */`.

*Troubleshooting:* `Template render error for {glossary-stripped}` means the
`glossary-stripped` inline block is missing from the Yomitan template. Paste
the snippet from `glossary-stripped.handlebars` before the final marker lookup
and save.

## Optional: Convert Kaishi 1.5k

`scripts/convert-kaishi.ps1` copies Kaishi 1.5k notes into a new Tentou deck,
leaving the source untouched. It requires Anki Desktop + AnkiConnect and the
`Tentou` note type (run `setup.ps1` first if installing from source). The welcome
card is skipped; Kaishi sentence meanings/notes/pitch notes are folded into
`Notes` and the first accent variant becomes the graph.

```powershell
pwsh -File .\scripts\convert-kaishi.ps1 -Mode DryRun
pwsh -File .\scripts\convert-kaishi.ps1 -Mode Canary
pwsh -File .\scripts\convert-kaishi.ps1 -Mode Full
pwsh -File .\scripts\convert-kaishi.ps1 -Mode Verify
```

By default it finds notes of note type `Kaishi 1.5k` (`-SourceModel`) and
auto-detects the source deck when they all live in one deck. Pass `-SourceDeck`
if the deck was renamed or multiple copies exist. The target deck defaults to
`"<SourceDeck> - Tentou"`.

`Canary` copies sample notes and verifies mapping/scheduler state; `Full` backs
up to `backups/` (gitignored) and copies everything. Scheduler state is copied;
review logs stay with the source cards. Remove a conversion with
`-Mode Rollback` (pass the target deck or source deck so the target resolves).

## Development

### Install from source

To work on the template or update an existing Anki collection without a release
package, use Anki Desktop with AnkiConnect enabled and PowerShell 7:

```powershell
pwsh -File .\scripts\setup.ps1
```

This creates or updates the `Tentou` note type (one template: **Mining Card**)
and uploads `_miningKanjiHover.js`, `_kanjiData.js`, and the local fonts to Anki
media. Re-running updates templates/CSS and adds missing fields without removing
or reordering existing fields.

AnkiConnect defaults to `http://127.0.0.1:8765` and operates on the active
profile. Optional flags: `-AnkiConnectUrl`, `-AnkiConnectApiKey`, `-ModelName`
(default `Tentou`).

### Repository layout

- `front.html`, `back.html`, `style.css` - card templates and styling
- `_miningKanjiHover.js` - kanji tooltip logic; lazily loads `_kanjiData.js` and
  caches `window.KANJI_DATA`; falls back to kanjiapi.dev
- `_kanjiData.js` - generated compact dataset (13,108 kanji, ~1 MB)
- `fonts/` - bundled Noto Sans/Serif JP and Kanji Stroke Orders fonts + licenses
- `glossary-stripped.handlebars` - optional custom glossary inline snippet
- `scripts/` - setup, dataset build, and Kaishi conversion scripts

### Editing templates

Edit `front.html`, `back.html`, or `style.css`, then re-run:

```powershell
pwsh -File .\scripts\setup.ps1
```

### Scripts

- **`scripts/setup.ps1`** - creates/updates the `Tentou` note type, pushes
  templates/CSS/fields, and uploads `_miningKanjiHover.js`, `_kanjiData.js`, and
  fonts via AnkiConnect.
- **`scripts/build-kanji-data.ps1`** - downloads kanjiapi.dev's full snapshot
  (~19 MB zip, internet required) and regenerates `_kanjiData.js`. Re-run
  `setup.ps1` afterward to upload it.
- **`scripts/convert-kaishi.ps1`** - copies Kaishi 1.5k notes to a new Tentou
  deck.

`convert-kaishi.ps1` modes: `DryRun` (preview), `Canary` (copy sample notes and
verify), `Full` (backup + copy all), `Verify` (re-check copies/source),
`Rollback` (delete converter-tagged notes in the target deck).

Options: `-SourceDeck`, `-SourceModel`, `-TargetDeck`, `-TargetModel`,
`-SourceLabel` (defaults to `-SourceModel`), `-AnkiConnectUrl`,
`-AnkiConnectApiKey`, `-CanaryNoteIds`, `-CanaryCount` (default 4),
`-ExcludeNoteIds`, `-BatchSize` (default 50), `-BackupDirectory`.

### Building a release `.apkg`

1. Install/update the note type with `setup.ps1` in a test Anki profile.
2. Create at least one sample card using `Tentou` (so Anki exports the note type).
3. Export a deck (`.apkg`) with **Include Media** checked.
4. Confirm the package contains `_miningKanjiHover.js`, `_kanjiData.js`, and the
   three `_*.ttf` fonts, then attach it to the GitHub release.

### Third-party data and licenses

- Fonts retain their own licenses in `fonts/` (Noto: OFL 1.1; Kanji Stroke
  Orders license/readme included).
- `_kanjiData.js` is generated from KANJIDIC2 via kanjiapi.dev (© Electronic
  Dictionary Research and Development Group, CC BY-SA 4.0).
- `glossary-stripped.handlebars` is adapted from Yomitan (GPL-3.0).
