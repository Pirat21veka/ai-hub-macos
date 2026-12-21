# AI Hub — Project Passport

**English** | [Русский](PROJECT_PASSPORT.ru.md) · [AGENTS.md](AGENTS.md) · [README](README.md)

Last updated: 2026-12-21 · Version: 0.1.0

> **If you are an AI assistant asked to accept this project and continue it, read this file and [AGENTS.md](AGENTS.md) first.** The project is a local macOS app with a Git history, tests, CI configuration and planned work. Do not rely on the conversation that produced it; this file is the handoff.

## 1. Snapshot

- **Product:** AI Hub — a native macOS SwiftUI client for several AI providers, with chats and a Projects mode based on hierarchical “project passports”.
- **Platform:** macOS 14+, Swift tools 5.9+, SwiftUI, no third-party Swift packages.
- **License:** MIT (`LICENSE`).
- **Repository state:** local Git repository on `main`. Initial source commit `f860936`; tag `v0.1.0` is the shareable release state after this handoff commit. **No GitHub remote or push has happened yet.** CI has been configured but not yet run on GitHub.
- **Build state:** `./scripts/build-app.sh` produces `dist/AI Hub.app` and `dist/AI Hub.zip`. The build is universal (arm64 + x86_64), **ad-hoc signed and not notarized**. `dist/` is ignored by Git.
- **Last verification (2026-12-21):** `swift test` → 75 tests executed, 1 skipped (snapshot), 0 failures. Snapshot tests pass when `AIHUB_SNAPSHOT_DIR` is set. The benchmark printed 12,105 route tokens vs 46,575 full-project tokens.
- **Interface language:** Russian only. Public documentation is maintained in English and Russian.
- **User data:** API keys in macOS Keychain (`local.aihub.desktop.api-keys`); settings, chats and project data in `~/Library/Application Support/AIHub/state.json`. No telemetry, no AI Hub server.

## 2. What the product does

### Chat mode

Configure providers and models, then send messages. Supported protocol families: OpenAI-compatible, Anthropic, Google Gemini, GigaChat (OAuth key exchange) and Yandex AI Studio (`Api-Key`, `OpenAI-Project`). Streams are SSE-based; reasoning content is shown separately.

### Projects mode

A project is a tree of sections. Every node has:

- a short summary for the map;
- a **passport** (rules, boundaries, acceptance criteria);
- for sections, canonical documents.

The root project also has a **project passport** — fundamental rules, design style and rules for AI — which is included with every task.

The workflow: create a project → fill the passport and sections/documents → add a task (code, title, goal, acceptance criteria, section, priority) → move it to Queue → Run. Running creates a chat linked to the task and inserts a system message with the branch context. On success the task moves to Review; on error it moves to Blocked; cancelling returns it to Queue. The Journal records model, route, estimated tokens, share of the full project, response preview and errors. Export writes a Markdown folder.

The **Схема** tab renders the section/document hierarchy on a SwiftUI Canvas as a BPMN-inspired left-to-right map. Solid edges are hierarchy, dashed edges are document associations. Selecting a section highlights its root path and the documents included in its context; unrelated branches fade out. It toggles document leaves, resets to the project root and can jump to the selected passport. The map is built from `ProjectDocument` records in `state.json`, not from files on disk, and is not an executable BPMN 2.0 diagram.

### Context route (the core idea)

`ProjectContextBuilder.build(project:targetSectionID:)` includes:

1. the project passport;
2. a map of all sections — titles and short descriptions only;
3. passports of the sections on the path from the root to the task’s section;
4. canonical documents of **every section on that path** (parent documents are inherited);
5. working rules: do not invent facts, do not read sibling branches, list what to update.

Sibling sections, their passports and their documents must not enter the context. With no section selected, only the project passport and the map are loaded.

Token numbers are a heuristic (`ceil(character count / 3.2)`) for comparing routes, not billing. The “full project” comparison is a hypothetical prompt built by the same builder. Quality of answers is not measured by the benchmark.

### Actual token usage

Provider-reported usage is stored separately from the context estimate. `TokenUsage` normalizes input/output and optional cached, cache-creation and reasoning tokens. `TokenUsageRecord` attributes one usage event to a provider, model and optional project/task/conversation/run; `ProjectRun.usage` keeps the same value next to a task run. `PersistedState.usageRecords` is local and optional for old state files.

The **Расход токенов** sheet groups by API, project or model and filters 7 days / 30 days / all time. The project journal shows actual tokens per run and a project total. `stream_options.include_usage` is requested for OpenAI-compatible/Yandex streams; HTTP 400/422 retries once without it. Anthropic, Gemini and GigaChat payloads are normalized as described in `docs/token-accounting.md`. Missing usage is not converted to zero: only provider-reported usage creates a record. No monetary pricing is implemented.

## 3. Repository map

Read these in order:

1. `PROJECT_PASSPORT.md` / `PROJECT_PASSPORT.ru.md` — this handoff.
2. `AGENTS.md` — operational rules for coding agents.
3. `README.md` or `README.ru.md` — user-facing documentation.
4. Relevant source files and their tests.

