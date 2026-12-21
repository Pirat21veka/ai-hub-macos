import XCTest
@testable import AIHubCore

final class StreamingTests: XCTestCase {
    func testSSEParserCombinesMultilineDataAndIgnoresComments() {
        var parser = SSEParser()
        XCTAssertEqual(parser.feed(": keepalive"), [])
        XCTAssertEqual(parser.feed("event: content_block_delta"), [])
        XCTAssertEqual(parser.feed("data: {\"a\":"), [])
        XCTAssertEqual(parser.feed("data: 1}"), [])
        XCTAssertEqual(parser.feed(""), ["{\"a\":\n1}"])
        XCTAssertEqual(parser.finish(), [])
    }

    func testSSEParserFlushesFinalEventWithoutBlankLine() {
        var parser = SSEParser()
        XCTAssertEqual(parser.feed("data: first"), [])
        XCTAssertEqual(parser.feed("data: second"), [])
        XCTAssertEqual(parser.finish(), ["first\nsecond"])
    }

    func testSSEByteParserHandlesCRLFAndUTF8OneByteAtATime() {
        let stream = "data: {\"text\":\"Привет\"}\r\n\r\n: ping\r\ndata: [DONE]\r\n\r\n"
        var parser = SSEByteParser()
        var events: [String] = []
        for byte in stream.utf8 {
            events.append(contentsOf: parser.feed(byte))
        }
        events.append(contentsOf: parser.finish())
        XCTAssertEqual(events, ["{\"text\":\"Привет\"}", "[DONE]"])
    }

    func testSSEByteParserHandlesLFAndCRLineEndings() {
        var lfParser = SSEByteParser()
        var lfEvents: [String] = []
        for byte in "data: one\n\ndata: two\n".utf8 {
            lfEvents.append(contentsOf: lfParser.feed(byte))
        }
        lfEvents.append(contentsOf: lfParser.finish())
        XCTAssertEqual(lfEvents, ["one", "two"])

        var crParser = SSEByteParser()
        var crEvents: [String] = []
        for byte in "data: one\r\rdata: two\r".utf8 {
            crEvents.append(contentsOf: crParser.feed(byte))
        }
        crEvents.append(contentsOf: crParser.finish())
        XCTAssertEqual(crEvents, ["one", "two"])
    }

    func testOpenAIDecoderExtractsTextReasoningAndDone() throws {
        var decoder = OpenAIStreamDecoder()
        let reasoningChunk = """
        {"choices":[{"delta":{"role":"assistant","reasoning_content":"Сначала подумаю"}}]}
        """
        let textChunk = """
        {"choices":[{"delta":{"content":"Привет"}}]}
        """
        XCTAssertEqual(try decoder.consume(reasoningChunk), [.reasoning("Сначала подумаю")])
        XCTAssertEqual(try decoder.consume(textChunk), [.text("Привет")])
        XCTAssertFalse(decoder.isFinished)
        XCTAssertEqual(try decoder.consume("[DONE]"), [])
        XCTAssertTrue(decoder.isFinished)
    }

    func testOpenAIDecoderRejectsErrorChunk() {
        var decoder = OpenAIStreamDecoder()
        let chunk = """
        {"error":{"message":"Incorrect API key provided","type":"invalid_request_error"}}
        """
        XCTAssertThrowsError(try decoder.consume(chunk)) { error in
            XCTAssertEqual(
                error as? ProviderAPIError,
                .server(message: "Incorrect API key provided")
            )
        }
    }

    func testAnthropicDecoderExtractsDeltasAndStops() throws {
        var decoder = AnthropicStreamDecoder()
        let thinking = """
        {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Хм…"}}
        """
        let text = """
        {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Ответ"}}
        """
        let stop = """
        {"type":"message_stop"}
        """
        XCTAssertEqual(try decoder.consume(thinking), [.reasoning("Хм…")])
        XCTAssertEqual(try decoder.consume(text), [.text("Ответ")])
        XCTAssertEqual(try decoder.consume(stop), [])
        XCTAssertTrue(decoder.isFinished)
    }

    func testAnthropicDecoderRejectsErrorEvent() {
        var decoder = AnthropicStreamDecoder()
        let event = """
        {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}
        """
        XCTAssertThrowsError(try decoder.consume(event)) { error in
            XCTAssertEqual(error as? ProviderAPIError, .server(message: "Overloaded"))
        }
    }

    func testGeminiDecoderSeparatesThoughtParts() throws {
        var decoder = GeminiStreamDecoder()
        let chunk = """
        {"candidates":[{"content":{"role":"model","parts":[{"text":"Рассуждение","thought":true},{"text":"Готовый ответ"}]}}]}
        """
        XCTAssertEqual(
            try decoder.consume(chunk),
            [.reasoning("Рассуждение"), .text("Готовый ответ")]
        )
    }

    func testGeminiDecoderReportsBlockedPrompt() {
        var decoder = GeminiStreamDecoder()
        let chunk = """
        {"promptFeedback":{"blockReason":"SAFETY"}}
        """
        XCTAssertThrowsError(try decoder.consume(chunk)) { error in
            XCTAssertEqual(error as? ProviderAPIError, .blocked(reason: "SAFETY"))
        }
    }
}
