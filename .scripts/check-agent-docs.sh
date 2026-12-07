#!/usr/bin/env bash
# Lints the agent harness: size limits, skill frontmatter, relative links, repo paths in code spans, no CLAUDE.md
# that would stop Claude Code loading AGENTS.md, and every wired hook present and executable.
# Prints OK, or one line per error. Exit 0 when clean, 1 otherwise.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1
err=0
fail() { echo "ERROR: $*"; err=1; }

files="AGENTS.md $(find .agents -name '*.md' | sort)"
[ "$(wc -l <AGENTS.md)" -le 150 ] || fail "AGENTS.md exceeds 150 lines"

# Claude Code reads AGENTS.md only when no CLAUDE.md, .claude/CLAUDE.md or CLAUDE.local.md exists here or above.
d=$root
while :; do
  for c in CLAUDE.md .claude/CLAUDE.md CLAUDE.local.md; do
    [ -e "$d/$c" ] && ! grep -q '@AGENTS.md' "$d/$c" &&
      fail "$d/$c exists without @AGENTS.md, so Claude Code stops loading AGENTS.md"
  done
  [ "$d" = / ] && break
  d=$(dirname "$d")
done

# Every hook a wiring file names must exist and be executable.
for h in $(grep -ohE '\.agents/hooks/[A-Za-z0-9_-]+\.sh' .claude/settings.json .cursor/hooks.json 2>/dev/null | sort -u); do
  [ -x "$h" ] || fail "wired hook $h is missing or not executable"
done

for s in .agents/skills/*/SKILL.md; do
  d=$(basename "$(dirname "$s")")
  [ "$(wc -l <"$s")" -le 500 ] || fail "$s exceeds 500 lines"
  [ "$(sed -n 1p "$s")" = --- ] || fail "$s: missing YAML frontmatter"
  grep -qx "name: $d" "$s" || fail "$s: frontmatter name must be '$d'"
  grep -Eq '^description: .{20,}' "$s" || fail "$s: description missing or too short"
done

for f in $files; do
  dir=$(dirname "$f")
  for link in $(grep -oE '\]\([^)#[:space:]]+' "$f" | sed 's/^](//'); do
    case "$link" in http*|mailto:*) continue ;; esac
    [ -e "$dir/$link" ] || fail "$f: broken link $link"
  done
  # Repo paths written in code spans must exist, including paths inside commands. Skip patterns and placeholders.
  # test/ and example/ paths are relative to pubnub/.
  for p in $(grep -oE '`[^`]+`' "$f" | tr -d '`' | tr ' ' '\n' | sed -E "s/^[('\"]+//; s/[),;:'\"]+\$//" |
    grep -E '^(\.agents|\.scripts|\.claude|\.cursor|\.github|pubnub|test|example)/' | grep -vE '[*<{\[]|\.\.\.'); do
    case "$p" in test/*|example/*) p=pubnub/$p ;; esac
    [ -e "$p" ] || fail "$f: missing path $p"
  done
done

[ "$err" = 0 ] && echo "OK: agent docs ($(echo $files | wc -w | tr -d ' ') files)"
exit "$err"
