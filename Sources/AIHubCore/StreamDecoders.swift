import Foundation

public enum ChatStreamEvent: Equatable, Sendable {
    case text(String)
    case reasoning(String)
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
}

struct OpenAIStreamDecoder {
    private(set) var isFinished = false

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

        let type: String?
        let delta: Delta?
        let error: APIError?
    }

    private(set) var isFinished = false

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

        let candidates: [Candidate]?
        let promptFeedback: PromptFeedback?
        let error: APIError?
    }

    private(set) var isFinished = false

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
