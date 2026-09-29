//
//  ServerDTO.swift
//  服务器 HTTP 接口的请求/响应形状。
//
//  字段名保持 snake_case, 与线上 JSON 一致 —— 不做 CodingKeys 映射,
//  少一层翻译就少一处能写错的地方。
//

import Foundation

/// GET /api/devices 的设备条目。
///
/// 刻意**不**解码 `token` 字段: 服务器返回体里带着每台设备的 token,
/// 但 iOS 端用不上 (它用看板密码鉴权), 不解码就不会进内存和状态。
public struct DeviceSummary: Codable, Identifiable, Hashable {
    public var name: String
    public var ip: String
    public var last_seen: Int64
    public var suspended: Bool

    public var id: String { name }

    /// 超过 3 个上报周期没消息就算离线 (默认周期 5s, 留足抖动余量)
    public func isOnline(now: Date = Date()) -> Bool {
        guard last_seen > 0 else { return false }
        return now.timeIntervalSince1970 - Double(last_seen) < 30
    }
}

/// 一条采样: 服务器 /api/latest 与 /api/metrics 的报文形状
public struct Snapshot: Codable {
    public var ts: Int64
    public var device_id: String
    public var data: ProbeResult
}

/// GET /api/history 的响应
public struct HistoryResponse: Codable {
    public var device: String
    public var paths: [String]
    public var series: [HistoryPoint]
}

public struct HistoryPoint: Codable {
    public var ts: Int64
    /// 点路径 -> 数值。值类型是 `Double?` 而不是 `Double`:
    /// 服务器按路径逐个取值, 取到 null 会原样写进 JSON, 用非可选类型解码会整条响应失败。
    public var values: [String: Double?]

    public func value(_ path: String) -> Double? {
        (values[path] ?? nil)
    }
}

/// POST /api/fan/command 的响应
public struct FanCommandResponse: Codable {
    public var queued: String
}

/// GET /api/fan/state 的响应。没有执行记录时服务器返回 `{}`, 所有字段为 nil。
public struct FanStateResponse: Codable {
    public var command_id: String?
    public var ok: Bool?
    public var error: String?
    public var at: Int64?
}
