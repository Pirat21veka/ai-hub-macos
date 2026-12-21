# Security Policy

**English** | [Русский](SECURITY.ru.md)

## Supported versions

Security fixes are made for the latest public release only. The current line is 0.1.x. This is a small community project with no commercial support or SLA.

## Reporting a vulnerability

Please do not disclose a vulnerability in a public issue, discussion, review or social post before it is fixed.

After this repository is published, use **GitHub → Security → Report a vulnerability** (private vulnerability reporting). If that option is not enabled yet, contact the repository owner privately through the contact shown on their GitHub profile and ask for a secure reporting channel.

Include:

- affected version and macOS version;
- steps to reproduce or a minimal proof of concept;
- impact and what data could be exposed;
- any suggested mitigation.

We aim to acknowledge a report within 7 days, but this is a best-effort community project. Please allow time for a fix before public disclosure.

## In scope

- disclosure or unintended storage of API keys outside the macOS Keychain;
- sending project data or prompts to an unintended endpoint;
- injection or unsafe handling of provider responses, Markdown or exported files;
- arbitrary file writes outside the folder chosen for project export;
- state manipulation that exposes secrets or corrupts local data.

## Out of scope

- availability, pricing, content policies or security of the third-party AI provider chosen by the user;
- prompt injection contained in documents or model answers (treat AI output as untrusted text);
- an attacker who already has full access to the user’s macOS account or Keychain;
- missing features such as SSO, a team server or audit logs; known limitations are listed in the README;
- issues in third-party providers’ APIs or local model servers.

## Security design notes

- AI Hub is a local macOS app. It has no AI Hub account, telemetry server or relay.
- API keys are stored in the macOS Keychain. Project files and chat history are stored locally in `~/Library/Application Support/AIHub/state.json`.
- Requests to providers are made directly from the Mac using the user’s credentials.
- The app does not promise to be a hardened multi-user or enterprise product; see the README for the current scope.

Thank you for helping keep users safe.
