# lang-emacs

This repository contains an Emacs setup for editing structured language-learning Markdown files.

## Overview

The active code in `src/` is split into a thin startup layer and a few feature modules:

- `src/init.el` — minimal user init entrypoint
- `src/dpurge.el` — main Emacs configuration
- `src/dpurge/dpurge-lang.el` — wires Markdown support and keybindings together
- `src/dpurge/dpurge-lang-fonts.el` — per-script font (family, size) configuration shared by all modes
- `src/dpurge/dpurge-fields.el` — shared field state, per-field IME/direction/font setup (no Markdown code)
- `src/dpurge/dpurge-entries.el` — shared entry parsing, TAB field navigation, edit minor mode and lookup (no Markdown code)
- `src/dpurge/dpurge-markdown-mode.el` — Markdown `{start-...}` block detection and the Markdown hooks/TAB on top of the shared code
- `src/dpurge/dpurge-phraseforge-mode.el` — `dpurge-phraseforge-mode` for PhraseForge `*.ff` files (preamble-driven field/IME switching; vocabulary, inflection tables, dialog, text)
- `src/dpurge/dpurge-ime-config.el` — language/script → field IME configuration; the input methods themselves come from the `ff-ime` repository (`phraseforge-ime`), ids are `<lang>-<script>` such as `ara-arab`, `cmn-hans`, `jpn-jpan`
- `src/dpurge/dpurge-schema-config.el` — transition schemas for structured block types
- `src/dpurge/dpurge-dictionary.el` — simple dictionary buffer and lookup stub

Legacy files moved out of the active codepath are kept under `old/` (the former `src/dpurge/ime/` is `old/ime/`).

## How startup works

### 1. `src/init.el`

This file is intended to be loaded from your real Emacs init.

It does only two things:

- sets `custom-file` to `~/.emacs.d/dpurge.el`
- loads that file if it exists

So `init.el` is just the bootstrap entrypoint.

### 2. `src/dpurge.el`

This is the main configuration file.

It:

- enables package management and MELPA
- installs and requires `use-package`
- installs and loads `markdown-mode`
- enables UTF-8 defaults
- autoloads `markdown-mode`
- associates `*.md` with `markdown-mode`
- adds `~/.emacs.d/dpurge`, `~/.emacs.d/ffime` and `~/.emacs.d/public` to `load-path`
- requires `phraseforge-ime` (the input methods, from the `ff-ime` repository) and `dpurge-lang`

This is the file that makes the feature code under `src/dpurge/` active.

## Feature modules

### `src/dpurge/dpurge-lang.el`

This is the top-level feature glue.

It requires:

- `markdown-mode`
- `dpurge-dictionary`
- `dpurge-lang-fonts`
- `dpurge-fields`
- `dpurge-entries`
- `dpurge-markdown-mode`
- `dpurge-phraseforge-mode`

It also maps `*.ff` files to `dpurge-phraseforge-mode` through `auto-mode-alist`.

Then it binds `C-c d` to `dpurge-vocabulary-lookup` in:

- `dpurge-field-edit-mode-map`
- `markdown-mode-map`
- `markdown-ts-mode-map` when available

That means the lookup command is available directly in Markdown buffers, while the command itself still checks whether point is inside a vocabulary block.

### `src/dpurge/dpurge-lang-fonts.el`

`dpurge-lang-fonts-config` has one row per ISO 15924 script code:

```elisp
("kore" :scripts (hangul han) :family nil :height 192)
```

- `:scripts` — Emacs character scripts (`char-script-table`) the row covers
- `:family` — font family name; `nil` keeps the default family
- `:height` — absolute height in 1/10 pt (the same unit as `dpurge-base-font-height`); `nil` keeps the default size
- a row with neither `:family` nor `:height` changes nothing

Rows exist for `arab`, `hebr`, `hans`, `hant`, `jpan`, `kore`, `thai`, `deva` (height 192) and `cyrl`, `grek`, `latn`, `armn`, `geor` (unset). Han characters belong to several rows (`hans`, `hant`, `jpan`, `kore`); `dpurge-lang-fonts-script-function` picks one by the script in effect at that position: the enclosing block's `script=` in Markdown, the preamble's `data: script` in `.ff` files. Fonts are per script only, so for example Arabic and Urdu share the `arab` row. Changing a `script=` value re-applies fonts only to text redisplayed afterwards. Assign a new list to `dpurge-lang-fonts-config` (do not edit it in place) so the lookup index is rebuilt. Each mode calls `dpurge-lang-fonts-setup`, which applies the fonts with overlays; `dpurge-lang-fonts-for-script` returns the settings for one script.

