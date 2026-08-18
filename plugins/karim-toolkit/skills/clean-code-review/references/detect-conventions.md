# Detect the project's conventions before reviewing

You review code against the standards *the project sets for itself*. Spend a few
minutes learning the repo first — a finding grounded in the project's own patterns
lands; a generic one gets ignored. Skip this and you'll flag idiomatic code as
wrong and miss real violations of the project's rules.

## 0. The project's written rules (read these first)

Inferring conventions from code is guesswork. Many repos state their rules
explicitly — those override anything you infer, and a violation of a written rule
is a finding you can cite instead of argue.

Look for and read whichever exist:

| File | What it gives you |
|---|---|
| `CLAUDE.md`, `AGENTS.md` (root + subdirectories) | The project's own instructions: architecture, forbidden patterns, required idioms |
| `CONTRIBUTING.md`, `docs/`, `ARCHITECTURE.md`, ADRs | Layering rules, review expectations, decisions already made |
| `README.md` | Stack, setup, module map |
| `analysis_options.yaml`, `.eslintrc*`, `eslint.config.*`, `ruff.toml`, `.rubocop.yml`, `.golangci.yml`, `tsconfig.json`, `.editorconfig` | Enabled lint rules, strictness settings, style the tooling already enforces |
| `.github/pull_request_template.md`, CI workflow files | What the team checks on every PR |

Two consequences for the review:
- A rule the linter already enforces is **not** your finding — the pipeline catches
  it. Spend the review on what tooling can't see.
- A rule written in `CLAUDE.md`/`CONTRIBUTING.md` but not enforced by tooling is
  exactly where to look: nothing else is checking it.

Nested `CLAUDE.md` files apply to their own subtree — check for one next to the
files under review, not just at the repo root.

## 1. Language & stack

Identify the language(s) and framework from the manifest/build files:

| Signal file | Stack |
|---|---|
| `pubspec.yaml` | Dart / Flutter |
| `package.json` | JS/TS (check deps: React, Vue, Express, Nest, Next…) |
| `pom.xml`, `build.gradle` | Java/Kotlin (Spring, Android…) |
| `requirements.txt`, `pyproject.toml` | Python (Django, FastAPI, Flask…) |
| `go.mod` | Go |
| `Cargo.toml` | Rust |
| `*.csproj`, `*.sln` | C#/.NET |
| `composer.json` | PHP (Laravel, Symfony…) |
| `Gemfile` | Ruby (Rails…) |

Note the language's own idioms — error handling (exceptions vs result types vs
error returns), null/optional handling, async model, immutability conventions.
A finding must respect the language: `Either`/`Result` types in FP-leaning
codebases, `error` returns in Go, exceptions in Java/Python, etc.

## 2. Architecture pattern

Read the directory tree (`find <src> -type d`, or list top folders) and infer the
pattern. Common ones:

- **Clean / Hexagonal / Onion** — `domain` / `data` (or `infrastructure`) /
  `application` / `presentation`. Dependencies point inward; the domain/core layer
  depends on nothing outward.
- **Layered / N-tier** — `controllers` / `services` / `repositories` / `models`.
- **MVC / MVVM** — `models` / `views` / `controllers` (or `viewmodels`).
- **Feature-first / modular** — top-level folders per feature, each with its own
  internal layering.
- **Flat / script** — small projects with no formal layering; judge by cohesion,
  not by an imaginary architecture.

Don't impose an architecture the project doesn't use. If it's a small flat repo,
reviewing it against "clean architecture" is wrong — review it for cohesion,
naming, and correctness instead.

## 3. The dependency rule (if the project is layered)

Once you know the pattern, the most valuable architecture check is: **do
dependencies flow the right way?** For inward-pointing architectures:

- Inner/core/domain layers must NOT import framework, I/O, DB, HTTP, or UI code,
  nor anything from outer layers.
- Business logic belongs in the core/service/usecase layer — not in
  controllers/views/widgets, and not in data-access classes.
- Implementation details (SQL, JSON keys, HTTP status codes, ORM entities) must
  not leak into the core layer or the presentation layer.

For non-layered projects, the equivalent check is module cohesion and coupling: is
each module focused, are dependencies sensible, is there a tangle of cross-imports?

## 4. The project's own idioms

Open 2–3 existing files *similar to the one under review* and note how the project
already does things:

- **Error handling** — exceptions? result/either types? error returns? Wrapped how?
- **Dependency injection** — a DI container, constructor injection, service
  locator, globals?
- **Naming** — casing, prefixes/suffixes (`*Service`, `*Impl`, `*Repository`),
  file naming.
- **State / data flow** — how state is managed and passed around.
- **Tests** — framework, file location (`test/`, `__tests__`, `*_test.go`), naming,
  mocking style.

When the change under review diverges from an established, working pattern *without
reason*, that inconsistency is itself a finding — consistency is part of clean.

## Output of this step

Before writing findings, you should be able to state in one line:
**"<language> / <framework> / <architecture>, errors via <idiom>, DI via <idiom>,
tests in <location> with <framework>."** That sentence anchors every finding that
follows, and goes in the report's **Stack:** line.

Plus, if the repo has written rules: the two or three that matter for this diff,
so you can cite them by file when a finding breaks one.
