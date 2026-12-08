---
name: sdk-docs
description: Writes and reviews contract-first dartdoc (///) comments on consumer-facing public API of the PubNub Dart SDK. Use when asked to document, or review the documentation of, an exported class, method, parameter or stream. Not for README, changelog, release notes, migration guides (sdk-migration) or implementation comments.
---

# sdk-docs

Document what callers observe, in the shape of a well-kept pub.dev package. All writing rules live in [the dartdoc style guide](references/style-guide.md). This file is the procedure.

## Workflow

1. Read [references/style-guide.md](references/style-guide.md), and the module guide for the code ([sdk-architecture](../sdk-architecture/SKILL.md)).
2. **Confirm the symbol is consumer API.** It is exported by `lib/pubnub.dart`, `lib/crypto.dart`, `lib/logging.dart` or `lib/networking.dart`, or it is a public member of `PubNub` or one of its mixins (`src/default.dart` is exported whole). Leave `/// @nodoc` symbols, anything reachable only through `package:pubnub/core.dart`, and `*Params` classes undocumented for consumers, unless the user explicitly includes them.
3. **Trace the symbol before writing:**
   - every constructor and named-parameter default that can set its value
   - reads, writes, callers and related state, including keyset `settings` extensions
   - focused tests in `pubnub/test/` and snippets in `pubnub/example/`
   - platform differences (VM and web), deprecation, `Future` completion and errors, stream broadcast and lifecycle, cancellation, persistence
4. **Place shared rules once,** in a `{@template}` on the owning declaration (style guide "Shared text").
5. **Write only supported claims** (code, tests, or established public docs). If behavior stays ambiguous, keep the existing accurate wording or report the uncertainty.
6. **Preserve** snippet markers, `{@category}` tags, existing `{@template}` names, `@Deprecated` annotations, and unrelated user changes.
7. **Validate:**
   - Re-read each edited comment beside its declaration.
   - Check every `[name]` reference by hand. Grep for it among the parameters or the consumer `show` lists. No tool verifies references here: `analysis_options.yaml` has no `comment_references` lint, and `dart doc` fails (see below).
   - Confirm code samples compile against the current API.
   - Run `.scripts/agent-check.sh --changed`.
   - Run `dart doc --dry-run` from `pubnub/` when categories, templates or library-level docs changed. It currently fails because `doc/DataSync.md` is missing (AGENTS.md "Known gaps"). Report that, and rely on the checks above.
8. Run the style guide's "Review checklist" before finishing.
