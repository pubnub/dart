---
name: sdk-release
description: Writes PR titles and release-bot changelog entries for the PubNub Dart SDK, and opens or edits PRs with gh. Owns the list of release-managed files. Use when opening or updating a PR, or writing its title or description. Does not bump versions, edit changelogs or run releases. Not for reviewing a PR (sdk-review).
---

# sdk-release

The release bot builds `pubnub/CHANGELOG.md` and `.pubnub.yml` and picks the next version from the PR body. Treat the body as machine input, not as free prose. A maintainer triggers the bot with a PR comment that starts with the bot's handle; `.github/workflows/commands-handler.yml` then runs the external client-engineering-deployment-tools action (a separate PubNub repository), which holds the parsing rules. The rules below are the contract this repository follows; they cannot be verified from this repository's code.

## Rules

- The title is free-form: no `type(scope):` prefix, about 60 characters, summarizing the net change against `master`.
- The description holds one entry per user-visible change, separated by blank lines, and nothing else. Do not add reviewer context, test notes, or checklists, and do not post any PR comment.
- Write each entry as `<type>(<scope>): <subject>`.
- `type` is exactly one of `build`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `style`, `test`. It picks the changelog section and the version bump: `feat` is minor, `fix` and `perf` are patch, the rest are not user-visible.
- `scope` is an optional short lowercase area name, such as `crypto`, `subscribe`, `datasync`, `pam`, `files`, `objects`, `presence`, `networking`, or `logging`. Omit the parentheses when none fits.
- Make the subject imperative and as short as the change allows; about 60 characters is a ceiling, not a target. Name public API as consumers write it, such as `pubnub.dataSync.updateUser`.
- Default to one line. Add a body after a blank line only for essential behavior or migration details. Use one or two plain-prose sentences, wrapped at 100 characters; no headings, bullets, or code blocks, as the bot joins lines.
- When the change breaks public API, end the entry with a body, a blank line, and `BREAKING CHANGES: <short description>`, whatever its type. Never choose a type to avoid it. Breaking changes in this package include:
  - removing or renaming an exported symbol, or narrowing a `show` list;
  - changing a public signature, default, or thrown exception type;
  - adding an abstract member to a public interface consumers implement: `INetworkingModule`, `IParserModule`, `ICryptoModule`, `ICryptor`, or `ILogger`;
  - adding a subtype to the sealed `SubscriptionEvent` or `ObjectsEvent`;
  - raising the SDK lower bound in `pubspec.yaml`.
- Note any widened visibility or new export in the entry body, as `.agents/skills/sdk-architecture/coding-standards.md` requires.
- Add `Closes #N` only when the user asks.
- Do not edit release-managed files (listed below) to describe the change; the bot does that from these entries.

## Opening the PR

1. Run `git diff master...HEAD` and write the title and entries from the net diff.
2. If the branch has no upstream, push it: `git push -u origin HEAD`. Never force-push.
3. Run `gh label list`. If `type:` labels exist, apply one for the highest-priority entry: `feat`, `fix`, `perf`, then any other. Use `type: <type>`, mapping `feat` to `feature`, `docs` to `documentation`, `perf` to `performance`, and `ci` or `style` to `chore`. Apply only labels that exist.
4. Use `priority: none`, if that label exists, unless the user names another priority (`high`, `medium`, `low`).
5. Run `gh pr create --base master` with the title, description, and labels.
6. Run `gh pr view`, check that the title, body, and labels match your intent, and tell the user the title, the entries, any `BREAKING CHANGES:` footer, and any label you could not apply.

If `gh` cannot reach the repository, for example because of an organization IP allow list, stop. Give the user the title, the description, and the intended labels to apply themselves.

## Editing an existing PR

Rewrite the title or description from the net diff and apply it with `gh pr edit` without waiting for approval, since edits are reversible. Then do step 6.

## Release-managed files

The release bot writes these in the release commit. Never edit them by hand, including for version bumps:

- `.pubnub.yml`
- `pubnub/CHANGELOG.md`
- `version:` in `pubnub/pubspec.yaml`
- `Core.version` in `pubnub/lib/src/core/core.dart`
- the version reference in `pubnub/README.md`

`version:` in `pubspec.yaml` and `Core.version` must always be identical: the `pnsdk` query parameter and unit-test expectations embed `Core.version`. Feature work does not bump the version. `.scripts/agent-check.sh` does not verify this pair yet; check it by hand when `pubspec.yaml` or `core.dart` changes.

Never run the release workflows or a real `dart pub publish`. `command-policy.sh` denies publish unless it is a dry run.

## Before opening the PR

Gates to pass first: `.scripts/agent-check.sh --all` (not `--changed`, which ignores committed work), the narrowest `.scripts/agent-test.sh` run, and `dart pub publish --dry-run` when pubspec, exports or layout changed. Report what ran and what was skipped.
