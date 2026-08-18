---
name: karim-ui-ux
description: Karim's UI/UX and design-code rules for building any app screen. Use whenever building, redesigning, or reviewing a screen, card, list, grid, or any visual component — Flutter or web. Covers design-system boundaries, Figma 1:1 parity, asking instead of guessing, alignment and spacing rhythm, responsive sizing, newest first-party framework widgets, screen file decomposition into per-widget files, OOP/SOLID for UI, and no-duplication reuse.
---

# Karim UI/UX Rules

Rules for building any screen. **Hard rules** — apply them on every visual change, no exceptions. Where a rule names a project-specific type or path (`Default*`, `AppAssetsManager`, `main_test.dart`), read that project's conventions first and apply the same rule with that project's names.

## 1. Design system boundaries

- One design system only. In this codebase its types are prefixed `Default*` (`DefaultButton`, `DefaultSurface`, `DefaultTextRole`) in `default_*.dart`. In another project, find the equivalent single system — don't start a second one.
- No parallel widget set. Never fork a design-system widget to tweak it: extend it, or add a variant inside it.
- `Legacy*` marks what is being retired. Never write a new `Legacy*`, never use one in a new screen.
- Frozen-widget guard: shared widgets are not edited casually. Any change to one must be swept across every place it appears.
- Design tokens (color, spacing, radius, typography) come from the theme/token layer. Never a hardcoded hex, never a magic padding number inside a screen.

## 2. Figma parity

- Target is **1:1** with the Figma frame, not "close enough". Compare against the exported PNGs, side by side.
- Pull the real assets from Figma (`get_design_context` → `localhost:3845` URLs + `curl`), never a screenshot crop, never a re-drawn approximation.
- Check both languages (Arabic RTL first) and both themes (light/dark) before calling it done.
- If the frame and an existing screen disagree, the frame wins — and flag the difference.

## 3. Ask when the design is unclear

- Anything ambiguous → **ask Karim before building it**. Never guess, never invent a value, never "approximate for now". Guessing is the main source of a mismatched screen.
- Typical questions: a missing state (empty / loading / error), a spacing or color not readable from the frame, tap behavior, what long text does, a missing tablet frame, a contradiction between two frames, an asset not in the file.
- Batch them: build everything that is clear first, then ask all open questions together in one numbered list. Don't halt the whole task at the first doubt.
- Every question carries the options you can see plus your recommended default, so the answer can be one word.
- The answer becomes a written rule in the project (or in this skill), not a one-off memory.

## 4. Alignment & internal rhythm

**Across siblings**
- Widgets side by side, in a grid, or in a list share **one spacing value** between their inner elements: same gap, same padding, same icon-to-text distance. No per-tile improvisation.
- Same row/grid ⇒ same height, same corner radius, same inner padding. A tile with more content grows by rule, not by ad-hoc padding.
- Baselines and centers line up across siblings — icons on one axis, titles on one axis, trailing chevrons on one axis. Scan the column: nothing may wobble.
- Gaps between sections and gaps inside a section both come from the same spacing scale.
- Repeated tiles are one widget class rendered N times, never N hand-built copies. That is what guarantees the rhythm.

**Inside a card**
- A card holding several elements (leading/trailing, or top/bottom) must **distribute them deliberately** — pinned to their edges with the card's padding, not dumped in the middle.
- Leading element hugs the start edge, trailing hugs the end edge, flexible content takes the rest (`Expanded` / `Spacer`), so the card stays correct at any width.
- Vertical stacks: title block at top, meta/actions at bottom, explicit gaps between — not everything centered by default.
- Card padding is uniform and from the token scale.
- Verify at both extremes — longest and shortest text. Distribution must hold: nothing collapses to center, nothing overflows.

## 5. Use the framework's newest first-party widgets

- Build on the **latest widgets and APIs shipped by the framework vendor itself** (Flutter / Material team), on the SDK version the project targets. First-party first; third-party only where there is no first-party answer.
- No deprecated APIs. A deprecation warning is work to do, not noise to silence.
- When two generations exist, use the current one (newest Material component version, current navigation API, current theming API) — don't copy an outdated call from an old screen out of habit.
- Don't hand-roll what the framework already gives: no custom scroll physics, ripple, sheet, or slider rebuilt from scratch.
- Order before writing a new widget: framework catalogue → design system → only then write it.

## 6. Assets

- Never an inline `'assets/...'` string. Every path is a constant in the central assets manager (`AppAssetsManager` here), grouped by section, built from the icons/images base paths.
- Adding an icon = drop the file under `assets/` → add one constant → point the caller at the constant.
- The icon catalogue holds names and icon-data entries only — no literal strings.

## 7. Redesign method

- A redesign replaces the old screen **in place**. Never a parallel mock screen beside the real one.
- Missing endpoint → build against mock + fixtures + tests. Disable the feature rather than fake data in the UI.
- Redesigned screens are reviewed by running the test flavor (`main_test.dart` here).

## 8. Code rules for UI

