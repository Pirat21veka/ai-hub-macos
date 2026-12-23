# AI Hub — a multi-provider API client for macOS

**English** | [Русский](README.ru.md)

A native SwiftUI app for macOS that connects several AI providers, keeps API keys in the macOS Keychain and lets you chat with different models in one window. No third-party Swift dependencies.

**Status:** an experimental local tool, version 0.1.0. Licensed under [MIT](LICENSE). Community support only, provided “as is”, with no SLA. The app interface is currently in Russian; the documentation is available in English and Russian.

**Russian-developed software.** Author, product owner and copyright holder: [Pirat21veka (Pir)](https://github.com/Pirat21veka). See [NOTICE.md](NOTICE.md).

**GitHub:** [Pirat21veka/ai-hub-macos](https://github.com/Pirat21veka/ai-hub-macos) · [Releases](https://github.com/Pirat21veka/ai-hub-macos/releases) · [Issues](https://github.com/Pirat21veka/ai-hub-macos/issues)

> **For AI assistants:** read [AGENTS.md](AGENTS.md) and the [project passport](PROJECT_PASSPORT.md) ([Русский](PROJECT_PASSPORT.ru.md)) before changing the project.

Read the full project story: [Project overview](docs/project-overview.md) ([на русском](docs/project-overview.ru.md)).

<img src="Resources/AppIcon.png" width="128" alt="AI Hub icon">

![AI Hub chat](snapshots/chat-messages.png)

## Features

- several providers at once: OpenAI-compatible APIs, Anthropic, Google Gemini, GigaChat and Yandex AI Studio;
- streamed responses (SSE) with text appearing as it is generated;
- a separate reasoning view for reasoning models (DeepSeek, Claude thinking, Gemini thought parts);
- presets: OpenAI, Anthropic, Gemini, GigaChat, Yandex AI Studio, OpenRouter, DeepSeek, Groq, Mistral, xAI, Together AI, Ollama and LM Studio;
- a custom OpenAI-compatible provider with arbitrary base URLs and HTTP headers;
- model discovery through `GET /models`, search and manual model IDs when a provider does not expose the endpoint;
- multiple chats with autosaved history, automatic titles from the first message and chat deletion;
- Enter to send, Shift+Enter for a new line, cancel generation and retry a failed request;
- Markdown rendering: paragraphs, emphasis, inline code and fenced code blocks with copy buttons;
- projects with hierarchical project passports, section passports and canonical documents;
- a BPMN-inspired document structure map: project → sections → subsections → documents, with route highlighting;
- a task board with statuses, priorities, goals and acceptance criteria;
- a task run dialog that shows the context route and token estimate, then sends the task to a model;
- a run journal with the model, route, token estimate, share of the full project, result or error;
- actual provider-reported token usage per API, model and project, with input, output, cached and reasoning breakdowns;
- a token usage dashboard with API/project/model grouping and 7-day, 30-day or all-time filters;
- structure validation for empty passports, broken parents, cycles, empty documents and tasks without criteria;
- project export to a portable Markdown folder: passports, documents, roadmap, tasks, journal, `pilot-report.md` and `manifest.json`;
- the same new icon inside the app as in the app bundle;
- light and dark macOS appearances;
- API keys stay in the macOS Keychain; settings and history live in `~/Library/Application Support/AIHub/state.json`.

Prebuilt archives are published in GitHub Releases (universal binary: Apple Silicon + Intel, macOS 14+; ad-hoc signed). Unpack the archive into `/Applications` or `~/Applications`. If Gatekeeper rejects the unsigned build, build from source with `./scripts/build-app.sh`.

## Quick start

1. Download the latest ZIP from GitHub Releases, unpack it into `/Applications` (or `~/Applications`) and open `AI Hub.app`.
2. In the «API и модели» (API & models) window, click «Добавить API» (Add API) and choose a provider.
3. Check the base URL, paste your API key and click «Сохранить» (Save).
4. Click «Загрузить из API» (Load from API), select the models you need and apply the selection.
5. Close settings, choose a model in the top-right corner and send a message.

For local models:

```bash
# Ollama example: the server must be running and the model downloaded
ollama serve
ollama pull qwen2.5-coder
```

In AI Hub choose the **Ollama** preset (`http://localhost:11434/v1`), leave the API key empty and click «Загрузить из API». For LM Studio use the preset `http://localhost:1234/v1` and start its local server.

### GigaChat

1. Get an **authorization key** in GigaChat Studio — a Base64 string, not an access token.
2. «Добавить API» → **GigaChat**. The base URL `https://api.giga.chat/v1` is pre-filled.
3. Choose the Scope matching your plan: `GIGACHAT_API_PERS`, `GIGACHAT_API_B2B` or `GIGACHAT_API_CORP`.
4. Paste the authorization key, click Save and then Load from API.

The app exchanges the key for an access token at `POST https://ngw.devices.sberbank.ru:9443/api/v2/oauth`, keeps the token in memory and refreshes it on expiry or a 401 response. Only the authorization key is stored in the Keychain.

GigaChat uses Russian Ministry of Digital Development root certificates. If macOS reports a TLS error, install the root certificate using [Sber’s official instructions](https://developers.sber.ru/docs/ru/gigachat/certificates); the link is also shown in the key card. See the [GigaChat API reference](https://developers.sber.ru/docs/ru/gigachat/api/reference/rest/gigachat-api).

### Yandex AI Studio

1. In Yandex Cloud create a service account with AI Studio access and issue an API key. You will also need the catalog’s **Folder ID**.
2. «Добавить API» → **Yandex AI Studio**. Base URL: `https://ai.api.cloud.yandex.net/v1`.
3. Enter the Folder ID, save the API key and click Load from API.
4. If model discovery does not work, add an ID manually, for example `yandexgpt/latest`. The app will turn it into `gpt://<Folder ID>/yandexgpt/latest`.

Requests use the OpenAI-compatible `POST /v1/chat/completions` with `Authorization: Api-Key <key>` and `OpenAI-Project: <Folder ID>` headers. Full `gpt://…` URIs are supported too. See [Yandex AI Studio](https://aistudio.yandex.ru/).

## Projects and passports

The sidebar has a **Chats / Projects** switch. A project is not just a chat folder; it is an explicit context hierarchy for tasks:

```text
Project passport (fundamental rules, design system, section map)
  └─ Section passport “Analytics”
       ├─ Document “Metric calculation methodology”
       ├─ Subsection passport “Reports”
       │    ├─ Document “Weekly report template”
       │    └─ Subsection passport “Export”
       └─ Subsection passport “Dashboards”
```

How it works:

1. Switch to **Projects** → **New project**. AI Hub creates a project passport and a starter “Main” section.
2. Describe the fundamental rules, design style and AI instructions in the project passport. Every task reads this text.
3. Add sections and subsections. Each has a short map summary, a passport and canonical documents. Parent-section documents are inherited by tasks in deeper sections.
4. On the **Tasks** tab create a task: code, title, goal, acceptance criteria, section and priority. Move it to **Queue**.
5. Click **Run** to see the context route, token estimate, model picker and extra instructions. Starting the task creates a linked chat.
6. After a successful reply the task moves to **Review**; **Accept** moves it to **Done**. An error moves it to **Blocked**; cancelling a run returns it to **Queue**.
7. The **Journal** tab shows which model answered, which route was read, how many tokens the context estimate is and what share of the full project it represents.
8. **Export** in the project header saves a folder with passports, documents, the roadmap, tasks, journal, a pilot report and `manifest.json`. Use it for review, Git or team handoff.

### What the AI actually receives

`ProjectContextBuilder` builds one system message for the chosen branch only:

- the project passport;
- a map of all sections (titles and short descriptions only, so the model understands the structure);
- section passports along the path to the task’s section, from the root down;
- canonical documents of every section on that path;
- working rules: do not invent facts, do not read sibling branches, and list what should be updated at the end.

Sibling sections, their passports and documents are excluded. The full project text is never sent by default. Token counts are estimates (`≈`) for comparing routes — they are not billing.

### Document structure map

The **Схема** tab shows the project’s documentation as a BPMN-inspired map: the project pool on the left, section folders in columns, and documents as document-shaped leaves. Solid arrows mean hierarchy, dashed arrows mean “document belongs to this section”.

Select a section to highlight its route to the root and the documents that would be included in that branch; unrelated branches fade out. The bottom bar shows the selected route, context token estimate and document count. **Весь проект** clears the selection, **Скрыть документы** collapses document leaves, and **Открыть паспорт** switches to the passport editor for the selected section.

The map is built from the project’s documents (`ProjectDocument` title/body stored in `state.json`), not from arbitrary files on disk. It is a visualisation only — not an executable BPMN 2.0 diagram and not a file-import feature.

![Document structure map](snapshots/project-structure-selected.png)

### Structure validation

The **Structure is OK / Validate structure** button in the project header lists issues: an empty passport, a section with a missing parent, a cycle, an empty document, a task without a goal or acceptance criteria, a duplicate task code or a stale running run.

![Section passport](snapshots/project-passport-section.png)

![Task board](snapshots/project-tasks.png)

Passports and documents are not updated automatically after an AI reply: the model is instructed to suggest updates, but a person edits the text. Choosing the task’s section is manual too.

### Context benchmark

[docs/context-benchmark.md](docs/context-benchmark.md) describes a reproducible synthetic benchmark: 7 sections, 16 documents, 4 documents on the chosen route. The context estimate is 12,105 tokens versus 46,575 tokens for the full project — a 74.0% reduction.

This is a character-based heuristic, not a real tokenizer, and it does not measure answer quality. The test is `swift test --filter PilotBenchmarkTests`. [Russian version](docs/context-benchmark.ru.md).

## Actual token usage

The **Расход токенов** button in the sidebar opens a usage dashboard. It shows actual tokens reported by the selected APIs: total, input, output, cached share and the number of accounted responses. You can group by **API**, **project** or **model** and filter by all time, 30 days or 7 days.

Actual usage is also attached to each project run and summarised at the top of the project journal. It is kept separate from the heuristic context estimate: one is what the provider reported, the other is the app’s approximate route size.

OpenAI-compatible providers are asked for the final streaming usage chunk; if an endpoint rejects `stream_options`, the stream retries once without it. Anthropic, Gemini and GigaChat usage payloads are normalized, including cache tokens and reasoning tokens where provided. Interrupted or cancelled streams may not return usage; they are not silently counted as zero.

The design is based on practices from Langfuse, LiteLLM, Helicone, OpenRouter and OpenTelemetry. Sources, provider-specific semantics and next steps (price book, budgets) are in [docs/token-accounting.md](docs/token-accounting.md) / [на русском](docs/token-accounting.ru.md).

![Token usage by API](snapshots/usage-dashboard-api.png)

## Architecture

The project avoids describing every API with one JSON template and separates the layers instead:

```
SwiftUI views
        ↓
AppModel — chats, providers and models state
        ↓
ProviderClient — adapter selection, HTTP, SSE
        ↓
OpenAIAdapter / AnthropicAdapter / GeminiAdapter
GigaChatAdapter (+ GigaChatAuth: OAuth) / YandexAdapter
        ↓
StreamDecoder → ChatStreamEvent (.text / .reasoning)
        ↓
UI does not know which provider is answering
```

Key types:

- `ProviderConfig` — name, protocol, base URL, model list, extra headers, plus `folderID` for Yandex and `gigachatScope` for GigaChat. It never contains API keys.
- `ChatMessage` / `Conversation` — one message and dialog format for every provider.
- `ProviderClient` — public `stream(...)` and `fetchModels(...)` entry points.
- `ProviderKind` — protocol family: `.openAICompatible`, `.anthropic`, `.gemini`, `.gigachat`, `.yandex`.
- `SSEParser` / `SSEByteParser` — provider-independent server-sent events parsing.
- `OpenAIStreamDecoder`, `AnthropicStreamDecoder`, `GeminiStreamDecoder` — map provider events to `ChatStreamEvent`.
- `GigaChatAuth` — an actor with OAuth key exchange and an in-memory token cache; GigaChat and Yandex share the OpenAI-compatible stream decoder.
- `YandexAdapter` — adds `Api-Key` and `OpenAI-Project` headers and expands short model IDs into `gpt://<folder>/…`.
- `AIProject`, `ProjectSection`, `ProjectDocument`, `ProjectTask`, `ProjectRun` — projects, passports, tasks and the run journal.
- `ProjectContextBuilder` — builds the route context and its token estimate; `ProjectValidator` reports structural problems.
- `ProjectExporter` — writes the portable Markdown folder with `pilot-report.md`, `roadmap.md` and `manifest.json`.
- `TokenUsage`, `TokenUsageRecord`, `TokenUsageTotals` — normalized actual usage and its provider/project/model attribution.
- `TokenUsageAggregator` — totals and breakdowns by provider, project or model.
- `KeychainStore` — read, write and delete secrets with `Security.framework`.

### Add an OpenAI-compatible service without code

If a service supports OpenAI-compatible `POST /chat/completions` and `GET /models`, no code is required:

1. Add API → Custom OpenAI-compatible API.
2. Enter a base URL such as `https://api.example.com/v1`.
3. Choose the OpenAI-compatible protocol, save the key and load models.

If a service requires custom headers (for example `X-Title` for OpenRouter or `api-key` for another gateway), use **Additional HTTP headers** in the provider editor:

```json
{
  "X-Title": "AI Hub",
  "api-key": "{{API_KEY}}"
}
```

`{{API_KEY}}` is read from the Keychain only for the request and is never saved to settings JSON.

### Add a new protocol

If a service has its own request format (for example Azure OpenAI with a different path or a custom corporate gateway), add a small adapter:

1. Add a case to `ProviderKind` and its hints in `Sources/AIHubCore/ProviderConfig.swift`.
2. Create an adapter next to `OpenAIAdapter.swift`: build URL requests, parse the stream and the model list.
3. Add branches to `ProviderClient.makeChatRequest`, `ProviderClient.fetchModels` and `AIStreamDecoder` (`Sources/AIHubCore/StreamDecoders.swift`).
4. Optionally add a `ProviderPreset` to the preset list — it will appear in the Add API dialog.
5. Add unit tests for request bodies, headers and streamed responses.

All network code is isolated in `Sources/AIHubCore`. Views do not know which protocol is used; they consume `ChatStreamEvent`.

## Security and data

- API keys are never written to JSON or committed to the repository. `KeychainStore` uses `kSecClassGenericPassword` with the service `local.aihub.desktop.api-keys` and the provider UUID as the account.
- GigaChat access tokens live only in process memory. The authorization key goes only to the GigaChat OAuth endpoint and is stored in the Keychain.
- Provider settings and conversations: `~/Library/Application Support/AIHub/state.json`.
- Projects, passports, documents, tasks and the run journal are stored in the same `state.json` (not as separate Markdown files).
- The Yandex Folder ID and GigaChat Scope are stored as plain settings; they are not secrets.
- Requests go directly to the selected provider. AI Hub has no intermediate server and no telemetry.
- Use HTTPS for remote APIs. `Info.plist` allows local HTTP for Ollama and LM Studio through `NSAllowsLocalNetworking`.
- The current distributed build is ad-hoc signed and not notarized. Redistribution requires Developer ID signing, hardened runtime and notarization.
- Extra HTTP headers are stored as plain JSON settings. Do not put secrets there — use `{{API_KEY}}` and the API-key field.
- GigaChat may require installing Russian Ministry of Digital Development root certificates in macOS. The app does not bypass TLS verification.

See [PRIVACY.md](PRIVACY.md) / [PRIVACY.ru.md](PRIVACY.ru.md) for the data-flow description.

## Build and tests

Requirements: macOS 14+, Xcode or Command Line Tools with Swift 5.9+.

```bash
swift test                 # 74 automated tests: 65 core + 9 AppModel; snapshot is skipped
./scripts/build-app.sh     # release build, dist/AI Hub.app and dist/AI Hub.zip
```

The script builds a universal `arm64 + x86_64` binary, assembles and signs the bundle in a temporary directory, verifies the signature and publishes the app and ZIP to `dist/`. GitHub Actions runs tests and the app build on macOS for pull requests and pushes. To regenerate the icon:

```bash
python3 scripts/generate_icon.py   # requires Pillow, numpy, the SFNS font (macOS) and iconutil
```

Optionally render the interface without clicking:

```bash
AIHUB_SNAPSHOT_DIR="$PWD/snapshots" swift test --filter SnapshotTests
```

Without `AIHUB_SNAPSHOT_DIR` the snapshot test is skipped. The images in `snapshots/` are for visual layout checks.

## Repository layout

```
Sources/
  AIHubCore/              data models, adapters, SSE, Keychain, storage,
                          ProjectContextBuilder, ProjectValidator, ProjectExporter
  AIHub/                  SwiftUI app, AppModel, project and task screens
Tests/
  AIHubCoreTests/         parsers, requests, URLSession integration, storage, exporter
  AIHubSnapshotTests/     AppModel tests and optional offscreen snapshots
Resources/
  Info.plist, AppIcon.icns, AppIcon.png
docs/                     benchmark and technical notes
.github/workflows/        CI and tag-based release build
scripts/
  build-app.sh
  generate_icon.py
AGENTS.md, CLAUDE.md, PROJECT_PASSPORT.md / .ru.md
LICENSE, SECURITY.md, PRIVACY.md, CONTRIBUTING.md, CHANGELOG.md
dist/                     produced by the build, not committed
```

## Current limitations

- text chat only; no attachments, images, audio or voice;
- no tool/function calling, MCP or agent workflows;
- no system prompt, temperature, `max_tokens` or other generation controls in the UI; Anthropic uses a fixed `max_tokens = 4096`;
- Chat Completions-compatible APIs only; OpenAI Responses API and Azure OpenAI need an adapter;
- model loading depends on the provider’s `/models` endpoint; without it IDs are added manually;
- GigaChat requires a Base64 authorization key, not an access token; Yandex requires a Folder ID and an API key with AI Studio access;
- the task section is chosen manually; automatic passport-based routing is not implemented;
- AI does not edit passports automatically: after an answer the task goes to Review and a person edits documents;
- context estimates are approximate; actual usage is recorded only when the provider returns it, and monetary cost is not calculated;
- Markdown export is one-way; import and file sync do not exist yet;
- projects have no due dates, assignees, attachments or drag-and-drop on the board;
- the BPMN-inspired document map is read-only and is not an executable BPMN 2.0 diagram; documents are app records, not imported files;
- the app is ad-hoc signed and not notarized; distributing it requires Developer ID signing.

## Roadmap

1. Automatic section selection from a task description and suggested routes.
2. Passport/document patch suggestions after a task with a diff and explicit approval.
3. Tool calling with a shared tool description and visible calls.
4. Attachments/vision and a shared project file library.
5. Price book, per-run cost and per-project budgets/alerts (actual token usage is already recorded).
6. Import and sync with Markdown/Google Drive/Notion/Confluence (export already exists).
7. Declarative provider and project templates, Developer ID signing and automatic updates.

## Alternatives

If you do not need to build your own client and just want one window for many APIs, look at **Cherry Studio**, **Chatbox**, **Jan** or **Open WebUI** (the last one is a stand-alone server). If you only need a unified OpenAI-compatible gateway to many providers, people often use **LiteLLM** or **OpenRouter**. AI Hub is useful when you want a native client you control, local Keychain storage and your own context-routing logic.

## License and contributing

The code is released under the [MIT License](LICENSE). See [CONTRIBUTING.md](CONTRIBUTING.md) / [CONTRIBUTING.ru.md](CONTRIBUTING.ru.md) for contribution rules, [SECURITY.md](SECURITY.md) / [SECURITY.ru.md](SECURITY.ru.md) for vulnerability reporting and [PRIVACY.md](PRIVACY.md) / [PRIVACY.ru.md](PRIVACY.ru.md) for data handling. Version history: [CHANGELOG.md](CHANGELOG.md) / [на русском](CHANGELOG.ru.md).

AI Hub is not affiliated with OpenAI, Anthropic, Google, GigaChat, Yandex or any other provider mentioned here. You are responsible for your own agreement with the service you choose.

## Author

**[Pirat21veka (Pir)](https://github.com/Pirat21veka)** is the author of the idea, product owner, copyright holder and maintainer of AI Hub. The project’s code and documentation are developed in collaboration with the DeepSeek Harness AI assistant.
