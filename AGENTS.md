# AGENTS.md

**English** | [Русский](AGENTS.ru.md)

This repository is **AI Hub**, a local macOS SwiftUI app with a Git history, tests and CI. If you are an AI agent asked to continue this project, start here.

## Read first

1. [PROJECT_PASSPORT.md](PROJECT_PASSPORT.md) or [PROJECT_PASSPORT.ru.md](PROJECT_PASSPORT.ru.md) — the complete handoff: current state, architecture, decisions, limitations and next work.
2. [README.md](README.md) or [README.ru.md](README.ru.md) — user-facing documentation.
3. The source files and tests relevant to the request.

## Working rules

- The project is ready for a local push, but **nothing has been pushed to GitHub yet**. Do not add a remote, push, publish or create a release without explicit user confirmation.
- Keep the package dependency-free (no third-party Swift packages). Target macOS 14+, Swift tools 5.9.
- Keep API keys out of JSON, logs, errors, tests and Git. Keys belong in the macOS Keychain through `KeychainStore`.
- Preserve backward compatibility of `state.json`. New persisted fields need a default and a legacy-load test.
- A project task’s context must include only the project passport, the section map, path passports and documents on the chosen path. Never leak sibling sections or documents.
- Token counts are heuristic estimates for route comparison — not billing, not exact tokenizer output, not measured money savings.
- Actual usage comes only from a provider response. Store it in `TokenUsage` / `TokenUsageRecord`; never mix it with context estimates and never turn missing usage into zero. Normalization details and tests must change together (see `docs/token-accounting.md`).
- Do not add automatic passport editing. Suggested updates require human approval.
- The app interface is Russian-only; documentation is maintained in English and Russian. Update both languages when behaviour or setup changes.
- Never commit `.private/`, `.build/`, `dist/`, `.swiftpm/` or local export folders. `.private/` contains internal commercial drafts and must stay out of public commits.
- Do not rewrite published Git history. The local tag `v0.1.0` is the intended first public release.
- Do not claim “notarized”, “App Store ready”, “enterprise ready” or similar unverified statements.

## Verify before and after changes

```bash
git status
swift test
```

At the last verified state: `swift test` → 75 executed, 1 skipped (snapshot), 0 failures. With `AIHUB_SNAPSHOT_DIR="$PWD/snapshots" swift test --filter SnapshotTests` the snapshot/layout tests run and render PNGs.

For build/export changes:

```bash
./scripts/build-app.sh
swift test --filter PilotBenchmarkTests
```

The build script produces an ad-hoc-signed universal macOS bundle and `dist/AI Hub.zip`. `dist/` is git-ignored.

## Definition of done

- the smallest reasonable change is made in the right layer (`AIHubCore` for protocol/storage/project logic, `AIHub` for UI and app state);
- relevant tests pass and new core behaviour has tests;
- UI changes have updated snapshots or screenshots;
- English and Russian docs are updated if behaviour/setup changed;
- no secrets, personal data, generated artifacts or `.private/` content are added;
- report exactly which commands were run and what remains uncertain.

## Current state and pending work

See section 8 of the project passport. In short: the public repository is prepared locally with commit/tag `v0.1.0`; the next human action is choosing a GitHub owner/repository and pushing `main` + `v0.1.0`. Then replace `[REPO_URL]` in `docs/launch-post*.md`. A donation link is still missing. Possible engineering next steps (confirm with the human first): price book/costs/budgets, document import/sync, passport patch suggestions with diff approval, routing assistance, evaluation harness, team server.

## Useful prompt for another agent

> Read `AGENTS.md` and `PROJECT_PASSPORT.md`. Check `git status`; run `swift test`. Do not push or publish without my explicit request. Then: [task].
