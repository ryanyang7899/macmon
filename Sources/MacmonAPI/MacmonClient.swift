//
//  MacmonClient.swift
//  服务器 HTTP 客户端 —— 平台中立, macOS 与 iOS 共用。
//
//  鉴权用看板密码 (WEB_PASSWORD), 以 `X-Auth-Token` 头发送。
//  服务器两种鉴权都支持, 但只读的 agent token 走的是 /api/monitor/*,
//  拿不到 /api/history —— 历史曲线是看板接口。既然要看曲线又要控风扇,
//  统一用看板密码最省事。
//

import Foundation

/// 风扇动作, 与服务器 fan.go 的 action 取值一致
public enum FanAction: String, Sendable {
    /// 手动指定转速
    case speed
    /// 交还系统自动控制
    case auto
    /// 重置 (等价于 auto, 但语义上表示"撤销刚才的手动设置")
    case reset
}

public enum MacmonError: LocalizedError, Sendable {
    case unauthorized
    case notFound(String)
    case http(Int, String)
    case decoding(String)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "看板密码不对"
        case .notFound(let what):
            return "服务器上没有 \(what)"
        case .http(let code, let body):
            let detail = body.trimmingCharacters(in: .whitespacesAndNewlines)
            return detail.isEmpty ? "服务器返回 \(code)" : "服务器返回 \(code): \(detail)"
        case .decoding(let detail):
            return "响应格式不对: \(detail)"
        case .transport(let detail):
            return detail
        }
    }
}

public struct MacmonClient: Sendable {
    public let baseURL: URL
    private let credential: String

    /// ephemeral: 不落磁盘缓存, 也不带 cookie。监控数据每次都要新鲜的。
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 20
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()

    public init(baseURL: URL, credential: String) {
        self.baseURL = baseURL
        self.credential = credential
    }

    // MARK: - 接口

    /// 设备列表。也用作"测试连接"。
    public func devices() async throws -> [DeviceSummary] {
        try await get("/api/devices")
    }

    /// 某台设备的最新全量快照
    public func latest(device: String) async throws -> Snapshot {
        try await get("/api/latest", query: [URLQueryItem(name: "device", value: device)])
    }

    /// 历史序列。服务端已抽稀到 3000 点。
    public func history(device: String, hours: Int, paths: [String]) async throws -> HistoryResponse {
        try await get("/api/history", query: [
            URLQueryItem(name: "device", value: device),
            URLQueryItem(name: "hours", value: String(hours)),
            URLQueryItem(name: "paths", value: paths.joined(separator: ",")),
        ])
    }

    /// 下发风扇指令, 返回服务器生成的命令 ID (用于后续比对回执)
    @discardableResult
    public func sendFanCommand(device: String, fanID: Int, action: FanAction, rpm: Int = 0) async throws -> String {
        struct Body: Encodable {
            let device: String
            let fan_id: Int
            let action: String
            let rpm: Int
        }
        let resp: FanCommandResponse = try await post(
            "/api/fan/command",
            body: Body(device: device, fan_id: fanID, action: action.rawValue, rpm: rpm))
        return resp.queued
    }

    /// 读某台设备最近一次的风扇执行结果。没有记录时返回 nil。
    public func fanState(device: String) async throws -> FanStateResponse? {
        let resp: FanStateResponse = try await get("/api/fan/state",
                                                   query: [URLQueryItem(name: "device", value: device)])
        return resp.command_id == nil ? nil : resp
    }

    // MARK: - 传输

    private func url(_ path: String, query: [URLQueryItem]) throws -> URL {
        guard var comps = URLComponents(url: baseURL.appendingPathComponent(path),
                                        resolvingAgainstBaseURL: false) else {
            throw MacmonError.transport("服务器地址不合法")
        }
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else {
            throw MacmonError.transport("服务器地址不合法")
        }
        return url
    }

    private func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET",
                         body: Data? = nil) throws -> URLRequest {
        var req = URLRequest(url: try url(path, query: query))
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        // 服务器同时认 Basic Auth 和这个头; 用头是因为密码里有特殊字符时
        // 手搓 Basic 的 base64 容易出错
        req.setValue(credential, forHTTPHeaderField: "X-Auth-Token")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try await perform(try request(path, query: query))
    }

    private func post<T: Decodable>(_ path: String, body: some Encodable) async throws -> T {
        let data: Data
        do {
            data = try JSONEncoder().encode(body)
        } catch {
            throw MacmonError.decoding(error.localizedDescription)
        }
        return try await perform(try request(path, method: "POST", body: data))
    }

    private func perform<T: Decodable>(_ req: URLRequest) async throws -> T {
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await Self.session.data(for: req)
        } catch {
            throw MacmonError.transport((error as? URLError)?.localizedDescription
                                        ?? error.localizedDescription)
        }
        guard let http = resp as? HTTPURLResponse else {
            throw MacmonError.transport("响应不是 HTTP")
        }
        switch http.statusCode {
        case 200..<300:
            break
        case 401:
            throw MacmonError.unauthorized
        case 404:
            throw MacmonError.notFound(req.url?.path ?? "该资源")
        default:
            throw MacmonError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw MacmonError.decoding(error.localizedDescription)
        }
    }
}
