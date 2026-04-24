# classic-dispatch

Compatibility dispatchers that route common invocations of classic Unix tools to their faster modern replacements, falling back to the originals for anything outside a guaranteed-safe subset. Designed for machines shared with LLM coding agents, which tend to emit classic tool names (`find`, `sed`) by reflex.

## The tools

**`find`**: use [`bfs`](https://github.com/tavianator/bfs) directly. No dispatcher needed. `bfs` advertises drop-in compatibility with GNU/BSD `find` and has been verified here on `-name`, `-type`, `-maxdepth`, `-exec`, and boolean operators. Just `alias find=bfs`.

**`grep`**: alias to [`rg`](https://github.com/BurntSushi/ripgrep). `rg` handles most `grep` syntax natively — no dispatcher required. Differences in defaults (recursive, `.gitignore`-aware) generally help agent workflows. Just `alias grep=rg`.

**`sed`**: use `sed-dispatch` from this repo. Unlike find/grep, `sed` has no clean drop-in replacement — it's a small programming language whose regex dialect (BRE), replacement metacharacters (`&`, `\1`), and command model (addresses, hold space, labels) have no counterpart in [`sd`](https://github.com/chmln/sd). The dispatcher only accepts a narrow, guaranteed-safe subset; everything else is passed through to `/usr/bin/sed` unchanged.

## `sed-dispatch` safe subset

Dispatched to `sd -F` (literal mode) if and only if all of these hold:

- Invocation shape: `sed [-E|-r] 's/PAT/REP/g'` reading from stdin, or `sed -i '' [-E|-r] 's/PAT/REP/g' FILE [FILE …]` writing in place.
- Script uses `/` as delimiter and has flags exactly `g` (no `/i`, no `/p`, no others).
- PAT is non-empty, does not start with `-`, and contains no regex metacharacters: `. * + ? ( ) [ ] { } | ^ $ \`
- REP contains no sed metacharacters: `&` or any backslash sequence.
- If `-i` is present, it must be followed by `''` (the BSD empty-extension form); any other form hands off to real sed.

Under those conditions the dispatcher runs `sd -F -- PAT REP [FILE …]`, which has identical semantics to sed for literal find-and-replace.

Everything else passes through to `/usr/bin/sed` with the original argv unchanged:

- Stdout mode with file args (file-open error behavior differs from sed's)
- Regex patterns or replacement backreferences (BRE vs Rust-regex disagree; `&` and `\1` mean different things in sd)
- Addresses, non-`s` commands, multi-command scripts via `-e` or `-f`
- Alternative delimiters (`s|…|…|`, `s#…#…#`)
- `/i` case-insensitive, hold-space ops, labels, branches
- `-i` with non-empty backup extension
- Anything the parser doesn't recognize

Exit code, stdout, stderr, and file side effects all pass through real sed on fallback.

The motivation for conservatism: sed's BRE vs sd's Rust regex disagree on `+`, `\{…\}`, `\(…\)`, `\b`, and character classes. Sed's `&` and `\1` in the replacement have different meanings in sd (`$0`, `$1`). Naive translation silently produces wrong output on common real-world commands. The narrow fast path sacrifices coverage for guaranteed correctness.

## Install

```bash
./install.sh        # symlinks sed-dispatch into /usr/local/bin
```

Then in `~/.zshrc`:

```bash
alias grep='rg'
alias find='bfs'
alias sed='/usr/local/bin/sed-dispatch'
```

Original tools still live at `/usr/bin/grep`, `/usr/bin/find`, `/usr/bin/sed`. `fd` and `sd` are available on PATH for explicit use.

## Prereqs

- `bfs` (for `find` alias)
- `rg` (ripgrep, for `grep` alias)
- `sd` (for sed-dispatch fast path; dispatcher behaves as pure `sed` if absent)
- `fd` (recommended, for agents that explicitly prefer modern syntax)

On macOS: `brew install bfs ripgrep sd fd`.

## Tests

```bash
./tests.sh
```

25 test cases covering fast-path literals (identical output expected) and fallback cases (passthrough to real sed). Exit code = number of failures.

Test categories:
- Fast path: stdout / stdin / in-place / multi-file in-place / -E no-op
- Fallback correctness: no /g, /gi, alt delimiters, addresses, non-s commands, multi -e, regex metachars, BRE quantifiers, ERE quantifiers, `&` in replacement, `\1` backref, pattern starting with `-`, empty pattern, `-f` script, `-i` with backup extension
- Parity: exit code on invalid regex, exit code on missing file, behavior when `sd` is unavailable

## Why this architecture

Coding agents trained on a decade of shell Q&A emit `grep`/`find`/`sed` by reflex. A naive `alias` to the modern replacement works for `rg` and (per verification) `bfs`, but breaks for `sd` because the regex and replacement dialects differ. A dispatcher preserves the alias pattern — zero agent retraining on the common case — while guaranteeing correctness through a conservative fast-path gate and unconditional fallback.

The fast path covers literal find-and-replace, which is the most common agent sed usage (e.g., `sed -i '' 's/localhost:3000/localhost:8080/g' config.json`). Anything more complex stays on real sed, so no silent-failure mode ever corrupts a file.
