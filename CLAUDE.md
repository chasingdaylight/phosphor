# Phosphor

Pointers and unwritten rules only; don't repeat the docs or source here.

## Look up

- Design, layout, branches: `docs/development.md`, before a first change
- Behavior: `docs/readme.md` lists the pages; guesses about the original are in `docs/shows.md`
- Purpose of a source file: its first lines
- Show commands: `src/show/parse.zig` (syntax), `src/show/apply.zig` (effect)
- Data origins and terms: `src/data/sources.csv`, `sources.md`, `licenses.md`

## Verify

- `zig fmt --check build.zig build src`, `zig build test`, `npx markdownlint-cli2 FILE`, `flake8 FILE`
- Look at visual changes: `phosphor --shot`, `play`, or `still` (see `--help`). Build with `--prefix DIR`; the program in `zig-out` may be running.
- Update the affected page in `docs/`.

## Rules

- Match the Digistar II except for its errors, copyright, or a decision of the user; never for taste.
- No original files or data, and none barred from commercial use, not even single values (Hipparcos, Gaia).
- New data: a row in `sources.csv`, terms in `licenses.md`, source in the file header. List only what is used.
- Other sessions may share the tree; leave their changes alone.

## Style

- American English, except proper names and quotes
- Oxford commas; commas between independent clauses and after introductory words, phrases, and clauses
- Docs and comments: plain, short sentences that read quickly; no filler
- Avoid possessives where possible: `the window title`, not `the window's title`
- Practical names in code, not whimsical ones
