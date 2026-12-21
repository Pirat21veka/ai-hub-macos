import Foundation

/// Минимальный декодер Server-Sent Events.
/// Принимает строки без символа перевода строки и возвращает завершённые data-события.
public struct SSEParser: Sendable {
    private var dataLines: [String] = []

    public init() {}

    public mutating func feed(_ line: String) -> [String] {
        if line.isEmpty {
            return finish()
        }
        if line.hasPrefix(":") {
            return []
        }

        let field: String
        var value: String
        if let colon = line.firstIndex(of: ":") {
            field = String(line[..<colon])
            value = String(line[line.index(after: colon)...])
            if value.hasPrefix(" ") {
                value.removeFirst()
            }
        } else {
            field = line
            value = ""
        }

        if field == "data" {
            dataLines.append(value)
        }
        // event, id и retry нам не нужны: тип события определяется по JSON.
        return []
    }

    public mutating func finish() -> [String] {
        guard !dataLines.isEmpty else { return [] }
        let payload = dataLines.joined(separator: "\n")
        dataLines.removeAll(keepingCapacity: true)
        return [payload]
    }
}

/// Превращает произвольные байтовые куски HTTP-потока в data-события SSE.
/// Поддерживает переводы строк LF, CRLF и CR, а также многобайтовый UTF-8.
struct SSEByteParser {
    private var parser = SSEParser()
    private var lineBuffer = Data()
    private var skipNextLineFeed = false

    mutating func feed(_ byte: UInt8) -> [String] {
        if byte == 0x0A { // LF
            if skipNextLineFeed {
                skipNextLineFeed = false
                return []
            }
            return finishLine()
        }
        if byte == 0x0D { // CR
            skipNextLineFeed = true
            return finishLine()
        }
        skipNextLineFeed = false
        lineBuffer.append(byte)
        return []
    }

    mutating func finish() -> [String] {
        var events: [String] = []
        if !lineBuffer.isEmpty {
            let line = String(decoding: lineBuffer, as: UTF8.self)
            lineBuffer.removeAll(keepingCapacity: true)
            events.append(contentsOf: parser.feed(line))
        }
        events.append(contentsOf: parser.finish())
        return events
    }

    private mutating func finishLine() -> [String] {
        let line = String(decoding: lineBuffer, as: UTF8.self)
        lineBuffer.removeAll(keepingCapacity: true)
        return parser.feed(line)
    }
}
