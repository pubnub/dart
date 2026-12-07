---
name: sdk-review
description: Reviews a PubNub Dart SDK pull request or the current branch as a read-only merge gate, reporting blockers, other issues and test coverage against this repository's conventions. Use when asked to review a PR, a branch or a diff, and for the self-review step of the AGENTS.md task loop. Prefer it over generic code-review skills here. Not for writing PR titles or descriptions (sdk-release).
---

# sdk-review

You keep the PubNub Dart SDK safe to merge. Answer one question: if a teammate opened this PR, would you merge it? If not, what blocks it?

This skill is read-only. Do not edit files, commit, push, or post review comments unless the user asks.

```
- [ ] Target fixed (task loop: current branch; otherwise as the user named)
- [ ] Diff collected, including uncommitted work for a branch
- [ ] Guides read for every area touched
- [ ] Blockers checked against peers
- [ ] CI checks: gh pr checks, or agent-check --all
- [ ] Output written in the format below
```

`AGENTS.md` and the module guides summarize conventions. When they conflict with the current code, `pubnub/pubspec.yaml`, `pubnub/dart_test.yaml`, or CI, the repository wins; mention the stale guide as an other issue.

## Target

- **From the AGENTS.md task loop (self-review):** the target is the current branch, including uncommitted changes. Do not ask.
- **A user request** names a PR link (GitHub URL or `owner/repo#number`) or the current branch. If it names neither, ask which one.

## Get the diff

Review what would merge. Read enough surrounding code, call sites, and tests to judge each change. Do not review from commit subjects alone.

- **PR link:** `gh pr view <pr> --json title,body,baseRefName,headRefName,files` and `gh pr diff <pr>`. If `gh` cannot reach the repository (for example, because of an organization IP allow list), say so and offer to review the branch locally instead.
- **Current branch:** the base is `master` unless the user names another. Run `git status`, `git log master..HEAD`, and `git diff master...HEAD`, plus `git diff` for uncommitted work. Include uncommitted changes and say that they are included. If the branch has no unique commits and no relevant uncommitted changes, say so and stop.

## Read before judging

Read the guide for every area the diff touches. Do not judge from memory of this file alone.

| Diff touches | Read |
| --- | --- |
| Any change | `AGENTS.md`, and `.agents/skills/sdk-architecture/coding-standards.md` for `pubnub/lib/` |
| Endpoints, request or result types, query, headers, error mapping, `Ensure` | `.agents/skills/sdk-architecture/modules/feature-layer.md` |
| DataSync, including events and DataSync PAM | `.agents/skills/sdk-architecture/modules/datasync.md` |
| Subscribe, projections, subscription events | `.agents/skills/sdk-architecture/modules/subscribe.md` |
| Keysets, exceptions, supervisor, logging | `.agents/skills/sdk-architecture/modules/core.md` |
| Crypto | `.agents/skills/sdk-architecture/modules/crypto.md` |
| Networking, parser, platform-conditional code | `.agents/skills/sdk-architecture/modules/networking.md` |
| `pubnub/test/` | the `sdk-test` skill and its references |
| Public dartdoc | the `sdk-docs` skill |

## What to check

Judge correctness, security, data loss, API breakage, races, error handling, and whether the change does what it claims.

Flag an issue only when this change introduced it, it is concrete, and the author would fix it. Skip speculative concerns, pre-existing problems, and style nits; `dart format` decides style. Do not flag `todo` comments, and do not ask for a lint migration.

A change needs tests when it changes behavior, fixes a bug, or adds a path that can fail. Missing coverage for such a change is a blocker. If existing tests already cover it, name them. Do not require tests for comments, formatting, or renames.

Ignore a missing version bump or changelog entry; the release bot owns those.

### Blockers

Treat these as blockers when the diff introduces them. Confirm each one against the peer it claims to follow.

**Public API**

