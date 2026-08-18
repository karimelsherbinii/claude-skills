# Karim's Claude Code Skills

A Claude Code plugin marketplace with the skills I use daily.

## Install

```bash
claude plugin marketplace add karimelsherbinii/claude-skills
claude plugin install karim-toolkit@karim-skills
```

Or run `/plugin` inside Claude Code, pick **karim-skills**, and install
**karim-toolkit** from the browser.

Restart Claude Code afterwards. Verify with `/plugin` — the skills show up as
`karim-toolkit:karim-ui-ux` and `karim-toolkit:clean-code-review`.

## Update

```bash
claude plugin marketplace update karim-skills
claude plugin update karim-toolkit
```

## What's inside

### `karim-ui-ux`

Hard rules for building any screen, card, list, or grid — Flutter or web.
Design-system boundaries, 1:1 Figma parity, asking instead of guessing,
alignment and spacing rhythm, responsive sizing, first-party framework widgets,
screen decomposition into per-widget files, OOP/SOLID for UI, and
no-duplication reuse.

Triggers when you build, redesign, or review a visual component.

### `clean-code-review`

Review a teammate's code — PR, branch, diff, or files — in any language or
framework, as a team lead. Two passes: correctness, security, and
breaking-change risk first; then Clean Code (Robert C. Martin), SOLID, the
project's own architecture and conventions, function design, scalability, and
test coverage. Auto-detects the stack and the repo's written rules, and reviews
against those rather than generic boilerplate. Findings are shown for approval
before anything is posted to the PR.

Triggers on "review this PR", "audit this code", "راجع الكود ده".

## Repository layout

```
.claude-plugin/marketplace.json     # marketplace manifest
plugins/karim-toolkit/
  .claude-plugin/plugin.json        # plugin manifest
  skills/karim-ui-ux/SKILL.md
  skills/clean-code-review/SKILL.md
  skills/clean-code-review/references/
```

Adding a skill: drop the folder under `plugins/karim-toolkit/skills/`, bump
`version` in both manifests, and push.

## License

MIT — see [LICENSE](LICENSE).