### `src/dpurge/dpurge-markdown-mode.el`

This file contains only the Markdown-specific logic: block detection from `{start-...}` markers, the `markdown-mode`/`markdown-ts-mode` hooks, and the Markdown TAB command. Field state, IME switching, entry parsing and navigation live in `dpurge-fields.el` and `dpurge-entries.el`, which `dpurge-phraseforge-mode` also uses; their symbols use the `dpurge-field-*` prefix.

#### Buffer-local state

Important buffer-local variables include:

- `dpurge-field-block-type`
- `dpurge-field-block-lang`
- `dpurge-field-block-script`
- `dpurge-field-block-as`
- `dpurge-field-current-field-state`
- `dpurge-field-current-input-method`
- `dpurge-field-current-font`
- `dpurge-field-current-setup-function`

These describe the current block and the active editing field/IME state.

#### Minor mode

It defines a minor mode:

- `dpurge-field-edit-mode`

This mode is enabled when point is inside structured entry blocks such as `vocabulary`, `models`, and `questions`.

#### Block parser

The main parser is:

- `dpurge-markdown-current-block`

It scans backward for lines like:

```text
{start-vocabulary lang=heb script=hebr}
```

and matches them with closing lines like:

```text
{end-vocabulary}
```

If point is inside such a block, it returns a plist such as:

```elisp
(:type vocabulary :lang "heb" :script "hebr" :as nil)
```

For block types that define it, the plist may also include `:as`, for example in `text` and `dialog` blocks.

#### Mode update logic

The function:

- `dpurge-markdown-update-block-mode`

checks the current block and updates the buffer-local state.

Behavior:

- inside structured entry blocks (`vocabulary`, `models`, `questions`, `parallel`, `parallel-dialog`): enable `dpurge-field-edit-mode`; in `parallel`/`parallel-dialog` blocks, `TAB` inserts the next `---` field separator and `M-RET` starts a new `===` record; `translation` and `transcription` fields are both forced left-to-right regardless of source script
- inside text-like blocks (`text`, `dialog`): keep block metadata and update IME state from `as=`
- outside special blocks: disable the minor mode and clear local state

#### Hooks

The function:

- `dpurge-markdown-blocks-setup`

adds `dpurge-markdown-update-block-mode` to `post-command-hook` locally and also runs it once immediately.

That setup is installed from both:

- `markdown-mode-hook`
- `markdown-ts-mode-hook`

So the feature works in both classic Markdown mode and tree-sitter Markdown mode.

#### User command

The command:

- `dpurge-vocabulary-lookup`

works like this:

1. verify that `dpurge-field-edit-mode` is active
2. parse the current vocabulary entry line
3. extract only the `phrase` field
4. call `dpurge-dictionary-lookup` with the phrase, language, and script

If point is not in a vocabulary block, it raises:

```text
Not inside a vocabulary block
```

### `src/dpurge/dpurge-phraseforge-mode.el`

`dpurge-phraseforge-mode` (derived from `text-mode`) is selected automatically for `*.ff` files. It reuses the field/IME machinery of `dpurge-markdown-mode`, but takes its settings from the YAML preamble (the lines before the first blank line) instead of a `{start-...}` block header:

```yaml
document: sharbatov-1998
type: vocabulary
data:
  language: arb
  script: arab
translation:
  language: pol
  script: latn
```

