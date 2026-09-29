//
//  DeviceListView.swift
//  服务器上的设备一览。只看在线状态, 不拉快照 —— 快照进详情页再取。
//

import SwiftUI
import MacmonAPI

struct DeviceListView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore

    var body: some View {
        List {
            if !monitor.isConfigured {
                ContentUnavailableView {
                    Label("还没配置服务器", systemImage: "gearshape")
                } description: {
                    Text("到「设置」里填上服务器地址和看板密码。")
                }
            } else if monitor.devices.isEmpty && !monitor.isLoadingDevices {
                ContentUnavailableView {
                    Label("服务器上还没有设备", systemImage: "cpu")
                } description: {
                    Text("在 Mac 上运行 macmon App 并填入服务器地址, 它就会出现在这里。")
                }
            } else {
                ForEach(monitor.devices) { device in
                    NavigationLink(value: device.name) {
                        DeviceRow(device: device)
                    }
                }
            }
        }
        .navigationTitle("设备")
        .navigationDestination(for: String.self) { name in
            DeviceDetailView(deviceName: name)
        }
        .refreshable { await monitor.refreshDevices() }
        // 改了服务器地址或密码就重来: id 变了, task 会取消旧的轮询重新起一个
        .task(id: settings.serverURL + "\u{1}" + settings.password) {
            monitor.attach(settings)
            await pollDevices()
        }
    }

    /// 列表不需要太实时, 30 秒够用 —— 详情页才是 5 秒一跳
    private func pollDevices() async {
        while !Task.isCancelled {
            await monitor.refreshDevices()
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
        }
    }
}

private struct DeviceRow: View {
    let device: DeviceSummary

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(device.suspended ? Color.orange
                                       : (device.isOnline() ? Color.green : Color.secondary.opacity(0.4)))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.body.weight(.medium))
                Text(device.ip.isEmpty ? "—" : device.ip)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if device.suspended {
                    Text("已停用").font(.caption).foregroundStyle(.orange)
                } else {
                    Text(device.isOnline() ? "在线" : "离线")
                        .font(.caption)
                        .foregroundStyle(device.isOnline() ? .green : .secondary)
                }
                Text(Self.ago(device.last_seen))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }

    private static func ago(_ ts: Int64) -> String {
        guard ts > 0 else { return "从未上报" }
        let seconds = Int(Date().timeIntervalSince1970) - Int(ts)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(seconds / 60) 分钟前" }
        if seconds < 86400 { return "\(seconds / 3600) 小时前" }
        return "\(seconds / 86400) 天前"
    }
}
