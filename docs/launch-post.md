# Launch announcement (draft)

**English** | [Русский](launch-post.ru.md)

Repository: [github.com/Pirat21veka/ai-hub-macos](https://github.com/Pirat21veka/ai-hub-macos). The app interface is currently Russian-only.

## Long version

I have open-sourced **AI Hub**, a native macOS app for working with several AI providers from one window: OpenAI-compatible APIs, Anthropic, Gemini, GigaChat and Yandex AI Studio.

The part I found most interesting is the Projects mode. Instead of sending a whole knowledge base to a model, it organises context as a hierarchy:

`project passport → section passport → subsection passport → documents`

A task gets the project passport, the section map, the passports and documents on its own branch — not sibling sections. The run dialog shows the route and an estimated context size; the journal records the model, route and result.

There is also a task board, structure validation, and Markdown export with a roadmap, journal, `pilot-report.md` and `manifest.json`.

A separate token-usage dashboard records actual provider-reported input, output, cached and reasoning tokens by API, project and model. These are kept separate from the app’s rough context estimates; no monetary pricing is implemented.

The synthetic benchmark in the repository shows 12,105 estimated tokens for the chosen route versus 46,575 for the full project (a 74% reduction). That is a character-based estimate on synthetic data, not a real tokenizer and not a measure of answer quality.

AI Hub is an experiment, not an enterprise platform: one local user, no team server or SSO, manual section routing, no automatic passport updates, no monetary cost accounting or budgets. It is MIT licensed and requires macOS 14+.

Source: [github.com/Pirat21veka/ai-hub-macos](https://github.com/Pirat21veka/ai-hub-macos). Feedback, bug reports and pull requests are welcome.

## Short version

Open-sourced my macOS AI client, AI Hub. It supports several providers, but the interesting part is “project passports”: a task reads only its branch of the passport/document tree instead of the whole workspace. It shows the context route, a rough token estimate and a journal of runs; projects export to Markdown. MIT, macOS 14+. An experiment — honest limitations in the README. [GitHub](https://github.com/Pirat21veka/ai-hub-macos)

## One-line version

AI Hub — an open-source macOS AI client with project passports that send only the relevant context branch to the model. MIT. [GitHub](https://github.com/Pirat21veka/ai-hub-macos)
