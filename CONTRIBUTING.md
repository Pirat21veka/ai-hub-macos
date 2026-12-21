# Contributing to AI Hub

**English** | [Русский](CONTRIBUTING.ru.md)

Thanks for considering a contribution. AI Hub is a small, experimental open-source project; focused fixes and well-tested changes are more useful than large rewrites.

## Before you start

- For a substantial change, open an issue first and describe the problem and intended approach.
- Do not add third-party Swift packages without discussing it in an issue first.
- Never include API keys, real conversations, customer documents or local `state.json` files in an issue, commit or screenshot.
- Do not commit `.build/`, `dist/`, `.private/` or generated export folders.

## Development setup

Requirements: macOS 14+, Xcode or Command Line Tools with Swift 5.9+.

```bash
swift test
./scripts/build-app.sh --no-archive
```

Optionally render the interface snapshots (requires no screen recording permission):

```bash
AIHUB_SNAPSHOT_DIR="$PWD/snapshots" swift test --filter SnapshotTests
```

Without `AIHUB_SNAPSHOT_DIR` the snapshot test is skipped. Snapshot images are written to the selected directory and can be reviewed as normal files.

## What to test

- network and parsing logic belongs in `AIHubCore` and should have unit tests (`Tests/AIHubCoreTests/`);
- a new provider needs tests for request body, headers, streamed events and model-list parsing;
- model, storage and provider-state changes belong in `Tests/AIHubSnapshotTests/AppModelTests.swift`;
- project routing, validation and export changes need tests in `ProjectPassportTests.swift` or `ProjectExporterTests.swift`;
- UI changes should include updated snapshots when possible;
- use synthetic data and tests’ temporary directories, never real credentials.

## Code style

- target macOS 14 and Swift 5.9 language mode; keep the package dependency-free;
- keep protocol-specific networking in `Sources/AIHubCore`; SwiftUI views should consume `ChatStreamEvent` rather than provider details;
- mark UI state and app mutations with `@MainActor` where the surrounding type already uses it;
- keep credentials out of `ProviderConfig`, logs, errors and preset JSON;
- the app interface is currently Russian-only; public documentation is maintained in English and Russian. If you add a user-facing string, keep it understandable and avoid hard-coded personal data;
- prefer small, focused diffs and explain behaviour changes in the pull request.

## Pull request checklist

- [ ] `swift test` passes locally (the snapshot test may be skipped without `AIHUB_SNAPSHOT_DIR`);
- [ ] new behaviour has tests, or the omission is explained;
- [ ] `README.md`, `README.ru.md` or `CHANGELOG.md` are updated when behaviour, setup or limitations change;
- [ ] no secrets, personal data, build artifacts or private commercial documents are included;
- [ ] screenshots and snapshot changes are included for UI work where relevant.

## Security

Please do not report vulnerabilities in public issues. See [SECURITY.md](SECURITY.md) / [SECURITY.ru.md](SECURITY.ru.md).

## License

By contributing, you agree that your contribution is licensed under the [MIT License](LICENSE), the same license as the project.
