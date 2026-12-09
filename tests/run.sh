#!/bin/bash
# Checks are passed as strings and eval'd on purpose.
# shellcheck disable=SC2016,SC2034
# Runs quiet-spotlight against a fake home and a scratch plist. No sudo, no system changes.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
QS="$HERE/../quiet-spotlight"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fails=0
ok()   { printf '  ok    %s\n' "$1"; }
bad()  { printf '  FAIL  %s\n' "$1"; fails=$((fails + 1)); }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }
excl() { local i=0 v; while v="$(plutil -extract "Exclusions.$i" raw -o - "$PL" 2>/dev/null)"; do echo "$v"; i=$((i+1)); done; }
newplist() { echo '{}' | plutil -convert xml1 -o "$1" -; }
addx() { plutil -insert Exclusions -string "$2" -append "$1"; }
resetx() { plutil -remove Exclusions "$PL" 2>/dev/null; plutil -insert Exclusions -array "$PL"; local p; for p in "$@"; do addx "$PL" "$p"; done; }
has()  { excl | grep -qxF "$1"; }

H="$T/home/Jane O'Neil"           # space + straight apostrophe in the path
PL="$T/VolumeConfiguration.plist"
mkdir -p "$H/.claude" "$H/.codex" "$H/Library/Application Support/Claude" "$H/.nvm" \
         "$H/Library/Caches" "$H/.cache" "$H/Development" "$H/Pictures"
# existing config: one exclusion the user made themselves, plus an unrelated key
newplist "$PL"; plutil -insert ConfigurationVersion -integer 3 "$PL"; resetx "$H/Pictures" "$H/.codex"

run() { "$QS" --home "$H" --plist "$PL" "$@"; }

echo "scan"
out="$(run scan 2>&1)"
check "scan lists Claude Code"            'grep -q "Claude Code" <<<"$out"'
check "scan shows .codex as excluded"     'grep -q "\.codex.*excluded" <<<"$out"'
check "scan does not list projects"       '! grep -q "~/Development" <<<"$out"'
check "scan changes nothing"              '[ "$(excl | wc -l | tr -d " ")" = 2 ]'

echo "apply --only agents"
run apply --only agents >/dev/null 2>&1
check "adds .claude"                      'has "$H/.claude"'
check "adds path with spaces"             'has "$H/Library/Application Support/Claude"'
check "skips toolchains"                  '! has "$H/.nvm"'
check "no duplicate .codex"               '[ "$(excl | grep -cxF "$H/.codex")" = 1 ]'

echo "apply (all) twice"
run apply >/dev/null 2>&1
n1="$(excl | wc -l | tr -d ' ')"
run apply >/dev/null 2>&1
n2="$(excl | wc -l | tr -d ' ')"
check "adds toolchains + caches"          'has "$H/.nvm" && has "$H/Library/Caches" && has "$H/.cache"'
check "idempotent"                        '[ "$n1" = "$n2" ]'
check "projects untouched by default"     '! has "$H/Development"'
check "unrelated keys kept"               '[ "$(plutil -extract ConfigurationVersion raw -o - "$PL")" = 3 ]'
check "plist still valid"                 'plutil -lint "$PL" >/dev/null'
check "backup written"                    'ls "$T"/.quiet-spotlight/VolumeConfiguration-*.plist >/dev/null 2>&1'

echo "apply --include-projects"
run apply --include-projects >/dev/null 2>&1
check "adds ~/Development"                'has "$H/Development"'

echo "child of an excluded folder is skipped"
resetx "$H/Library"
rm -f "$T/.quiet-spotlight/added.txt"
run apply --only caches >/dev/null 2>&1
check "Library/Caches not added under Library" '! has "$H/Library/Caches"'

echo "undo"
resetx "$H/Pictures"
rm -f "$T/.quiet-spotlight/added.txt"
run apply --include-projects >/dev/null 2>&1
run undo >/dev/null 2>&1
check "removes everything it added"       '[ "$(excl)" = "$H/Pictures" ]'
check "keeps user exclusion"              'has "$H/Pictures"'
check "plist valid after undo"            'plutil -lint "$PL" >/dev/null'
out="$(run undo 2>&1)"
check "second undo is a no-op"            'grep -q "Nothing to undo" <<<"$out"'

echo "bad input fails closed"
printf 'not a plist' > "$T/bad.plist"
"$QS" --home "$H" --plist "$T/bad.plist" apply >/dev/null 2>&1
check "invalid plist rejected, untouched" '[ "$(cat "$T/bad.plist")" = "not a plist" ]'
newplist "$T/weird.plist"; plutil -insert Exclusions -string oops "$T/weird.plist"
"$QS" --home "$H" --plist "$T/weird.plist" apply >/dev/null 2>&1
check "non-array Exclusions rejected"     '[ "$(plutil -extract Exclusions raw -o - "$T/weird.plist")" = oops ]'
"$QS" --only 'agents;rm' scan >/dev/null 2>&1
check "bad --only rejected"               '[ $? -ne 0 ]'

echo
if [ "$fails" -eq 0 ]; then echo "all tests passed"; else echo "$fails test(s) failed"; exit 1; fi
