#!/usr/bin/env bash
#
# Behavioral parity tests for sed-dispatch. Every test runs the dispatcher
# and /usr/bin/sed on identical argv (plus identical stdin / file state)
# and compares the full (stdout, stderr-shape, exit-status, file-effect)
# tuple. Anything diverging is a failure.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DISPATCH="$SCRIPT_DIR/sed-dispatch"
REAL_SED="/usr/bin/sed"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

pass=0
fail=0

check() {
    local label="$1"; shift
    local want="$1"; shift
    local got="$1"; shift
    if [ "$want" = "$got" ]; then
        pass=$((pass+1))
        echo "PASS: $label"
    else
        fail=$((fail+1))
        echo "FAIL: $label"
        echo "  want: $(printf '%q' "$want")"
        echo "  got:  $(printf '%q' "$got")"
    fi
}

# Run a command, capture (stdout, stderr-shape, exit) as one blob.
# stderr-shape = "err" if stderr non-empty, "" otherwise (to avoid depending on
# specific error strings that differ between sed and sd).
run_tuple() {
    local stdout_file stderr_file ec
    stdout_file="$TMPDIR/out.$$.$RANDOM"
    stderr_file="$TMPDIR/err.$$.$RANDOM"
    "$@" > "$stdout_file" 2> "$stderr_file"
    ec=$?
    local stderr_shape=""
    [ -s "$stderr_file" ] && stderr_shape="err"
    printf 'EC=%d\n---OUT---\n%s\n---ERR---\n%s' "$ec" "$(cat "$stdout_file")" "$stderr_shape"
    rm -f "$stdout_file" "$stderr_file"
}

run_tuple_stdin() {
    local input="$1"; shift
    local stdout_file stderr_file ec
    stdout_file="$TMPDIR/out.$$.$RANDOM"
    stderr_file="$TMPDIR/err.$$.$RANDOM"
    printf '%s' "$input" | "$@" > "$stdout_file" 2> "$stderr_file"
    ec=$?
    local stderr_shape=""
    [ -s "$stderr_file" ] && stderr_shape="err"
    printf 'EC=%d\n---OUT---\n%s\n---ERR---\n%s' "$ec" "$(cat "$stdout_file")" "$stderr_shape"
    rm -f "$stdout_file" "$stderr_file"
}

# Run both sed and dispatch on file input, compare tuples.
compare_stdout_file() {
    local label="$1"; shift
    local content="$1"; shift
    local tmp_real="$TMPDIR/real.$RANDOM"
    local tmp_disp="$TMPDIR/disp.$RANDOM"
    printf '%s' "$content" > "$tmp_real"
    printf '%s' "$content" > "$tmp_disp"
    local want got
    want=$(run_tuple "$REAL_SED" "$@" "$tmp_real")
    got=$(run_tuple "$DISPATCH" "$@" "$tmp_disp")
    check "$label" "$want" "$got"
}

compare_stdin() {
    local label="$1"; shift
    local content="$1"; shift
    local want got
    want=$(run_tuple_stdin "$content" "$REAL_SED" "$@")
    got=$(run_tuple_stdin "$content" "$DISPATCH" "$@")
    check "$label" "$want" "$got"
}

compare_inplace() {
    local label="$1"; shift
    local content="$1"; shift
    local tmp_real="$TMPDIR/realip.$RANDOM"
    local tmp_disp="$TMPDIR/dispip.$RANDOM"
    printf '%s' "$content" > "$tmp_real"
    printf '%s' "$content" > "$tmp_disp"
    local want got
    want=$(run_tuple "$REAL_SED" "$@" "$tmp_real"; echo "---FILE---"; cat "$tmp_real")
    got=$(run_tuple "$DISPATCH" "$@" "$tmp_disp"; echo "---FILE---"; cat "$tmp_disp")
    check "$label" "$want" "$got"
}

# ========== fast-path literal substitutions ==========

compare_stdin \
    "stdin literal s///g" \
    $'foo bar\n' \
    's/bar/BAR/g'

compare_inplace \
    "in-place (BSD ext) literal s///g" \
    $'one two three\n' \
    -i '' 's/two/TWO/g'

# -E no-op on literal
compare_inplace \
    "-E accepted on literal in-place" \
    $'abc\n' \
    -E -i '' 's/abc/XYZ/g'

# Multi-file in-place
cp_real_a="$TMPDIR/mra"; cp_real_b="$TMPDIR/mrb"
cp_disp_a="$TMPDIR/mda"; cp_disp_b="$TMPDIR/mdb"
printf 'x=1\n' > "$cp_real_a"; printf 'x=1\n' > "$cp_real_b"
printf 'x=1\n' > "$cp_disp_a"; printf 'x=1\n' > "$cp_disp_b"
"$REAL_SED" -i '' 's/x=1/x=2/g' "$cp_real_a" "$cp_real_b"
"$DISPATCH" -i '' 's/x=1/x=2/g' "$cp_disp_a" "$cp_disp_b"
check "multi-file in-place (a)" "$(cat "$cp_real_a")" "$(cat "$cp_disp_a")"
check "multi-file in-place (b)" "$(cat "$cp_real_b")" "$(cat "$cp_disp_b")"

