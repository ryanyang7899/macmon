//
//  MonitorStore.swift
//  所有服务器交互的唯一入口。视图只读它的 @Published, 不自己发请求。
//

import Foundation
import MacmonAPI

/// 从快照里抽出画图要用的字段。
///
/// macOS 端 AppModel 里有个同名的结构, 但字段集不一样 (那边不需要磁盘 IO),
/// 而且是菜单栏图表的内部实现, 没必要为了共享把两边拧成同一个形状。
struct MonitorPoint: Identifiable {
    var id: Int64 { ts }
    let ts: Int64
    let cpuUsage: Double
    let cpuTemp: Double?
    let memUsed: Double
    let memTotal: Double
    let rxBps: Double
    let txBps: Double
    let diskRead: Double
    let diskWrite: Double
    let gpuUsage: Double?
    let gpuTemp: Double?
    let battery: Double?
}

@MainActor
final class MonitorStore: ObservableObject {
    @Published private(set) var devices: [DeviceSummary] = []
    @Published private(set) var snapshots: [String: Snapshot] = [:]
    /// 本次打开 App 以来收到的采样, 用来画卡片上的迷你趋势。
    /// 冷启动是空的, 拉几次就有了 —— 不为了它去请求历史接口。
    @Published private(set) var liveHistory: [String: [MonitorPoint]] = [:]
    @Published var error: String?

    @Published private(set) var isLoadingDevices = false
    @Published private(set) var loadingSnapshots: Set<String> = []

    /// "设备名|风扇号" -> 已下发但还没等到回执
    @Published private(set) var fanPending: Set<String> = []
    /// 设备名 -> 最近一次失败原因 (成功则清空)
    @Published private(set) var fanErrors: [String: String] = [:]

    /// 弱引用: SettingsStore 由 App 持有, 生命周期更长, 这里不需要持有它。
    /// 每次取 client 都现算, 这样改了地址或密码立刻生效, 不用额外的失效通知。
    private weak var settings: SettingsStore?

    /// "设备名|小时数" -> 缓存。历史曲线不跟着实时刷新一起拉, 太重。
    private var historyCache: [String: (at: Date, response: HistoryResponse)] = [:]
    private var fanCommandID: [String: String] = [:]

    private let liveHistoryLimit = 180
    private let historyCacheTTL: TimeInterval = 60

    func attach(_ settings: SettingsStore) {
        self.settings = settings
    }

    private var client: MacmonClient? { settings?.makeClient() }

    var isConfigured: Bool { client != nil }

    func clearError() { error = nil }

    // MARK: - 设备列表

    func refreshDevices() async {
        guard let client else {
            error = "还没配置服务器地址或看板密码"
            return
        }
        isLoadingDevices = true
        defer { isLoadingDevices = false }
        do {
            devices = try await client.devices().sorted { $0.name < $1.name }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: - 最新快照

    func refreshSnapshot(device: String) async {
        guard let client else { return }
        loadingSnapshots.insert(device)
        defer { loadingSnapshots.remove(device) }
        do {
            let snapshot = try await client.latest(device: device)
            snapshots[device] = snapshot
            appendLive(device: device, snapshot: snapshot)
            error = nil
        } catch MacmonError.notFound {
            // 设备刚注册、还没推过数据。这是正常状态, 不该弹错误。
            snapshots[device] = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func appendLive(device: String, snapshot: Snapshot) {
        let d = snapshot.data
        let point = MonitorPoint(
            ts: snapshot.ts,
            cpuUsage: d.cpu.usage,
            cpuTemp: d.cpu.temp,
            memUsed: d.memory.usedGB,
            memTotal: d.memory.totalGB,
            rxBps: d.network.rxBps,
            txBps: d.network.txBps,
            diskRead: d.disk.readBps,
            diskWrite: d.disk.writeBps,
            gpuUsage: d.gpu.first?.utilization,
            gpuTemp: d.gpu.first?.temperature,
            battery: d.battery.present ? d.battery.chargePercent : nil
        )
        var list = liveHistory[device] ?? []
        // 服务器上这条还没被新数据顶掉时, 轮询会反复拿到同一条, 别重复入列
        guard list.last?.ts != point.ts else { return }
        list.append(point)
        if list.count > liveHistoryLimit {
            list.removeFirst(list.count - liveHistoryLimit)
        }
        liveHistory[device] = list
    }

    // MARK: - 历史曲线

    func history(device: String, hours: Int, paths: [String],
                 maxAge: TimeInterval? = nil) async -> HistoryResponse? {
        guard let client else { return nil }
        let key = "\(device)|\(hours)"
        let ttl = maxAge ?? historyCacheTTL
        if let cached = historyCache[key], Date().timeIntervalSince(cached.at) < ttl {
            return cached.response
        }
        do {
            let response = try await client.history(device: device, hours: hours, paths: paths)
            historyCache[key] = (Date(), response)
            return response
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    // MARK: - 风扇控制

    /// 下发指令并等回执。返回后 UI 可以立刻收起 spinner。
    ///
    /// 命令是"至多一次"的: 服务器在设备 GET 时就出队, 设备没执行成功也不会重发。
    /// 所以超时只能如实报"没回报", 不能悄悄重试 —— 重试等于往 SMC 里再写一次。
    func sendFanAndWait(device: String, fanID: Int, action: FanAction, rpm: Int = 0) async {
        guard let client else {
            fanErrors[device] = "还没配置服务器地址或看板密码"
            return
        }
        let key = Self.fanKey(device, fanID)
        let commandID: String
        do {
            commandID = try await client.sendFanCommand(device: device, fanID: fanID,
                                                        action: action, rpm: rpm)
        } catch {
            fanErrors[device] = error.localizedDescription
            return
        }

        fanPending.insert(key)
        fanErrors[device] = nil
        let deadline = Date().addingTimeInterval(10)
        while !Task.isCancelled && Date() < deadline {
            // sleep 抛错 = 任务被取消, 直接退出, 不要落进下面的超时分支
            do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
            do {
                guard let state = try await client.fanState(device: device),
                      state.command_id == commandID else { continue }
                fanPending.remove(key)
                fanErrors[device] = state.ok == true ? nil : (state.error ?? "设备执行失败")
                return
            } catch {
                continue  // 单次查询失败不算数, 等下一次轮询
            }
        }
        fanPending.remove(key)
        fanErrors[device] = "设备没有回报结果, 可能不在线"
    }

    func isFanPending(device: String, fanID: Int) -> Bool {
        fanPending.contains(Self.fanKey(device, fanID))
    }

    private static func fanKey(_ device: String, _ fanID: Int) -> String {
        "\(device)|\(fanID)"
    }
}
