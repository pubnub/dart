#!/usr/bin/env bash
# Edit hook. Formats an edited .dart file under pubnub/lib, test or example, then runs .scripts/agent-check.sh --file:
# analyzer errors and warnings in that file, test discovery, and the key scan (the key scan runs for any edited file).
#   .agents/hooks/post-edit.sh [--format-only] [<path>]
#   <hook JSON on stdin>   .tool_input.file_path (Claude Code) or .file_path (Cursor)
# --format-only: format but do not check. Use it where the runtime cannot show findings to the agent (Cursor).
# Exit 2 with findings on stderr when the agent must act; 0 otherwise. Setup problems (no dart, no packages) are silent.

format_only=0
file=
for arg in "$@"; do
  case "$arg" in
    --format-only) format_only=1 ;;
    *) file=$arg ;;
  esac
done
if [ -z "$file" ] && [ ! -t 0 ]; then
  command -v jq >/dev/null 2>&1 || exit 0
  file=$(jq -r '.tool_input.file_path // .file_path // empty' 2>/dev/null)
fi
[ -n "$file" ] || exit 0

root=$(cd "$(dirname "$0")/../.." && pwd -P)
case "$file" in
  /*) abs=$file ;;
  *) abs=$PWD/$file ;;
esac
[ -f "$abs" ] || exit 0
abs=$(cd "$(dirname "$abs")" && pwd -P)/$(basename "$abs")
case "$abs" in "$root"/*) ;; *) exit 0 ;; esac

case "$abs" in
  "$root"/pubnub/lib/*.dart|"$root"/pubnub/test/*.dart|"$root"/pubnub/example/*.dart)
    command -v dart >/dev/null 2>&1 && dart format "$abs" >/dev/null 2>&1 ;;
esac
[ "$format_only" = 1 ] && exit 0

out=$("$root/.scripts/agent-check.sh" --file "$abs" 2>&1)
if [ $? = 1 ]; then
  echo "$out" >&2
  exit 2
fi
exit 0
