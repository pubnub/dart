# PubNub Dart SDK

The `pubnub` package on pub.dev, used by Dart VM, web (dart2js and dart2wasm) and Flutter apps. Consumers depend on its public types and real-time behavior, so small changes can break them. The package root is `pubnub/`. Run `.scripts/*` from the repository root (they find `pubnub/` themselves); run bare `dart` commands in a subshell, `(cd pubnub && dart ...)`, so the working directory does not move.

## Commands

- Install: `(cd pubnub && dart pub get)`. Keys for integration tests: copy `.env.example` to `.env` (gitignored) and load it with `set -a; . ./.env; set +a` in the same shell command.
- Gates: `.scripts/agent-check.sh --changed`. It does nothing when no Dart file under `pubnub/` is uncommitted; otherwise it runs package-wide `dart analyze --fatal-warnings lib`, the `lib/` format check, analyzer errors in `test/` and `example/`, test-discovery rules for changed tests, and a scan for real-looking PubNub keys. It cannot see committed work, so use `--all` to check a whole branch.
- One test file: `.scripts/agent-test.sh test/unit/dx/publish_test.dart [--name '<regex>']`
- Unit preset (no keys, no network): `.scripts/agent-test.sh unit`
- Integration preset (live): `.scripts/agent-test.sh integration`. Returns BLOCKED without the `DS_*` keys.
- Browser (live, needs Chrome): `.scripts/agent-test.sh web`. Run it when platform-conditional code, `package:web`, `dart:js_interop` or number parsing changed.
- Package check: `(cd pubnub && dart pub publish --dry-run)`, when pubspec, exports or package layout changed.
- Harness check: `.scripts/check-agent-docs.sh`.
- CI (`.github/workflows/run-tests.yml`) runs analyze and format on `lib/`, then the unit and integration presets.
- Read logs with `grep` or `tail`, never in full.
- Never run `build_runner` (no such dependency), `dart fix --apply`, or a real `dart pub publish`.

## Layout

- `pubnub/lib/pubnub.dart`, `crypto.dart`, `logging.dart`, `networking.dart`: consumer libraries. Public API is what their `show` lists export, plus every public member of `PubNub` and its mixins, because `pubnub.dart` exports `src/default.dart` whole.
- `pubnub/lib/core.dart`: internal `@nodoc` barrel that `lib/src/` imports. Not consumer API.
- `pubnub/lib/src/`: implementation. Areas: `core/`, `dx/` (REST features), `subscribe/`, `crypto/`, `networking/`, `parser/`, `logging/`. `default.dart` holds `PubNub`.
- `pubnub/test/unit/` mirrors the `lib/src/` areas and uses `FakeNetworkingModule`. `pubnub/test/integration/` makes live requests and is tagged.
- `pubnub/example/`: runnable programs, plus snippet files whose `// snippet.<name>` regions are extracted into docs.
- `pubnub/doc/`: category pages. Migration guides go in a `migration/` folder under `pubnub/doc/` (none exist yet).
- Module guides for each `lib/src` area: `.agents/skills/sdk-architecture/modules/`.

## Conventions that differ from the defaults

- Methods take positional and named arguments and return a `Future` of a `Result`. There are no builders. Consumers call `pubnub.publish(...)`, or façades such as `pubnub.dataSync.createEntity(...)`.
- Validate arguments with `Ensure` before any work (failures are `InvariantException`). Throw only `PubNubException` subclasses from public API.
- Timetokens are `Timetoken` (wraps `BigInt`), never `int`. Integers above 2^53 lose precision on the web.
- Platform code uses a conditional export with `stub`, `io` and `web` variants. Platform-neutral code imports none of the platform libraries listed in [networking](.agents/skills/sdk-architecture/modules/networking.md).
- JSON mapping is hand-written (`fromJson` / `toJson`). No code generation.
- There is no event engine, heartbeat timer or subscription status stream. Do not port those designs from other PubNub SDKs.
- Per-keyset feature state goes in `Keyset.settings` extensions, not new `Keyset` fields.
- Objects (`v2/objects/...`, `pubnub.objects`) and DataSync (`v1/datasync/subkeys/...`, `pubnub.dataSync`) are different APIs. Never mix their paths, types or PAM scopes.
- The SDK floor is `environment: sdk: '>=3.2.0 <4.0.0'`. Do not use newer language features or SDK APIs.
- Never document or extend AES-GCM encryption, the v2 `grant` API (callable, but undocumented), or `@nodoc` symbols.

## Boundaries

