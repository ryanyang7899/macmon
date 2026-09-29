//
//  DeviceDetailView.swift
//  一台设备的实时面板: 设备信息 + 各分区卡片 + 风扇控制。
//
//  只有这一层在轮询 (默认 5 秒)。列表和曲线都不跟着跳。
//

import SwiftUI
import MacmonAPI

struct DeviceDetailView: View {
    let deviceName: String

    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore

    private var snapshot: Snapshot? { monitor.snapshots[deviceName] }
    private var device: DeviceSummary? { monitor.devices.first { $0.name == deviceName } }

    var body: some View {
        List {
            if let snapshot {
                deviceSection(snapshot)
                liveSections(snapshot)
                FanControlCard(device: deviceName, data: snapshot.data)
            } else {
                Section {
                    HStack {
                        ProgressView()
                        Text("正在读取 \(deviceName) 的数据…")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let error = monitor.error {
                Section {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(deviceName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: HistoryTarget.self) { target in
            HistoryChartsView(deviceName: target.device, section: target.section)
        }
        .refreshable { await monitor.refreshSnapshot(device: deviceName) }
        .task(id: deviceName) { await pollSnapshot() }
    }

    // MARK: - 各块

    @ViewBuilder
    private func deviceSection(_ snapshot: Snapshot) -> some View {
        let info = snapshot.data.device
        Section("设备") {
            LabeledContent("型号", value: info.model)
            LabeledContent("芯片", value: info.chip)
            LabeledContent("系统", value: info.os)
            LabeledContent("运行时长", value: MetricFormat.uptime(info.uptimeSeconds))
            if let ip = info.localIP, !ip.isEmpty {
                LabeledContent("本机 IP", value: ip)
            }
            if let device, !device.ip.isEmpty, device.ip != info.localIP {
                LabeledContent("上报来源", value: device.ip)
            }
            LabeledContent("数据时间", value: Self.clock(snapshot.ts))
        }
    }

    @ViewBuilder
    private func liveSections(_ snapshot: Snapshot) -> some View {
        let history = monitor.liveHistory[deviceName] ?? []
        Section("实时") {
            ForEach(MetricSection.allCases) { section in
                // 台式机没有电池, 直接不显示这一块, 免得占一屏写"无电池"
                if section == .battery && !snapshot.data.battery.present { EmptyView() }
                else if section == .gpu && snapshot.data.gpu.isEmpty { EmptyView() }
                else {
                    MetricCardLink(section: section,
                                   deviceName: deviceName,
                                   live: section.live(from: snapshot.data,
                                                      spark: spark(for: section, history: history)))
                }
            }
        }
    }

    /// 卡片上的迷你趋势。冷启动时 liveHistory 是空的, 卡片就先不画线。
    private func spark(for section: MetricSection, history: [MonitorPoint]) -> [Double] {
        history.compactMap { point in
            switch section {
            case .cpu:     return point.cpuUsage
            case .memory:  return point.memUsed
            case .network: return point.rxBps
            case .disk:    return point.diskRead
            case .gpu:     return point.gpuUsage
            case .battery: return point.battery
            }
        }
    }

    private func pollSnapshot() async {
        while !Task.isCancelled {
            await monitor.refreshSnapshot(device: deviceName)
            // 间隔可以随时在设置里改, 每轮都重新读一次, 不用重启页面
            let interval = max(settings.refreshInterval, 1)
            do { try await Task.sleep(for: .seconds(interval)) } catch { return }
        }
    }

    private static func clock(_ ts: Int64) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: Double(ts)))
    }
}
