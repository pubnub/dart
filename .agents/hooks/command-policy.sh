#!/usr/bin/env bash
# Shell command guard. Denies force-push, skipped git hooks and a few publish or codegen commands.
#   .agents/hooks/command-policy.sh '<command>'
#   <hook JSON on stdin>   .tool_input.command (Claude Code) or .command (Cursor)
# Each segment between ; && || | and newlines is checked on its own, after stripping env/VAR=/command prefixes,
# git -c/-C options and commit messages. Best-effort text matching, not a security boundary: commands hidden in
# scripts, aliases or eval are not seen.
# Denied: git push -f/--force/-fu/+ref/--mirror (--force-with-lease is allowed); --no-verify on commit, push, merge,
#   rebase, am, cherry-pick, revert; git commit -n (also -an, -nm); core.hooksPath=; dart|flutter (pub) run
#   build_runner; dart|flutter pub publish|lish without --dry-run or -n; dart fix --apply.
# Output: Claude Code shape: exit 2 with the reason on stderr. Cursor shape: JSON deny on stdout; nothing when allowed.
# Regression probes (expect deny): git push -fu o x | git -C pubnub push --force | git push origin +main |
#   ls && git push -f | git commit -an | git -c core.hooksPath=/dev/null commit | dart pub lish -f |
#   dart pub publish --dry-run && dart pub publish -f | git rebase --no-verify
# (expect allow): git commit -m "fix -n flag" | dart pub publish -n | grep -r build_runner README.md |
#   git push --force-with-lease | git push origin main && echo +x

cmd=${1:-}
cursor=0
if [ -z "$cmd" ] && [ ! -t 0 ]; then
  command -v jq >/dev/null 2>&1 || exit 0
  payload=$(cat)
  cmd=$(jq -r '.tool_input.command // .command // empty' <<<"$payload" 2>/dev/null)
  [ "$(jq -r 'has("tool_input")' <<<"$payload" 2>/dev/null)" = true ] || cursor=1
fi
[ -n "$cmd" ] || exit 0

deny() {
  local msg="Blocked by repo policy: $1. Ask a human."
  if [ "$cursor" = 1 ]; then
    jq -n --arg m "$msg" '{permission:"deny", user_message:$m, agent_message:$m}'
    exit 0
  fi
  echo "$msg" >&2
  exit 2
}

# Normalize one segment: drop leading env assignments and wrappers, and git global options.
normalize() {
  sed -E 's/^[[:space:]]+//; s/^(env[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*//; s/^(command|exec|sudo)[[:space:]]+//' |
    sed -E 's/^git([[:space:]]+-(c|C)[[:space:]]+[^[:space:]]+|[[:space:]]+--git-dir=[^[:space:]]+|[[:space:]]+--work-tree=[^[:space:]]+)+/git/'
}

check() {
  local s=$1 f='([[:space:]]|$)'
  # Any hooksPath override anywhere in the segment (checked before git options are stripped).
  grep -Eq 'core\.hooksPath=' <<<"$s" && deny "overriding core.hooksPath skips git hooks"
  s=$(normalize <<<"$s")
  if grep -Eq "^git[[:space:]]+push([[:space:]]|$)" <<<"$s"; then
    grep -Eq "[[:space:]](-[a-zA-Z]*f[a-zA-Z]*|--force|--mirror)$f|[[:space:]]\+[^[:space:]]" <<<"$s" &&
      deny "force-push is not allowed (--force-with-lease is fine)"
  fi
  grep -Eq "^git[[:space:]]+(commit|push|merge|rebase|am|cherry-pick|revert)[[:space:]].*--no-verify$f" <<<"$s" &&
    deny "skipping git hooks with --no-verify is not allowed"
  grep -Eq "^git[[:space:]]+commit([[:space:]].*)?[[:space:]]-[a-zA-Z]*n[a-zA-Z]*$f" <<<"$s" &&
    deny "git commit -n skips hooks and is not allowed"
  grep -Eq "^(dart|flutter)[[:space:]]+(pub[[:space:]]+)?run[[:space:]]+build_runner$f" <<<"$s" &&
    deny "this package has no build_runner dependency; do not run code generation"
  if grep -Eq "^(dart|flutter)[[:space:]]+pub[[:space:]]+(publish|lish)$f" <<<"$s"; then
    grep -Eq "[[:space:]](--dry-run|-n)$f" <<<"$s" ||
      deny "publishing is done by the release process; only dart pub publish --dry-run is allowed"
  fi
  grep -Eq "^dart[[:space:]]+fix[[:space:]].*--apply$f" <<<"$s" &&
    deny "dart fix --apply rewrites many files at once; run dart fix --dry-run and apply by hand"
  return 0
}

# Commit messages are removed first (keeping any flags bundled before m, as in -nm), so their text never matches.
# Then sh -c strings, subshells and substitutions are opened up, quotes dropped, and the command split into segments
# on ; && || | & and newlines.
segments=$(printf '%s\n' "$cmd" |
  sed -E "s/(^|[[:space:]])(-[a-zA-Z]*)m(=|[[:space:]]+)(\"[^\"]*\"|'[^']*'|[^[:space:]]+)/\1\2 /g; s/(^|[[:space:]])--message(=|[[:space:]]+)(\"[^\"]*\"|'[^']*'|[^[:space:]]+)/\1 /g" |
  sed -E 's/(^|[[:space:]])(sh|bash|zsh)[[:space:]]+-c[[:space:]]+/\1/g' |
  tr -d "\"'" |
  awk '{ gsub(/\$\(|[()`]/, ";"); gsub(/[[:space:]]*(&&|\|\||;|\||&)[[:space:]]*/, "\n"); print }')
while IFS= read -r seg; do
  [ -n "$seg" ] && check "$seg"
done <<<"$segments"
exit 0
