---
name: bxos-boxlang-gotchas
description: BoxLang and MatchBox pitfalls hit while writing BxOS CLI classes, plus the DocBox and test conventions.
---

# BoxLang gotchas

- A backslash is not an escape character. Write the regex `"\S"` or `"\."` with one backslash in the file. Two backslashes match a literal backslash.
- `arrayAppend` takes exactly two arguments. Merge arrays with a loop.
- `getAbsolutePath` does not exist. Use `expandPath`.
- A class method named `find` shadows the builtin. Name it `byId` or similar.
- Build structs by assignment. Avoid `{ "#key#": v }`.
- A `#` in a string starts an interpolation in BoxLang. Write `##` for a literal hash (`"##00ff78"`, `"##!/bin/sh"`). A lone `#` passes MatchBox but fails `boxlang check`, which CI runs. A class needs no name (`class {`): `class Name {` makes an annotation.
- Do not write `a ?: function() {...}`: the BoxLang JVM rejects a function literal after `?:`. Put the function in a variable first.
- The Luau structural test counts the word `do` (even as a field name) as a block opener. Do not use it as a field name in `.luau`.
- Do not name a variable `does`, `contains` or another operator word. BoxLang 1.20 reads `does` as "does not contain" and fails only when the line runs; 1.21 accepts it.
- CI and users run the services on the released BoxLang. Test with that one too, not only with the snapshot.
- Indent with tabs. `scripts/format.sh` rewrites and `--check` enforces tabs and trailing newlines.
- In MatchBox, `new Neighbour()` for a class in the same package can fail with "Can only instantiate classes" (seen inside `try` in `Plugins.bx`). Write the full path: `new bxos.models.plugins.PluginFolder()`.
- MatchBox regular expressions have no look-ahead or look-behind.
- An error thrown with only a message has no `type` key in MatchBox. Read it as `e.type ?: ""`.

## Conventions

- DocBox on every new or changed function and class, public or private (AGENTS.md). One-sentence summary, `@param` for every argument, `@return`.
- New command: route in `src/bxos/Entry.bx`, add it to `website/docs/reference/cli.json`, run `bootstrap/gen-docs.sh`, add a `tests/*-test.sh` (built on `tests/lib/harness.sh`: `stub`, `fail`, `code`) and list it in the run step of `.github/workflows/ci.yml`. The syntax check finds the new script by itself.
- `.bxs` tests run as `(cd src && $M ../tests/X_test.bxs)` with `M=$(realpath .cache/matchbox-src/*/target/debug/matchbox)`.
- Mutating commands need `--yes`, `--dry-run` shows the plan, `--json` prints `{command, data, exit, ok, ...}`. Exit codes: 0 ok, 2 usage, 4 precondition, 5 needs admin, 6 the command failed.
- Build: `scripts/dev-build.sh` produces `dist/bxos`.
