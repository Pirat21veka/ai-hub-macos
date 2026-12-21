import Foundation

public enum ChatStreamEvent: Equatable, Sendable {
    case text(String)
    case reasoning(String)
    case usage(TokenUsage)
}

/// usage-объект OpenAI Chat Completions, GigaChat и OpenAI-совместимых API.
/// Поля разных совместимых диалектов объединены; отсутствующие значения — nil.
struct OpenAIUsagePayload: Decodable {
    struct PromptDetails: Decodable {
        let cachedTokens: Int?
        let cacheWriteTokens: Int?

        enum CodingKeys: String, CodingKey {
            case cachedTokens = "cached_tokens"
            case cacheWriteTokens = "cache_write_tokens"
        }
    }

    struct CompletionDetails: Decodable {
        let reasoningTokens: Int?

        enum CodingKeys: String, CodingKey {
            case reasoningTokens = "reasoning_tokens"
        }
    }

    struct InputDetails: Decodable {
        let promptTokens: Int?
        let cachedTokens: Int?

        enum CodingKeys: String, CodingKey {
            case promptTokens = "prompt_tokens"
            case cachedTokens = "cached_tokens"
        }
    }

    let promptTokens: Int?
    let completionTokens: Int?
    let promptTokensDetails: PromptDetails?
    let completionTokensDetails: CompletionDetails?
    let precachedPromptTokens: Int?
    let inputTokens: Int?
    let outputTokens: Int?
    let inputTokensDetails: InputDetails?

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case promptTokensDetails = "prompt_tokens_details"
        case completionTokensDetails = "completion_tokens_details"
        case precachedPromptTokens = "precached_prompt_tokens"
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case inputTokensDetails = "input_tokens_details"
    }

    var tokenUsage: TokenUsage? {
        // OpenAI: prompt_tokens/completion_tokens.
        // GigaChat v1: prompt_tokens исключает precached_prompt_tokens.
        // GigaChat v2/Responses-like: input_tokens/output_tokens с details.
        var input = promptTokens
        var cached = promptTokensDetails?.cachedTokens
        if let precached = precachedPromptTokens {
            input = (input ?? 0) + precached
            cached = (cached ?? 0) + precached
        }
        if input == nil {
            input = inputTokens ?? inputTokensDetails?.promptTokens
        }
        if cached == nil {
            cached = inputTokensDetails?.cachedTokens
        }

        let output = completionTokens ?? outputTokens
        let reasoning = completionTokensDetails?.reasoningTokens
        let cacheCreation = promptTokensDetails?.cacheWriteTokens

        guard input != nil || output != nil || cached != nil || reasoning != nil
                || cacheCreation != nil else {
            return nil
        }
        return TokenUsage(
            inputTokens: input ?? 0,
            outputTokens: output ?? 0,
            cachedInputTokens: cached,
            cacheCreationInputTokens: cacheCreation,
            reasoningTokens: reasoning
        )
    }
}

struct OpenAIStreamChunk: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable {
            let content: String?
            let reasoningContent: String?
            let reasoning: String?

            enum CodingKeys: String, CodingKey {
                case content
                case reasoningContent = "reasoning_content"
                case reasoning
            }
        }

        let delta: Delta?
    }

    struct APIError: Decodable {
        let message: String?
    }

    let choices: [Choice]?
    let error: APIError?
    let usage: OpenAIUsagePayload?
}

struct OpenAIStreamDecoder {
    private(set) var isFinished = false
    private(set) var usage: TokenUsage?

    mutating func consume(_ payload: String) throws -> [ChatStreamEvent] {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if trimmed == "[DONE]" {
            isFinished = true
            return []
        }

        let chunk: OpenAIStreamChunk
        do {
            chunk = try JSONDecoder().decode(OpenAIStreamChunk.self, from: Data(trimmed.utf8))
        } catch {
            throw ProviderAPIError.decoding(error.localizedDescription)
        }

        if let message = chunk.error?.message, !message.isEmpty {
            throw ProviderAPIError.server(message: message)
        }
        if let parsed = chunk.usage?.tokenUsage {
            usage = parsed
        }
        guard let delta = chunk.choices?.first?.delta else { return [] }

        var events: [ChatStreamEvent] = []
        if let reasoning = delta.reasoningContent ?? delta.reasoning, !reasoning.isEmpty {
            events.append(.reasoning(reasoning))
        }
        if let content = delta.content, !content.isEmpty {
            events.append(.text(content))
        }
        return events
    }
}

struct AnthropicStreamDecoder {
    private struct Envelope: Decodable {
        struct Delta: Decodable {
            let type: String?
            let text: String?
            let thinking: String?
        }

        struct APIError: Decodable {
            let message: String?
        }

        struct Message: Decodable {
            let usage: AnthropicUsage?
        }

        let type: String?
        let delta: Delta?
        let error: APIError?
        let message: Message?
        let usage: AnthropicUsage?
    }

    private(set) var isFinished = false
    private var inputTokens: Int?
    private var outputTokens: Int?
    private var cacheCreationInputTokens: Int?
    private var cacheReadInputTokens: Int?

    var usage: TokenUsage? {
        let input: Int?
        if inputTokens == nil, cacheCreationInputTokens == nil, cacheReadInputTokens == nil {
            input = nil
        } else {
            input = (inputTokens ?? 0)
                + (cacheCreationInputTokens ?? 0)
                + (cacheReadInputTokens ?? 0)
        }
        guard input != nil || outputTokens != nil else { return nil }
        return TokenUsage(
            inputTokens: input ?? 0,
            outputTokens: outputTokens ?? 0,
            cachedInputTokens: cacheReadInputTokens,
            cacheCreationInputTokens: cacheCreationInputTokens,
            reasoningTokens: nil
        )
    }

