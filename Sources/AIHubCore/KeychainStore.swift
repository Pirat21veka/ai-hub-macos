import Foundation
import Security

public struct KeychainError: LocalizedError, Sendable {
    public let operation: String
    public let status: OSStatus

    public init(operation: String, status: OSStatus) {
        self.operation = operation
        self.status = status
    }

    public var errorDescription: String? {
        let systemMessage = SecCopyErrorMessageString(status, nil) as String? ?? "код ошибки \(status)"
        return "Связка ключей macOS: не удалось \(operation) (\(systemMessage))."
    }
}

/// API-ключи хранятся только в Связке ключей macOS и никогда не записываются в JSON настроек.
public struct KeychainStore: Sendable {
    public let service: String

    public init(service: String = "local.aihub.desktop.api-keys") {
        self.service = service
    }

    public func apiKey(for providerID: UUID) throws -> String? {
        var query = baseQuery(for: providerID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw KeychainError(operation: "прочитать API-ключ", status: status)
        }
        guard let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func setAPIKey(_ value: String, for providerID: UUID) throws {
        if value.isEmpty {
            try deleteAPIKey(for: providerID)
            return
        }

        let data = Data(value.utf8)
        let query = baseQuery(for: providerID)
        let attributes: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

        if status == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrLabel as String] = "AI Hub — API-ключ"
            newItem[kSecAttrDescription as String] = "Ключ доступа к API ИИ-провайдера"
            status = SecItemAdd(newItem as CFDictionary, nil)
        }

        guard status == errSecSuccess else {
            throw KeychainError(operation: "сохранить API-ключ", status: status)
        }
    }

    public func deleteAPIKey(for providerID: UUID) throws {
        let status = SecItemDelete(baseQuery(for: providerID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(operation: "удалить API-ключ", status: status)
        }
    }

    private func baseQuery(for providerID: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: providerID.uuidString
        ]
    }
}
