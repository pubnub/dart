#!/usr/bin/env bash
# Blocks agent edits to protected paths.
#   .agents/hooks/protect-files.sh <path>
#   <hook JSON on stdin>   reads .tool_input.file_path, .tool_input.notebook_path or .file_path
# The path is made absolute, . and .. are resolved, and matching ignores case (the default macOS filesystem does).
# Exit 2 with the reason on stderr to block; 0 otherwise. Fails open when jq is missing.
# Known gap: edits made through shell commands (sed -i, redirects) are not seen by this hook.

file=${1:-}
if [ -z "$file" ] && [ ! -t 0 ]; then
  command -v jq >/dev/null 2>&1 || exit 0
  file=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // .file_path // empty' 2>/dev/null)
fi
[ -n "$file" ] || exit 0

root=$(cd "$(dirname "$0")/../.." && pwd -P)
case "$file" in
  /*) abs=$file ;;
  *) abs=$PWD/$file ;;
esac
# Resolve the deepest existing directory, so . and .. and symlinked parents collapse even for a new file.
dir=$(dirname "$abs") base=$(basename "$abs") tail=
while [ ! -d "$dir" ] && [ "$dir" != / ]; do
  tail=$(basename "$dir")/$tail
  dir=$(dirname "$dir")
done
abs=$(cd "$dir" && pwd -P)/$tail$base
rel=${abs#"$root"/}
rel=$(printf '%s' "$rel" | tr '[:upper:]' '[:lower:]')
name=${rel##*/}
why=

case "$rel" in
  .pubnub.yml) why="written by the release bot from the PR description" ;;
  pubnub/changelog.md) why="written by the release bot" ;;
  .github/*) why="CI and release configuration" ;;
  .agents/hooks/*|.scripts/*|.claude/settings.json|.claude/settings.local.json|.cursor/hooks.json)
    why="guardrail configuration" ;;
esac
case "$name" in
  .env.example) ;;
  .env|.env.*) why="may contain secrets" ;;
  *.pem|*.key) why="may contain secrets" ;;
esac

if [ -n "$why" ]; then
  echo "Blocked: ${abs#"$root"/} is protected ($why). Ask a human to change it." >&2
  exit 2
fi
exit 0