- Widgets are `StatelessWidget` + Bloc/Cubit. No API calls, no navigation decisions, no formatting logic inside `build`.
- One public widget per file; file name = snake_case of the class.
- Names spelled out in full — no abbreviations anywhere: files, classes, methods, params, variables.
- Small reviewable diffs, one concern per change. No drive-by reformatting of untouched code.

## 9. Responsive sizing

- Every size is responsive: phone (small → large), tablet, iPad. No layout that only looks right on the design device.
- **Flutter mobile: `flutter_screenutil`.** Sizes go through `.w` / `.h` / `.r` / `.sp`, design size initialized once from the Figma frame. No raw pixel numbers in a screen.
- **Web / other platform: use that project's proper responsive approach** (named breakpoints, `LayoutBuilder`, `MediaQuery`) — don't port screenutil onto it.
- Breakpoints are named and shared, not re-invented per screen. Tablet/iPad gets a real layout decision (wider columns, max content width, split view), not a stretched phone screen.
- Text scales with the system font-size setting without clipping. Long Arabic strings wrap, never overflow.
- Fixed values only where the design system genuinely fixes them (hairline borders, icon strokes) — and they live in tokens.
- Check before done: smallest supported phone, largest phone, tablet portrait and landscape.

## 10. OOP + SOLID — everywhere, UI included

Not only for domain/data. The same principles govern widgets, cubits, and design-system types.

**OOP**
- Model UI pieces as real types, not loose functions returning widgets. A card is a class with its own constructor contract.
- Encapsulation: a widget owns its internal layout. Callers pass data and callbacks, never internal padding or color knobs.
- Composition over inheritance. Subclass only inside the design system, when the variant is genuinely a subtype.
- Abstraction: the constructor is the public contract — small, named, required params, no leaked implementation details.
- Polymorphism for variants (a sealed set of states/appearances) instead of boolean flags and `if` chains.

**SOLID**
- **S** — one reason to change per type. A widget renders one piece of UI; a Cubit holds one bounded concern; a usecase is one business action.
- **O** — a new appearance is a new type or enum case handled inside the design system, not surgery on a stable widget at every call site.
- **L** — a variant honors the base contract: same sizing, same semantics, no surprises when swapped in.
- **I** — small focused constructor surfaces. Don't force a caller to pass params it doesn't care about; split the widget.
- **D** — presentation depends on abstractions (usecases, repository interfaces); concretes bound only in DI. A widget never reaches for a global or service locator.

**Smells that fail this rule**
- `_buildX()` helper methods instead of classes.
- Boolean flags that change a widget's meaning (`isSpecial: true`).
- A widget reading singletons/DI inside `build`.
- One class doing layout + formatting + navigation.

## 11. Screen file decomposition

- A screen file stays small. A long `build` is a decomposition failure, not a style preference.
- Big UI = split into named widgets. The screen file only composes them — it reads as a list of widget names, top to bottom.
- Each extracted widget goes in **its own file**, one public widget per file, file name = snake_case of the widget class.
- Those files live in **the feature's own** `presentation/widgets/` folder — never in the app-wide `core/widgets/`.
- `core/widgets/` is only for what is genuinely shared across features, and by then it belongs to the design system (`Default*`).
- Widget names describe the piece of UI in full: `AccountSummaryCard`, `MoreHubTileRow` — never `Card1`, `SectionW`.
- No private `_buildSomething()` returning a widget as a substitute for extracting a widget class.

## 12. No duplication — build it once, reuse it

- Anything used more than once is written **once** as a named widget/component and called wherever needed. Copy-pasted UI is a defect.
- Second occurrence = extract. Not the third, not "later": write it in place the first time; the second time lift it into a reusable widget and replace both call sites.
- Where the extracted piece lives:
  - reused **inside one feature** → that feature's `presentation/widgets/`
  - reused **across features** → the design system in `core/widgets/`, prefixed `Default*`
  - never copy a widget from one feature into another — promote it instead.
- The difference between two copies is data, not code: pass title / icon / callback as params. A visual difference becomes a variant on the one widget, not a clone.
- Same rule for non-widget code: repeated formatting, date/number helpers, validation, mapping → one helper in `core/`.
- Before writing any widget, search for an existing one (design system first, then the feature). Reuse beats rewrite.
- Deleting the duplicates is part of the task. Extracting a shared widget while the old copies stay alive is not done.
- Boundary: don't over-abstract. Two things that merely look alike but have different reasons to change stay separate (§10). Duplication of *the same concept* is the smell; coincidental similarity is not.

## 13. Verification before done

- Static analysis clean (`flutter analyze`).
- Run the app and look at the screen — not tests alone.
- Re-read every new name against the naming rule; rename anything unclear.
- Re-check §4 rhythm and §9 breakpoints on the built screen, not on the code.
- Report failures honestly with the output. Never claim done on unverified work.

## Communication

- Reply to Karim in Arabic. Code, identifiers, comments, commit messages, and PRs stay English.
