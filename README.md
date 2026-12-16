# mining_template

A simple, hand-written Anki note type for sentence mining with **asbplayer** (video)
and **Game Sentence Miner / GSM** (games). Screenshots and audio are captured by
those tools and pushed to Anki via AnkiConnect; this note type just renders them.

Built to mirror the front-end behavior of the JP Mining Note (Example 1) without the
framework: word-front with hover-revealed sentence, pitch-accent reading, two audio
buttons, frequency widget, and a settable source label.

## Install

1. Start Anki with the **AnkiConnect** add-on enabled.
2. Run the setup script (PowerShell):

   ```powershell
   .\scripts\setup.ps1
   ```

   - First run creates the `JP-Mining` note type.
   - Re-running updates styling + templates and adds any missing expected fields without removing or reordering existing fields.
   - Make sure AnkiConnect is reachable at `http://127.0.0.1:8765`.

The note type has one card template: **Mining Card**.

## Fonts

`fonts` contains local copies of the Noto Sans JP and Noto Serif JP
variable fonts used by the card, along with their OFL licenses. Their filenames
start with `_` so Anki preserves them as template media and includes them when
sharing a deck. The setup script stores them in Anki's collection media, so the
cards do not need Google Fonts or an internet connection to render. The latest
Kanji Stroke Order Font (v4.005) is bundled with its license/readme and renders
the stroke-order diagram at the bottom of each kanji hover/tap tooltip.

## Fields

| Field          | Purpose                                  | Filled by                                    |
| -------------- | ---------------------------------------- | -------------------------------------------- |
| `Word`         | Target word / expression (front)         | Yomitan / JL / asbplayer `Word`              |
| `WordReading`  | Kana reading (shown as furigana)         | Yomitan `Reading`                            |
| `WordPitch`    | Pitch accent reading + position, e.g. `おれ[0]` — the `[n]` drives the visual graph | Yomitan `Pitch Accent` / JL |
| `Sentence`     | Sentence the word appears in             | asbplayer `Sentence` / GSM / Yomitan         |
| `Definition`   | Clean gloss / definition (back)          | asbplayer `Definition` / Yomitan `Gloss`     |
| `AudioDict`    | Dictionary (word) audio                  | Yomitan `Audio` / GSM word audio             |
| `AudioSource`  | Source (sentence) audio from the media   | asbplayer `Audio` / GSM audio                |
| `Picture`      | Screenshot / GIF                         | GSM / asbplayer `Image`                      |
| `Frequency`    | Frequency number for the footer widget   | Yomitan `Frequency`                          |
| `Source`       | Source label, e.g. `anime_SX_EX`, a game title | asbplayer `Source` / GSM — settable by any app |
| `Notes`        | Optional extra information; shown after a line break only when non-empty | Kaishi sentence meaning, notes, pitch notes, original pitch graph |

## Behavior

- **Front:** the target word. Hover (desktop) or tap (mobile) reveals the sentence
  it came from. The word is highlighted in the sentence with the highlight color.
- **Back:** the sentence is shown at the top, expanded by default (click the word to
  collapse back to the word view). A divider separates it from the answer segment:
  - **Word block** — kanji with the reading in furigana, plus a **visual pitch-accent graph**
  below it, colored by pitch type (heiban=blue, atamadaka=red, nakadaka=orange,
  odaka=green). The target word in the sentence is colored the same way. The graph is
  built from `WordReading` (kana) + the `[n]` pitch position in `WordPitch`
  (e.g. `おれ[0]`). If no `[n]` is present, `WordPitch` is shown as plain text.
  - Audio plays by clicking the word or sentence on desktop, or double-tapping
    them on mobile.
  - Screenshot, then the definition (clean, centered).
- Hovering or tapping a kanji in the word opens its meaning/readings tooltip, with a
  large stroke-order diagram at the bottom.
- **Footer:** source on the left, frequency widget on the right.
- **Notes:** always visible after a line break when populated; the field and line break are both omitted when empty.
- **Notes:** optional and collapsed by default; it is omitted entirely when `Notes` is empty.
- `WordPitch` accepts a pitch position such as `[0]` or a reading with position such as
  `ひと[0]`. When the latter is used, the pitch graph uses that reading while the
  furigana above the word continues to use `WordReading`.

## Field mapping for the mining tools

### asbplayer (Card Fields settings)

