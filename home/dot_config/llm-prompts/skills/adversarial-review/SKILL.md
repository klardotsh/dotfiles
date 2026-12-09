---
name: adversarial-review
description: |
  Adversarial type-safety and helper-library review for Rust code, aimed at
  agent-written (subagent) work before it lands. Assumes the code took the easy
  path somewhere and hunts for it: stringly-typed values, parse-at-use-site,
  hand-rolled impls that std traits or derive crates already cover, error types
  not referenced through their trait, free functions that belong on a type,
  redundant type annotations, feature gates on dependencies the product cannot
  exist without, and shared plumbing sorted into whichever crate needed it
  first. Use when the user says "adversarial review", "review this like the
  reviewer would", "type-safety review", before opening a pull request (PR) or
  merge request (MR) for agent-written code, or when a diff bumps a dependency
  version.
compatibility: claude-code cursor codex gemini-cli opencode
metadata:
  version: "1.2.0"
---

# Adversarial review: type safety and helper libraries

Agent-written code optimizes for "it compiles and the tests pass". This review
optimizes for "it could not have been written wrong": every value carries the
strongest type available, every trait that can carry the semantics does, every
function lives on the type or trait it serves, and no helper is hand-rolled
when a crate or the standard library provides it.

## Process: a clean reviewer, every time

Run this review through a fresh subagent. Give it only:

- the diff (or branch range) under review,
- this checklist, verbatim,
- read access to the checked-out worktree.

The subagent must not know that earlier reviews ran, must not see their
findings, and must not see the author's rebuttals. Review context anchors a
reviewer to what was already found and hides what was missed; a reviewer
without context still sees the whole diff with fresh eyes. If the reviewer ever
runs in-session instead, say so in the report.

Work hunk by hunk through the diff. For each new or changed type, function, and
signature, run the checklist below. A finding is only a finding after you have
read the real call sites and confirmed the replacement compiles into the
surrounding design - a "this should be a type" claim is wrong when the value
legitimately carries arbitrary text.

## Step 0: Find the right layer

Before the hunk review, take each new helper, type, and trait impl. Decide which layer must own it. Put code at the lowest layer that all its consumers can use:

- The Rust standard library
- A dependency in `Cargo.toml`
- A crate in the internal crate group, if applicable
- A workspace member crate
- The local module

Search each lower layer before you accept a local item:

- Read the public API of each direct dependency with `cargo doc`.
- Read `.cargo/config.toml`. A registry other than `crates.io` means an
  internal crate group exists.
- List the internal group on the gih host. Then scan the source root for
  checkouts that match its remote URLs.
- Search the workspace for types and functions of the same name or the same
  purpose.

A hunk is a finding when a lower layer already provides the item.

## The attack checklist

1. **Stringly-typed values.** Every `String`/`&str` field, parameter, or return
   that carries meaning beyond raw text is a candidate. Ask: is it re-parsed
   downstream (`Foo::from_str` at a use site)? Does it have a closed
   vocabulary? Does equality, ordering, or serialization treat it as a semantic
   unit? If any answer is yes, the type is wrong.
   - Closed vocabulary: an enum with `derive_more::Display` (`#[display("lab")]
     Lab`), never a bare string or `(String, bool)`.
   - Open vocabulary with a grammar: a validated newtype - private inner,
     `FromStr` as the only constructor, a `thiserror` error type,
     `serde_with::{DeserializeFromStr, SerializeDisplay}` for the wire,
     `AsRef<str>`/derived `Display` for reads.
   - Reuse before inventing: `http::Uri` for URLs, `secrecy::SecretString` for
     credentials, existing internal types. Search the workspace first; a
     hand-rolled second copy of an existing domain type is a finding.

2. **Parse-at-use-site.** A `&str` parameter whose first act is `.parse()?`
   means the parse boundary is in the wrong place. Either the caller should
   pass the parsed type, or the type should own a constructor that parses once.
   Same for validation repeated at several consumers: validate at the source,
   store the validated type.

3. **Hand-rolled impls a trait or derive covers.** Manual `Display` on a closed
   enum (derive_more does it), a manual `TryFrom<&str>` beside a `FromStr` impl
   (this should be macroed away so that the `TryFrom` implementation is
   generated code, delegating to `FromStr`), manual error display boilerplate
   (thiserror), manual Serde bridges for `FromStr` types (serde_with), and
   manual ordering that a derived `Ord` on a well-ordered enum would give.
   Numeric rank constants (`const SOMETHING_RANK: usize`, stride arithmetic to
   keep ranks disjoint) that exist only to feed sort keys are a smell: encode
   the order in an enum's variant order and lean on the derived `Ord`.

4. **Error types not tied to their source.** When a function returns an error
   that a `FromStr`/`TryFrom` impl raised, prefer `<Foo as FromStr>::Err` over
   naming the concrete error struct - the trait form survives refactors of the
   error type and matches the outgoing style of the codebase. A wrapper enum is
   honest only when it unifies genuinely distinct error sources; then its
   variants take the trait-referenced types via `#[from]`.