# ========== fallback cases — must produce identical tuples ==========

# sed 's/…/g' file (stdout mode with file arg) — must fall back.
compare_stdout_file \
    "stdout mode with file arg (fallback)" \
    $'hello world\n' \
    's/world/there/g'

# No /g
compare_stdin \
    "no /g (fallback)" \
    $'aa bb aa cc\n' \
    's/aa/XX/'

# /i case-insensitive
compare_stdin \
    "/gi (fallback)" \
    $'Hello HELLO hello\n' \
    's/hello/hi/gi'

# Alt delimiter
compare_stdin \
    "alt delim s|…|…| (fallback)" \
    $'/usr/local/bin\n' \
    's|/usr/local|/opt|g'

# Address range
compare_stdin \
    "address range 2,3d (fallback)" \
    $'one\ntwo\nthree\nfour\n' \
    '2,3d'

# Non-s command
compare_stdin \
    "delete /pat/d (fallback)" \
    $'one\ntwo\nthree\n' \
    '/two/d'

# Multiple -e
compare_stdin \
    "multiple -e (fallback)" \
    $'a\nb\nc\n' \
    -e 's/a/A/g' -e 's/b/B/g'

# Regex metachar . in pattern
compare_stdin \
    "regex metachar . (fallback)" \
    $'abc\naXc\n' \
    's/a.c/Z/g'

# BRE quantifier
compare_stdin \
    "BRE \\{2\\} (fallback)" \
    $'aaa bb cccc\n' \
    's/a\{2\}/X/g'

# ERE quantifier
compare_stdin \
    "ERE a+ with -E (fallback)" \
    $'aaa bb\n' \
    -E 's/a+/X/g'

# & in replacement
compare_stdin \
    "replacement & (fallback)" \
    $'foo\n' \
    's/foo/<&>/g'

# Backref
compare_stdin \
    "replacement \\1 with capture (fallback)" \
    $'abc123\n' \
    -E 's/([a-z]+)([0-9]+)/\2\1/g'

# Pattern starts with -
compare_stdin \
    "pattern starts with - (fallback)" \
    $'hello -n world\n' \
    's/-n/[flag]/g'

# Empty pattern
compare_stdin \
    "empty pattern s//x/g (fallback)" \
    $'foo\n' \
    's//x/g'

# -f script
printf 's/x/Y/g\n' > "$TMPDIR/script.sed"
compare_stdin \
    "-f script file (fallback)" \
    $'x x x\n' \
    -f "$TMPDIR/script.sed"

# -i with non-empty backup extension (BSD requires this style)
printf 'alpha\n' > "$TMPDIR/bk_real"
printf 'alpha\n' > "$TMPDIR/bk_disp"
"$REAL_SED" -i '.bak' 's/alpha/beta/g' "$TMPDIR/bk_real"
"$DISPATCH" -i '.bak' 's/alpha/beta/g' "$TMPDIR/bk_disp"
check "-i '.bak' file contents" "$(cat "$TMPDIR/bk_real")" "$(cat "$TMPDIR/bk_disp")"
check "-i '.bak' backup exists" \
    "$([ -f "$TMPDIR/bk_real.bak" ] && echo yes || echo no)" \
    "$([ -f "$TMPDIR/bk_disp.bak" ] && echo yes || echo no)"

# ========== parity on error cases ==========

# Invalid regex
compare_stdin \
    "invalid regex '[' (fallback, both error)" \
    $'x\n' \
    's/[/X/g'

# Missing file
want=$(run_tuple "$REAL_SED" 's/x/Y/g' /nonexistent/file)
got=$(run_tuple "$DISPATCH" 's/x/Y/g' /nonexistent/file)
check "missing file (fallback, both error)" "$want" "$got"

# ========== sd missing: dispatcher must behave as pure sed ==========

# Run the dispatcher itself under a PATH without sd. Dispatcher does
# `command -v sd` at startup; if it can't find sd, it exec's real sed.
want=$(run_tuple_stdin $'hello\n' "$REAL_SED" 's/hello/hi/g')
got=$(PATH="/usr/bin:/bin" run_tuple_stdin $'hello\n' "$DISPATCH" 's/hello/hi/g')
check "sd-missing fallback (PATH without sd)" "$want" "$got"

echo
echo "Results: $pass passed, $fail failed"
exit $fail
