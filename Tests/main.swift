import Darwin
import Foundation

private var failures = 0
private var checks = 0

private func expect(
    _ condition: @autoclosure () -> Bool,
    _ message: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    checks += 1
    if !condition() {
        failures += 1
        print("FAIL \(file):\(line): \(message)")
    }
}

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: StaticString = #filePath,
    line: UInt = #line
) {
    checks += 1
    if actual != expected {
        failures += 1
        print("FAIL \(file):\(line): \(message) — got \(actual), expected \(expected)")
    }
}

private func fixture(_ text: String) -> Data {
    Data(text.utf8)
}

private func expectThrows(
    _ expression: @autoclosure () throws -> Any,
    _ message: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    checks += 1
    do {
        _ = try expression()
        failures += 1
        print("FAIL \(file):\(line): \(message) — no error thrown")
    } catch {
        // Expected.
    }
}

private func runTests() throws {
    try testDeepSeek()
    try testMiniMax()
    try testSub2API()
    testURLBuilder()
    try testConfigStore()
    try testDisplaySettings()
    testKeyFallback()
    print("\(checks - failures)/\(checks) checks passed")
    if failures > 0 { exit(1) }
}

private func testDeepSeek() throws {
    let parsed = try QuotaParser.deepSeek(fixture("""
    {
      "is_available": true,
      "balance_infos": [
        {"currency":"USD","total_balance":"0.00","granted_balance":"0.00","topped_up_balance":"0.00"},
        {"currency":"CNY","total_balance":"17.98","granted_balance":"0.00","topped_up_balance":"17.98"}
      ]
    }
    """))
    expect(parsed.isAvailable, "DeepSeek availability")
    expectEqual(parsed.balances.count, 2)
    expectEqual(parsed.balances[1].currency, "CNY")
    expectEqual(parsed.balances[1].total, "17.98")
    expectEqual(parsed.primaryBalance?.currency, "CNY", "CNY is the primary balance")
    if let fraction = parsed.progressFraction(totalQuota: 100) {
        expect(abs(fraction - 0.1798) < 0.0000001, "DeepSeek progress divides balance by total quota")
    } else {
        expect(false, "DeepSeek progress fraction should exist")
    }
    if let usage = parsed.usageFraction(totalQuota: 100) {
        expect(abs(usage - 0.8202) < 0.0000001, "DeepSeek usage is the complement of remaining")
    } else {
        expect(false, "DeepSeek usage fraction should exist")
    }
    expect(parsed.usageFraction(totalQuota: 0) == nil, "zero total quota yields no usage")
    expect(parsed.progressFraction(totalQuota: 0) == nil, "zero total quota yields no progress")
    let overQuota = DeepSeekSnapshot(
        isAvailable: true,
        balances: [DeepSeekBalance(currency: "CNY", total: "150")]
    )
    expectEqual(overQuota.progressFraction(totalQuota: 100), 1, "progress is capped at 100%")
    expectEqual(overQuota.usageFraction(totalQuota: 100), 0, "over-quota balance yields zero usage")
    let grouped = DeepSeekSnapshot(
        isAvailable: true,
        balances: [DeepSeekBalance(currency: "CNY", total: "1,234.50")]
    )
    expectEqual(grouped.progressFraction(totalQuota: 1000), 1, "oversized grouped total is capped")
    expectEqual(grouped.primaryBalance?.numericTotal, 1234.5, "grouped balances parse as numbers")

    let unavailable = try QuotaParser.deepSeek(fixture("""
    {"is_available":false,"balance_infos":[{"currency":"cny","total_balance":"0.00"}]}
    """))
    expect(!unavailable.isAvailable, "DeepSeek unavailable flag")
    expectEqual(unavailable.balances[0].currency, "CNY")

    expectThrows(try QuotaParser.deepSeek(fixture("not-json")), "invalid JSON")
    expectThrows(
        try QuotaParser.deepSeek(fixture(#"{"is_available":true,"balance_infos":[]}"#)),
        "missing balances"
    )
}

private func testMiniMax() throws {
    let liveShape = try QuotaParser.miniMax(fixture("""
    {
      "model_remains": [
        {
          "model_name":"other",
          "current_weekly_used_percent":"90%",
          "current_weekly_total_percent":"100%",
          "weekly_end_time":1790000000000
        },
        {
          "model_name":"general",
          "start_time":1798092808964,
          "end_time":1798110808964,
          "remains_time":17999991,
          "weekly_start_time":1798074042192,
          "weekly_end_time":1798678842192,
          "weekly_remains_time":586033219,
          "current_weekly_total_count":-1,
          "current_weekly_remains_count":-1,
          "current_weekly_used_percent":"2%",
          "current_weekly_total_percent":"100%"
        }
      ],
      "base_resp":{"status_code":0,"status_msg":"success"}
    }
    """))
    expectEqual(liveShape.remainingPercent, 98, "weekly remaining = total - used")
    expectEqual(
        liveShape.resetAt,
        Date(timeIntervalSince1970: 1_798_678_842.192),
        "weekly_end_time is epoch milliseconds"
    )

    let explicit = try QuotaParser.miniMax(fixture("""
    {"model_remains":[{"model_name":"general","current_weekly_remains_percent":"73.5%","weekly_end_time":1798678842192}]}
    """))
    expectEqual(explicit.remainingPercent, 73.5)

    let countFallback = try QuotaParser.miniMax(fixture("""
    {"model_remains":[{"model_name":"general","current_weekly_total_count":200,"current_weekly_remains_count":50}]}
    """))
    expectEqual(countFallback.remainingPercent, 25)

    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let durationFallback = try QuotaParser.miniMax(
        fixture(#"{"model_remains":[{"model_name":"general","current_weekly_used_percent":"10%","weekly_remains_time":3600000}]}"#),
        now: now
    )
    expectEqual(durationFallback.remainingPercent, 90)
    expectEqual(durationFallback.resetAt, now.addingTimeInterval(3600))

    do {
        _ = try QuotaParser.miniMax(fixture("""
        {"base_resp":{"status_code":1004,"status_msg":"invalid api key"}}
        """))
        expect(false, "MiniMax base_resp error should throw")
    } catch let error as QuotaError {
        expect(error.localizedDescription.contains("MiniMax"), "MiniMax error context")
    }
    expectThrows(
        try QuotaParser.miniMax(fixture(#"{"model_remains":[]}"#)),
        "missing MiniMax weekly quota"
    )
}

private func testSub2API() throws {
    let parsed = try QuotaParser.sub2API(fixture("""
    {
      "code":0,
      "message":"success",
      "data":{
        "rate_limit":{
          "allowed":true,
          "primary_window":{
            "used_percent":72,
            "limit_window_seconds":604800,
            "reset_after_seconds":251282,
            "reset_at":1798344102
          }
        },
        "rate_limit_reset_credits":{"available_count":0},
        "credits":{"balance":"0"},
        "fetched_at":1798092821
      }
    }
    """))
    expectEqual(parsed.weekly.remainingPercent, 28)
    expectEqual(parsed.weekly.resetAt, Date(timeIntervalSince1970: 1_798_344_102))
    expectEqual(parsed.resetCredits.availableCount, 0)
    expectEqual(parsed.resetCredits.credits.count, 0)

    let credits = try QuotaParser.sub2API(fixture("""
    {
      "code":0,
      "data":{
        "rate_limit":{"primary_window":{"used_percent":"14.5","reset_after_seconds":3600}},
        "rate_limit_reset_credits":{
          "available_count":2,
          "credits":[
            {"expires_at":"2027-01-02T01:00:00.500Z"},
            {"expires_at":"2026-12-31T01:00:00Z"}
          ]
        }
      }
    }
    """), now: Date(timeIntervalSince1970: 1_800_000_000))
    expectEqual(credits.weekly.remainingPercent, 85.5)
    expectEqual(credits.weekly.resetAt, Date(timeIntervalSince1970: 1_800_003_600))
    expectEqual(credits.resetCredits.availableCount, 2)
    expectEqual(credits.resetCredits.earliestExpiry, Date(timeIntervalSince1970: 1_798_678_800))

    let derivedCount = try QuotaParser.sub2API(fixture("""
    {"code":0,"data":{"rate_limit":{"primary_window":{"used_percent":0}},"rate_limit_reset_credits":{"credits":[{"expires_at":"2026-12-31T01:00:00Z"}]}}}
    """))
    expectEqual(derivedCount.resetCredits.availableCount, 1)

    do {
        _ = try QuotaParser.sub2API(fixture(#"{"code":403,"message":"permission denied"}"#))
        expect(false, "Sub2API code error should throw")
    } catch let error as QuotaError {
        expect(error.localizedDescription.contains("permission denied"), "Sub2API error message")
    }
    expectThrows(
        try QuotaParser.sub2API(fixture(#"{"code":0,"data":{"rate_limit":{}}}"#)),
        "missing Sub2API quota window"
    )
}

private func testURLBuilder() {
    let url = try? QuotaAPI.sub2APIURL(
        baseURL: "https://sub2api.darkred.vip:8888/",
        accountID: 5
    )
    expectEqual(
        url?.absoluteString,
        "https://sub2api.darkred.vip:8888/api/v1/admin/openai/accounts/5/quota"
    )
    expectThrows(
        try QuotaAPI.sub2APIURL(baseURL: "ftp://example.com", accountID: 5),
        "non-HTTP Sub2API URL"
    )
    expectThrows(
        try QuotaAPI.sub2APIURL(baseURL: "http://example.com", accountID: 5),
        "plain HTTP Sub2API URL"
    )
    expectThrows(
        try QuotaAPI.sub2APIURL(baseURL: "https://example.com", accountID: 0),
        "non-positive account ID"
    )
    expectThrows(
        try QuotaAPI.sub2APIURL(baseURL: "https://example.com/?x=1", accountID: 5),
        "Sub2API URL with query"
    )
}

private func testConfigStore() throws {
    let fileManager = FileManager.default
    let temp = fileManager.temporaryDirectory
        .appendingPathComponent("quotabar-tests-\(UUID().uuidString)")
    defer { try? fileManager.removeItem(at: temp) }

    let configURL = temp.appendingPathComponent("nested/config.json")
    let store = ConfigFileStore(url: configURL)
    expectEqual(store.load(), AppConfig(), "missing config returns defaults")

    let first = AppConfig(
        deepseekAPIKey: "ds-test",
        minimaxAPIKey: "mm-test",
        sub2apiAdminKey: "s2-test",
        sub2apiBaseURL: "https://example.test:8443",
        sub2apiAccountID: 7,
        didPrompt: true
    )
    try store.save(first)
    expectEqual(store.load(), first, "config round trip")
    expectEqual(
        (try fileManager.attributesOfItem(atPath: configURL.path)[.posixPermissions] as? NSNumber)?.intValue,
        0o600,
        "config mode"
    )
    expectEqual(
        (try fileManager.attributesOfItem(atPath: configURL.deletingLastPathComponent().path)[.posixPermissions] as? NSNumber)?.intValue,
        0o700,
        "config directory mode"
    )

    var second = first
    second.sub2apiAccountID = 9
    try store.save(second)
    expectEqual(store.load().sub2apiAccountID, 9, "config update")

    try fixture("not json").write(to: configURL)
    expectEqual(store.load(), AppConfig(), "invalid config falls back to defaults")
}

private func testKeyFallback() {
    let saved = AppConfig(deepseekAPIKey: "  saved-key  ")
    expectEqual(
        saved.effectiveKey(
            saved: saved.deepseekAPIKey,
            environmentName: "DEEPSEEK_API_KEY",
            environment: ["DEEPSEEK_API_KEY": "env-key"]
        ),
        "saved-key",
        "saved key wins"
    )
    expectEqual(
        saved.effectiveKey(
            saved: "   ",
            environmentName: "DEEPSEEK_API_KEY",
            environment: ["DEEPSEEK_API_KEY": " env-key "]
        ),
        "env-key",
        "environment fallback"
    )
    expect(
        saved.effectiveKey(
            saved: "",
            environmentName: "MINIMAX_API_KEY",
            environment: [:]
        ) == nil,
        "missing key"
    )
}

private func testDisplaySettings() throws {
    // A config written before the display switches existed implicitly showed
    // every provider and the status-bar numbers.
    let legacy = try JSONDecoder().decode(AppConfig.self, from: fixture("""
    {
      "deepseekAPIKey": "ds",
      "minimaxAPIKey": "mm",
      "sub2apiAdminKey": "s2",
      "sub2apiBaseURL": "https://example.test",
      "sub2apiAccountID": 9,
      "didPrompt": true
    }
    """))
    expect(legacy.showDeepSeek, "legacy config shows DeepSeek")
    expect(legacy.showMiniMax, "legacy config shows MiniMax")
    expect(legacy.showSub2API, "legacy config shows Sub2API")
    expect(!legacy.sub2apiCodexStyle, "legacy config keeps the Sub2API style")
    expectEqual(legacy.statusBarMode, .numbers, "legacy config keeps numeric status bar mode")
    expectEqual(legacy.deepseekTotalQuota, 100, "legacy config gets the default DeepSeek total")

    // The previous boolean switch migrates to the equivalent mode.
    let oldOff = try JSONDecoder().decode(
        AppConfig.self,
        from: fixture(#"{"showStatusBarQuota": false}"#)
    )
    expectEqual(oldOff.statusBarMode, .iconOnly, "legacy off switch becomes icon-only")
    let oldOn = try JSONDecoder().decode(
        AppConfig.self,
        from: fixture(#"{"showStatusBarQuota": true}"#)
    )
    expectEqual(oldOn.statusBarMode, .numbers, "legacy on switch becomes numbers")

    // Non-default values must survive a round trip.
    let custom = AppConfig(
        showDeepSeek: false,
        showMiniMax: false,
        showSub2API: true,
        sub2apiCodexStyle: true,
        statusBarMode: .rings,
        deepseekTotalQuota: 250.5
    )
    let encoded = try JSONEncoder().encode(custom)
    let decoded = try JSONDecoder().decode(AppConfig.self, from: encoded)
    expectEqual(decoded, custom, "display settings round trip")
    expect(!decoded.showDeepSeek, "showDeepSeek false persists")
    expect(!decoded.showMiniMax, "showMiniMax false persists")
    expect(decoded.showSub2API, "showSub2API true persists")
    expect(decoded.sub2apiCodexStyle, "Codex style persists")
    expectEqual(decoded.statusBarMode, .rings, "ring mode persists")
    expectEqual(decoded.deepseekTotalQuota, 250.5, "DeepSeek total quota persists")
    let whiteRings = AppConfig(statusBarMode: .whiteRings)
    let whiteRingsData = try JSONEncoder().encode(whiteRings)
    let whiteRingsDecoded = try JSONDecoder().decode(AppConfig.self, from: whiteRingsData)
    expectEqual(whiteRingsDecoded.statusBarMode, .whiteRings, "white ring mode round trips")
    let whiteRingsJSON = try JSONDecoder().decode(
        AppConfig.self,
        from: fixture(#"{"statusBarMode":"whiteRings"}"#)
    )
    expectEqual(whiteRingsJSON.statusBarMode, .whiteRings, "white ring mode decodes")
    let unknownMode = try JSONDecoder().decode(
        AppConfig.self,
        from: fixture(#"{"statusBarMode":"unknown"}"#)
    )
    expectEqual(unknownMode.statusBarMode, .numbers, "unknown status mode falls back to numbers")
    let zeroTotal = try JSONDecoder().decode(
        AppConfig.self,
        from: fixture(#"{"deepseekTotalQuota": 0}"#)
    )
    expectEqual(zeroTotal.deepseekTotalQuota, 100, "invalid saved total falls back to 100")
}

do {
    try runTests()
} catch {
    failures += 1
    print("FAIL uncaught error: \(error)")
    exit(1)
}
