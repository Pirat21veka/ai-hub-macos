import Foundation

public enum ProviderAPIError: LocalizedError, Equatable, Sendable {
    case invalidURL(String)
    case invalidRequest(String)
    case http(status: Int, message: String)
    case server(message: String)
    case decoding(String)
    case emptyResponse
    case blocked(reason: String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let detail):
            return "Некорректный адрес API. \(detail)"
        case .invalidRequest(let detail):
            return "Некорректный запрос: \(detail)"
        case .http(let status, let message):
            return "API вернул ошибку \(status): \(message)"
        case .server(let message):
            return "Ошибка API: \(message)"
        case .decoding(let detail):
            return "Не удалось разобрать ответ API. \(detail)"
        case .emptyResponse:
            return "Модель завершила ответ, не вернув текст. Возможно, она вернула только вызов инструмента или отказ."
        case .blocked(let reason):
            return "Запрос заблокирован API: \(reason)"
        }
    }
}

enum APIEndpoint {
    static func append(
        baseURL: String,
        pathComponents: [String],
        queryItems: [URLQueryItem]? = nil
    ) throws -> URL {
        let raw = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            throw ProviderAPIError.invalidURL("Заполните Base URL.")
        }
        guard var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              let host = components.host,
              !host.isEmpty,
              scheme == "http" || scheme == "https" else {
            throw ProviderAPIError.invalidURL("Укажите полный адрес, начинающийся с https:// (или http:// для локального сервера).")
        }

        var parts = components.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        parts.append(contentsOf: pathComponents.filter { !$0.isEmpty })
        components.path = "/" + parts.joined(separator: "/")

        if let queryItems, !queryItems.isEmpty {
            components.queryItems = (components.queryItems ?? []) + queryItems
        }

        guard let url = components.url else {
            throw ProviderAPIError.invalidURL("Не удалось собрать URL из Base URL и пути запроса.")
        }
        return url
    }

    /// Возвращает путь с версией API, не дублируя её, если пользователь уже указал /v1.
    static func anthropicPath(baseURL: String, _ tail: [String]) -> [String] {
        let parts = pathParts(of: baseURL)
        return parts.last == "v1" ? tail : ["v1"] + tail
    }

    static func geminiPath(baseURL: String, _ tail: [String]) -> [String] {
        let parts = pathParts(of: baseURL)
        if let last = parts.last, ["v1beta", "v1", "v1alpha"].contains(last) {
            return tail
        }
        return ["v1beta"] + tail
    }

    private static func pathParts(of baseURL: String) -> [String] {
        guard let components = URLComponents(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return []
        }
        return components.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
    }
}

enum HTTPHeaders {
    static func applyExtras(_ extras: [String: String], apiKey: String, to request: inout URLRequest) {
        for (rawName, rawValue) in extras {
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard isValidHeaderName(name) else { continue }
            let value = rawValue
                .replacingOccurrences(of: "{{API_KEY}}", with: apiKey)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.contains("\r"), !value.contains("\n") else { continue }
            request.setValue(value, forHTTPHeaderField: name)
        }
    }

    static func isValidHeaderName(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "!#$%&'*+-.^_`|~"))
        return name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}

enum HTTPErrorParser {
    static func message(from data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) {
            if let text = extractMessage(from: object) {
                return text
            }
        }

        var raw = String(decoding: data, as: UTF8.self)
        raw = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let collapsed = collapseWhitespace(raw)
        guard !collapsed.isEmpty else { return "пустой ответ сервера" }
        return String(collapsed.prefix(600))
    }

    private static func extractMessage(from object: Any) -> String? {
        guard let dictionary = object as? [String: Any] else { return nil }
        if let error = dictionary["error"] as? [String: Any] {
            for key in ["message", "detail", "type", "code"] {
                if let value = error[key] as? String, !value.isEmpty {
                    return collapseWhitespace(value)
                }
            }
        }
        if let error = dictionary["error"] as? String, !error.isEmpty {
            if let description = dictionary["error_description"] as? String,
               !description.isEmpty {
                return collapseWhitespace("\(error): \(description)")
            }
            return collapseWhitespace(error)
        }
        for key in ["message", "detail", "detail_message"] {
            if let value = dictionary[key] as? String, !value.isEmpty {
                return collapseWhitespace(value)
            }
        }
        if let detail = dictionary["detail"] as? [[String: Any]],
           let first = detail.first,
           let message = first["msg"] as? String {
            return collapseWhitespace(message)
        }
        return nil
    }

    static func collapseWhitespace(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