- `type:` selects the block type through `dpurge-phraseforge-document-types` (`vocabulary`, `inflection`, `dialog` and `text`; other types are parsed but get no field editing)
- `data: language/script` selects the IME and direction of the phrase, grammar and transcription fields
- `translation: language/script` selects the IME of the translation field (its `phrase` entry in `dpurge-vocabulary-language-config`); with no entry the field has no IME and is left-to-right
- the preamble is parsed once and cached until a change touches it; `# comments` after values are ignored
- the preamble and `=== N ===` separator lines have no block state in `vocabulary`, `dialog` and `text` files: edit mode is off and the active input method is deactivated there. `//` comment lines are treated the same way in `vocabulary` files
- `type: vocabulary` entry lines use the vocabulary syntax `phrase {grammar} [transcription] = translation (notes)`
- `type: inflection` files hold inflection tables, see [Inflection tables](#inflection-tables)
- `type: dialog` and `type: text` have one field: the whole body is the `source` field (IME, direction and font from `data:`), with no TAB cycling, as in Markdown `text`/`dialog` blocks with `as=source`
- `TAB`, `M-RET` and `C-c d` behave as in Markdown vocabulary blocks (inflection files: see the key table below)

#### Inflection tables

A `type: inflection` file holds many words (one table each). The Emacs side matches the `ff` command-line tool's format for inflection tables and `//` comments.

```text
type: inflection
data:
  language: arb
  script: arab
translation:
  language: pol
  script: latn

// a comment line
=== kataba ===
كتب {V} [kataba] = pisać (uwaga)
## past
كَتَبَ {3sg.m} [kataba] (he wrote)
كَتَبَتْ {3sg.f} [katabat]
```

- the body is a list of entries; each starts with an `=== id ===` line (the id is free text)
- the first content line of an entry is the lemma line `phrase {tags} [transcription] = translation (notes)`
- `## tags` lines set block tags for the form lines that follow
- every other content line is a form line `form {tags} [transcription] (notes)`; it has no translation field, so ` = ` there is plain text
- `//` lines are comments

Field state per line kind (`dpurge-inflection-line-kind`):

| Line kind | Fields and state |
| --- | --- |
| `=== id ===` | id text is `phrase` (data-language IME, direction, font); the `===` delimiters have no field state |
| lemma | `phrase`, `grammar`, `transcription`, `translation`, `notes` as in vocabulary; translation uses the IME of the header `translation:` language, none when the header has no `translation:` |
| `## tags` | text after `## ` is `grammar` (no IME, left-to-right) |
| form | `phrase`, `grammar`, `transcription`, `notes` |
| `//` comment | no field state (also in vocabulary files) |
| blank (inside the body) | counts as `phrase` (data-language IME on) |

Grammar fields in inflection files are always left-to-right (in vocabulary files grammar follows the data direction). Whenever a body line has no field state, the active input method is deactivated; edit mode stays on across the whole inflection body.

Keys in inflection files:

| Key | Lemma / form line | `## tags` line | `=== id ===` line | `//` comment line | blank line |
| --- | --- | --- | --- | --- | --- |
| `TAB` | cycles fields (lemma: phrase, grammar, transcription, translation, notes; form: phrase, grammar, transcription, notes), creating missing field text ` {}`, ` []`, ` = `, ` ()`; empty `{}`/`[]` are removed as in vocabulary | goes to the end of the line | goes to the start of the next line | inserts a TAB character | `indent-for-tab-command` |
| `M-RET` | opens a new empty form line below (data-language IME on) | same | same | does nothing | does nothing |
| `C-u M-RET` | opens a `## ` line below and puts point after it (grammar field) | same | same | does nothing | does nothing |
| `C-c d` | looks up the phrase (on a form line the phrase region includes any ` = x` text) | `user-error` | `user-error` | `user-error` | `user-error` |

### `src/dpurge/dpurge-dictionary.el`

This is a simple dictionary UI stub.

It currently does not call a real external dictionary backend.

Important functions:

- `dpurge-dictionary-open` — opens or reuses a `*Dictionary*` buffer
- `dpurge-dictionary-send` — appends text to that buffer
- `dpurge-dictionary-lookup` — formats a lookup message using the word, language, and script

Right now a lookup produces output like:

```text
Looking up שלום in language=heb script=hebr
```

## Expected Markdown format

The editor currently understands several structured block families.

### Vocabulary

```md
{start-vocabulary lang=heb script=hebr}
שלום {N} [šālōm] = pokój (uwaga)
{end-vocabulary}
```

Field order:

- `phrase`
- `grammar`
- `transcription`
- `translation`
- `notes`

### Models

```md
{start-models lang=cmn script=hans}
越…越… [yuè… yuè…] = im bardziej… tym bardziej…
{end-models}
```

Field order:

- `phrase`
- `transcription`
- `translation`
- `notes`

### Questions

```md
{start-questions lang=cmn script=hans}
为什么 [wèishénme] = 因为 [yīnwèi]
{end-questions}
```

Field order:

- `question`
- `question-transcription`
- `answer`
- `answer-transcription`

### Text and dialog

```md
{start-text as=source lang=cmn script=hans}
你好
{end-text}

{start-dialog as=translation lang=lat script=latn}
@A:
  Witaj.
{end-dialog}
```

`text` and `dialog` do not use structured TAB field-cycling. Their IME behavior is driven by `as=`:

- `source` → phrase IME
- `transcription` → transcription IME
- `translation` → no IME
- `grammar` → no IME

### Parallel

```md
{start-parallel lang=ara script=arab}
مرحبا
---
hello
---
marhaba
===
شكرا
---
thanks
{end-parallel}
```

A record splits on every lone `---` line into up to three fields — **source**,
**translation**, **transcription** (the last two optional). Records are
separated by a lone `===` line. Field-driven behavior:

- `source` → the marker's `lang=`/`script=` IME, font, and text direction
- `translation` → no IME (book language), text direction **forced left-to-right** regardless of the source's own script
- `transcription` → the source language's transcription IME, text direction **forced left-to-right**

`TAB` inserts the next `---` field separator and moves into it; `M-RET` starts a
new record (`===`). A 4th+ `---` field is absorbed into the transcription.

### Parallel Dialog

```md
{start-parallel-dialog lang=ara script=arab}
**Ahmad**: مرحبا
---
**Ahmad**: hello
---
**Ahmad**: marhaba
{end-parallel-dialog}
```

`{start-parallel-dialog}` shares `parallel`'s exact row/field grammar
(`---` field separators, `===` record separators) and editing behavior
(`TAB`, `M-RET`, field-driven IME/direction) — the only difference is that
each field holds a dialog turn or heading instead of plain prose, and
`as=` is not accepted (both columns' languages are already fixed by
field position).

### PhraseForge files

`*.ff` files do not use `{start-...}` markers. After the YAML preamble, `type: vocabulary` files use the Vocabulary line syntax above, and `type: inflection` files use `=== id ===` entries with a lemma line, `## tags` lines, form lines `form {tags} [transcription] (notes)` and `//` comments; see `dpurge-phraseforge-mode` and "Inflection tables" above.

## Typical control flow

When you open a Markdown file:

1. `src/init.el` loads `src/dpurge.el`
2. `src/dpurge.el` requires `dpurge-lang`
3. `dpurge-lang` loads the Markdown, structured editing, and dictionary modules
4. entering `markdown-mode` or `markdown-ts-mode` runs `dpurge-markdown-blocks-setup`
5. moving point updates block detection and field-specific IME state
6. inside a structured block, `TAB` may insert/move between fields depending on the block type
7. inside a vocabulary block, `C-c d` runs `dpurge-vocabulary-lookup`
8. the dictionary buffer opens and shows the lookup request

## Installation assumptions

The current code assumes your live Emacs uses symlinks under `~/.emacs.d/`, especially:

- `~/.emacs.d/init.el`
- `~/.emacs.d/dpurge.el`
- `~/.emacs.d/dpurge/`
- `~/.emacs.d/ffime/` (the `ff-ime` repository, installed for development with `task install` there; it provides the input methods)
- `~/.emacs.d/public/` when present

It also assumes your main startup file loads `~/.emacs.d/init.el`.

For example, `~/.emacs` can contain:

```elisp
(load (expand-file-name "~/.emacs.d/init.el") nil t)
```

The repository also provides cross-platform tasks in `Taskfile.yml`:

- `task install`
- `task uninstall`
- `task doctor`
- `task test`

## Limitations / next steps

Current limitations:

- dictionary lookup is only a stub
- ERT tests run in batch Emacs and cannot exercise interactive input or IME key handling; real keyboard IME input and font rendering are checked by hand
- block parsing is regex-based and line-oriented
- some structured editing logic is still duplicated across block types
- `dpurge.el` uses `~/.emacs.d/...` paths directly

Possible improvements:

- connect `dpurge-dictionary-lookup` to a real dictionary package or API
- continue refactoring toward a more generic field-parsing/navigation engine
- make paths repo-relative or package-relative instead of home-directory-specific
- add more ERT tests for real file opening and point motion
