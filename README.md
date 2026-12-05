# Karim's Claude Code Skills

[![GitHub stars](https://img.shields.io/github/stars/karimelsherbinii/claude-skills?style=social)](https://github.com/karimelsherbinii/claude-skills/stargazers)

If one of these saves you time, a ⭐ on the repo helps other developers find it.

A Claude Code plugin marketplace with the skills I use daily.

## Install

```bash
claude plugin marketplace add karimelsherbinii/claude-skills
claude plugin install karim-toolkit@karim-skills
claude plugin install store-upload@karim-skills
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

### `store-upload` (plugin)

Ship Flutter apps from your Mac to Google Play and the App Store, without CI.
**[Full guide with screenshots →](plugins/store-upload/README.md)**

<p align="center">
  <img src="plugins/store-upload/docs/images/pocketly-store-en-1.png" width="180" alt="Store screenshot made with store-upload">
  <img src="plugins/store-upload/docs/images/pocketly-store-en-2.png" width="180" alt="Second store screenshot made with store-upload">
  <img src="plugins/store-upload/docs/images/pocketly-store-ar-1.png" width="180" alt="Arabic store screenshot made with store-upload">
</p>

- **Setup**: the first run checks every tool (fastlane, Xcode, Android SDK, Node, Chrome …), installs the missing ones after you say yes, and walks you through one credentials profile per developer account.
- **Release**: preflight, a build number neither store has used, a signed AAB/IPA, a confirmation gate, then the upload. It can also promote a tested build to production.
- **Screenshots**:
  - Capture from the simulator or emulator, by hand or with an `integration_test` that taps through the app.
  - Frame them with [ICoreSoft Screenshot Studio](https://icoresoft.org/apps/screenshot-studio) through the bundled `screenshot-studio` MCP server.
  - Check every size against what the stores accept.
- **Listing**:
  - Pull the live store text and images into `store/` as files, edit them, validate them with Google, then push.
  - Guidance for the Data safety, App Privacy and content-rating forms, with answers taken from the app's code.

Nothing is uploaded or published without your yes in the chat. Requires macOS for iOS (Android works anywhere), Flutter, and Node 22+ for the MCP.

Ask Claude: «جهزلي الجهاز للرفع» or "set up store uploads" to start.

## Repository layout

```
.claude-plugin/marketplace.json     # marketplace manifest
plugins/karim-toolkit/
  .claude-plugin/plugin.json        # plugin manifest
  skills/karim-ui-ux/SKILL.md
  skills/clean-code-review/SKILL.md
  skills/clean-code-review/references/
plugins/store-upload/
  .claude-plugin/plugin.json
  .mcp.json                         # screenshot-studio MCP server
  mcp/screenshot-studio.mjs         # zero-dependency, drives Studio in headless Chrome
  skills/store-upload/              # SKILL.md, scripts/, references/, assets/
```

Adding a skill: drop the folder under `plugins/karim-toolkit/skills/`, bump
`version` in both manifests, and push.

## License

MIT — see [LICENSE](LICENSE).
