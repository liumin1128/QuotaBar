import Foundation

struct AppConfig: Codable, Equatable {
    static let defaultSub2APIBaseURL = "https://sub2api.darkred.vip:8888"
    static let defaultSub2APIAccountID = 5

    var deepseekAPIKey: String
    var minimaxAPIKey: String
    var sub2apiAdminKey: String
    var sub2apiBaseURL: String
    var sub2apiAccountID: Int
    var didPrompt: Bool

    init(
        deepseekAPIKey: String = "",
        minimaxAPIKey: String = "",
        sub2apiAdminKey: String = "",
        sub2apiBaseURL: String = AppConfig.defaultSub2APIBaseURL,
        sub2apiAccountID: Int = AppConfig.defaultSub2APIAccountID,
        didPrompt: Bool = false
    ) {
        self.deepseekAPIKey = deepseekAPIKey
        self.minimaxAPIKey = minimaxAPIKey
        self.sub2apiAdminKey = sub2apiAdminKey
        self.sub2apiBaseURL = sub2apiBaseURL
        self.sub2apiAccountID = sub2apiAccountID
        self.didPrompt = didPrompt
    }

    private enum CodingKeys: String, CodingKey {
        case deepseekAPIKey
        case minimaxAPIKey
        case sub2apiAdminKey
        case sub2apiBaseURL
        case sub2apiAccountID
        case didPrompt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        deepseekAPIKey = try container.decodeIfPresent(String.self, forKey: .deepseekAPIKey) ?? ""
        minimaxAPIKey = try container.decodeIfPresent(String.self, forKey: .minimaxAPIKey) ?? ""
        sub2apiAdminKey = try container.decodeIfPresent(String.self, forKey: .sub2apiAdminKey) ?? ""
        sub2apiBaseURL = try container.decodeIfPresent(String.self, forKey: .sub2apiBaseURL)
            ?? AppConfig.defaultSub2APIBaseURL
        sub2apiAccountID = try container.decodeIfPresent(Int.self, forKey: .sub2apiAccountID)
            ?? AppConfig.defaultSub2APIAccountID
        didPrompt = try container.decodeIfPresent(Bool.self, forKey: .didPrompt) ?? false
    }
}

struct ConfigFileStore {
    let url: URL

    init(url: URL = ConfigFileStore.defaultURL()) {
        self.url = url
    }

    static func defaultURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        if let override = environment["QUOTABAR_CONFIG_PATH"]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath).standardizedFileURL
        }
        return home.appendingPathComponent(".config/quotabar/config.json")
    }

    func load() -> AppConfig {
        guard let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return AppConfig()
        }
        return config
    }

    func save(_ config: AppConfig) throws {
        let fileManager = FileManager.default
        let directory = url.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)

        // Write the secret-bearing file as 0600 from its first byte, then swap it in.
        let temporary = directory.appendingPathComponent(
            ".\(url.lastPathComponent).\(UUID().uuidString).tmp"
        )
        guard fileManager.createFile(
            atPath: temporary.path,
            contents: nil,
            attributes: [.posixPermissions: 0o600]
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            let handle = try FileHandle(forWritingTo: temporary)
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
            try fileManager.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: temporary.path
            )
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try fileManager.moveItem(at: temporary, to: url)
            }
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }
}

extension AppConfig {
    func effectiveKey(
        saved: String,
        environmentName: String,
        environment: [String: String]
    ) -> String? {
        let savedKey = saved.trimmingCharacters(in: .whitespacesAndNewlines)
        if !savedKey.isEmpty { return savedKey }
        let ambient = (environment[environmentName] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return ambient.isEmpty ? nil : ambient
    }
}