    /// Поля usage в Anthropic кумулятивные: message_start несёт input/cache,
    /// message_delta — итоговый output_tokens.
    private mutating func ingest(_ payload: AnthropicUsage) {
        if let value = payload.inputTokens { inputTokens = value }
        if let value = payload.outputTokens { outputTokens = value }
        if let value = payload.cacheCreationInputTokens { cacheCreationInputTokens = value }
        if let value = payload.cacheReadInputTokens { cacheReadInputTokens = value }
    }

    mutating func consume(_ payload: String) throws -> [ChatStreamEvent] {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: Data(trimmed.utf8))
        } catch {
            throw ProviderAPIError.decoding(error.localizedDescription)
        }

        if envelope.type == "error" {
            throw ProviderAPIError.server(
                message: envelope.error?.message ?? "неизвестная ошибка потокового ответа"
            )
        }
        if let usage = envelope.message?.usage { ingest(usage) }
        if let usage = envelope.usage { ingest(usage) }
        if envelope.type == "message_stop" {
            isFinished = true
            return []
        }
        guard envelope.type == "content_block_delta", let delta = envelope.delta else {
            return []
        }

        switch delta.type {
        case "text_delta":
            guard let text = delta.text, !text.isEmpty else { return [] }
            return [.text(text)]
        case "thinking_delta":
            guard let thinking = delta.thinking, !thinking.isEmpty else { return [] }
            return [.reasoning(thinking)]
        default:
            return []
        }
    }
}

struct AnthropicUsage: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
    let cacheCreationInputTokens: Int?
    let cacheReadInputTokens: Int?

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
    }
}

struct GeminiStreamDecoder {
    private struct Chunk: Decodable {
        struct Candidate: Decodable {
            struct Content: Decodable {
                struct Part: Decodable {
                    let text: String?
                    let thought: Bool?
                }

                let parts: [Part]?
            }

            let content: Content?
        }

        struct PromptFeedback: Decodable {
            let blockReason: String?
        }

        struct APIError: Decodable {
            let message: String?
            let status: String?
        }

        struct UsageMetadata: Decodable {
            let promptTokenCount: Int?
            let cachedContentTokenCount: Int?
            let candidatesTokenCount: Int?
            let thoughtsTokenCount: Int?
            let totalTokenCount: Int?
        }

        let candidates: [Candidate]?
        let promptFeedback: PromptFeedback?
        let error: APIError?
        let usageMetadata: UsageMetadata?
    }

    private(set) var isFinished = false
    private(set) var usage: TokenUsage?

    mutating func consume(_ payload: String) throws -> [ChatStreamEvent] {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let chunk: Chunk
        do {
            chunk = try JSONDecoder().decode(Chunk.self, from: Data(trimmed.utf8))
        } catch {
            throw ProviderAPIError.decoding(error.localizedDescription)
        }

        if let error = chunk.error {
            throw ProviderAPIError.server(
                message: error.message ?? error.status ?? "неизвестная ошибка потокового ответа"
            )
        }
        if let blockReason = chunk.promptFeedback?.blockReason, !blockReason.isEmpty {
            throw ProviderAPIError.blocked(reason: blockReason)
        }
        if let metadata = chunk.usageMetadata {
            let input = metadata.promptTokenCount
            let reasoning = metadata.thoughtsTokenCount
            let output: Int?
            if metadata.candidatesTokenCount == nil, reasoning == nil {
                output = nil
            } else {
                // В Gemini candidatesTokenCount не включает thoughts.
                output = (metadata.candidatesTokenCount ?? 0) + (reasoning ?? 0)
            }
            if input != nil || output != nil {
                usage = TokenUsage(
                    inputTokens: input ?? 0,
                    outputTokens: output ?? 0,
                    cachedInputTokens: metadata.cachedContentTokenCount,
                    cacheCreationInputTokens: nil,
                    reasoningTokens: reasoning
                )
            }
        }

        var events: [ChatStreamEvent] = []
        for part in chunk.candidates?.first?.content?.parts ?? [] {
            guard let text = part.text, !text.isEmpty else { continue }
            events.append(part.thought == true ? .reasoning(text) : .text(text))
        }
        return events
    }
}

enum AIStreamDecoder {
    case openAI(OpenAIStreamDecoder)
    case anthropic(AnthropicStreamDecoder)
    case gemini(GeminiStreamDecoder)

    init(kind: ProviderKind) {
        switch kind {
        case .openAICompatible, .gigachat, .yandex: self = .openAI(OpenAIStreamDecoder())
        case .anthropic: self = .anthropic(AnthropicStreamDecoder())
        case .gemini: self = .gemini(GeminiStreamDecoder())
        }
    }

    var isFinished: Bool {
        switch self {
        case .openAI(let decoder): return decoder.isFinished
        case .anthropic(let decoder): return decoder.isFinished
        case .gemini(let decoder): return decoder.isFinished
        }
    }

    var usage: TokenUsage? {
        switch self {
        case .openAI(let decoder): return decoder.usage
        case .anthropic(let decoder): return decoder.usage
        case .gemini(let decoder): return decoder.usage
        }
    }

    mutating func consume(_ payload: String) throws -> [ChatStreamEvent] {
        switch self {
        case .openAI(var decoder):
            let events = try decoder.consume(payload)
            self = .openAI(decoder)
            return events
        case .anthropic(var decoder):
            let events = try decoder.consume(payload)
            self = .anthropic(decoder)
            return events
        case .gemini(var decoder):
            let events = try decoder.consume(payload)
            self = .gemini(decoder)
            return events
        }
    }
}
