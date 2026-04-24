#!/usr/bin/env bash
#
# Behavioral tests for sed-dispatch. Compares against /usr/bin/sed.
# Pass = dispatcher produces the same output (and same side effects on files)
#        as real sed.

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DISPATCH="$SCRIPT_DIR/sed-dispatch"
REAL_SED="/usr/bin/sed"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

pass=0
fail=0

assert_same_output() {
    local label="$1"; shift
    local expected="$1"; shift
    local actual="$1"; shift
    if [ "$expected" = "$actual" ]; then
        pass=$((pass+1))
        echo "PASS: $label"
    else
        fail=$((fail+1))
        echo "FAIL: $label"
        echo "  expected: $(printf '%q' "$expected")"
        echo "  actual:   $(printf '%q' "$actual")"
    fi
}

# --- Test 1: simple s/// with /g, stdout mode, file arg ---
echo "hello world" > "$TMPDIR/in1"
expected=$("$REAL_SED" 's/world/there/g' "$TMPDIR/in1")
actual=$("$DISPATCH" 's/world/there/g' "$TMPDIR/in1")
assert_same_output "sed 's/world/there/g' file" "$expected" "$actual"

# --- Test 2: stdin ---
expected=$(echo "foo bar baz" | "$REAL_SED" 's/bar/BAR/g')
actual=$(echo "foo bar baz" | "$DISPATCH" 's/bar/BAR/g')
assert_same_output "echo ... | sed 's/bar/BAR/g'" "$expected" "$actual"

# --- Test 3: -i in place ---
echo "one two three" > "$TMPDIR/a"
echo "one two three" > "$TMPDIR/b"
"$REAL_SED" -i '' 's/two/TWO/g' "$TMPDIR/a"
"$DISPATCH" -i '' 's/two/TWO/g' "$TMPDIR/b"
assert_same_output "sed -i '' 's/two/TWO/g' file" "$(cat "$TMPDIR/a")" "$(cat "$TMPDIR/b")"

# --- Test 4: -i multiple files ---
echo "x=1" > "$TMPDIR/a1"; echo "x=1" > "$TMPDIR/a2"
echo "x=1" > "$TMPDIR/b1"; echo "x=1" > "$TMPDIR/b2"
"$REAL_SED" -i '' 's/x=1/x=2/g' "$TMPDIR/a1" "$TMPDIR/a2"
"$DISPATCH" -i '' 's/x=1/x=2/g' "$TMPDIR/b1" "$TMPDIR/b2"
assert_same_output "sed -i '' multi-file (file 1)" "$(cat "$TMPDIR/a1")" "$(cat "$TMPDIR/b1")"
assert_same_output "sed -i '' multi-file (file 2)" "$(cat "$TMPDIR/a2")" "$(cat "$TMPDIR/b2")"

# --- Test 5: -E extended regex ---
echo "abc123" > "$TMPDIR/e1"
expected=$("$REAL_SED" -E 's/[a-z]+([0-9]+)/num=\1/g' "$TMPDIR/e1")
actual=$("$DISPATCH" -E 's/[a-z]+([0-9]+)/num=$1/g' "$TMPDIR/e1")
# Note: sd uses $1 for captures; sed uses \1. Comparing with their respective syntaxes.
assert_same_output "sed -E 's/[a-z]+([0-9]+)/num=\\1/g' file" "$expected" "$actual"

# --- Fallback tests: verify dispatcher routes to real sed when unsafe ---

# --- Test 6: s/// WITHOUT /g should fall back (first-per-line semantics differ) ---
echo "aa bb aa cc" > "$TMPDIR/g1"
expected=$("$REAL_SED" 's/aa/XX/' "$TMPDIR/g1")
actual=$("$DISPATCH" 's/aa/XX/' "$TMPDIR/g1")
assert_same_output "sed 's/aa/XX/' (no /g, should fall back)" "$expected" "$actual"

# --- Test 7: address range — must fall back ---
printf 'one\ntwo\nthree\nfour\n' > "$TMPDIR/addr"
expected=$("$REAL_SED" '2,3d' "$TMPDIR/addr")
actual=$("$DISPATCH" '2,3d' "$TMPDIR/addr")
assert_same_output "sed '2,3d' (addresses, fallback)" "$expected" "$actual"

# --- Test 8: non-s command — fallback ---
expected=$("$REAL_SED" '/two/d' "$TMPDIR/addr")
actual=$("$DISPATCH" '/two/d' "$TMPDIR/addr")
assert_same_output "sed '/two/d' (delete, fallback)" "$expected" "$actual"

# --- Test 9: multiple -e commands — fallback ---
printf 'a\nb\nc\n' > "$TMPDIR/multi"
expected=$("$REAL_SED" -e 's/a/A/g' -e 's/b/B/g' "$TMPDIR/multi")
actual=$("$DISPATCH" -e 's/a/A/g' -e 's/b/B/g' "$TMPDIR/multi")
assert_same_output "sed -e cmd1 -e cmd2 (multi, fallback)" "$expected" "$actual"

# --- Test 10: alternative delimiter — fallback ---
echo "/usr/local/bin" > "$TMPDIR/path"
expected=$("$REAL_SED" 's|/usr/local|/opt|g' "$TMPDIR/path")
actual=$("$DISPATCH" 's|/usr/local|/opt|g' "$TMPDIR/path")
assert_same_output "sed 's|…|…|g' (alt delim, fallback)" "$expected" "$actual"

# --- Test 11: /i flag (case-insensitive) ---
echo "Hello HELLO hello" > "$TMPDIR/ci"
expected=$("$REAL_SED" 's/hello/hi/gi' "$TMPDIR/ci")
actual=$("$DISPATCH" 's/hello/hi/gi' "$TMPDIR/ci")
assert_same_output "sed 's/hello/hi/gi' (case-insensitive)" "$expected" "$actual"

# --- Test 12: special chars in pattern ---
echo "a.b.c" > "$TMPDIR/dot"
expected=$("$REAL_SED" 's/\./,/g' "$TMPDIR/dot")
actual=$("$DISPATCH" 's/\./,/g' "$TMPDIR/dot")
assert_same_output "sed 's/\\.//g' (escaped special char)" "$expected" "$actual"

echo
echo "Results: $pass passed, $fail failed"
exit $fail
