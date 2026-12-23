# AI Hub — project overview

**English** | [Русский](project-overview.ru.md) · [README](../README.md)

Repository: [github.com/Pirat21veka/ai-hub-macos](https://github.com/Pirat21veka/ai-hub-macos) · [Releases](https://github.com/Pirat21veka/ai-hub-macos/releases) · [Issues](https://github.com/Pirat21veka/ai-hub-macos/issues)

AI Hub is a free, local-first macOS app for working with several AI models and for giving them a controlled, auditable project context. It is built with SwiftUI, has no third-party Swift dependencies, and is distributed under the MIT License.

AI Hub is a **Russian-developed software project**. Author, product owner and copyright holder: [Pirat21veka (Pir)](https://github.com/Pirat21veka). See [NOTICE.md](../NOTICE.md).

## Why it exists

Most chat clients send either too little context or too much. A small prompt loses project rules and source material; pasting a whole workspace spends tokens on irrelevant sections and makes it harder to tell what the model actually read.

AI Hub explores a third option: **project passports**. The project’s fundamental rules, its section hierarchy and its canonical documents form an explicit context tree. A task declares its section, and the app assembles only the branch that belongs to that task. The user can inspect the route before running it and the post-run journal records what happened.

## What the app does

### Multi-provider chat

- OpenAI-compatible APIs, Anthropic, Google Gemini, GigaChat and Yandex AI Studio;
- streamed answers with separate reasoning display;
- provider presets, model discovery through `/models`, manual model IDs and custom headers;
- multiple chats, Markdown rendering, stop and retry;
- API keys stored in the macOS Keychain.

### Projects and passports

A project is a tree of sections. Every section has a short summary, a passport (rules, boundaries, acceptance criteria) and optional canonical documents. The root has a project passport for rules that apply to every task.

For a task, `ProjectContextBuilder` includes the project passport, the section map, the passports and documents along the path to the task’s section, and working rules. Sibling sections are excluded.

### Task board and run journal

Tasks have a code, status, priority, goal, acceptance criteria and a section. Moving a task to Queue and pressing Run opens a context-review dialog, then creates a task-linked chat. A successful answer moves the task to Review. The journal records the model, route, context estimate, result preview and errors.

### Document structure map

The **Схема** tab shows the documentation hierarchy as a BPMN-inspired map: a project pool, section folders and document leaves. Solid edges show nesting, dashed edges show document ownership. Selecting a section highlights its route and the documents that would enter the context; unrelated branches fade out. The map can hide documents, reset to the whole project and jump to the passport editor.

The map visualises `ProjectDocument` records stored in the app. It is not an executable BPMN 2.0 model and it does not import arbitrary files.

### Actual token usage

The **Расход токенов** sheet aggregates provider-reported actual usage by API, project or model and supports all-time, 30-day and 7-day filters. It keeps input, output, cached input, cache creation and reasoning tokens separate. Actual usage is also attached to each project run and shown in the journal.

This is deliberately separate from the app’s approximate context estimate. A record exists only when a provider returned usage. Monetary cost, price books and budgets are not implemented yet.

### Export and validation

Structure validation reports empty passports, missing parents, cycles, empty documents, incomplete tasks, duplicate task codes and stale runs. Export writes a portable Markdown folder with passports, documents, roadmap, task cards, journal, `pilot-report.md` and `manifest.json`.

## Privacy and data

AI Hub is local-first:

- there is no AI Hub account, analytics, telemetry or intermediate AI Hub server;
- API keys live in the macOS Keychain;
- settings, chats, projects and usage records live in `~/Library/Application Support/AIHub/state.json`;
- requests go directly to the provider chosen by the user;
- exported folders and files are written only when the user chooses to export.

The app is not affiliated with any AI provider. The user’s agreement with a provider applies to requests sent there.

## Technical character

- macOS 14+, Swift 5.9+, SwiftUI;
- separate `AIHubCore` layer for provider adapters, SSE parsing, storage, project routing, validation and export;
- `ProjectContextBuilder` and `ProjectValidator` are pure, testable types;
- `AppModel` accepts an injectable `ChatStreamFactory`, so app-level tests run without network calls;
- 75 tests, including core, AppModel and offscreen SwiftUI snapshot tests; 74 automated tests without the optional snapshot;
- synthetic context benchmark: 12,105 route tokens vs 46,575 full-project tokens (74% estimate reduction — heuristic, not billing and not an answer-quality measurement);
- GitHub Actions CI for tests and app build; a tag-triggered release workflow; MIT license.

## Current limitations

AI Hub is an experiment, not an enterprise platform. It is one local user, with no team server, SSO, roles or central audit. Section routing is manual; AI does not automatically edit passports. The UI is Russian-only while public documentation is bilingual. The app is ad-hoc signed and not notarized. Documents are app records rather than imported files. Costs and budgets are not calculated.

## Roadmap

1. A human-approved AI curator: analyse an incoming document, propose where it belongs and show a **“Now → After”** change-set preview.
2. AI-assisted section routing and document placement with a feedback memory.
3. Passport/document patch suggestions with a diff and explicit approval.
4. File import/sync with Markdown, Google Drive, Notion and Confluence.
5. A versioned price book, cost per run, budgets and alerts.
6. Team server, SSO, roles and audit.

## Author

**[Pir](https://github.com/Pirat21veka)** is the author of the idea, product owner and maintainer of AI Hub. The concept of project passports as a context-routing mechanism is his. The code and documentation are developed in collaboration with the DeepSeek Harness AI assistant.

Questions, bug reports and proposals can be posted in the repository’s GitHub Issues after publication.

## Read next

- [README](../README.md) — installation, providers and usage;
- [Project passport](../PROJECT_PASSPORT.md) — the full technical handoff for AI assistants;
- [Token accounting research](token-accounting.md) — provider semantics and industry practice;
- [Context benchmark](context-benchmark.md) — reproducible synthetic measurement;
- [Contributing](../CONTRIBUTING.md) and [Security](../SECURITY.md).
