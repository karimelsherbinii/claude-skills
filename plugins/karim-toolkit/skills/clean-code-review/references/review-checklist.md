# Pass 2 — Clean Code, SOLID, functions, performance, comments

Quality. Run **after** `correctness-and-security.md` — that pass owns bugs,
security, and breaking changes; this one owns how the code reads, scales, and holds
up to change. If a finding here is really a bug, it belongs in pass 1's severity.

Language-agnostic. Apply per changed file, weighted by the file's layer/module
(see `detect-conventions.md`). Each finding = problem + why + fix, with `file:line`.
Always phrase the fix in the project's own language and idioms.

## 1. Clean Code (Robert C. Martin)

**Naming**
- Names reveal intent. No `data2`, `tmp`, `x`, `flag`, single letters (except loop
  indices/math). No abbreviations a teammate must decode.
- Booleans read as predicates (`isLoading`, `hasError`, `canRetry`). Functions are
  verbs; classes/types are nouns. No type-encoded names (`strName`, `lstItems`).
- Consistent vocabulary: one word per concept (don't mix `fetch`/`get`/`load` for
  the same idea). Match the casing/convention the project already uses.

**Functions**
- Small, do one thing at one level of abstraction. A function that validates, then
  maps, then calls an API, then formats output is doing four things.
- Few parameters (0–2 ideal; 3 needs a reason; 4+ → pass an object/struct). No
  boolean flag args that switch behavior — split into two functions.
- No hidden side effects behind an innocent name. No output params where the
  language offers return values.
- Prefer early return / guard clauses over deep nesting.

**Error handling**
- Use the project's established idiom (exceptions / result-or-either types / error
  returns). Don't return `null`/`-1`/magic sentinels to signal failure where the
  project uses something better.
- No empty/swallowed catch blocks. Don't catch broadly where a specific error type
  applies. Don't ignore returned errors (e.g. unchecked `err` in Go).
- Fail loud in the right layer; don't let a low-level detail leak as a raw error to
  the top.

**Other smells**
- Duplication (DRY) — repeated logic extracted to a function/helper.
- Magic numbers/strings → named constants. Secrets/keys/URLs never hardcoded.
- Dead code, commented-out blocks, unused imports/vars, leftover debug prints/logs.
- Deep nesting (>3 levels) → extract or invert.

## 2. SOLID

- **S — Single Responsibility:** a class/function/module has one reason to change.
  A "God" class juggling I/O + business rules + formatting + state is a violation.
  Oversized files/classes → split.
- **O — Open/Closed:** extending behavior shouldn't require editing a growing
  `switch`/`if-else` over types. Prefer polymorphism/strategy/handlers.
- **L — Liskov:** subtypes/implementations honor the base contract; no
  `NotImplemented`/throwing in an override callers will hit, no narrowing behavior
  the base promised.
- **I — Interface Segregation:** interfaces/contracts stay focused; don't force
  implementers to stub methods they don't need.
- **D — Dependency Inversion:** depend on abstractions, inject dependencies. Catch
  `new`-ing / hard-instantiating a concrete dependency (DB client, HTTP client)
  inside a class instead of injecting it — it couples and blocks testing.

## 3. Comments — remove the useless

The user specifically wants **no excess comments**. Flag:
- Comments restating the code (`// increment i` over `i++`; `// constructor`).
- Commented-out code — delete it (version control remembers).
- Stale/misleading comments that no longer match the code.
- Redundant doc on self-evident getters/setters.

Keep comments that explain **why** (non-obvious business reason, a workaround, a
warning about consequences), `TODO`/`FIXME` with context, and public API docs that
add real information. Bar: would a competent teammate be confused without it? If
not, it's noise.

## 4. Optimal function design (fit for purpose)

For each non-trivial function: does it achieve its goal the best way?
- Right algorithm/data structure (no `O(n²)` where a hash/map gives `O(1)`; no
  linear scan inside a loop over the same collection).
- No redundant work: repeated computation that could be hoisted/cached, rebuilding
  the same object each call, re-reading the same source twice.
- Correct async/concurrency: sequential awaits in a loop that could run
  concurrently; blocking the main/UI/event-loop thread with heavy sync work
  (parse/sort/crypto/IO on large data) — offload to a worker/thread/isolate.
- Handles edge cases: empty/null inputs, single element, very large input, and
  failure of any dependency it calls.
- Returns the simplest thing callers need; no leaking internal mutable state.

## 5. Scalability & performance (load + large data)

The user explicitly wants code that survives many users and big datasets.

**Data / queries**
- No N+1 queries/requests (a query or call inside a loop over rows/items). Batch,
  join, or parallelize.
- Pagination / streaming / limits for large result sets — not "load everything
  then filter in memory".
- Indexed/efficient lookups for data that grows unbounded; avoid full scans.
- Cache/dedupe repeated identical work where the codebase supports it.
- Parse/serialize large payloads off the hot path / main thread.

**Memory & resources**
- No unbounded growth (lists/maps/caches that only ever add). Watch fixed-size
  assumptions that break with real data volume.
- Release resources: close files, connections, streams, timers, subscriptions;
  no leaks. Use the language's RAII/defer/try-with/finally idiom.

**Concurrency**
- Shared mutable state guarded against races; no obvious deadlock/ordering hazard.

**UI (if applicable)**
- Lazy/virtualized rendering for large lists instead of materializing everything.
- Don't recompute or allocate heavily inside render/draw paths.
- Scope reactive rebuilds so one change doesn't re-render the whole screen.

## 6. Tests

- New/changed logic (business rules, services, repositories, non-trivial helpers)
  has tests, in the project's existing framework and location.
- Tests assert observable behavior/outcomes, not private implementation details.
- Failure paths covered, not only the happy path.
- Edge cases: empty, large, boundary inputs.
- External dependencies (DB, network) mocked/faked in unit tests; no real I/O.
- Critical logic merged with zero tests → 🟠 Major (🔴 if it's a money/auth/
  data-integrity path).