Key paths:

| Path | Role |
|---|---|
| `Sources/AIHubCore/` | Provider adapters, SSE parsing, storage, Keychain, project models, context builder, validator, exporter |
| `Sources/AIHub/` | SwiftUI views, `AppModel` (state and side effects), app entry point |
| `Sources/AIHubCore/ProjectModels.swift` | `AIProject`, `ProjectSection`, `ProjectDocument`, `ProjectTask`, `ProjectRun` |
| `Sources/AIHubCore/ProjectContextBuilder.swift` | Context route, task prompt, token estimates, `ProjectValidator` |
| `Sources/AIHubCore/ProjectExporter.swift` | Portable Markdown export, `pilot-report.md`, manifest, ASCII slugs |
| `Sources/AIHubCore/TokenUsageModels.swift` | Normalized `TokenUsage`, `TokenUsageRecord`, totals and groupings by API/project/model |
| `Sources/AIHub/AppModel.swift` | Chat/task state, streaming, run journal, persistence; accepts an injectable `ChatStreamFactory` for tests |
| `Sources/AIHub/UsageDashboardView.swift` | “Расход токенов” sheet and period/grouping filters |
| `Sources/AIHub/ProjectStructureView.swift` | Layout and SwiftUI Canvas for the BPMN-inspired document structure map |
| `Tests/AIHubCoreTests/` | Parser, request, storage, context, validation and export tests |
| `Tests/AIHubSnapshotTests/` | `@MainActor` AppModel tests and offscreen SwiftUI snapshot tests |
| `scripts/build-app.sh` | Universal release build, ad-hoc signing, ZIP publication; `--no-archive` skips the ZIP |
| `.github/workflows/ci.yml` | `swift test` and app build on push/PR; configured, not yet run on GitHub |
| `.github/workflows/release.yml` | On a `v*` tag: test, build, attach `dist/AI Hub.zip` to a GitHub Release |
| `docs/` | Benchmark and launch announcement in English and Russian |
| `docs/token-accounting.md` / `.ru.md` | Provider usage semantics, industry practice, implementation rules and next steps |
| `.private/` | **Not public and git-ignored.** Internal pilot sales documents, publishing checklist and donation drafts |

`dist/`, `.build/`, `.private/` are in `.gitignore`. Never add them to a public commit.

## 4. Constraints and invariants

- **No third-party Swift dependencies.** Keep the package self-contained.
- **API keys never go into JSON, logs, errors or the repository.** Use `KeychainStore`. `ProviderConfig` must stay key-free.
- **Preserve backward compatibility of `state.json`.** `PersistedState` has custom decoding so old files without `projects` and optional provider fields still load. Any new persisted field needs a default and a legacy-load test.
- **Do not leak sibling context.** The route must contain only the selected branch plus the project-level map. Preserve the root map, path passports and inherited path documents.
- **Label token figures as estimates.** They are not exact tokenizer counts and are not a billing or ROI measurement.
- **One stream at a time.** Task-run state changes happen only while the task is `inProgress`; do not overwrite a status the user changed manually. Success → `review`, failure → `blocked`, cancel → `ready`.
- **AI never auto-applies passport edits.** It can mention needed updates; a human makes changes.
- **Project export is a one-way snapshot.** Import/sync is not implemented.
- **The interface is Russian-only.** Docs are bilingual. If you add UI strings, keep the current language style unless the user explicitly starts localization.
- **No telemetry or intermediate server.** Requests go directly to the provider chosen by the user.
- **Do not push, create a public fork or publish a release without explicit user confirmation.** The user said the repo is not published yet.
- **Do not make unverified claims.** Do not say “notarized”, “App Store ready”, “enterprise ready”, “saves 74% money” or “auto-updates passports”. The current build is ad-hoc, the benchmark is synthetic and sections are chosen manually.

## 5. Important implementation decisions

- The app is local and single-user by design for now; there is no backend, auth, team server, SSO or usage ledger.
- The context message is a **system message inserted into the API history**, not stored in the visible `Conversation.messages`.
- `TaskRun` lives inside the project (`project.runs`). A task run is linked to a `Conversation` by `projectID`/`taskID`.
- Project runs are finalized in `cancelStreaming` / stream completion. The active run is tracked in memory; after a restart `sanitizeLoadedProjects` resets stale `inProgress` tasks and marks running runs cancelled.
- `ProjectExporter` generates ASCII-transliterated folder/file slugs. IDs, tree titles and content remain intact. Export uses a new folder, appending `-2`, `-3` if the name exists.
- `AppMark` loads `Contents/Resources/AppIcon.png` in the app bundle and falls back to a small SwiftUI mark when running tests/dev without that resource.
- `AppModel` has an injectable `ChatStreamFactory`; tests use it to verify context injection and run-state transitions without network calls.
- `README.md` is English; `README.ru.md` is Russian. Other public docs have `.ru.md` counterparts. Keep both sides in sync.

