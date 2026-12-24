import Darwin
import Foundation

@main
struct QuotaProbe {
    static func main() async {
        let config = ConfigFileStore().load()
        let environment = ProcessInfo.processInfo.environment
        let api = QuotaAPI()
        let formatter = ISO8601DateFormatter()
        var failed = false

        if let key = config.effectiveKey(
            saved: config.deepseekAPIKey,
            environmentName: "DEEPSEEK_API_KEY",
            environment: environment
        ) {
            do {
                let snapshot = try await api.fetchDeepSeek(apiKey: key)
                let balances = snapshot.balances.map { "\($0.currency) \($0.total)" }
                    .joined(separator: ", ")
                print("DeepSeek  OK  available=\(snapshot.isAvailable)  \(balances)")
            } catch {
                failed = true
                print("DeepSeek  ERROR  \(error.localizedDescription)")
            }
        } else {
            failed = true
            print("DeepSeek  ERROR  未配置 API Key")
        }

        if let key = config.effectiveKey(
            saved: config.minimaxAPIKey,
            environmentName: "MINIMAX_API_KEY",
            environment: environment
        ) {
            do {
                let quota = try await api.fetchMiniMax(apiKey: key)
                let reset = quota.resetAt.map(formatter.string(from:)) ?? "unknown"
                print("MiniMax   OK  remaining=\(String(format: "%.1f", quota.remainingPercent))%  reset=\(reset)")
            } catch {
                failed = true
                print("MiniMax   ERROR  \(error.localizedDescription)")
            }
        } else {
            failed = true
            print("MiniMax   ERROR  未配置 API Key")
        }

        if let key = config.effectiveKey(
            saved: config.sub2apiAdminKey,
            environmentName: "SUB2API_ADMIN_KEY",
            environment: environment
        ) {
            do {
                let quota = try await api.fetchSub2API(
                    adminKey: key,
                    baseURL: config.sub2apiBaseURL,
                    accountID: config.sub2apiAccountID
                )
                let reset = quota.weekly.resetAt.map(formatter.string(from:)) ?? "unknown"
                print("Sub2API   OK  remaining=\(String(format: "%.1f", quota.weekly.remainingPercent))%  reset=\(reset)")
                let count = quota.resetCredits.availableCount.map(String.init) ?? "unknown"
                let expiry = quota.resetCredits.earliestExpiry.map(formatter.string(from:)) ?? "none"
                print("重置卡    OK  available=\(count)  earliest_expiry=\(expiry)  (read-only GET)")
            } catch {
                failed = true
                print("Sub2API   ERROR  \(error.localizedDescription)")
            }
        } else {
            failed = true
            print("Sub2API   ERROR  未配置 Admin Key")
        }

        exit(failed ? 1 : 0)
    }
}
