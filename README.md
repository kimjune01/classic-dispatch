# classic-dispatch

Compatibility dispatchers that route common invocations of classic Unix tools to their faster modern replacements, and fall back to the original tools for anything outside a safe subset. Designed for machines shared with LLM coding agents, which tend to emit classic tool names (`find`, `sed`) by reflex.

## The tools

**`find`**: use [`bfs`](https://github.com/tavianator/bfs) directly. No dispatcher needed. `bfs` advertises drop-in compatibility with GNU/BSD `find` and has been verified here for `-name`, `-type`, `-maxdepth`, `-exec`, and boolean operators. Just `alias find=bfs` in your shell.

**`sed`**: use `sed-dispatch` from this repo. `sed` is a small programming language and has no clean drop-in replacement; `sd` handles the common substitution case ~10× faster but has an incompatible CLI and different semantics (in-place by default, no per-line "first match" mode). `sed-dispatch` translates the narrow safe subset to `sd` and hands everything else to `/usr/bin/sed` unchanged.

**`grep`**: alias to `rg` ([ripgrep](https://github.com/BurntSushi/ripgrep)). `rg` handles most `grep` syntax natively — no dispatcher required. Differences in defaults (recursive, `.gitignore`-aware) generally help rather than hurt agent workflows. Just `alias grep=rg`.

## `sed-dispatch` safe subset

Dispatched to `sd`:

| Form | Becomes |
|---|---|
| `sed 's/PAT/REP/g' FILE` | `sd 'PAT' 'REP' < FILE` |
| `sed 's/PAT/REP/g'` (stdin) | `sd 'PAT' 'REP'` |
| `sed -i 's/PAT/REP/g' FILE [FILE…]` | `sd 'PAT' 'REP' FILE [FILE…]` |
| `sed -i '' 's/PAT/REP/g' FILE [FILE…]` | same (BSD `-i ''` syntax) |
| `sed -E 's/PAT/REP/g' …` | same, extended regex (sd uses extended by default) |
| `sed 's/PAT/REP/gi' …` | same with `(?i)` prepended to pattern |

Everything else is passed through to `/usr/bin/sed`:

- `s///` without `/g` (sd has no "first match per line" mode)
- Address ranges (`/pat/d`, `1,5s///`)
- Non-substitution commands (`d`, `p`, `q`, `a`, `i`, `c`, `y`)
- Multiple `-e` commands
- Scripts via `-f file`
- Alternative delimiters (`s|…|…|`, `s#…#…#`)
- Hold-space operations, labels, branches
- Anything the parser doesn't recognize

Fallback is unconditional on ambiguity: when in doubt, exec real `sed`.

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

Original tools still live at `/usr/bin/grep`, `/usr/bin/find`, `/usr/bin/sed` if you need them. `fd` and `sd` are available on PATH for explicit use.

## Tests

```bash
./tests.sh
```

Runs the dispatcher against `/usr/bin/sed` on 13 cases: fast-path substitutions (expected same output) and fallback cases (expected passthrough to real sed). Exit code = number of failures.

## Why

Coding agents trained on a decade of Stack Overflow emit `grep`/`find`/`sed` by reflex. Replacing those invocations with their modern Rust rewrites (`rg`, `fd`, `sd`) gets speedups of 2–100× on common workloads — but `fd` and `sd` have incompatible CLIs, so a naive alias breaks things.

The dispatcher architecture preserves the alias trick on the hot path (simple substitutions, common find patterns) while guaranteeing correctness on the cold path (complex scripts, addresses, non-s commands). Zero retraining on the agent side; no correctness cliff on the user side.
