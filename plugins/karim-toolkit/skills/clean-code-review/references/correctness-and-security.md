# Pass 1 — correctness, security, and blast radius

The findings that block a merge. Run this pass **before** the quality checklist.
Language-agnostic; phrase every fix in the project's own idioms.

Each item below is a question to ask of the changed code, not a pattern to
string-match. Verify against the real file before reporting (see SKILL.md step 8).

---

## 1. Logic correctness

**Boundaries and off-by-one**
- Loop bounds: `<` vs `<=`, `length` vs `length - 1`, slice/substring end indices.
- Empty collection, single element, exactly-at-the-limit, one past the limit.
- Pagination math: page 0 vs page 1, `offset = page * size` consistency.

**Null / absence**
- A value that can be absent, used without a check — especially after a lookup,
  a cast, a parse, a map access, or a nullable API field.
- Force-unwraps / non-null assertions / `!` / `unwrap()` on values that can be
  absent in production but never in the dev fixture.
- Default-on-missing that silently hides a real failure (`?? 0`, `|| ''`) where the
  caller needed to know the value was missing.

**Comparisons and conditions**
- Inverted condition, wrong operator, `&&` vs `||`, negation over a compound.
- Identity vs equality (`==` vs `equals`/`===`/`eq`) on objects and strings.
- Comparing values of different units or types (ms vs s, string vs number).
- Conditions whose branches are unreachable, or an `else` that swallows a case.

**Async and ordering**
- A missing `await`/`.then`/`join`: the call returns a future/promise that nobody
  waits on, so the next line runs against stale state.
- Fire-and-forget with no error handler — a rejection that becomes an unhandled
  crash or a silent no-op.
- Assuming order across concurrent calls; a callback that can fire after the
  object/screen/context it captured is gone (use-after-dispose).
- Cancellation: an in-flight request whose result is applied after the user moved
  on, overwriting newer state.

**State and mutation**
- Mutating a collection while iterating it.
- Sharing a mutable object (list, map, config, buffer) that a caller also holds —
  one side's write surprises the other. Copy or make it immutable.
- Mutable default parameter values that persist across calls.
- State updated in one place but derived state not updated with it.

**Data-type traps**
- Floating point for money or exact quantities → use integers of the minor unit or
  a decimal type. `0.1 + 0.2 != 0.3`.
- Integer division/truncation where a fraction was meant; overflow on 32-bit ints.
- Dates: timezone assumed to be local, DST gaps, `now()` compared against a stored
  UTC value, date-only vs instant, ISO parsing without a zone.
- Locale-dependent case/sort/number parsing used for machine-readable data.
- Encoding: byte length vs character length, non-ASCII in a fixed-width field.

**Error paths**
- What happens when each dependency this code calls fails? Timeout, empty result,
  malformed payload, permission denied — is every one of those handled or does one
  crash the caller?
- Retry without a cap or backoff; retry on a non-idempotent operation.
- Partial failure mid-sequence leaving data half-written with no compensation.

**Resources**
- Files, sockets, streams, DB connections, timers, subscriptions, listeners,
  watchers opened without a guaranteed close/cancel on **every** exit path,
  including the error path.

---

## 2. Security

Check every one of these that the change touches. Silence here is not safety.

**Input and injection**
- Any external input (request body, query param, header, file, deep link, QR,
  scanned data, third-party API response) reaching a sink without validation.
- SQL built by string concatenation/interpolation → parameterized query.
- Shell/command execution built from input → argument array, no shell.
- Path built from input → traversal (`../`) out of the intended directory.
- Rendered into HTML/WebView without escaping → XSS. Template/expression injection.
- Deserializing untrusted data into arbitrary types.

**Authentication and authorization**
- A new endpoint/handler/route/screen with no auth check, or auth checked but
  **ownership not verified** ("is this record *this user's* record?"). The most
  common real hole: authenticated ≠ authorized.
- Authorization decided on the client only, with the server trusting the input.
- IDs that are guessable sequential integers exposing other users' data.
- Session/token: missing expiry, no rotation on privilege change, no invalidation
  on logout.

**Secrets and sensitive data**
- API keys, tokens, passwords, connection strings hardcoded or committed —
  including in test files, fixtures, and config samples.
- Secrets, tokens, full request bodies, PII, card/ID numbers written to logs,
  crash reports, or analytics events.
- Sensitive data stored unencrypted at rest (local DB, shared prefs, plain files).
- Sensitive values placed in URLs/query strings (they land in logs and referrers).

**Crypto and transport**
- Home-rolled crypto; `MD5`/`SHA1` for passwords → a real password KDF (bcrypt,
  scrypt, argon2). Fixed/reused IV or salt. `random()` where a CSPRNG is required.
- Plain HTTP, disabled certificate validation, trust-all TLS, cleartext exemptions.

**Exposure**
- Stack traces, internal paths, SQL, or dependency versions returned to the client.
- Debug flags, verbose logging, test backdoors, or seeded accounts left enabled.
- New third-party dependency: is it needed, maintained, and reasonably trusted?
  Does it pull in a large or unfamiliar transitive tree?
- Missing rate limit on an endpoint that sends mail/SMS, authenticates, or costs
  money per call.

---

## 3. Blast radius — what breaks *after* this merges

This is the class of problem that a diff-local review misses entirely. Ask: who or
what, outside this diff, depends on the thing that changed?

**Contract changes**
- A public/exported function, endpoint, event, or model whose signature, field
  names, nullability, defaults, units, or return type changed. Search for callers
  (`grep` the symbol repo-wide) — a change that compiles here may break another
  module, another repo, or a shipped client that can't be updated.
- Removed or renamed field in an API response, or a response field that silently
  changed type/meaning.
- Behavioral change under the same signature — same name, different semantics — is
  worse than a rename, because nothing fails loudly.

**Old clients / old versions still in the wild**
- Mobile and desktop apps: users stay on old builds for months. A server change
  must keep working for them, or be gated.
- Additive changes are safe; removals and renames need a deprecation window.

**Stored data and migrations**
- A change to a persisted schema (DB table, local DB, cached JSON, shared prefs,
  serialized model) needs a migration path for **existing** data. Fresh-install
  works ≠ upgrade works.
- Is the migration reversible, or at least non-destructive? Is there a rollback if
  the deploy is reverted after the migration ran?
- Non-nullable column added without a default over existing rows.
- Long-running migration that locks a large table during deploy.
- Cache/key format changed without a version bump → stale entries deserialized as
  the new shape.

**Config and environment**
- New required env var / config key with no default and no note for whoever
  deploys — works locally, fails on the next environment.
- New feature flag: what is its default, who turns it off, is the old path still
  intact for rollback?

**Ops**
- Can this change be reverted alone, or is it entangled with a migration/flag/data
  backfill that makes revert impossible? Say so explicitly if it's one-way.
- New background job/timer/listener: is it idempotent if it runs twice or
  overlaps itself?

**Scheduled traps**
- Hardcoded dates, certificates, tokens, or version checks that expire.
- Unbounded growth (a table, log, list, or cache that only ever gets appended to)
  that is fine at today's volume and fails at next year's.
