import Foundation

struct QuotaAPI {
    let session: URLSession

    init(session: URLSession? = nil) {
        self.session = session ?? QuotaAPI.makeSession()
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 60
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.waitsForConnectivity = false
        configuration.httpMaximumConnectionsPerHost = 3
        return URLSession(configuration: configuration)
    }

    func fetchDeepSeek(apiKey: String) async throws -> DeepSeekSnapshot {
        guard let url = URL(string: "https://api.deepseek.com/user/balance") else {
            throw QuotaError.invalidConfiguration("DeepSeek 接口地址无效")
        }
        let data = try await request(url, headers: ["Authorization": "Bearer \(apiKey)"])
        return try QuotaParser.deepSeek(data)
    }

    func fetchMiniMax(apiKey: String) async throws -> WeeklyQuota {
        guard let url = URL(
            string: "https://api.minimax.cn/backend/account/token_plan/remains_percent"
        ) else {
            throw QuotaError.invalidConfiguration("MiniMax 接口地址无效")
        }
        let data = try await request(url, headers: ["Authorization": "Bearer \(apiKey)"])
        return try QuotaParser.miniMax(data)
    }

    func fetchSub2API(
        adminKey: String,
        baseURL: String,
        accountID: Int
    ) async throws -> Sub2APIQuota {
        let url = try QuotaAPI.sub2APIURL(baseURL: baseURL, accountID: accountID)
        let data = try await request(url, headers: ["x-api-key": adminKey])
        return try QuotaParser.sub2API(data)
    }

    static func sub2APIURL(baseURL: String, accountID: Int) throws -> URL {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard accountID > 0,
              let components = URLComponents(string: base),
              let scheme = components.scheme?.lowercased(),
              scheme == "https",
              let host = components.host, !host.isEmpty,
              components.query == nil, components.fragment == nil,
              let url = URL(
                string: base + "/api/v1/admin/openai/accounts/\(accountID)/quota"
              ) else {
            throw QuotaError.invalidConfiguration("Sub2API 服务地址需使用 HTTPS，账号 ID 必须为正整数")
        }
        return url
    }
}

private extension QuotaAPI {
    func request(_ url: URL, headers: [String: String]) async throws -> Data {
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 60
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("QuotaBar/1.0", forHTTPHeaderField: "User-Agent")
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw QuotaError.badResponse("无效的 HTTP 响应")
            }
            guard (200..<300).contains(http.statusCode) else {
                throw QuotaAPI.httpError(status: http.statusCode, data: data)
            }
            return data
        } catch let error as QuotaError {
            throw error
        } catch let error as URLError {
            switch error.code {
            case .timedOut:
                throw QuotaError.timeout
            case .cancelled:
                throw QuotaError.cancelled
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
                 .cannotConnectToHost, .dnsLookupFailed, .internationalRoamingOff,
                 .dataNotAllowed, .secureConnectionFailed:
                throw QuotaError.offline
            default:
                throw QuotaError.transport
            }
        } catch is CancellationError {
            throw QuotaError.cancelled
        } catch {
            throw QuotaError.transport
        }
    }

    static func httpError(status: Int, data: Data) -> QuotaError {
        switch status {
        case 401:
            return .unauthorized
        case 403:
            return .forbidden
        case 429:
            return .rateLimited
        default:
            if let message = serverMessage(data) {
                return .api("请求失败（HTTP \(status)）：\(message)")
            }
            return .server(status)
        }
    }

    static func serverMessage(_ data: Data) -> String? {
        guard let value = try? JSONSerialization.jsonObject(with: data),
              let root = value as? [String: Any] else { return nil }
        let candidates: [Any?] = [
            root["message"],
            root["detail"],
            root["error"],
            (root["error"] as? [String: Any])?["message"],
        ]
        for candidate in candidates {
            guard let text = candidate as? String else { continue }
            let clean = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !clean.isEmpty { return String(clean.prefix(120)) }
        }
        return nil
    }
}
