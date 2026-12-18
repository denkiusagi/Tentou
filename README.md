<h1>
  Tentou Anki Template <img src="assets/readme/tentoumushi.png" width="49" height="46" align="center" />
</h1>

![showcase](assets/readme/tentou_example.gif)

An Anki note type for Japanese sentence mining with **asbplayer**,
**Game Sentence Miner (GSM)**, **Yomitan**, and [**MangaJisho**](https://github.com/denkiusagi/MangaJisho).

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

1. Download the latest **`.apkg`** [**here**](https://github.com/denkiusagi/Tentou-Anki-Template/releases)].
2. Import it into Anki:
   - **Anki Desktop:** File → Import
   - **AnkiDroid / AnkiMobile:** open the downloaded `.apkg`
1. After importing the deck delete the sample card, the note type remains.
## Field mapping
> [!IMPORTANT]
> #### For the `{glossary-stripped}` field you need to add the handlebars snippet to Yomitan. [Go to instructions](#optional-glossary-stripped-for-jitendex)
### Yomitan/MangaJisho

| Yomitan Value             | Field         |
| ------------------------- | ------------- |
| {expression}              | `Word`        |
| {furigana-plain}          | `WordReading` |
| {sentence-furigana-plain} | `Sentence`    |
| {pitch-accent-positions}  | `WordPitch`   |
| {glossary-stripped}       | `Definition`  |
| {audio}                   | `AudioDict`   |
| {frequencies}             | `Frequency`   |
> [!NOTE]
> This assumes that asbplayer or GSM are used along with Yomitan thus the 
> missing fields are covered by Yomitan. In the case where you are using just
> asbplayer or GSM you can fill in the fields similarly to the above table and
> everything ***should*** work :)
### asbplayer

| **asbplayer Value** | **Field**     |
| ------------------- | ------------- |
| Audio Field         | `AudioSource` |
| Image Field         | `Picture`     |
| Source Field        | `Source`      |
### GSM (GameSentenceMiner)

| **GSM Value** | **Field**     |
| ------------- | ------------- |
| Word          | `Word`        |
| Sentence      | `Sentence`    |
| SentenceAudio | `AudioSource` |
| Game Name     | `Source`      |
> [!NOTE]
> Check `Enabled` and `Overwrite` for the above fields in GSM
## Fields

| Field         | Purpose                                                      |
| ------------- | ------------------------------------------------------------ |
| `Word`        | Target word / expression (front)                             |
| `WordReading` | Kana reading (furigana)                                      |
| `WordPitch`   | Pitch reading/position, e.g. `おれ[0]`                         |
| `Sentence`    | Sentence containing the word                                 |
| `Definition`  | Gloss / definition                                           |
| `AudioDict`   | Word audio                                                   |
| `AudioSource` | Sentence audio                                               |
| `Picture`     | Screenshot / GIF                                             |
| `Frequency`   | Frequency rank                                               |
| `Source`      | Source label (e.g. `anime_SX_EX`)                            |
| `Notes`       | Optional extra info; shown after a line break when populated |

## Optional: `glossary-stripped` for Jitendex

Jitendex `{glossary}` output is heavily inline-styled. For clean, styleable
markup:

1. In Yomitan, open **Settings → Anki → Customize handdlebars templates...**.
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
