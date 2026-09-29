//
//  MetricCatalog.swift
//  指标的分区、单位与格式化 —— 详情页卡片和历史曲线共用同一份定义,
//  免得"卡片上写 42%、曲线里画 0.42"这种对不上的事。
//
//  历史路径照抄 Web 看板 (server/web/index.html), 服务端按点路径取值。
//

import Foundation
import MacmonAPI

// MARK: - 单位

enum MetricUnit {
    case percent        // 数据里存 0~1
    case celsius
    case bytesPerSec
    case bytes
    case gigabytes
    case watts
    case raw
}

enum MetricFormat {
    /// 卡片/图例上的完整写法
    static func live(_ value: Double, _ unit: MetricUnit) -> String {
        switch unit {
        case .percent:    return String(format: "%.0f%%", value * 100)
        case .celsius:    return String(format: "%.0f°", value)
        case .bytesPerSec: return bytes(value) + "/s"
        case .bytes:      return bytes(value)
        case .gigabytes:  return String(format: "%.1f GB", value)
        case .watts:      return String(format: "%.1f W", value)
        case .raw:        return String(format: "%.1f", value)
        }
    }

    /// 坐标轴刻度: 短到不会互相挤在一起
    static func axis(_ value: Double, _ unit: MetricUnit) -> String {
        switch unit {
        case .percent:    return String(format: "%.0f", value * 100)
        case .celsius:    return String(format: "%.0f", value)
        case .bytesPerSec: return bytes(value, compact: true)
        case .bytes:      return bytes(value, compact: true)
        case .gigabytes:  return String(format: "%.0f", value)
        case .watts:      return String(format: "%.0f", value)
        case .raw:        return String(format: "%.1f", value)
        }
    }

    static func bytes(_ value: Double, compact: Bool = false) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var scaled = max(value, 0)
        var index = 0
        while scaled >= 1024, index < units.count - 1 {
            scaled /= 1024
            index += 1
        }
        if compact {
            return index == 0 ? String(format: "%.0f", scaled)
                              : String(format: "%.1f%@", scaled, units[index])
        }
        return String(format: scaled >= 100 ? "%.0f %@" : "%.1f %@", scaled, units[index])
    }

    /// 秒 -> "3 天 4 小时"
    static func uptime(_ seconds: Double) -> String {
        let total = Int(max(seconds, 0))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        if days > 0 { return "\(days) 天 \(hours) 小时" }
        if hours > 0 { return "\(hours) 小时 \(minutes) 分" }
        return "\(minutes) 分"
    }
}

// MARK: - 图表定义

struct ChartSpec: Identifiable {
    let id: String
    let title: String
    let paths: [String]
    let unit: MetricUnit
    /// 路径 -> 图例名。缺省时图例直接用路径。
    var names: [String: String] = [:]

    func name(_ path: String) -> String { names[path] ?? path }
}

