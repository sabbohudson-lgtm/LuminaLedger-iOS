import Foundation

enum APIError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let msg): return msg
        }
    }
}

struct AuthResponse: Codable {
    let ok: Bool
    let token: String?
    let user: UserProfile?
    let ledgers: [LedgerBook]?
    let serverTime: Int64?
    let error: String?
}

struct ProfileResponse: Codable {
    let ok: Bool
    let user: UserProfile?
    let error: String?
}

struct UploadImageResponse: Codable {
    let ok: Bool
    let url: String?
    let displayUrl: String?
    let error: String?
}

struct FriendsResponse: Codable {
    let ok: Bool
    let friends: [FriendItem]?
    let incoming: [FriendItem]?
    let outgoing: [FriendItem]?
    let message: String?
    let error: String?
}

struct LedgersResponse: Codable {
    let ok: Bool
    let ledgerId: String?
    let ledgers: [LedgerBook]?
    let error: String?
}

struct SyncRequestBody: Codable {
    let lastSyncAt: Int64
    let changes: SyncPayload
}

struct SyncResponse: Codable {
    let ok: Bool
    let serverTime: Int64?
    let pushedCount: Int?
    let user: UserProfile?
    let ledgers: [LedgerBook]?
    let changes: SyncPayload?
    let error: String?
}

final class CloudflareAPIClient {
    static let shared = CloudflareAPIClient()
    static let baseURL = "https://ledger-api.biboke.cc.cd"

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 35
        return URLSession(configuration: cfg)
    }()

    private func send<T: Decodable>(
        method: String,
        path: String,
        token: String? = nil,
        body: Data? = nil
    ) async throws -> T {
        guard let url = URL(string: Self.baseURL + path) else {
            throw APIError.message("服务地址无效")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body

        let (data, resp): (Data, URLResponse)
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            throw APIError.message("网络连接失败，请稍后重试")
        }

        let httpStatus = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if let decoded = try? JSONDecoder().decode(T.self, from: data) {
            if httpStatus >= 400 {
                if let errObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let errMsg = errObj["error"] as? String, !errMsg.isEmpty {
                    throw APIError.message(errMsg)
                }
                throw APIError.message("请求失败 (\(httpStatus))")
            }
            return decoded
        }

        if let errObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let errMsg = errObj["error"] as? String, !errMsg.isEmpty {
            throw APIError.message(errMsg)
        }
        throw APIError.message("服务响应异常 (\(httpStatus))")
    }

    func register(username: String, password: String, displayName: String) async throws -> AuthResponse {
        let payload: [String: Any] = [
            "username": username.trimmingCharacters(in: .whitespaces).uppercased(),
            "password": password,
            "displayName": displayName.trimmingCharacters(in: .whitespaces)
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await send(method: "POST", path: "/api/auth/register", body: body)
    }

    func login(username: String, password: String) async throws -> AuthResponse {
        let payload: [String: Any] = [
            "username": username.trimmingCharacters(in: .whitespaces).uppercased(),
            "password": password
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await send(method: "POST", path: "/api/auth/login", body: body)
    }

    func getMe(token: String) async throws -> AuthResponse {
        try await send(method: "GET", path: "/api/auth/me", token: token)
    }

    func updateProfile(token: String, displayName: String, motto: String, avatarUrl: String?) async throws -> ProfileResponse {
        var payload: [String: Any] = [
            "displayName": displayName.trimmingCharacters(in: .whitespaces),
            "motto": motto.trimmingCharacters(in: .whitespaces)
        ]
        if let avatar = avatarUrl?.nilIfBlank {
            payload["avatarUrl"] = avatar
        } else {
            payload["avatarUrl"] = NSNull()
        }
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await send(method: "PUT", path: "/api/auth/profile", token: token, body: body)
    }

    func uploadImage(token: String, base64: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["image": base64])
        let res: UploadImageResponse = try await send(method: "POST", path: "/api/upload-image", token: token, body: body)
        guard res.ok, let url = res.url ?? res.displayUrl, !url.isEmpty else {
            throw APIError.message(res.error ?? "图床上传失败")
        }
        return url
    }

    func getFriends(token: String) async throws -> FriendsResponse {
        try await send(method: "GET", path: "/api/friends", token: token)
    }

    func sendFriendRequest(token: String, username: String) async throws -> FriendsResponse {
        let body = try JSONSerialization.data(withJSONObject: ["username": username.trimmingCharacters(in: .whitespaces).uppercased()])
        return try await send(method: "POST", path: "/api/friends/request", token: token, body: body)
    }

    func respondFriendRequest(token: String, friendshipId: String, accept: Bool) async throws -> FriendsResponse {
        let body = try JSONSerialization.data(withJSONObject: [
            "friendshipId": friendshipId,
            "action": accept ? "accept" : "reject"
        ])
        return try await send(method: "POST", path: "/api/friends/respond", token: token, body: body)
    }

    func removeFriend(token: String, friendshipId: String) async throws -> FriendsResponse {
        try await send(method: "DELETE", path: "/api/friends/\(friendshipId)", token: token)
    }

    func createLedger(
        token: String,
        name: String,
        description: String,
        isShared: Bool,
        colorHex: String,
        ledgerType: String = "DAILY",
        displayMode: String = "MONTHLY"
    ) async throws -> LedgersResponse {
        let body = try JSONSerialization.data(withJSONObject: [
            "name": name,
            "description": description,
            "isShared": isShared,
            "colorHex": colorHex,
            "ledgerType": ledgerType,
            "displayMode": displayMode
        ])
        return try await send(method: "POST", path: "/api/ledgers", token: token, body: body)
    }

    func updateLedger(
        token: String,
        ledgerId: String,
        name: String,
        description: String,
        ledgerType: String? = nil,
        displayMode: String? = nil,
        colorHex: String? = nil
    ) async throws -> LedgersResponse {
        var payload: [String: Any] = [
            "name": name,
            "description": description
        ]
        if let ledgerType { payload["ledgerType"] = ledgerType }
        if let displayMode { payload["displayMode"] = displayMode }
        if let colorHex { payload["colorHex"] = colorHex }
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await send(method: "PUT", path: "/api/ledgers/\(ledgerId)", token: token, body: body)
    }

    func deleteLedger(token: String, ledgerId: String) async throws -> LedgersResponse {
        try await send(method: "DELETE", path: "/api/ledgers/\(ledgerId)", token: token)
    }

    func shareLedger(token: String, ledgerId: String, friendUserId: String, role: String = "editor") async throws -> LedgersResponse {
        let body = try JSONSerialization.data(withJSONObject: [
            "friendUserId": friendUserId,
            "role": role
        ])
        return try await send(method: "POST", path: "/api/ledgers/\(ledgerId)/members", token: token, body: body)
    }

    func removeLedgerMember(token: String, ledgerId: String, memberUserId: String) async throws -> LedgersResponse {
        try await send(method: "DELETE", path: "/api/ledgers/\(ledgerId)/members/\(memberUserId)", token: token)
    }

    func sync(token: String, lastSyncAt: Int64, changes: SyncPayload) async throws -> SyncResponse {
        let body = try JSONEncoder().encode(SyncRequestBody(lastSyncAt: lastSyncAt, changes: changes))
        return try await send(method: "POST", path: "/api/sync", token: token, body: body)
    }
}