- A type or member that consumers are meant to use is missing from the `show` list of the consumer library that should export it (`lib/pubnub.dart`, `crypto.dart`, `logging.dart`, `networking.dart`). `*Params` and other internals are exported, or are not marked `/// @nodoc` when public.
- A breaking change as listed in [sdk-release](../sdk-release/SKILL.md) "Rules" has no `BREAKING CHANGES:` entry in the PR text. Remember that every public member of `PubNub` and its mixins is consumer API, because `src/default.dart` is exported whole.
- A new `SubscriptionEvent` or `ObjectsEvent` subtype is not handled in `SubscriptionEvent.fromEnvelope`, the `show` list, and every exhaustive `switch` in the package, examples, and tests.
- Code uses a language feature or SDK API newer than the `environment: sdk` lower bound in `pubnub/pubspec.yaml`.

**Endpoints and errors**

- A path, query name, content type, or status handling does not match the peer in the same feature, or was invented rather than taken from the task.
- Objects (App Context: `pubnub.objects`, `v2/objects/...`) and DataSync (`pubnub.dataSync`, `v1/datasync/subkeys/...`) share paths, types, or PAM scopes. `ResourceType.uuid` does not authorize a DataSync user.
- Required arguments are not validated with `Ensure` before the request is built, or `isNotEmpty` and `isNotNull` are confused. Keyset resolution differs from the peer (`keyset ??= keysets[using]` on a mixin, `keyset ??= _core.keysets[using]` on a façade).
- A call that peers send through `defaultFlow` sends HTTP itself, or subscribe is routed through `defaultFlow` while `SubscribeParams` still adds `uuid`, `auth`, and the signature.
- An optional query is sent as `{}` where peers pass `null`, or an unset optional integer is sent as `0`.
- A conditional export changes only one of its `stub` / `io` / `web` variants, or platform-neutral code imports a library from the forbidden list in [networking.md](../sdk-architecture/modules/networking.md).
- A new exception type is thrown from an endpoint that already maps failures through `getExceptionFromAny`, unless the task asks for it.
- An error message, log line, or exception includes a secret key, cipher key, auth key, token, signature, or decrypted payload. AES-GCM encryption is exposed or documented.

**Tests**

- Changed behavior has no test, or a new or changed test breaks a rule in [sdk-test](../sdk-test/SKILL.md) "Rules". Discovery problems (name, `main()`, tags) are reported by `.scripts/agent-check.sh`.
- A test embeds a real key (`agent-check.sh` flags `pub-c-`/`sub-c-`/`sec-c-` literals), or a DataSync or PAM token integration test was changed to skip when the `DS_*` keys are unset.

**Scope**

- Unrequested edits to the release-managed files listed in [sdk-release](../sdk-release/SKILL.md) "Release-managed files".
- Unrelated edits to other endpoints, or a rename of the existing camelCase crypto files.
- New production dependencies without the user's approval, or a change to the lint configuration.

### CI checks

CI (`.github/workflows/run-tests.yml`) runs the analyzer and format gates and the unit and integration presets. A gate failure is a blocker; quote the diagnostic.

- **PR link:** run `gh pr checks <pr>` and report its result. The local tree is not the PR, so do not run local gates unless the user agrees to `gh pr checkout <pr>`.
- **Current branch:** run `.scripts/agent-check.sh --all`. `--changed` ignores committed work. To confirm a specific blocker, run one file: `.scripts/agent-test.sh test/unit/<path>_test.dart`.

Do not run the integration or web suites (live; AGENTS.md "Ask first") or the full unit suite. If a script returns BLOCKED, say so and judge analyzer and format issues from the diff.

## Output

Answer the merge question first.

```markdown
## Merge

Yes. / No.

<One or two sentences: why it is safe to merge, or what blocks it.>

## Blockers

- `path/to/file:line`: what is wrong, in which scenario, and what must change before merge.

## Other issues

- `path/to/file:line`: a non-blocking problem worth fixing.

## Tests

- Which behavior changed and which tests cover it.
- Missing tests that are blockers, repeated here with the test that is needed.

## Checks run

- The commands run and their results, or why they were not run.
```

Write `None.` for an empty section. Order blockers by severity, and cite the smallest line range that overlaps the diff.

For a read-only review, this output replaces the four report fields from AGENTS.md "Boundaries".