/// 详情页的一个分区: 一张卡片, 点进去是它对应的历史曲线
enum MetricSection: String, CaseIterable, Identifiable {
    case cpu, memory, network, disk, gpu, battery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu:     return "CPU"
        case .memory:  return "内存"
        case .network: return "网络"
        case .disk:    return "磁盘"
        case .gpu:     return "GPU"
        case .battery: return "电池"
        }
    }

    var symbol: String {
        switch self {
        case .cpu:     return "cpu"
        case .memory:  return "memorychip"
        case .network: return "network"
        case .disk:    return "internaldrive"
        case .gpu:     return "cube.transparent"
        case .battery: return "battery.100"
        }
    }

    var charts: [ChartSpec] {
        switch self {
        case .cpu:
            return [
                ChartSpec(id: "cpu", title: "CPU 占用", paths: ["cpu.usage"], unit: .percent),
                ChartSpec(id: "cputemp", title: "CPU 温度", paths: ["cpu.temp"], unit: .celsius),
            ]
        case .memory:
            return [
                ChartSpec(id: "mem", title: "内存细分",
                          paths: ["memory.usedGB", "memory.activeGB", "memory.wiredGB", "memory.compressedGB"],
                          unit: .gigabytes,
                          names: ["memory.usedGB": "已用", "memory.activeGB": "活跃",
                                  "memory.wiredGB": "联动", "memory.compressedGB": "压缩"]),
                ChartSpec(id: "swap", title: "Swap 已用", paths: ["memory.swapUsedGB"], unit: .gigabytes),
            ]
        case .network:
            return [
                ChartSpec(id: "net", title: "网络速率", paths: ["network.rxBps", "network.txBps"],
                          unit: .bytesPerSec,
                          names: ["network.rxBps": "↓ 下载", "network.txBps": "↑ 上传"]),
                ChartSpec(id: "nettotal", title: "累计流量",
                          paths: ["network.rxTotalBytes", "network.txTotalBytes"], unit: .bytes,
                          names: ["network.rxTotalBytes": "↓ 累计", "network.txTotalBytes": "↑ 累计"]),
            ]
        case .disk:
            return [
                ChartSpec(id: "disk", title: "磁盘 IO", paths: ["disk.readBps", "disk.writeBps"],
                          unit: .bytesPerSec,
                          names: ["disk.readBps": "↓ 读", "disk.writeBps": "↑ 写"]),
            ]
        case .gpu:
            return [
                ChartSpec(id: "gpu", title: "GPU 占用", paths: ["gpu.0.utilization"], unit: .percent),
                ChartSpec(id: "gpur", title: "渲染 / 切片",
                          paths: ["gpu.0.renderUtilization", "gpu.0.tilerUtilization"], unit: .percent,
                          names: ["gpu.0.renderUtilization": "渲染", "gpu.0.tilerUtilization": "切片"]),
                ChartSpec(id: "gputemp", title: "GPU 温度", paths: ["gpu.0.temperature"], unit: .celsius),
            ]
        case .battery:
            return [
                ChartSpec(id: "batt", title: "电池电量", paths: ["battery.chargePercent"], unit: .percent),
                ChartSpec(id: "battpower", title: "电池功率", paths: ["battery.batteryPower"], unit: .watts),
            ]
        }
    }

    /// 一次历史请求把本分区所有曲线要的路径都取回来
    var historyPaths: [String] { charts.flatMap(\.paths) }

    // MARK: 实时卡片

    func live(from data: ProbeResult, spark: [Double]) -> SectionLive {
        switch self {
        case .cpu:     return Self.cpuLive(data, spark)
        case .memory:  return Self.memoryLive(data, spark)
        case .network: return Self.networkLive(data, spark)
        case .disk:    return Self.diskLive(data, spark)
        case .gpu:     return Self.gpuLive(data, spark)
        case .battery: return Self.batteryLive(data, spark)
        }
    }

    private static func cpuLive(_ d: ProbeResult, _ spark: [Double]) -> SectionLive {
        var caption = "\(d.device.cores) 核"
        if let freq = d.cpu.freqMHz, freq > 0 {
            caption += String(format: " · %.2f GHz", Double(freq) / 1000)
        }
        var rows = [LiveRow("用户", pct(d.cpu.userLoad)), LiveRow("系统", pct(d.cpu.systemLoad))]
        if let temp = d.cpu.temp, temp > 0 { rows.insert(LiveRow("温度", tempText(temp)), at: 0) }
        return SectionLive(headline: pct(d.cpu.usage), caption: caption, rows: rows, spark: spark)
    }

    private static func memoryLive(_ d: ProbeResult, _ spark: [Double]) -> SectionLive {
        let m = d.memory
        return SectionLive(
            headline: String(format: "%.1f / %.0f GB", m.usedGB, m.totalGB),
            caption: "压力 \(m.pressureLevel)",
            rows: [
                LiveRow("活跃", gb(m.activeGB)),
                LiveRow("联动", gb(m.wiredGB)),
                LiveRow("压缩", gb(m.compressedGB)),
                LiveRow("Swap", gb(m.swapUsedGB)),
            ],
            spark: spark)
    }

    private static func networkLive(_ d: ProbeResult, _ spark: [Double]) -> SectionLive {
        let n = d.network
        var caption = n.interface ?? "无活动接口"
        if let ip = n.localIP, !ip.isEmpty { caption += " · \(ip)" }
        if let rate = n.wifiRateMbps, rate > 0 { caption += String(format: " · %.0f Mbps", rate) }
        return SectionLive(
            headline: "↓ " + MetricFormat.bytes(n.rxBps) + "/s",
            caption: caption,
            rows: [
                LiveRow("上传", MetricFormat.bytes(n.txBps) + "/s"),
                LiveRow("累计下行", MetricFormat.bytes(Double(n.rxTotalBytes))),
                LiveRow("累计上行", MetricFormat.bytes(Double(n.txTotalBytes))),
            ],
            spark: spark)
    }

    private static func diskLive(_ d: ProbeResult, _ spark: [Double]) -> SectionLive {
        var rows = d.disk.volumes.prefix(3).map { volume in
            LiveRow(volume.name.isEmpty ? volume.path : volume.name,
                    String(format: "%.0f GB 可用", volume.freeGB))
        }
        if rows.isEmpty { rows = [LiveRow("卷", "—")] }
        return SectionLive(
            headline: "读 " + MetricFormat.bytes(d.disk.readBps) + "/s",
            caption: "写 " + MetricFormat.bytes(d.disk.writeBps) + "/s",
            rows: rows,
            spark: spark)
    }

    private static func gpuLive(_ d: ProbeResult, _ spark: [Double]) -> SectionLive {
        guard let gpu = d.gpu.first else {
            return SectionLive(headline: "—", caption: "没有 GPU 数据", rows: [], spark: spark)
        }
        var rows: [LiveRow] = []
        if let render = gpu.renderUtilization { rows.append(LiveRow("渲染", pct(render))) }
        if let tiler = gpu.tilerUtilization { rows.append(LiveRow("切片", pct(tiler))) }
        if let temp = gpu.temperature, temp > 0 { rows.append(LiveRow("温度", tempText(temp))) }
        if let clock = gpu.coreClockMHz, clock > 0 {
            rows.append(LiveRow("核心频率", String(format: "%.0f MHz", clock)))
        }
        var caption = gpu.model
        // AGC 会主动断电独显省电, 这时候 utilization 是 nil 而不是 0, 别显示成 0%
        if gpu.poweredOffByAGC == true { caption += " · 已断电省电" }
        return SectionLive(
            headline: gpu.utilization.map(pct) ?? "—",
            caption: caption,
            rows: rows,
            spark: spark)
    }

    private static func batteryLive(_ d: ProbeResult, _ spark: [Double]) -> SectionLive {
        let b = d.battery
        guard b.present else {
            return SectionLive(headline: "—", caption: "无电池 (台式机)", rows: [], spark: spark)
        }
        var caption = b.powerSource
        if let health = b.health { caption += " · 健康 \(health)%" }
        var rows: [LiveRow] = []
        if let power = b.batteryPower { rows.append(LiveRow("功率", String(format: "%.1f W", power))) }
        if let cycles = b.cycles { rows.append(LiveRow("循环", "\(cycles) 次")) }
        if let voltage = b.voltage { rows.append(LiveRow("电压", String(format: "%.2f V", voltage))) }
        if let temp = b.temperature, temp > 0 { rows.append(LiveRow("温度", tempText(temp))) }
        return SectionLive(headline: pct(b.chargePercent / 100), caption: caption, rows: rows, spark: spark)
    }

    // MARK: 小工具

    private static func pct(_ value: Double) -> String { String(format: "%.0f%%", value * 100) }
    private static func gb(_ value: Double) -> String { String(format: "%.1f GB", value) }
    private static func tempText(_ value: Double) -> String { String(format: "%.0f°C", value) }
}

struct LiveRow {
    let label: String
    let value: String
    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }
}

struct SectionLive {
    let headline: String
    let caption: String
    let rows: [LiveRow]
    let spark: [Double]
}
