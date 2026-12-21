# Фактический учёт токенов: API и практика зрелых команд

[English](token-accounting.md) | **Русский** · [Документация](README.ru.md)

Дата исследования: 21.12.2026. Эта заметка объясняет устройство журнала токенов AI Hub. Это краткий обзор, а не копия документации вендоров; перед изменением нормализации или тарифов проверяйте первоисточники.

## Что делают зрелые инструменты

Ниже — инструменты для production-эксплуатации LLM. Несколько практик повторяются у всех.

### Langfuse — типы usage, стоимость, определения моделей

Langfuse для каждой генерации или embedding сохраняет **usage по типам** (`input`, `output`, `cached_tokens`, `audio_tokens` и т. д.) и **cost по типам**. Usage должен прислать интегратор. Стоимость можно получить из ответа провайдера или вычислить по определению цены модели. Явно переданная стоимость имеет приоритет над вычисленной. После обновления прайса уже сохранённые генерации сохраняют стоимость, рассчитанную на момент записи. Есть дашборды, алерты и Metrics API с разбивками по моделям, пользователям и метаданным.

Источник: [Langfuse — Model Usage & Cost Tracking](https://langfuse.com/docs/observability/features/token-and-cost-tracking)

### LiteLLM — фактический usage, завершение стрима, свои цены

LiteLLM возвращает usage в ответах на completion; есть `response_cost`, подсчёт токенов и кастомные цены для input/output/reasoning-output. В стриме стоимость становится окончательной только после завершения; если поток остановлен, остаётся начальное значение. Это важно: недополученный `usage` нельзя считать полным расходом.

Источники: [LiteLLM — Completion Token Usage & Cost](https://docs.litellm.ai/docs/completion/token_usage), [LiteLLM — Custom LLM Pricing](https://docs.litellm.ai/docs/proxy/custom_pricing)

### Helicone — стоимость запроса и атрибуция

Helicone рассчитывает стоимость запроса по usage от провайдера, включая стриминг, и позволяет прикреплять custom properties, чтобы фильтровать расходы по пользователю, диалогу или фиче — например, для unit-экономики.

Источники: [Helicone — How We Calculate Cost](https://docs.helicone.ai/references/how-we-calculate-cost), [Helicone — Custom Properties](https://docs.helicone.ai/features/advanced-usage/custom-properties)

### OpenRouter — usage в ответе

OpenRouter включает объект `usage` с токенами, стоимостью и кэшем в каждый ответ; для стрима документация указывает на финальное событие `response.completed` / `response.incomplete`. Дополнительный параметр запроса не нужен.

Источник: [OpenRouter — Usage Accounting](https://openrouter.ai/docs/cookbook/administration/usage-accounting)

### OpenTelemetry GenAI semantic conventions — общие имена полей

Стандарт OpenTelemetry для GenAI описывает общие поля вроде `gen_ai.usage.input_tokens`, `gen_ai.usage.output_tokens` и атрибуты типа токенов. AI Hub пока не отправляет OTel-телеметрию, но использует ту же идею: в интерфейсе — общая нормализованная модель input/output/reasoning, а не имена полей конкретного вендора.

Источник: [OpenTelemetry GenAI attribute registry](https://opentelemetry.io/docs/specs/semconv/registry/attributes/gen-ai/)

## Различия провайдеров, которые нельзя смешивать

«Токены» у провайдеров устроены по-разному — особенно кэш и reasoning:

| Провайдер | Что присылает API | Как нормализует AI Hub |
|---|---|---|
| OpenAI-совместимые | `prompt_tokens`, `completion_tokens`; `prompt_tokens_details.cached_tokens`, `cache_write_tokens`; `completion_tokens_details.reasoning_tokens`. Для usage в стриме нужен `stream_options.include_usage`; финальный чанк может иметь пустой `choices`; прерванный стрим может не содержать usage. | Вход = `prompt_tokens`; выход = `completion_tokens`; кэш, cache-write и reasoning — отдельные подмножества. |
| Anthropic Messages | `input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`. В стриме вход приходит в `message_start`, итоговый выход — в `message_delta`. | **Вход = input + cache creation + cache read**; кэш и создание кэша — подмножества. Выход берётся из кумулятивной дельты. |
| Google Gemini | `usageMetadata`: `promptTokenCount`, `cachedContentTokenCount`, `candidatesTokenCount`, `thoughtsTokenCount`, `totalTokenCount`. `promptTokenCount` включает кэш; кандидаты **не** включают размышления, total — включает. | Вход = prompt; выход = candidates + thoughts; reasoning и кэш отдельно. |
| GigaChat | В usage стрима есть `prompt_tokens` (после вычитания кэша), `completion_tokens`, `precached_prompt_tokens`. Usage приходит в событии стрима; `stream_options` не используется. В новых payload может быть `input_tokens_details`. | Вход = prompt + precached; кэш = precached; выход = completion. |
| Yandex AI Studio | OpenAI-совместимые chat completions с usage. | Тот же парсер, что для OpenAI-совместимых; `stream_options` при отказе endpoint’а повторяется без него. |

Источники: [OpenAI Chat Completions reference](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create), [OpenAI streaming guide](https://developers.openai.com/api/docs/guides/streaming-responses?api-mode=responses), [Anthropic Messages API](https://platform.claude.com/docs/en/api/messages), [Gemini tokens](https://ai.google.dev/gemini-api/docs/generate-content/tokens), [Gemini token counting details (Firebase AI Logic)](https://firebase.google.com/docs/ai-logic/count-tokens), [GigaChat — Подсчёт токенов](https://developers.sber.ru/docs/ru/gigachat/guides/counting-tokens). Изменения форматов API должны фиксироваться тестами.

## Что AI Hub записывает сейчас

`TokenUsage` — нормализованная запись:

- `inputTokens` — весь вход, включая кэш;
- `outputTokens` — весь выход, включая размышления;
- необязательные `cachedInputTokens`, `cacheCreationInputTokens`, `reasoningTokens` — подмножества для будущего расчёта стоимости;
- `totalTokens = inputTokens + outputTokens`.

`TokenUsageRecord` — одна фактическая порция usage со снимком имён:

- ID и имя провайдера;
- ID модели;
- необязательные ID проекта, имя проекта, задачи, диалога и проектного запуска;
- время и `TokenUsage`.

`PersistedState.usageRecords` хранит эти записи локально. `ProjectRun.usage` хранит usage конкретного запуска задачи, чтобы он показывался в журнале рядом с запуском. Старый `state.json` без новых полей продолжает загружаться.

В интерфейсе есть окно **«Расход токенов»**:

- итоги: все токены, вход, выход, доля кэша, число учтённых ответов;
- группировка **по API**, **проектам** или **моделям**;
- фильтр периода: всё время, 30 дней, 7 дней;
- фактический usage в карточке запуска и итог по проекту в журнале.

Фактические суммы есть только там, где провайдер вернул usage. Оценка контекста из символьной эвристики приложения — отдельная метрика.

## Правила, которые мы взяли из практики

1. **Не выдавать оценку за фактический расход.** Оценка контекста и usage провайдера показываются раздельно и с подписями.
2. **Хранить нормализованные input/output и подмножества.** Кэш, cache-write и reasoning — детали, а не второй суммируемый итог.
3. **Фиксировать атрибуцию в момент запроса.** Провайдер, модель, проект и имена сохраняются как снимки. Удаление проекта или API не стирает историю.
4. **Не превращать отсутствие usage в ноль молча.** Запись создаётся только при наличии usage. UI говорит «учтённых ответов»; отменённый или прерванный стрим может туда не попасть. В экспортируемом отчёте есть строка «с usage N из M запусков».
5. **Период — фильтр, а не экстраполяция.** Суммируются только реальные записи окна. Синтетических рядов по дням пока нет.
6. **Стоимость — отдельный слой.** Langfuse и LiteLLM разделяют usage и прайсы; прошлые стоимости не пересчитываются при смене цены. AI Hub деньги пока не считает.
7. **Стриминг — особый случай.** OpenAI-совместимые API могут не знать `stream_options`; AI Hub один раз повторяет запрос без него при HTTP 400/422, чтобы обычный чат не ломался. Без этого usage просто не придёт.

## Следующие шаги для стоимости и бюджета

- версионируемый прайс-лист по провайдеру/модели с датой действия и источником цены;
- стоимость на запись и группу с явным состоянием «цена не задана»;
- отдельные цены для кэшированного входа, записи кэша и reasoning-output, где применимо;
- бюджеты по проекту/API, пороги алертов и экспорт CSV/JSON;
- предварительный подсчёт через официальные count-эндпоинты провайдеров, где они есть;
- политика хранения записей usage (там только счётчики и ID, без текста сообщений).

AI Hub сейчас записывает только число токенов. Он не заявляет точную экономию денег, пока нет прайс-листа и сверки с реальным биллингом провайдера.
