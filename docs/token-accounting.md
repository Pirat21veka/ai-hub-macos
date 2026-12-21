# Actual token accounting: provider usage and industry practice

**English** | [Русский](token-accounting.ru.md) · [Documentation](README.md)

Research date: 2026-12-21. This note explains the design behind AI Hub’s token journal. It is a summary, not a copy of vendor documentation; check the original sources before changing pricing or normalization logic.

## What mature tooling does

The tools below are built for production LLM operations. Several practices repeat across them.

### Langfuse — usage types, cost details, model definitions

Langfuse records, for each generation or embedding, **usage details by type** (for example `input`, `output`, `cached_tokens`, `audio_tokens`) and **cost details by type**. Usage must be supplied by the integration. Cost can be ingested from the provider or inferred by multiplying usage by a model price definition. Ingested cost takes priority over inferred cost. When default prices are updated, generations already stored keep the cost calculated at ingestion time. Langfuse also exposes usage and cost breakdowns through dashboards, alerts and its Metrics API.

Source: [Langfuse — Model Usage & Cost Tracking](https://langfuse.com/docs/observability/features/token-and-cost-tracking)

### LiteLLM — actual responses, explicit streaming completion, custom prices

LiteLLM returns token usage on completion calls and exposes `response_cost` helpers plus model-specific token counting and custom pricing. For streaming, the cost is only final after the stream ends; if a stream is stopped halfway, it retains its initial value. LiteLLM’s custom pricing model can price input, output and reasoning-output tokens separately.

Source: [LiteLLM — Completion Token Usage & Cost](https://docs.litellm.ai/docs/completion/token_usage), [LiteLLM — Custom LLM Pricing](https://docs.litellm.ai/docs/proxy/custom_pricing)

### Helicone — cost per request and grouping attributes

Helicone calculates request cost from provider usage data (including streamed responses) and lets teams attach custom properties to requests so costs can be filtered by user, conversation or feature — for example, to calculate unit economics or spend per feature.

Sources: [Helicone — How We Calculate Cost](https://docs.helicone.ai/references/how-we-calculate-cost), [Helicone — Custom Properties](https://docs.helicone.ai/features/advanced-usage/custom-properties)

### OpenRouter — usage in the response

OpenRouter includes a `usage` object with token counts, cost and caching details in every response; for streaming its docs point to the terminal `response.completed` / `response.incomplete` event. No extra request option is needed.

Source: [OpenRouter — Usage Accounting](https://openrouter.ai/docs/cookbook/administration/usage-accounting)

### OpenTelemetry GenAI semantic conventions — common field names

OpenTelemetry’s GenAI semantic conventions standardize usage fields such as `gen_ai.usage.input_tokens`, `gen_ai.usage.output_tokens` and token-type attributes. AI Hub does not emit OTel telemetry today, but we use the same idea: a normalized input/output/reasoning vocabulary rather than provider-specific field names in the UI.

Source: [OpenTelemetry GenAI attribute registry](https://opentelemetry.io/docs/specs/semconv/registry/attributes/gen-ai/)

## Provider semantics that must not be blurred

“Tokens” reported by different providers are not automatically comparable. Their cache and reasoning conventions differ:

| Provider | What the API reports | How AI Hub normalizes it |
|---|---|---|
| OpenAI-compatible | `prompt_tokens`, `completion_tokens`; optional `prompt_tokens_details.cached_tokens`, `cache_write_tokens`; `completion_tokens_details.reasoning_tokens`. Streaming usage is requested with `stream_options.include_usage`; the final chunk may have an empty `choices` array. An interrupted stream can omit usage. | Input = `prompt_tokens`; output = `completion_tokens`; cached / cache-write / reasoning kept as separate subsets. |
| Anthropic Messages | `input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`. Streaming sends input usage in `message_start` and updated output usage in `message_delta`. | **Input = input + cache creation + cache read**; cached and cache creation are stored as subsets. Output is taken from the cumulative delta. |
| Google Gemini | `usageMetadata`: `promptTokenCount`, `cachedContentTokenCount`, `candidatesTokenCount`, `thoughtsTokenCount`, `totalTokenCount`. `promptTokenCount` includes cached content; candidates do **not** include thoughts; total includes them. | Input = prompt; output = candidates + thoughts; reasoning and cached are kept separately. |
| GigaChat | Usage object in streaming: `prompt_tokens` (after subtracting cached tokens), `completion_tokens`, `precached_prompt_tokens`. GigaChat sends usage in a streaming event; we do not rely on `stream_options`. Newer payloads may use `input_tokens_details`. | Input = prompt + precached; cached = precached; output = completion. |
| Yandex AI Studio | OpenAI-compatible chat completions with usage fields. | Uses the same OpenAI-compatible parser; stream-usage request option has a one-time fallback if the endpoint rejects it. |

Provider sources: [OpenAI Chat Completions reference](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create), [OpenAI streaming guide](https://developers.openai.com/api/docs/guides/streaming-responses?api-mode=responses), [Anthropic Messages API](https://platform.claude.com/docs/en/api/messages), [Gemini token documentation](https://ai.google.dev/gemini-api/docs/generate-content/tokens), [Gemini token counting details (Firebase AI Logic)](https://firebase.google.com/docs/ai-logic/count-tokens), [GigaChat — Подсчёт токенов](https://developers.sber.ru/docs/ru/gigachat/guides/counting-tokens). Exact payload shapes must be covered by tests whenever a provider API changes.

## What AI Hub records now

`TokenUsage` is a normalized record:

- `inputTokens` — all input tokens, including cached input;
- `outputTokens` — all output tokens, including reasoning;
- optional `cachedInputTokens`, `cacheCreationInputTokens`, `reasoningTokens` — subsets kept for future price calculations;
- `totalTokens = inputTokens + outputTokens`.

`TokenUsageRecord` stores one actual provider usage event with snapshot names:

- provider ID and provider name;
- model ID;
- optional project ID, project name, task ID, conversation ID and project-run ID;
- timestamp and `TokenUsage`.

`PersistedState.usageRecords` stores these local records. `ProjectRun.usage` stores the same usage for a task run, so the project journal can show it next to the run. Legacy `state.json` without these fields still loads.

The UI shows a **Расход токенов** sheet with:

- totals: tokens, input, output, cached share, number of accounted responses;
- grouping by **API**, **project**, or **model**;
- time filter: all time, 30 days, 7 days;
- per-run actual usage in the project journal and project actual totals at the top of the journal.

The figures are actual only where the provider returned usage. The context estimate from the app’s own character heuristic remains a separate metric.

## Rules we adopted from that practice

1. **Never present an estimate as actual usage.** The context estimate and provider usage are shown separately and labelled.
2. **Store normalized input/output plus provider-style subsets.** Keep cached/cache-creation/reasoning tokens as details, not as a second additive total.
3. **Record attribution at the moment of the request.** Provider, model, project and names are stored as snapshots. Deleting a project or provider does not erase the history.
4. **Do not turn missing usage into zero silently.** A record is created only when the provider returns usage. The UI says “accounted responses”; a cancelled or interrupted stream may not be represented. The exported pilot report shows “with usage N of M runs.”
5. **Time filters are filters, not extrapolation.** Period totals only sum actual records inside the window. There are no synthetic per-day series yet.
6. **Costs must be a separate layer.** Langfuse and LiteLLM keep usage separate from price definitions, and past costs are not repriced when prices change. AI Hub currently does not calculate money.
7. **Streaming is special.** OpenAI-compatible endpoints may reject `stream_options`; AI Hub retries once without it (HTTP 400/422) so ordinary chat still works. The fallback loses usage only if the endpoint cannot report it at all.

## Next steps for cost and budgeting

- versioned price book per provider/model with effective dates and price source;
- cost per record and per group, with a clear “price missing” state;
- separate pricing for cached input, cache writes and reasoning output when applicable;
- budgets per project/API, threshold alerts and exported CSV/JSON;
- per-provider preflight token counting where the provider offers an endpoint (`countTokens`, Anthropic count tokens, etc.);
- retention policy for usage records (they contain counters and IDs, not message content).

AI Hub records token counts only. It does not claim exact money savings until a price book and real provider billing data are added.