- **Always** end a task with four fields: breaking change (yes, no or uncertain, with evidence); behavior change, however small; validation actually run versus skipped, with exact commands; customer impact. A skipped or zero-test run is not a pass.
- **Always** update this file or the affected skill in the same change when a command, path, prerequisite or hook changes. Hooks and tool settings are protected from agent edits: propose the change and let a maintainer apply it.
- **Always** run one test or build command at a time.
- **Ask first:** public signature, export or `show`-list changes; new or widened production dependencies; live-key or browser suites; wire-format or endpoint-path changes without a supplied spec; lint configuration changes; edits outside the task's scope.
- **Never** (the guard that backs each rule is in brackets; guards are best-effort, not a security boundary):
  - Hand-edit release-managed files; the list is in [sdk-release](.agents/skills/sdk-release/SKILL.md). [`protect-files.sh` blocks `.pubnub.yml` and `pubnub/CHANGELOG.md` for Claude Code edits.]
  - Commit or print keys and secrets. [`protect-files.sh` blocks edits to `.env` files; `agent-check.sh` flags real-looking PubNub keys in changed files. No CI secret scan exists.]
  - Force-push, `--no-verify` or `git commit -n`. [`command-policy.sh`. No local git hooks are installed yet, so the hook rules are pre-emptive.]
  - Add `// ignore:` comments to silence the analyzer, except `deprecated_member_use_from_same_package` on the SDK's own deprecated API.
  - Finish with failing gates.

## Task loop

1. Pick one skill, using the index below.
2. Load the module guide the change touches ([sdk-architecture](.agents/skills/sdk-architecture/SKILL.md)). Before any `pubnub/lib/` edit, read [coding-standards](.agents/skills/sdk-architecture/coding-standards.md).
3. Make the smallest change. Copy the nearest peer in the same area.
4. Gate: `.scripts/agent-check.sh --changed`, then the narrowest `.scripts/agent-test.sh`. Repeat until both pass, or until a prerequisite is BLOCKED and you report it.
5. Review your own diff with [sdk-review](.agents/skills/sdk-review/SKILL.md) (target: the current branch) before you report it. Revert unrelated changes.
6. Report with the four fields and the exact commands run.

Mechanical work (running suites, triaging logs, dependency listings) can go to a smaller, cheaper model that returns only a summary. Keep design, debugging and review on the main model.

## Skills

Open only the skill the task needs. Claude Code does not register these as skills; this index is how a task reaches them.

- [sdk-architecture](.agents/skills/sdk-architecture/SKILL.md): before any work in `pubnub/lib/`. Routes to the module guide and coding standards.
- [sdk-feature](.agents/skills/sdk-feature/SKILL.md): add an endpoint, parameter or public API. Not for restructuring (sdk-refactor).
- [sdk-debug](.agents/skills/sdk-debug/SKILL.md): a bug, regression, customer report or flaky SDK behavior. Not for a test that is wrong by itself (sdk-test).
- [sdk-refactor](.agents/skills/sdk-refactor/SKILL.md): restructure with no behavior change.
- [sdk-test](.agents/skills/sdk-test/SKILL.md): write, fix or review tests, or a test the runner does not discover. Not for SDK bugs (sdk-debug).
- [sdk-review](.agents/skills/sdk-review/SKILL.md): read-only review of a PR or branch, including self-review in step 5. Not for writing PR text (sdk-release).
- [sdk-docs](.agents/skills/sdk-docs/SKILL.md): dartdoc on public API.
- [sdk-migration](.agents/skills/sdk-migration/SKILL.md): a major-version migration guide.
- [sdk-deps](.agents/skills/sdk-deps/SKILL.md): add, upgrade or audit dependency constraints. Not the package's own version (release-managed).
- [sdk-release](.agents/skills/sdk-release/SKILL.md): PR title and body for the release bot, opening a PR. Does not bump versions or cut releases.

## Hooks

`.agents/hooks/` holds tool-neutral guards; `.claude/settings.json` and `.cursor/hooks.json` only wire them. Hooks do not run tests and do not replace the gates.

- `protect-files.sh`: before a Claude Code edit, refuses release-managed, secret, hook and tool-config files.
- `command-policy.sh`: before a shell command, refuses force-push, skipped git hooks, `build_runner`, real publish and `dart fix --apply`.
- `post-edit.sh`: after an edit, formats the Dart file (so do not run `dart format` by hand) and, in Claude Code, reports analyzer findings, discovery problems and real-looking keys in that file.

## Known gaps

- `pubnub/test/unit/net/utils.dart` never runs: its name lacks the `_test.dart` suffix.
- `pubnub/test/integration/app_context/app_context_test.dart` has no `integration` tag, so the preset skips it.
- `pubnub/doc/*.md` category pages are empty. `pubnub/dartdoc_options.yaml` references a missing `doc/DataSync.md` (so `dart doc` fails), sets `examplePathPrefix: "./examples"` although the folder is `example/`, and does not configure the `{@category PAM v3}` used in `pubnub/lib/src/dx/_endpoints/pam.dart`.
- `PublishResult.timetoken`, `SignalResult.timetoken` and `PublishFileMessageResult.timetoken` are `int`, so they lose precision on the web. Changing them is a public signature change.
- `dart pub publish --dry-run` warns about the pre-release `form_data` dependency. Only new warnings are failures.
- The library comment in `pubnub/lib/networking.dart` mentions `package:dio`, which is not a dependency.
- `pubnub/README.md` and the root `README.md` tell contributors to run a code-generation step. That step is stale.
- No CI secret scan exists.
