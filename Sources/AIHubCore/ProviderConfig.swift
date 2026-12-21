import Foundation

public enum ProviderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case openAICompatible
    case anthropic
    case gemini
    case gigachat
    case yandex

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .openAICompatible: return "OpenAI-совместимый"
        case .anthropic: return "Anthropic Messages"
        case .gemini: return "Google Gemini"
        case .gigachat: return "GigaChat API"
        case .yandex: return "Yandex AI Studio"
        }
    }

    public var protocolHint: String {
        switch self {
        case .openAICompatible:
            return "Работает с OpenAI, OpenRouter, DeepSeek, Groq, Mistral, xAI, Ollama, LM Studio и другими сервисами с тем же форматом API."
        case .anthropic:
            return "Нативный протокол Anthropic Messages: потоковый текст и reasoning-блоки Claude."
        case .gemini:
            return "Нативный Gemini API: streamGenerateContent с SSE и поддержкой thought-частей."
        case .gigachat:
            return "GigaChat API Сбера. Приложение обменивает ключ авторизации на access token и использует OpenAI-совместимый /chat/completions."
        case .yandex:
            return "OpenAI-совместимый Chat Completions Yandex AI Studio. API-ключ передаётся как Api-Key, каталог — в заголовке OpenAI-Project."
        }
    }

    public var baseURLHint: String {
        switch self {
        case .openAICompatible:
            return "Обычно адрес заканчивается на /v1. Например: https://api.openai.com/v1"
        case .anthropic:
            return "Корневой адрес сервиса. Например: https://api.anthropic.com"
        case .gemini:
            return "Корневой адрес сервиса. Например: https://generativelanguage.googleapis.com"
        case .gigachat:
            return "Базовый адрес API: https://api.giga.chat/v1. Access token приложение получает само."
        case .yandex:
            return "Базовый адрес OpenAI-совместимого API: https://ai.api.cloud.yandex.net/v1"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .openAICompatible: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com"
        case .gemini: return "https://generativelanguage.googleapis.com"
        case .gigachat: return "https://api.giga.chat/v1"
        case .yandex: return "https://ai.api.cloud.yandex.net/v1"
        }
    }

    public var keyPlaceholder: String {
        switch self {
        case .gigachat: return "Ключ авторизации GigaChat (Base64)"
        case .yandex: return "API-ключ Yandex Cloud"
        default: return "Вставьте API-ключ"
        }
    }

    public var keyHint: String {
        switch self {
        case .gigachat:
            return "Ключ авторизации из GigaChat Studio (уже в Base64). Приложение само получает и обновляет access token. Если macOS не доверяет сертификату Минцифры, установите корневой сертификат по инструкции Sber."
        case .yandex:
            return "API-ключ сервисного аккаунта Yandex Cloud с ролью ai.languageModels.user (или gpt.inferencer). Folder ID укажите выше."
        case .anthropic:
            return "API-ключ Anthropic; подставляется в заголовок x-api-key."
        case .gemini:
            return "API-ключ Google AI Studio; подставляется в заголовок x-goog-api-key."
        case .openAICompatible:
            return "Для локальных серверов (Ollama, LM Studio) поле можно оставить пустым."
        }
    }

    public var modelsHint: String {
        switch self {
        case .gigachat:
            return "Нажмите «Загрузить из API»: приложение получит access token и загрузит чат-модели. ID можно добавить и вручную, например GigaChat."
        case .yandex:
            return "Для Yandex укажите Folder ID выше. Загрузите модели из /v1/models или добавьте вручную, например yandexgpt/latest — Folder ID подставится автоматически."
        case .anthropic:
            return "Список моделей загружается из Anthropic /v1/models. При необходимости ID можно добавить вручную."
        case .gemini:
            return "Список моделей загружается из Gemini API; служебные embedding-модели отфильтровываются."
        case .openAICompatible:
            return "ID можно добавить вручную, если провайдер не отдаёт /models или нужна конкретная модель. При загрузке ключ из поля выше используется сразу; после успешной загрузки он сохраняется."
        }
    }

    public var modelIDPlaceholder: String {
        switch self {
        case .openAICompatible: return "ID модели, например gpt-4o"
        case .anthropic: return "ID модели, например claude-sonnet-4-5"
        case .gemini: return "ID модели, например gemini-2.5-flash"
        case .gigachat: return "ID модели, например GigaChat"
        case .yandex: return "ID модели, например yandexgpt/latest"
        }
    }
}

public enum GigaChatScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case personal = "GIGACHAT_API_PERS"
    case businessPackage = "GIGACHAT_API_B2B"
    case businessPayAsYouGo = "GIGACHAT_API_CORP"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .personal: return "Физлица — GIGACHAT_API_PERS"
        case .businessPackage: return "Бизнес-пакет — GIGACHAT_API_B2B"
        case .businessPayAsYouGo: return "Бизнес pay-as-you-go — GIGACHAT_API_CORP"
        }
    }

    public var detail: String {
        switch self {
        case .personal: return "Доступ для физических лиц."
        case .businessPackage: return "Доступ для ИП и юридических лиц по платным пакетам."
        case .businessPayAsYouGo: return "Доступ для ИП и юридических лиц по схеме pay-as-you-go."
        }
    }
}

