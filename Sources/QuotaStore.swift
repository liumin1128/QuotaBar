import Foundation

struct ProviderState<Value> {
    var value: Value?
    var error: String?
    var isLoading = false
    var lastSuccess: Date?
    var lastAttempt: Date?
}

struct ResetCreditsState {
    var info: ResetCreditsInfo?
    var error: String?
    var isLoading = false
    var checkedAt: Date?
    var lastSuccess: Date?
}

@MainActor
final class QuotaStore {
    private let configStore: ConfigFileStore
    private let api: QuotaAPI
    let environment: [String: String]

    private(set) var config: AppConfig
    private(set) var deepseek = ProviderState<DeepSeekSnapshot>()
    private(set) var minimax = ProviderState<WeeklyQuota>()
    private(set) var sub2api = ProviderState<Sub2APIQuota>()
    private(set) var resetCredits = ResetCreditsState()

    var onChange: (() -> Void)?
    private var tasks: [String: Task<Void, Never>] = [:]

    init(
        configStore: ConfigFileStore = ConfigFileStore(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        api: QuotaAPI = QuotaAPI()
    ) {
        self.configStore = configStore
        self.environment = environment
        self.api = api
        self.config = configStore.load()
    }

    var anyLoading: Bool {
        deepseek.isLoading || minimax.isLoading || sub2api.isLoading || resetCredits.isLoading
    }

    var latestSuccess: Date? {
        [
            deepseek.lastSuccess,
            minimax.lastSuccess,
            sub2api.lastSuccess,
            resetCredits.lastSuccess,
        ].compactMap { $0 }.max()
    }

    var deepSeekKey: String? {
        effectiveKey(config.deepseekAPIKey, environmentName: "DEEPSEEK_API_KEY")
    }

    var miniMaxKey: String? {
        effectiveKey(config.minimaxAPIKey, environmentName: "MINIMAX_API_KEY")
    }

    var sub2APIKey: String? {
        effectiveKey(config.sub2apiAdminKey, environmentName: "SUB2API_ADMIN_KEY")
    }

    var hasAnyCredential: Bool {
        deepSeekKey != nil || miniMaxKey != nil || sub2APIKey != nil
    }

    var needsOnboarding: Bool {
        !config.didPrompt && !hasAnyCredential
    }

    func environmentHasKey(_ name: String) -> Bool {
        let value = (environment[name] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return !value.isEmpty
    }

    var configFileDisplayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = configStore.url.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    func markOnboardingShown() {
        guard !config.didPrompt else { return }
        config.didPrompt = true
        try? configStore.save(config)
    }

    func applySettings(_ newConfig: AppConfig) throws {
        var saved = newConfig
        saved.didPrompt = true
        try configStore.save(saved)

        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        config = saved
        deepseek = ProviderState()
        minimax = ProviderState()
        sub2api = ProviderState()
        resetCredits = ResetCreditsState()
        notify()
        refreshAll()
    }

    func refreshAll() {
        refreshDeepSeek()
        refreshMiniMax()
        refreshSub2API()
    }

    func refreshIfStale(maxAge: TimeInterval = 60) {
        guard !anyLoading else { return }
        let stamps = [
            deepseek.lastAttempt,
            minimax.lastAttempt,
            sub2api.lastAttempt,
            resetCredits.checkedAt,
        ].compactMap { $0 }
        if let latest = stamps.max(), Date().timeIntervalSince(latest) < maxAge { return }
        refreshAll()
    }

    func refreshDeepSeek() {
        guard tasks["deepseek"] == nil else { return }
        deepseek.lastAttempt = Date()
        guard let key = deepSeekKey else {
            deepseek.isLoading = false
            deepseek.error = QuotaError.missingKey("DeepSeek").localizedDescription
            notify()
            return
        }

        deepseek.isLoading = true
        deepseek.error = nil
        notify()
        let api = self.api
        tasks["deepseek"] = Task { [weak self] in
            do {
                let snapshot = try await api.fetchDeepSeek(apiKey: key)
                guard let self, !Task.isCancelled else { return }
                self.deepseek.value = snapshot
                self.deepseek.error = nil
                self.deepseek.isLoading = false
                self.deepseek.lastSuccess = Date()
                self.tasks["deepseek"] = nil
                self.notify()
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.deepseek.isLoading = false
                self.deepseek.error = QuotaStore.message(for: error)
                self.tasks["deepseek"] = nil
                self.notify()
            }
        }
    }

    func refreshMiniMax() {
        guard tasks["minimax"] == nil else { return }
        minimax.lastAttempt = Date()
        guard let key = miniMaxKey else {
            minimax.isLoading = false
            minimax.error = QuotaError.missingKey("MiniMax").localizedDescription
            notify()
            return
        }

        minimax.isLoading = true
        minimax.error = nil
        notify()
        let api = self.api
        tasks["minimax"] = Task { [weak self] in
            do {
                let quota = try await api.fetchMiniMax(apiKey: key)
                guard let self, !Task.isCancelled else { return }
                self.minimax.value = quota
                self.minimax.error = nil
                self.minimax.isLoading = false
                self.minimax.lastSuccess = Date()
                self.tasks["minimax"] = nil
                self.notify()
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.minimax.isLoading = false
                self.minimax.error = QuotaStore.message(for: error)
                self.tasks["minimax"] = nil
                self.notify()
            }
        }
    }

    func refreshSub2API() {
        guard tasks["sub2api"] == nil, !resetCredits.isLoading else { return }
        sub2api.lastAttempt = Date()
        guard let key = sub2APIKey else {
            sub2api.isLoading = false
            sub2api.error = QuotaError.missingKey("Sub2API").localizedDescription
            notify()
            return
        }

        sub2api.isLoading = true
        sub2api.error = nil
        notify()
        let api = self.api
        let baseURL = config.sub2apiBaseURL
        let accountID = config.sub2apiAccountID
        tasks["sub2api"] = Task { [weak self] in
            do {
                let quota = try await api.fetchSub2API(
                    adminKey: key,
                    baseURL: baseURL,
                    accountID: accountID
                )
                guard let self, !Task.isCancelled else { return }
                let now = Date()
                self.sub2api.value = quota
                self.sub2api.error = nil
                self.sub2api.isLoading = false
                self.sub2api.lastSuccess = now
                self.resetCredits.info = quota.resetCredits
                self.resetCredits.error = nil
                self.resetCredits.checkedAt = now
                self.resetCredits.lastSuccess = now
                self.tasks["sub2api"] = nil
                self.notify()
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.sub2api.isLoading = false
                self.sub2api.error = QuotaStore.message(for: error)
                self.tasks["sub2api"] = nil
                self.notify()
            }
        }
    }

    /// Read-only: GET the same quota endpoint and refresh only the reset-card summary.
    /// The app never calls Sub2API's reset-quota endpoint, so this cannot consume a card.
    func queryResetCredits() {
        guard tasks["resetCredits"] == nil,
              tasks["sub2api"] == nil,
              !resetCredits.isLoading else { return }
        guard let key = sub2APIKey else {
            resetCredits.isLoading = false
            resetCredits.error = QuotaError.missingKey("Sub2API").localizedDescription
            notify()
            return
        }

        resetCredits.isLoading = true
        resetCredits.error = nil
        notify()
        let api = self.api
        let baseURL = config.sub2apiBaseURL
        let accountID = config.sub2apiAccountID
        tasks["resetCredits"] = Task { [weak self] in
            do {
                let quota = try await api.fetchSub2API(
                    adminKey: key,
                    baseURL: baseURL,
                    accountID: accountID
                )
                guard let self, !Task.isCancelled else { return }
                let now = Date()
                self.resetCredits.info = quota.resetCredits
                self.resetCredits.error = nil
                self.resetCredits.isLoading = false
                self.resetCredits.checkedAt = now
                self.resetCredits.lastSuccess = now
                self.sub2api.value = quota
                self.sub2api.error = nil
                self.sub2api.lastSuccess = now
                self.tasks["resetCredits"] = nil
                self.notify()
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.resetCredits.isLoading = false
                self.resetCredits.error = QuotaStore.message(for: error)
                self.tasks["resetCredits"] = nil
                self.notify()
            }
        }
    }

    func cancelAll() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
    }

    private func effectiveKey(_ saved: String, environmentName: String) -> String? {
        config.effectiveKey(
            saved: saved,
            environmentName: environmentName,
            environment: environment
        )
    }

    private func notify() {
        onChange?()
    }

    private static func message(for error: Error) -> String {
        if let error = error as? QuotaError {
            return error.localizedDescription
        }
        if error is CancellationError {
            return QuotaError.cancelled.localizedDescription
        }
        return "查询失败"
    }
}
