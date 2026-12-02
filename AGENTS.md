# AGENTS.md

## Purpose
This repo contains an Emacs setup for editing structured language-learning Markdown.

Main active code lives in `src/`.
Legacy / archived files live in `old/` and should not be edited unless explicitly requested.

## Important paths
- `README.md` — human-facing project overview; keep it synchronized with current code and block support
- `src/init.el` — bootstrap init
- `src/dpurge.el` — main Emacs config
- `src/dpurge/dpurge-lang.el` — mode/keybinding glue
- `src/dpurge/dpurge-lang-fonts.el` — font (family, height) per script; table `dpurge-lang-fonts-config`
- `src/dpurge/dpurge-fields.el` — shared field state + IME/direction/font setup (`dpurge-field-*`)
- `src/dpurge/dpurge-entries.el` — shared entry parsing, TAB navigation, edit minor mode, lookup (`dpurge-field-*`)
- `src/dpurge/dpurge-markdown-mode.el` — Markdown block detection and hooks only
- `src/dpurge/dpurge-phraseforge-mode.el` — major mode for `*.ff` files; reads the YAML preamble and reuses the markdown field/IME code
- `src/dpurge/dpurge-ime-config.el` — language/script → field IME config
- `src/dpurge/dpurge-schema-config.el` — block transition schemas
- `src/dpurge/ime/*.el` — IME implementations
- `test/dpurge/markdown-test.el` — block/navigation tests
- `test/dpurge/ime-test.el` — IME/config tests
- `test/dpurge/fonts-test.el` — script font tests
- `test/dpurge/phraseforge-test.el` — `.ff` mode tests
- `test/dpurge/test-setup.el` — shared test setup
- `test/run-tests.el` — suite entrypoint
- `Taskfile.yml` — `install`, `uninstall`, `doctor`, `test`

## How to validate
Always run after changes:

```sh
task test
```

This runs:

```sh
emacs --batch -Q -L ./src/dpurge -L ./src/dpurge/ime -l test/run-tests.el -f ert-run-tests-batch-and-exit
```

If you change install logic, also consider:

```sh
task doctor
```

## Architecture notes
Structured Markdown blocks currently supported:
- `vocabulary`
- `models`
- `questions`
- `text` with `as=source|transcription|translation|grammar`
- `dialog` with `as=source|transcription|translation|grammar`
- `parallel`

Field/IME behavior is split like this:
- block schema transitions: `src/dpurge/dpurge-schema-config.el`
- language/script IME mapping: `src/dpurge/dpurge-ime-config.el`
- runtime parsing + navigation: `src/dpurge/dpurge-entries.el`; Markdown block detection: `src/dpurge/dpurge-markdown-mode.el`
- fonts per script: `src/dpurge/dpurge-lang-fonts.el`

## Editing rules
- Keep changes small and local.
- Prefer extending config files over hardcoding new language logic in multiple places.
- Do not reintroduce legacy `jdp-` names in active `src/` code unless explicitly asked.
- IME names in active code should use `dpurge-` prefix for custom IMEs.
- When renaming fields or schemas, update both runtime code and tests.

## Current naming conventions
Custom IMEs:
- file names are short, e.g. `heb.el`, `urd.el`, `zho-pinyin.el`
- provided input method names are `dpurge-*`, e.g. `dpurge-heb`

Structured state variables are now markdown-generic, not vocabulary-specific.

## PhraseForge `.ff` files
- `dpurge-phraseforge-mode` must not require `dpurge-markdown-mode`; shared code belongs in `dpurge-fields.el`/`dpurge-entries.el`.
- `dpurge-phraseforge-mode` is auto-selected for `*.ff` (see `dpurge-lang.el`); preamble = lines before the first blank line.
- Supported `type:` values live in `dpurge-phraseforge-document-types` (`vocabulary`, and `dialog`/`text` as a single `source` field); rows are `(type block-type as)`; add a row to support another type that has a matching block type.
- The translation field uses the preamble's `translation:` language (`dpurge-field-translation-lang`/`-script`).

## Common pitfalls
- `src/dpurge/dpurge-entries.el` and `dpurge-markdown-mode.el` are sensitive to parenthesis mistakes; run tests immediately after edits.
- `questions` uses field names:
  - `question`
  - `question-transcription`
  - `answer`
  - `answer-transcription`
- `text` and `dialog` blocks do not use tab-cycling, only IME switching by `as=`.
- When block support changes, update `README.md` and `AGENTS.md` together so the docs stay aligned.
- `parallel` fields are **multi-line**: field boundaries are lone `---` lines (exactly `^---$`) and record boundaries are lone `===` lines (exactly `^===$`). These are NOT markdown thematic breaks (`***`, `----`, `- - -` etc.) — only the exact 3-character forms count, matching the cli-tools parser byte-for-byte. The `transcription` (and `translation`) fields in parallel blocks are force-pinned **left-to-right** via the schema `:field-directions` key, even when the source language is RTL. This override is `parallel`-only; vocabulary/models/questions/text/dialog are unaffected.
- Windows install uses PowerShell symlinks; Unix install uses `ln -sfn`.

## Preferred next-step style
If refactoring, do it incrementally:
1. extract one helper
2. run `task test`
3. extract the next helper

Avoid large parser rewrites in one shot.