5. **Free functions that belong on a type.** Default to `impl` blocks and
   traits; treat every free function as guilty until proven innocent, and
   bundle it into a struct or trait impl whenever possible. Flag it when any of
   these hold:

   - It constructs the type it returns. Move it onto that type as a
     constructor: `fn target_verdict(pipeline, jobs, job) -> TargetVerdict`
     becomes `impl TargetVerdict { fn from_poll(...) -> Self }`.
   - It takes a value of one type as its first meaningful parameter. It is a
     method on that type: `fn deploy_job_name(branch: &str) -> Option<String>`
     beside `Stage::from_branch` belongs on `Stage`, as a paired constructor
     (`Stage::from_deployment_branch`) plus method (`Stage::deploy_job_name`).
   - It exists only because the type lacks a helper. Add the helper to the type
     - in the crate that owns the type, if the type lives in a dependency - and
     delete the free function.

   Also flag call-site arithmetic that a constructor of the type states
   directly: `Duration::from_secs(2 * 60 * 60)` is `Duration::from_hours(2)`
   (always verify stdlib demands such as this against pinned MSRV, if
   applicable). The reader should read intent, not arithmetic.

   Exception by design: cross-surface label/format helpers that exist so two
   surfaces cannot drift (CLI and web UI rendering the same aggregate) may stay
   free - but say so explicitly when you decline to flag one.

6. **Methods that duplicate a derive trait.** An `as_str()` beside a derived
   `Display`, a `rank()` beside a derived `Ord` that the doc comment itself
   admits agrees with it - delete the method and use the trait at the call
   sites.

7. **Redundant type annotations.** An annotation the return type or the first
   use already determines is noise. Keep annotations only where they pin down a
   real inference break or document a non-obvious choice.

8. **Feature gates on core dependencies.** A cfg/feature gate on a dependency
   the product cannot exist without (say, a parser for a config file format
   that is core to the entire application) is a finding. Make it unconditional,
   like the code it replaced. Gates are for genuinely optional capability, not
   for binary-size wishful thinking.

9. **Shared plumbing sorted into one crate.** Macros and helpers that more than
   one crate should use go in a shared crate in the workspace common to all
   subcrates, not in whichever crate needed them first, and not duplicated per
   crate.

10. **API surface honesty.** Test-only constructors taking stringly-typed
    parameters their typed siblings already take, `pub` items with no external
    consumers, and re-exports of functions that are now methods on the type -
    all findings.

11. **Types that copy a dependency type.** A struct or enum that has the same
    name or the same field shape as a type from a dependency is a copy. If the
    organization owns the dependency, extend the dependency. A missing field or
    a weak field type still means extend it. If the organization does not own
    the dependency, use its type only at the boundary. Convert to a local type
    there. Local logic uses the local type.

12. **Types with no producer.** If a change removes the only producer of a
    `pub` type, remove the type and its exports in the same change. A `pub`
    type with no producer is dead API.

13. **Two helpers, two behaviors.** Two functions that do the same task in
    different ways are different functions. For example, two percent-encode
    sets with different unreserved characters produce different output. If a
    change merges such a pair, write in the commit message which behavior
    survives and why. A silent swap is a finding.

14. **Library calls that replace local logic.** When a change replaces local
    logic with a library call, the user-visible behavior must stay the same:
    error text, order of checks, and warn-or-fail policy. If the behavior
    changes, state it in the commit message.

15. **Production logic copied into a test.** A test that recomputes what
    production code computes does not test productoin. Extract a helper at
    `pub(super)` or `pub(crate)` visibility. Use it in production code and in
    the test.

16. **Visibility wider than the consumers need.** Use the narrowest visibility:
    `pub(super)`, then `pub(crate)`, then `pub`. A `pub` item used only by
    sibling modules is a finding. In a `pub mod`, `pub` exposes the item to the
    whole crate or further.

## Dependency bumps

When a diff bumps a dependency version, search for local code that the new
version makes redundant. This means helpers that the dependency now provides
and copies that the dependency now exports. Fold the removal into the bump
commit.

## Severity and output

Report findings sorted by severity: type-safety holes first (items 1-4, 11),
then behavior and structure (5, 9, 10, 12-15), then idiom and noise (6-8, 16).
For each finding give:

- `file:line` and the offending form,
- the checklist item violated,
- the concrete replacement, shown as code,
- the introducing commit, because the fix must fold there.

## Findings that are migration tasks

Local code inside the scope of an internal group crate is a finding even when
the project does not use the crate yet. Report it as a migration task, separate
from the diff under review.

# Fold-fix discipline

Do this review before the branch is pushed. Fixes fold into the commits that
introduced the problem. After a push, a fold rewrites history and invalidates
the review threads of the PR/MR.

Fixes amend the commit that introduced the offending code. Never a standalone
"review hygiene" commit. After folding:

1. Every intermediate tree must compile (`cargo check --workspace
   --all-targets` per commit, or the project's equivalent, particularly if the
   project provides a `Makefile`-based wrapper).
2. The project's format, lint, and test gates must pass at the tip.
3. Force-push with a lease, and reply on each review thread with what changed
   and where it landed.
