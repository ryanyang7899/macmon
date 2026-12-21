//
//  Config.swift
//  Agent 配置: 持久化到 ~/Library/Application Support/macmon/config.json
//  deviceID 首次运行自动生成, 用于服务器端区分机器
//

import Foundation

public struct AgentConfig: Codable {
    public var deviceID: String
    public var interval: Double          // 采集周期 (秒)
    public var serverURL: String?        // 推送服务器地址
    public var token: String?            // 设备鉴权 token
    public var monitorDevices: [String]? // 勾选的被监控设备 (菜单栏实时显示), nil=未设置
    public var monitorItems: [String]?   // 菜单栏弹窗显示的条目 (cpu/memory/temp/network/battery/gpu), nil=未设置
    public var autoUpdateCheck: Bool?    // 启动时自动检查更新, nil/false=仅手动检查
    /// 状态栏 (菜单栏图标旁) 常驻显示什么: cpu/gpu/memory/temp/network/battery, 或 off=关闭(只留图标)。
    /// 旧配置没有这个字段, 解码为 nil, 由 load() 补成默认值 cpu。
    public var statusBarItem: String? = nil

    public static func load() -> AgentConfig {
        let file = configFileURL()
        if let data = try? Data(contentsOf: file),
           var cfg = try? JSONDecoder().decode(AgentConfig.self, from: data) {
            if cfg.monitorDevices == nil { cfg.monitorDevices = [] }   // 兼容旧配置
            if cfg.monitorItems == nil { cfg.monitorItems = Self.allItems } // 兼容旧配置: 默认全开
            if cfg.statusBarItem == nil { cfg.statusBarItem = Self.defaultStatusBarItem } // 兼容旧配置: 默认 CPU 占用
            return cfg
        }
        // 首次运行: 生成配置
        let cfg = AgentConfig(deviceID: UUID().uuidString,
                              interval: 5.0,
                              serverURL: nil,
                              token: nil,
                              monitorDevices: [],
                              monitorItems: Self.allItems)
        try? cfg.save()
        return cfg
    }

    public func save() throws {
        let file = Self.configFileURL()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: file)
    }

    /// 菜单栏条目的全集与默认值 (全开)
    public static let allItems = ["cpu", "memory", "temp", "network", "battery", "gpu"]

    /// 状态栏常驻显示: 关闭
    public static let statusBarOff = "off"
    /// 状态栏常驻显示: 默认值 (CPU 占用)
    public static let defaultStatusBarItem = "cpu"
    /// 状态栏常驻显示: 可选的指标 (不含 off)
    public static let statusBarChoices = ["cpu", "gpu", "memory", "temp", "network", "battery"]

    public static func configFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
        return base!.appendingPathComponent("macmon/config.json")
    }
}
