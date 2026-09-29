//
//  FanModels.swift
//  风扇状态的数据模型 —— 平台中立。
//
//  FanInfo 原本定义在 MacmonCore/FanControl.swift (那份文件链了 SMC, iOS 用不了),
//  但"从遥测数据还原风扇列表"这件事两端都要做: macOS 端控制本机, iOS 端看远端。
//

import Foundation

/// 单个风扇的状态快照 (XPC 以 JSON Data 传输)
public struct FanInfo: Codable, Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let rpm: Double        // 当前转速
    public let minRPM: Double     // 下限
    public let maxRPM: Double     // 上限
    public let forced: Bool       // true = 手动/强制, false = 系统自动

    public init(id: Int, name: String, rpm: Double, minRPM: Double, maxRPM: Double, forced: Bool) {
        self.id = id
        self.name = name
        self.rpm = rpm
        self.minRPM = minRPM
        self.maxRPM = maxRPM
        self.forced = forced
    }
}

extension ProbeResult {
    /// 从上报的原始 SMC key 还原风扇列表。
    /// 远端设备的风扇状态直接来自它的遥测数据, 因此转速刷新与监控刷新同频。
    public var fanSnapshots: [FanInfo] {
        let count = Int(fans["FNum"] ?? 0)
        guard count > 0, count < 64 else { return [] }
        return (0..<count).map { i in
            // arm64 用 F<i>md, Intel 用 F<i>Md, 1 = 强制/手动
            let mode = fans["F\(i)md"] ?? fans["F\(i)Md"] ?? 0
            return FanInfo(
                id: i,
                name: count == 2 ? (i == 0 ? "左侧风扇" : "右侧风扇") : "风扇 \(i + 1)",
                rpm: fans["F\(i)Ac"] ?? 0,
                minRPM: fans["F\(i)Mn"] ?? 0,
                maxRPM: fans["F\(i)Mx"] ?? 0,
                forced: mode == 1
            )
        }
    }
}