## 6. Verified behavior and test expectations

Run:

```bash
swift test
AIHUB_SNAPSHOT_DIR="$PWD/snapshots" swift test --filter SnapshotTests
./scripts/build-app.sh
swift test --filter PilotBenchmarkTests
```

Expected:

- `swift test` → **75 executed, 1 skipped, 0 failures** without `AIHUB_SNAPSHOT_DIR` (74 passing tests plus one skipped snapshot test);
- the snapshot command renders and checks AppModel tests plus the snapshot target (10 tests at last run);
- the build prints `Build complete!`, verifies its signature and publishes `dist/AI Hub.zip` (about 4.5 MB);
- the benchmark prints `PILOT_BENCHMARK context_tokens=12105 full_tokens=46575 share_percent=26.0 savings_percent=74.0 documents_in_route=4 total_sections=7`.

What is covered by tests:

- request construction, SSE decoding, model-list parsing, storage round trips and legacy state loading;
- context routing (path passports/docs, sibling exclusion), task prompts, validation and export folder tree;
- end-to-end `runTask` with an injected stream ensures the system context is present, the task goes to `review`, the journal is completed and the chat is linked;
- usage parsing for OpenAI-compatible, Anthropic, Gemini and GigaChat payloads; request `stream_options` fallback; aggregation by API/project/model; persistence and AppModel recording of actual usage;
- snapshot rendering for chats, providers, projects, board, journal and task sheets.
- snapshot rendering for the document structure map in both full-project and selected-route states.

What is **not** covered: real live provider requests with paid credentials, notarization, GitHub-hosted CI runs, end-user accessibility testing, live verification of provider usage payloads and monetary cost.

## 7. Known limitations and non-goals

- text chat only; no vision, attachments, audio or voice;
- no tool/function calling, MCP or agent workflows;
- no temperature/system prompt/max-token controls in the UI (Anthropic fixed `max_tokens = 4096`);
- OpenAI Responses API and Azure OpenAI need an adapter;
- model discovery depends on `/models`; fallback is manual model IDs;
- section routing and passport updates are manual;
- context estimates are approximate; actual usage exists only when the provider returns it, and monetary cost is not calculated;
- one-way export; no import/sync with Markdown, Google Drive, Notion or Confluence;
- no deadlines, assignees or drag-and-drop on the board;
- no team server, SSO, roles or central audit;
- ad-hoc signing only; not notarized;
- UI Russian only.
- the document map is read-only, not BPMN 2.0 and cannot import real files;

See `README.md` / `README.ru.md` for the user-facing list.

## 8. What is next

### Waiting on the human

1. Choose the GitHub owner/repository name and push `main` plus tag `v0.1.0` (see `.private/publishing-checklist.md`). This publishes the tag-triggered release workflow.
2. Replace `[REPO_URL]` in `docs/launch-post.md` and `docs/launch-post.ru.md` before announcing.
3. Donation links are not set. `.private/donation-snippets.md` contains drafted copy. Add a real Boosty/DonationAlerts/ЮMoney/GitHub Sponsors URL to both READMEs and optionally `.github/FUNDING.yml` — do not invent a link.
4. Decide whether the app interface should be localized to English (not started).

### Engineering candidates (not scheduled — confirm with the human first)

1. **Price book and budgets** — add per-model prices with effective dates, cost per run and budgets/alerts; actual token usage is already recorded.
2. **Document import/sync** — Markdown/Google Drive/Notion/Confluence; export already exists.
3. **Passport patch suggestions** — after a task, propose a diff to passports/documents for human approval (never auto-apply).
4. **Better routing assistance** — suggest a section from the task description; manual choice is current behaviour.
5. **Evaluation harness** — track answer quality / regressions independent of context size.
6. **Team/server capabilities** — SSO, roles, audit. This is a new architecture, not a small patch.

## 9. How to accept the project

1. Run `git status`, `git log --oneline -5` and `git tag --list`. Do not rewrite published history; the repository has not been pushed yet.
2. Run `swift test`. Read failing test names before editing.
3. Open the source area relevant to the request. The UI and `AppModel` are in `Sources/AIHub`; protocol/storage/project logic is in `Sources/AIHubCore`.
4. Make the smallest change. Add tests for core behaviour. Update English and Russian docs when behaviour changes.
5. Run tests and, for layout changes, render snapshots with `AIHUB_SNAPSHOT_DIR="$PWD/snapshots" swift test --filter SnapshotTests` and inspect the PNGs.
6. Update this passport if you change architecture, constraints, publication state or the current work list.
7. Report exactly what was run, what passed, and what remains uncertain. Do not claim a task is finished unless its acceptance criteria are met.

### Useful prompt for the human to give another AI

> You are taking over AI Hub in this folder. Read `AGENTS.md` and `PROJECT_PASSPORT.md` first. Check `git status` and run `swift test`. Do not push or publish anything unless I explicitly ask. Then do: [task].
