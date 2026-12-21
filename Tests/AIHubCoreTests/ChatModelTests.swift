import XCTest
@testable import AIHubCore

final class ChatModelTests: XCTestCase {
    func testPreviewStripsCommonMarkdownAndCollapsesWhitespace() {
        let conversation = Conversation(
            messages: [
                ChatMessage(
                    role: .assistant,
                    content: "**SSE** — это поток.\n\n```swift\nlet x = 1\n```\n[Подробнее](https://example.com)"
                )
            ]
        )
        let preview = conversation.preview
        XCTAssertFalse(preview.contains("**"))
        XCTAssertFalse(preview.contains("`"))
        XCTAssertFalse(preview.contains("\n"))
        XCTAssertTrue(preview.contains("SSE — это поток."))
        XCTAssertTrue(preview.contains("Подробнее"))
        XCTAssertFalse(preview.contains("https://example.com"))
    }

    func testPreviewShowsEmptyAndErrorStates() {
        let empty = Conversation(messages: [ChatMessage(role: .user, content: "   ")])
        XCTAssertEqual(empty.preview, "Пустое сообщение")

        let failed = Conversation(
            messages: [ChatMessage(role: .assistant, content: "", error: "Нет связи")]
        )
        XCTAssertEqual(failed.preview, "Ошибка запроса")

        let streaming = Conversation(messages: [ChatMessage(role: .assistant, content: "")])
        XCTAssertEqual(streaming.preview, "Печатает…")
    }
}