public struct ProviderConfig: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: ProviderKind
    public var baseURL: String
    public var models: [String]
    /// Дополнительные HTTP-заголовки. В значении можно использовать {{API_KEY}}.
    /// API-ключ в них не сохраняется: он подставляется из Связки ключей только на время запроса.
    public var extraHeaders: [String: String]
    /// Идентификатор каталога Yandex Cloud; используется в заголовке OpenAI-Project и в URI модели.
    public var folderID: String?
    /// Тариф GigaChat, для которого запрашивается access token. nil означает GIGACHAT_API_PERS.
    public var gigachatScope: GigaChatScope?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        kind: ProviderKind,
        baseURL: String,
        models: [String] = [],
        extraHeaders: [String: String] = [:],
        folderID: String? = nil,
        gigachatScope: GigaChatScope? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
        self.models = models
        self.extraHeaders = extraHeaders
        self.folderID = folderID
        self.gigachatScope = gigachatScope
        self.createdAt = createdAt
    }
}

public struct ProviderPreset: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let kind: ProviderKind
    public let baseURL: String
    public let summary: String
    public let isLocal: Bool

    public init(
        id: String,
        name: String,
        kind: ProviderKind,
        baseURL: String,
        summary: String,
        isLocal: Bool = false
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
        self.summary = summary
        self.isLocal = isLocal
    }
}

public extension ProviderPreset {
    static let openAI = ProviderPreset(
        id: "openai",
        name: "OpenAI",
        kind: .openAICompatible,
        baseURL: "https://api.openai.com/v1",
        summary: "Модели GPT и другие модели OpenAI"
    )

    static let anthropic = ProviderPreset(
        id: "anthropic",
        name: "Anthropic Claude",
        kind: .anthropic,
        baseURL: "https://api.anthropic.com",
        summary: "Claude через нативный Messages API"
    )

    static let gemini = ProviderPreset(
        id: "gemini",
        name: "Google Gemini",
        kind: .gemini,
        baseURL: "https://generativelanguage.googleapis.com",
        summary: "Gemini через нативный Google AI API"
    )

    static let gigachat = ProviderPreset(
        id: "gigachat",
        name: "GigaChat",
        kind: .gigachat,
        baseURL: "https://api.giga.chat/v1",
        summary: "GigaChat и GigaChat-2 от Сбера"
    )

    static let yandex = ProviderPreset(
        id: "yandex",
        name: "Yandex AI Studio",
        kind: .yandex,
        baseURL: "https://ai.api.cloud.yandex.net/v1",
        summary: "YandexGPT и другие модели AI Studio"
    )

    static let openRouter = ProviderPreset(
        id: "openrouter",
        name: "OpenRouter",
        kind: .openAICompatible,
        baseURL: "https://openrouter.ai/api/v1",
        summary: "Сотни моделей разных компаний по одному ключу"
    )

    static let deepSeek = ProviderPreset(
        id: "deepseek",
        name: "DeepSeek",
        kind: .openAICompatible,
        baseURL: "https://api.deepseek.com/v1",
        summary: "DeepSeek Chat и Reasoner"
    )

    static let groq = ProviderPreset(
        id: "groq",
        name: "Groq",
        kind: .openAICompatible,
        baseURL: "https://api.groq.com/openai/v1",
        summary: "Быстрое выполнение открытых моделей"
    )

    static let mistral = ProviderPreset(
        id: "mistral",
        name: "Mistral AI",
        kind: .openAICompatible,
        baseURL: "https://api.mistral.ai/v1",
        summary: "Модели Mistral и Codestral"
    )

    static let xAI = ProviderPreset(
        id: "xai",
        name: "xAI",
        kind: .openAICompatible,
        baseURL: "https://api.x.ai/v1",
        summary: "Модели Grok"
    )

    static let together = ProviderPreset(
        id: "together",
        name: "Together AI",
        kind: .openAICompatible,
        baseURL: "https://api.together.xyz/v1",
        summary: "Открытые модели на облачной платформе Together"
    )

    static let ollama = ProviderPreset(
        id: "ollama",
        name: "Ollama",
        kind: .openAICompatible,
        baseURL: "http://localhost:11434/v1",
        summary: "Локальные модели на вашем Mac. Ключ не требуется",
        isLocal: true
    )

    static let lmStudio = ProviderPreset(
        id: "lmstudio",
        name: "LM Studio",
        kind: .openAICompatible,
        baseURL: "http://localhost:1234/v1",
        summary: "Локальный OpenAI-совместимый сервер LM Studio",
        isLocal: true
    )

    static let primaryPresets: [ProviderPreset] = [.openAI, .anthropic, .gemini]
    static let russianPresets: [ProviderPreset] = [.gigachat, .yandex]
    static let otherCloudPresets: [ProviderPreset] = [
        .openRouter, .deepSeek, .groq, .mistral, .xAI, .together
    ]
    static let cloudPresets: [ProviderPreset] = primaryPresets + russianPresets + otherCloudPresets

    static let localPresets: [ProviderPreset] = [.ollama, .lmStudio]
    static let all: [ProviderPreset] = cloudPresets + localPresets
}
