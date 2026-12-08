#!/usr/bin/env bash
# Analysis, formatting and secret gates for the pubnub package, with compact findings. Runs from any directory.
#   .scripts/agent-check.sh [--changed]   default: skip when nothing relevant is uncommitted; otherwise CI gates
#                                         for lib/, errors in test/ and example/, test-discovery rules for changed
#                                         tests, and a key scan of every changed file. Committed work is invisible.
#   .scripts/agent-check.sh --all         the same over the whole package and every test file
#   .scripts/agent-check.sh --file <path> one file: key scan; for a .dart file under pubnub/lib, test or example also
#                                         analyzer findings and test discovery (used by post-edit.sh)
# Pass: one line. Fail: up to 15 findings, the total, and the path of the full analyzer log.
# Exit: 0 clean, 1 findings, 2 blocked (dart missing, packages not fetched, or the analyzer itself failed).
set -u

root=$(cd "$(dirname "$0")/.." && pwd -P)
pkg="$root/pubnub"
mode=changed
file=
case "${1:---changed}" in
  --changed) ;;
  --all) mode=all ;;
  --file) mode=file; file=${2:-}; [ -n "$file" ] || { echo "usage: agent-check.sh --file <path>"; exit 2; } ;;
  *) echo "usage: agent-check.sh [--changed|--all|--file <path>]"; exit 2 ;;
esac

# A real PubNub key: pub-c- or sub-c- followed by a UUID, or sec-c- followed by a long token.
# Placeholders such as "demo" or "sec-c-..." in docs do not match.
key_re='(pub|sub)-c-[0-9a-f]{8}-[0-9a-f]{4}-|sec-c-[A-Za-z0-9]{20,}'

# Prints "<path>:<line>: ..." for each line in the given repo-relative files that holds a real-looking key.
secret_findings() {
  local rel
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    case "${rel##*/}" in .env|.env.*) continue ;; esac
    [ -f "$root/$rel" ] || continue
    grep -nE "$key_re" "$root/$rel" 2>/dev/null | cut -d: -f1 | while IFS= read -r n; do
      echo "$rel:$n: looks like a real PubNub key; read keys from the environment and never commit them."
    done
  done
}

