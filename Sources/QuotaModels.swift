import CoreFoundation
import Foundation

enum QuotaError: Error, LocalizedError, Equatable {
    case missingKey(String)
    case invalidConfiguration(String)
    case badResponse(String)
    case api(String)
    case unauthorized
    case forbidden
    case rateLimited
    case server(Int)
    case timeout
    case offline
    case cancelled
    case transport

    var errorDescription: String? {
        switch self {
        case .missingKey(let provider):
            return "未配置 \(provider) API Key"
        case .invalidConfiguration(let message):
            return message
        case .badResponse(let message):
            return message.isEmpty ? "响应格式异常" : message
        case .api(let message):
            return message
        case .unauthorized:
            return "密钥无效或无权限（HTTP 401）"
        case .forbidden:
            return "访问被拒绝（HTTP 403）"
        case .rateLimited:
            return "请求过于频繁（HTTP 429）"
        case .server(let status):
            return "请求失败（HTTP \(status)）"
        case .timeout:
            return "请求超时"
        case .offline:
            return "无法连接网络"
        case .cancelled:
            return "查询已取消"
        case .transport:
            return "网络请求失败"
        }
    }
}

struct DeepSeekBalance: Equatable {
    let currency: String
    let total: String
}

struct DeepSeekSnapshot: Equatable {
    let isAvailable: Bool
    let balances: [DeepSeekBalance]
}

extension DeepSeekSnapshot {
    /// The balance the cards feature: CNY when present, otherwise the first one.
    var primaryBalance: DeepSeekBalance? {
        balances.first(where: { $0.currency == "CNY" }) ?? balances.first
    }

    /// Remaining share of the user's configured total (0...1).
    func progressFraction(totalQuota: Double) -> Double? {
        guard totalQuota.isFinite, totalQuota > 0,
              let balance = primaryBalance?.numericTotal,
              balance.isFinite else { return nil }
        return min(1, max(0, balance / totalQuota))
    }

    /// Used share of the user's configured total (0...1).
    /// The card meter uses this; the status-bar ring keeps `progressFraction`
    /// (remaining) so both visualizations stay intentionally different.
    func usageFraction(totalQuota: Double) -> Double? {
        guard let remaining = progressFraction(totalQuota: totalQuota) else { return nil }
        return 1 - remaining
    }
}

extension DeepSeekBalance {
    /// API totals can contain grouping separators even though they are strings.
    var numericTotal: Double? {
        let normalized = total
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(normalized)
    }
}

struct WeeklyQuota: Equatable {
    /// 0...100, remaining rather than used.
    let remainingPercent: Double
    let resetAt: Date?
}

struct ResetCredit: Equatable {
    let expiresAt: Date?
}

struct ResetCreditsInfo: Equatable {
    let availableCount: Int?
    let credits: [ResetCredit]

    var earliestExpiry: Date? {
        credits.compactMap(\.expiresAt).min()
    }
}

struct Sub2APIQuota: Equatable {
    let weekly: WeeklyQuota
    let resetCredits: ResetCreditsInfo
}

/// Parses only the fields the UI needs. No response body or credential is persisted.
enum QuotaParser {
    static func deepSeek(_ data: Data, now: Date = Date()) throws -> DeepSeekSnapshot {
        let root = try object(data)
        let rows = dictionaries(root["balance_infos"]) ?? []
        let balances = rows.compactMap { row -> DeepSeekBalance? in
            guard let currency = string(row["currency"]), !currency.isEmpty,
                  let total = string(row["total_balance"]) ?? numberString(row["total_balance"])
            else { return nil }
            return DeepSeekBalance(currency: currency.uppercased(), total: total)
        }
        guard !balances.isEmpty else {
            throw QuotaError.badResponse("DeepSeek 未返回余额")
        }
        return DeepSeekSnapshot(
            isAvailable: boolean(root["is_available"]) ?? true,
            balances: balances
        )
    }

    static func miniMax(_ data: Data, now: Date = Date()) throws -> WeeklyQuota {
        let root = try object(data)
        let payload = dictionary(root["data"])

        if let base = dictionary(root["base_resp"]) ?? payload.flatMap({ dictionary($0["base_resp"]) }),
           let status = number(base["status_code"]), status != 0 {
            let detail = cleanMessage(string(base["status_msg"]) ?? string(root["message"]))
            throw QuotaError.api(detail.map { "MiniMax：\($0)" } ?? "MiniMax 返回错误（\(Int(status))）")
        }

        let rows = dictionaries(root["model_remains"])
            ?? dictionaries(root["models"])
            ?? payload.flatMap { dictionaries($0["model_remains"]) }
            ?? payload.flatMap { dictionaries($0["models"]) }
            ?? (root["data"] as? [Any]).flatMap { dictionaries($0) }
            ?? []

        let candidates = rows.filter { remainingPercent(in: $0) != nil }
        guard let row = candidates.first(where: { modelName(of: $0) == "general" }) ?? candidates.first,
              let remaining = remainingPercent(in: row) else {
            throw QuotaError.badResponse("MiniMax 未返回周额度")
        }

        var resetAt = epochDate(row["weekly_end_time"])
            ?? epochDate(row["current_weekly_end_time"])
            ?? epochDate(row["weekly_reset_at"])
        if resetAt == nil, let remains = number(row["weekly_remains_time"]), remains >= 0 {
            // The MiniMax remains payload reports this duration in milliseconds.
            resetAt = now.addingTimeInterval(remains / 1_000)
        }

        return WeeklyQuota(remainingPercent: remaining, resetAt: resetAt)
    }

