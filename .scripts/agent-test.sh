#!/usr/bin/env bash
# Runs one test file, a preset, the browser suite, or any command from pubnub/, with quiet output.
#   .scripts/agent-test.sh test/<path>_test.dart [--name '<regex>']   path from pubnub/; a pubnub/ prefix is fine
#   .scripts/agent-test.sh unit                                       dart test -P unit (no keys, no network)
#   .scripts/agent-test.sh integration                                dart test -P integration (live; needs DS_* keys)
#   .scripts/agent-test.sh web                                        browser test on Chrome (live)
#   .scripts/agent-test.sh <any command...>                           run in pubnub/
# Pass: one line with the runner's summary line. A "~" count means skipped tests; skips are not validation.
# Fail: matching lines, the last 30 lines and the log path, with secret-looking env values redacted.
# Exit: the runner's status; 2 = BLOCKED (missing prerequisite) or no tests ran.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
pkg="$root/pubnub"

blocked() { echo "BLOCKED: $*"; exit 2; }
need_ds_keys() {
  for v in DS_PUBLISH_KEY DS_SUBSCRIBE_KEY DS_SECRET_KEY; do
    [ -n "${!v:-}" ] || blocked "env $v not set. Load the keys first (see sdk-test skill); never print their values."
  done
}
[ $# -gt 0 ] || { sed -n '2,10p' "$0"; exit 2; }
command -v dart >/dev/null 2>&1 || blocked "dart not found on PATH"
[ -f "$pkg/.dart_tool/package_config.json" ] || blocked "packages not fetched; run dart pub get in pubnub/"

label="$*"
first=${1#"$pkg"/}
first=${first#pubnub/}
case "$first" in
  test/*|*_test.dart)
    # A test path never falls through to the pass-through mode below, so an allow rule on
    # "agent-test.sh test/unit/..." cannot be used to run an arbitrary command.
    case "$first" in
      *..*) blocked "test paths must start with test/, end in _test.dart and must not contain .. (got: $1)" ;;
      test/*_test.dart) ;;
      *) blocked "test paths must start with test/, end in _test.dart and must not contain .. (got: $1)" ;;
    esac
    rel=$first
    shift
    [ -f "$pkg/$rel" ] || blocked "no such test file: $rel (paths are relative to the repo root or to pubnub/)"
    case "$rel" in test/integration/datasync/*|test/integration/pam_token/*) need_ds_keys ;; esac
    set -- dart test "$rel" "$@" ;;
  unit)
    set -- dart test -P unit ;;
  integration)
    need_ds_keys
    set -- dart test -P integration ;;
  web)
    chrome=0
    for c in google-chrome chromium chromium-browser; do command -v "$c" >/dev/null 2>&1 && chrome=1; done
    [ -d "/Applications/Google Chrome.app" ] && chrome=1
    [ "$chrome" = 1 ] || blocked "Chrome not found; the web suite needs it"
    set -- dart test -p chrome test/integration/web_compatibility_test.dart ;;
esac

redact() { # mask values of secret-looking env vars in stdin
  local text name val
  text=$(cat)
  for name in $(env | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' | grep -Ei 'key|token|secret|password'); do
    val=${!name:-}
    [ ${#val} -ge 6 ] && text=${text//"$val"/[REDACTED:$name]}
  done
  printf '%s\n' "$text"
}

log=$(mktemp "${TMPDIR:-/tmp}/agent-test.XXXXXX")
(cd "$pkg" && "$@") >"$log" 2>&1
status=$?
lines=$(wc -l <"$log" | tr -d ' ')

if grep -q 'No tests ran' "$log"; then
  echo "BLOCKED: no tests ran: $label (log: $log)"
  exit 2
fi
if [ "$status" = 0 ]; then
  echo "PASS: $label — $(tail -n 1 "$log")"
  rm -f "$log"
  exit 0
fi
echo "FAIL (exit $status): $label"
{
  grep -E -A 8 '(Expected:|Actual:|Error:|FAILED|failing|Exception)' "$log" | head -n 150
  echo "--- last 30 lines ---"
  tail -n 30 "$log"
} | redact
echo "Full log ($lines lines): $log (grep or tail it; do not read it whole)"
exit "$status"