# Which files to scan for keys, which test files to check for discovery rules, and whether to analyze at all
analyze=1
case "$mode" in
  changed)
    all_changed=$(git -C "$root" status --porcelain --untracked-files=all | sed -E 's/^.{3}//; s/.* -> //; s/^"(.*)"$/\1/')
    secret_files=$all_changed
    changed=$(grep -E '^pubnub/((lib|test|example)/.*\.dart|pubspec\.yaml|analysis_options\.yaml|dart_test\.yaml)$' \
      <<<"$all_changed" || true)
    [ -n "$changed" ] || analyze=0
    test_files=$(grep '^pubnub/test/.*\.dart$' <<<"$changed" || true)
    label="changed files" ;;
  all)
    secret_files=$(git -C "$root" ls-files --cached --others --exclude-standard)
    test_files=$(cd "$root" && find pubnub/test -name '*.dart' | sort)
    label="whole package" ;;
  file)
    abs=$(cd "$(dirname "$file")" 2>/dev/null && pwd -P)/$(basename "$file")
    [ -f "$abs" ] || { echo "OK: $file does not exist; nothing to check"; exit 0; }
    rel=${abs#"$root"/}
    secret_files=$rel
    case "$rel" in
      pubnub/lib/*.dart|pubnub/test/*.dart|pubnub/example/*.dart) ;;
      *) analyze=0 ;;
    esac
    test_files=$(grep '^pubnub/test/' <<<"$rel" || true)
    label="$rel" ;;
esac

if [ "$analyze" = 1 ]; then
  command -v dart >/dev/null 2>&1 || { echo "BLOCKED: dart not found on PATH"; exit 2; }
  [ -f "$pkg/.dart_tool/package_config.json" ] || { echo "BLOCKED: packages not fetched; run dart pub get in pubnub/"; exit 2; }

  log=$(mktemp "${TMPDIR:-/tmp}/agent-check.XXXXXX")
  if [ "$mode" = file ]; then
    (cd "$pkg" && dart analyze --format=machine "${abs#"$pkg"/}") >"$log" 2>&1
  else
    (cd "$pkg" && dart analyze --format=machine lib test example) >"$log" 2>&1
  fi
  astatus=$?
  # 0-3 are the analyzer's "no issues / info / warning / error" codes. Anything else, or a non-zero status with no
  # machine-format findings, means the analyzer did not run properly, and an empty filter result would be a false OK.
  case "$astatus" in 0|1|2|3) ;; *) echo "BLOCKED: dart analyze failed with exit $astatus (log: $log)"; exit 2 ;; esac
  if [ "$astatus" != 0 ] && ! grep -qE '^(ERROR|WARNING|INFO)\|' "$log"; then
    echo "BLOCKED: dart analyze failed with exit $astatus and no findings (log: $log)"
    exit 2
  fi
fi

# Analyzer findings. lib/: errors and warnings. test/ and example/: errors only, because they carry pre-existing
# warnings that CI does not gate (warnings too in --file mode, where only the edited file is reported).
analyzer_findings() {
  [ "$analyze" = 1 ] || return 0
  awk -F'|' -v root="$root/" -v mode="$mode" '
    $1 != "ERROR" && $1 != "WARNING" { next }
    {
      p = $4
      if (index(p, root) == 1) p = substr(p, length(root) + 1)
      keep = 0
      if (index(p, "pubnub/lib/") == 1) keep = 1
      else if (index(p, "pubnub/test/") == 1 || index(p, "pubnub/example/") == 1)
        keep = ($1 == "ERROR") || mode == "file"
      if (!keep) next
      msg = $8
      for (i = 9; i <= NF; i++) msg = msg "|" $i
      printf "%s:%s:%s: %s: %s (%s)\n", p, $5, $6, tolower($1), msg, tolower($3)
    }' "$log"
}

# CI formatting gate for lib/ (test/ and example/ are formatted by post-edit.sh, not gated)
format_findings() {
  [ "$analyze" = 1 ] && [ "$mode" != file ] || return 0
  (cd "$pkg" && dart format -o none --set-exit-if-changed lib) 2>&1 |
    sed -n 's|^Changed \(.*\)$|pubnub/\1: not formatted; run dart format on it.|p'
}

# Test discovery: a test the runner or preset never selects still analyzes cleanly, so check it here
conventions_findings() {
  local rel abs name has_main tag
  tag="@Tags\\(\\[[^]]*['\"]integration['\"]"
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    abs="$root/$rel"
    [ -f "$abs" ] || continue
    grep -qE '^[[:space:]]*part[[:space:]]+of[[:space:]]' "$abs" && continue
    name=${rel##*/}
    has_main=false
    grep -qE '^[[:space:]]*(void[[:space:]]+|Future<void>[[:space:]]+)?main[[:space:]]*\(' "$abs" && has_main=true
    if [[ "$name" != *_test.dart ]]; then
      $has_main && echo "$rel defines main() but is not named *_test.dart, so the runner never discovers it; rename it."
      continue
    fi
    $has_main || echo "$rel has no top-level main(); the test runner cannot load it."
    case "$rel" in
      pubnub/test/integration/*)
        grep -qE "@TestOn\\(['\"]browser" "$abs" || grep -qE "$tag" "$abs" ||
          echo "$rel is missing @Tags(['integration']), so the integration preset skips it." ;;
      pubnub/test/unit/*)
        grep -qE "$tag" "$abs" && echo "$rel is tagged integration, so the unit preset excludes it." ;;
    esac
  done <<<"$test_files"
}

findings=$({ secret_findings <<<"$secret_files"; analyzer_findings; format_findings; conventions_findings; } |
  awk 'NF && !seen[$0]++')

if [ -z "$findings" ]; then
  [ "$analyze" = 1 ] && rm -f "$log"
  if [ "$mode" = changed ] && [ "$analyze" = 0 ]; then
    echo "OK: no Dart changes under pubnub/lib, pubnub/test or pubnub/example"
  else
    echo "OK: $label"
  fi
  exit 0
fi
total=$(grep -c . <<<"$findings")
if [ "$analyze" = 1 ]; then
  echo "FAIL: $total finding(s) in $label (full analyzer log: $log)"
else
  echo "FAIL: $total finding(s) in $label"
fi
head -n 15 <<<"$findings"
((total > 15)) && echo "... $((total - 15)) more"
exit 1
