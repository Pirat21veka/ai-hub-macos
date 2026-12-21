# Privacy Policy

**English** | [Русский](PRIVACY.ru.md)

Last updated: 2026-12-21. This policy applies to the AI Hub macOS application and its source code in this repository.

## Summary

AI Hub is a local, open-source macOS client. There is no AI Hub account, analytics, telemetry or intermediate AI Hub server. Chats, projects and keys stay on the user’s Mac; prompts and the context you choose are sent directly to the AI provider you configured with your own credentials.

## Data processed on your Mac

- **API keys** are stored in the macOS Keychain (service `local.aihub.desktop.api-keys`, account = provider UUID).
- **Settings, chats, projects, passports, documents, tasks and the run journal** are stored in `~/Library/Application Support/AIHub/state.json`.
- **GigaChat access tokens** are cached only in process memory. The authorization key is sent to the GigaChat OAuth endpoint and kept in the Keychain.
- **Exported project folders** are written only when you press Export and choose a destination folder.

## Data sent to third parties

When you send a message or run a task, AI Hub sends the request over the network to the provider you selected. Depending on the provider, that request can include your prompt, the chosen project context, conversation history and the model name. Your API key is sent to that provider in the request. Requests go directly to the provider; AI Hub does not operate an intermediate server.

The provider’s own privacy policy and terms apply to its processing. AI Hub is not affiliated with OpenAI, Anthropic, Google, GigaChat, Yandex or other listed providers.

Local OpenAI-compatible servers (for example Ollama or LM Studio) receive requests directly on your machine or local network. Their data handling is outside this app’s control.

## Data we do not collect

The repository and app contain no AI Hub analytics, crash-reporting service, advertising SDK or user-tracking code. The developer does not receive your chats, documents or keys through the app.

## Your choices

- You choose the provider, model and endpoint.
- You choose which documents to put in a project and what to send in a task.
- You can delete chats and projects in the app.
- You can remove local data by deleting the app’s `state.json` and the corresponding Keychain items in Keychain Access. Back up anything you want to keep first.
- You can export a project to a Markdown folder; that folder remains under your control.

## Security

Local storage and Keychain are protected by macOS. The app uses HTTPS for remote providers; `Info.plist` permits local HTTP for locally running model servers. No method of storage or transmission is perfectly secure. This project is an experimental MVP and does not provide compliance certification or an SLA.

## Changes and contact

Changes to this policy will be reflected in this file and its Russian counterpart. For privacy questions, open a GitHub issue that does not contain sensitive data, or contact the repository owner privately if the topic is sensitive.