| asbplayer setting | Value              |
| ----------------- | ------------------ |
| Sentence Field    | `Sentence`         |
| Definition Field  | `Definition`       |
| Word Field        | `Word`             |
| Audio Field       | `AudioSource`      |
| Image Field       | `Picture`          |
| Source Field      | `Source`           |

AnkiConnect must list asbplayer's origin in its **web CORS list** (`webCorsOriginList`).

### Game Sentence Miner (GSM)

Point GSM's Anki audio + screenshot fields at `AudioSource` and `Picture`.

### Yomitan / JL

| Yomitan setting       | Value          |
| --------------------- | -------------- |
| Word / Expression     | `Word`         |
| Reading               | `WordReading`  |
| Pitch Accent          | `WordPitch`    |
| Gloss / Definition    | `Definition`   |
| Audio                 | `AudioDict`    |
| Frequency             | `Frequency`    |
| Sentence              | `Sentence`     |
| Picture               | `Picture`      |

> **Furigana note:** furigana only renders if the field carries `kanji[reading]`
> markup. `WordReading` must be `{furigana-plain}` and `Sentence` must be
> `{sentence-furigana-plain}` (never `{reading}` / `{sentence}`), otherwise the
> word/sentence show no furigana.

### Jitendex-free definitions (optional)

The full `{glossary}` output from Jitendex is heavily inline-styled (colored
pills, boxes, tables). To keep **all** the information (POS, numbered senses,
notes) but receive it as plain, card-styleable markup, use the custom
`jp_mining_glossary` marker (the default `{glossary}` marker is left untouched):

1. Yomitan → Settings → **Anki** → **Configure Anki card format…** → open the
   field-template editor. It is one textarea holding the *entire* template.
2. Paste the **entire** contents of `yomitan/glossary-stripped.handlebars`
   over the textarea (all default markers + the `jp_mining_glossary` block).
3. Set the **Definition** field's marker to **`{jp_mining_glossary}`** (not
   `{glossary}` / `{glossary-plain}`).
4. Save. New notes' `Definition` field will then contain the full definition
   with every `style="..."` attribute removed, keeping the semantic
   `data-sc-*` hooks; the default `{glossary}` and all other markers are
   unchanged.

The card does the rest at render time (`tidyDefinition` in `back.html`), so it
works for existing rich-format notes too:
- sense numbering (`①②③`) is added as circled numbers,
- `See also` cross-references become `<details class="xref">` (the referenced
  word with furigana is the summary; clicking reveals its simple definition),
- usage notes lose their `Note` label,
- any remaining inline styles are stripped.

The card CSS already knows how to present it: POS tags (noun, 5-dan, ...) are
faded text on their own line above the senses they apply to, the numbered sense
groups use circled numbers, notes are small + faded, and the noisy sections
(example sentences, forms table, attribution, and the `★ / priority / dictionary`
tags) are hidden by default — all overridable in `style.css` under
`/* ------- definition ------- */`.

> **Troubleshooting:** *"Template render error for {jp_mining_glossary}"* means
> Yomitan can't find the `jp_mining_glossary` inline partial — the block isn't
> in the template being rendered (wrong card format, paste didn't save, or a
> partial-paste). Pasting the whole `glossary-stripped.handlebars` file
> over the textarea after a Reset always restores it.

## Editing the templates

- `style.css` — styling (theme colors live in the CSS variables at the top).
- `front.html` — front card.
- `back.html` — back card.

Edit the files, then re-run `.\scripts\setup.ps1` to push the changes into Anki.

## Copying Kaishi 1.5k into JP-Mining

`scripts\convert-kaishi.ps1` creates JP-Mining copies in `Daily::Kaishi 1.5k - JP-Mining`
and leaves the original Kaishi deck untouched. It excludes the suspended welcome
card by default, folds Kaishi's sentence meaning/notes/pitch notes into the
`Notes` field, and retains the original pitch graph there while using
the first accent variant for JP-Mining's graph.

```powershell
.\scripts\setup.ps1
.\scripts\convert-kaishi.ps1 -Mode DryRun
.\scripts\convert-kaishi.ps1 -Mode Canary
.\scripts\convert-kaishi.ps1 -Mode Full
.\scripts\convert-kaishi.ps1 -Mode Verify
```

`Full` exports a scheduling backup and JSON snapshot under `backups/`. Scheduler
state (new/learning/review, due, interval, ease, reps, lapses, and learning steps)
is copied to the new cards; review-log entries remain on the original cards.
If the copy needs to be removed, run `.\scripts\convert-kaishi.ps1 -Mode Rollback`;
that deletes only notes tagged by this converter in the target deck.