    static func sub2API(_ data: Data, now: Date = Date()) throws -> Sub2APIQuota {
        let root = try object(data)
        if let code = number(root["code"]), code != 0 {
            let detail = cleanMessage(string(root["message"]) ?? string(root["error"]))
            throw QuotaError.api(detail.map { "Sub2API：\($0)" } ?? "Sub2API 返回错误（\(Int(code))）")
        }
        guard let payload = dictionary(root["data"]),
              let rateLimit = dictionary(payload["rate_limit"]) else {
            throw QuotaError.badResponse("Sub2API 未返回额度数据")
        }

        let windows = [rateLimit["primary_window"], rateLimit["secondary_window"]]
            .compactMap(dictionary)
        guard let window = windows.first(where: { number($0["used_percent"]) != nil }),
              let used = number(window["used_percent"]) else {
            throw QuotaError.badResponse("Sub2API 未返回周额度")
        }

        var resetAt = epochDate(window["reset_at"])
        if resetAt == nil, let seconds = number(window["reset_after_seconds"]), seconds >= 0 {
            resetAt = now.addingTimeInterval(seconds)
        }

        let credits = resetCredits(from: payload["rate_limit_reset_credits"])
        return Sub2APIQuota(
            weekly: WeeklyQuota(
                remainingPercent: clampPercent(100 - used),
                resetAt: resetAt
            ),
            resetCredits: credits
        )
    }
}

private extension QuotaParser {
    static func remainingPercent(in row: [String: Any]) -> Double? {
        let remainingKeys = [
            "current_weekly_remaining_percent",
            "weekly_remaining_percent",
            "current_weekly_remains_percent",
            "weekly_remains_percent",
            "current_weekly_remain_percent",
            "weekly_remain_percent",
        ]
        for key in remainingKeys {
            if let value = number(row[key]) {
                return clampPercent(value)
            }
        }

        let usedKeys = ["current_weekly_used_percent", "weekly_used_percent"]
        if let used = usedKeys.compactMap({ number(row[$0]) }).first {
            let total = ["current_weekly_total_percent", "weekly_total_percent"]
                .compactMap({ number(row[$0]) })
                .first ?? 100
            return clampPercent(total - used)
        }

        let totalKeys = ["current_weekly_total_count", "weekly_total_count"]
        if let total = totalKeys.compactMap({ number(row[$0]) }).first, total > 0 {
            let remainsKeys = [
                "current_weekly_remains_count",
                "current_weekly_remaining_count",
                "weekly_remains_count",
                "weekly_remaining_count",
                "current_weekly_usage_count",
                "weekly_usage_count",
            ]
            if let remains = remainsKeys.compactMap({ number(row[$0]) }).first, remains >= 0 {
                return clampPercent(remains / total * 100)
            }
        }
        return nil
    }

    static func modelName(of row: [String: Any]) -> String? {
        (string(row["model_name"]) ?? string(row["name"]) ?? string(row["model"]))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    static func resetCredits(from value: Any?) -> ResetCreditsInfo {
        guard let dict = dictionary(value) else {
            return ResetCreditsInfo(availableCount: nil, credits: [])
        }
        let credits = (dictionaries(dict["credits"]) ?? []).map { row in
            ResetCredit(expiresAt: dateValue(row["expires_at"]))
        }
        var count = integer(dict["available_count"]).map { max(0, $0) }
        if count == nil, !credits.isEmpty {
            count = credits.count
        }
        return ResetCreditsInfo(availableCount: count, credits: credits)
    }

    static func object(_ data: Data) throws -> [String: Any] {
        let value: Any
        do {
            value = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw QuotaError.badResponse("响应不是有效的 JSON")
        }
        guard let dict = value as? [String: Any] else {
            throw QuotaError.badResponse("响应格式异常")
        }
        return dict
    }

    static func dictionary(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func dictionaries(_ value: Any?) -> [[String: Any]]? {
        guard let rows = value as? [Any] else { return nil }
        return rows.compactMap { $0 as? [String: Any] }
    }

    static func string(_ value: Any?) -> String? {
        value as? String
    }

    static func numberString(_ value: Any?) -> String? {
        guard let number = number(value), number.isFinite else { return nil }
        return String(number)
    }

    static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber {
            if CFGetTypeID(number as CFTypeRef) == CFBooleanGetTypeID() { return nil }
            return number.doubleValue
        }
        if let string = value as? String {
            var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasSuffix("%") { text.removeLast() }
            return Double(text)
        }
        return nil
    }

    static func integer(_ value: Any?) -> Int? {
        guard let number = number(value), number.isFinite,
              number >= Double(Int.min), number <= Double(Int.max) else { return nil }
        return Int(number)
    }

    static func boolean(_ value: Any?) -> Bool? {
        if let value = value as? NSNumber {
            return CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
                ? value.boolValue : nil
        }
        if let value = value as? String {
            switch value.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        }
        return nil
    }

    static func clampPercent(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(100, max(0, value))
    }

    static func epochDate(_ value: Any?) -> Date? {
        guard let raw = number(value), raw.isFinite, raw > 0 else { return nil }
        let seconds = raw > 1_000_000_000_000 ? raw / 1_000 : raw
        return Date(timeIntervalSince1970: seconds)
    }

    static func dateValue(_ value: Any?) -> Date? {
        if let date = epochDate(value) { return date }
        guard let text = string(value)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: text) { return date }
        return nil
    }

    static func cleanMessage(_ value: String?) -> String? {
        guard let value else { return nil }
        let joined = value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !joined.isEmpty else { return nil }
        return String(joined.prefix(120))
    }
}
