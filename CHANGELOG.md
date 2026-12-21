# Changelog

All notable changes are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/), and versions use [Semantic Versioning](https://semver.org/).

## [0.1.0] — 2026-12-21

Initial public source release.

### Added

- native macOS SwiftUI client for OpenAI-compatible APIs, Anthropic, Google Gemini, GigaChat and Yandex AI Studio;
- streaming chat with reasoning display, Markdown rendering, chat history and retry/cancel controls;
- provider presets, model discovery, manual model IDs and custom HTTP headers;
- API-key storage in the macOS Keychain;
- projects with hierarchical passports, section passports and canonical documents;
- a context builder that loads only the task’s branch plus the project map;
- a task board with statuses, priorities, goals and acceptance criteria;
- task runs, automatic task status transitions, a run journal and token estimates;
- actual provider-reported token usage per API, model and project, including cached and reasoning token breakdowns;
- a “Token usage” dashboard with API/project/model grouping and 7-day, 30-day or all-time filters;
- normalized usage parsing for OpenAI-compatible, Anthropic, Gemini, GigaChat and Yandex streams;
- a BPMN-inspired document structure map with path highlighting, document collapsing and “open passport” navigation;
- structure validation and task-code generation;
- export to a portable Markdown folder with roadmap, tasks, journal, `pilot-report.md` and `manifest.json`;
- a new app icon, also used as the in-app brand mark;
- reproducible synthetic context benchmark;
- an AI handoff passport (`PROJECT_PASSPORT.md` / `.ru.md`) and agent instructions (`AGENTS.md`, `CLAUDE.md`, Copilot instructions);
- English and Russian documentation, CI and tag-based GitHub release workflow.

### Known limitations

- a single local user; no team server, roles, SSO or central audit;
- no automatic section routing or automatic passport updates;
- context estimates are approximate; actual usage exists only when the provider returns it, and monetary cost is not calculated;
- Markdown export only; no import yet;
- macOS 14+ only; app interface is Russian-only;
- ad-hoc signed builds, not notarized.

See [README.md](README.md) for details.
