---
name: sdk-test
description: Writes and reviews unit and integration tests (package:test) for the PubNub Dart SDK under pubnub/test/, and owns the test rules, the suite table and how to read test-runner output. Use when asked to add, fix or review a test, cover code with tests, choose or run a suite, or when a test is flaky, skipped or not discovered. Not for whole-PR review (sdk-review) or SDK bugs seen in apps (sdk-debug).
---

# sdk-test

Scope: `pubnub/test/unit/` and `pubnub/test/integration/`. Run every command through the scripts, from the repository root.

```
- [ ] Reference read (unit or integration)
- [ ] Cases listed: success, each failure path, boundaries
- [ ] Tests written to the Rules
- [ ] Finish loop passes
```

## Rules

Apply these rules to every new or changed test. Existing tests are migrated gradually; do not rewrite untouched tests to conform.

- Put tests in a file named `<subject>_test.dart` with a top-level `void main()`. Any other name is never discovered by the runner.
- Name groups in the existing `'<Area> [<feature>] <method or aspect>'` form, for example `'DX [publish]'` or `'DataSync [entity] createEntity'`. Describe each test in lowercase prose as `'<scenario> <expected outcome>'`, for example `'publish with empty channel throws InvariantException'`. The full name must be unique in the file.
- Call the SDK exactly as a consumer would, through `PubNub` and the types exported from `package:pubnub/pubnub.dart`. Import `package:pubnub/core.dart` or `package:pubnub/src/...` only when the subject under test is internal, such as a `Params` class, `CryptorHeader`, or `projectionChannel`.
- Await every asynchronous expectation: `await expectLater(future, throwsA(...))`, `await expectLater(stream, emitsInOrder([...]))`. Do not leave an async matcher unawaited.
- When failure is expected, assert the exact exception type and the field that identifies the failure, for example `throwsA(isA<ForbiddenException>().having((e) => e.reason, 'reason', 'Forbidden'))` or `DataSyncException.errorCode`. `throwsException` or a bare `throwsA(anything)` is not enough.
- Write fixed expected values inline in the assertion. Do not compute expected values from a fixture or from the result under test.
- Do not use `Future.delayed`, `sleep`, or wall-clock comparisons in unit tests. Wait for an observable signal: an awaited future, `expectLater` with a stream matcher, `StreamQueue.next` with `.timeout(...)`, or a `Completer`. Integration tests have one narrow exception, described in their reference.
- `FakeNetworkingModule()` clears the global mock queue, so build a fresh client in `setUp` or in the test. Never keep mutable state in `setUpAll` or in top-level `var`s.
- Do not widen production visibility, add exports, or add test-only behavior to `lib/` to make a test possible.
- Do not add test dependencies. Use the existing doubles instead of `mockito` or `mocktail`.
- Name test doubles with one of two prefixes. `Fake` is a working lightweight implementation of a module interface, such as `FakeNetworkingModule`. `Mock` returns canned data or records calls, such as `MockCryptoModule` and `MockResponse`.
- Keep large response bodies in fixture files under `fixtures/`, declared `part of '../<subject>_test.dart';` and pulled in with `part './fixtures/<subject>.dart';`. Fixture values are library-private `const` or `final` strings.
- Platform annotations go first in the file, before imports. Use `@TestOn('vm')` for tests that need `dart:io`. Every integration file also carries `@Tags(['integration'])`.
- Never put a real key in a test. `.scripts/agent-check.sh` reports `pub-c-`/`sub-c-`/`sec-c-` literals as findings.
- The new or changed test adds no analyzer errors or warnings. `post-edit.sh` formats test files after each edit.

## Choose the workflow

- For a unit test or unit-test review, read [references/unit-tests.md](references/unit-tests.md).
- For an integration test or integration-test review, read [references/integration-tests.md](references/integration-tests.md).

## Finish

Repeat until every step passes, or a step is BLOCKED and you report it:

1. `.scripts/agent-test.sh test/<path>_test.dart [--name '<regex>']`
2. `.scripts/agent-check.sh --changed` (analyzer findings plus test-discovery rules: `_test.dart` name, `main()`, tags)
3. `.scripts/agent-test.sh unit` when shared helpers or fixtures changed
4. Re-read the test against the Rules and the reference, and fix every deviation.

## Suites and prerequisites

`.scripts/agent-test.sh` prints one line on pass and only the failures on fail. Test paths may be relative to the repository root or to `pubnub/`.

| Command | Covers | Needs | Network |
| --- | --- | --- | --- |
| `.scripts/agent-test.sh <file>_test.dart [--name '<regex>']` | one test file | `dart pub get` | none (unit) |
| `.scripts/agent-test.sh unit` | `pubnub/test/unit` | `dart pub get` | none; no keys |
| `.scripts/agent-test.sh integration` | `pubnub/test/integration`, tagged files | `DS_PUBLISH_KEY`, `DS_SUBSCRIBE_KEY`, `DS_SECRET_KEY`; unset `SDK_*` keys fall back to `demo` (`SDK_PAM_*` to `demo-36`) | live; ask first |
| `.scripts/agent-test.sh web` | `web_compatibility_test.dart` on Chrome | Chrome | live; ask first |

- Keys: load them as AGENTS.md "Commands" describes. Refer to keys by name; never print values.
- The DataSync and PAM token suites fail, rather than skip, without the `DS_*` keys. The wrapper returns BLOCKED instead of running the preset without keys.
- Untagged or misnamed test files: see AGENTS.md "Known gaps".

## Reading script output

| Output | Exit | Meaning and action |
| --- | --- | --- |
| `PASS: <label> — <summary>` | 0 | Passed. A `~` count in the summary means skipped tests; skips are not validation, so report them. |
| `FAIL (exit N): <label>` + excerpt + `Full log (...): <path>` | N | Read the excerpt. `grep` or `tail` the log; never read it whole. |
| `BLOCKED: no tests ran: <label>` | 2 | Nothing executed. Usual causes: a `--name` regex that matches nothing, or a file excluded by its tag or platform. |
| `BLOCKED: no such test file: <path> ...` | 2 | Fix the path; it is relative to the repository root or to `pubnub/`. |
| `BLOCKED: test paths must start with test/, end in _test.dart and must not contain .. (got: <arg>)` | 2 | Pass a real `*_test.dart` file under `test/` (or `pubnub/test/`). |
| `BLOCKED: env DS_... not set. ...` | 2 | Keys are not loaded. Load them, or report the integration run as not done. |
| `BLOCKED: Chrome not found; ...` | 2 | Report the web run as not done. |
| `BLOCKED: dart not found on PATH` / `BLOCKED: packages not fetched; ...` | 2 | Report it, or run `(cd pubnub && dart pub get)`. |
| `OK: ...` (agent-check) | 0 | Clean. |
| `FAIL: N finding(s) in ... (full analyzer log: <path>)` (agent-check) | 1 | Fix each listed `file:line` finding, then rerun. |
| `BLOCKED: dart analyze failed with exit N (log: <path>)` (agent-check) | 2 | The analyzer itself failed. `grep` or `tail` the log. |
| `<path>:<line>: looks like a real PubNub key; ...` (agent-check finding) | 1 | Replace the literal with an environment lookup; never commit it. |

`--name` is a regular expression. Brackets in a group name such as `'DX [publish]'` form a character class, so match on the test description instead. Any BLOCKED result is a validation gap, never a pass: report the exact command and what it did not cover.
