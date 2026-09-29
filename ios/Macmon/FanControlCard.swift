//
//  FanControlCard.swift
//  远程风扇控制。
//
//  被监控设备在 NAT 后面, 手机连不上它, 所以走服务器中转:
//    POST /api/fan/command -> 入队, 设备自己来拉走执行
//    GET  /api/fan/state   -> 读回执行结果
//
//  转速本身不在这里取 —— 直接来自设备遥测 (ProbeResult.fans),
//  所以刷新频率和监控数据完全同步。
//

import SwiftUI
import MacmonAPI

struct FanControlCard: View {
    let device: String
    let data: ProbeResult

    @EnvironmentObject private var monitor: MonitorStore
    /// 风扇号 -> 用户拖动中的目标转速。没拖过的风扇走遥测里的当前值。
    @State private var drafts: [Int: Double] = [:]

    private var fans: [FanInfo] { data.fanSnapshots }

    var body: some View {
        Section("风扇控制") {
            if data.fanControl?.helper != true {
                Label("这台设备没装 macmonhelper, 无法远程调速",
                      systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if fans.isEmpty {
                Text("没有检测到风扇")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(fans) { fan in
                    FanRow(fan: fan,
                           draft: binding(for: fan),
                           isPending: monitor.isFanPending(device: device, fanID: fan.id),
                           onApply: { rpm in apply(fan: fan, rpm: rpm) },
                           onAuto: { apply(fan: fan, action: .auto) })
                }
            }

            if let error = monitor.fanErrors[device] {
                Label(error, systemImage: "xmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private func binding(for fan: FanInfo) -> Binding<Double> {
        Binding(
            get: { drafts[fan.id] ?? fan.rpm },
            set: { drafts[fan.id] = $0 }
        )
    }

    private func apply(fan: FanInfo, rpm: Int? = nil, action: FanAction = .speed) {
        let target = rpm ?? Int(drafts[fan.id] ?? fan.rpm)
        Task {
            await monitor.sendFanAndWait(device: device, fanID: fan.id, action: action, rpm: target)
            // 结果落定后交还给遥测值, 否则滑杆会一直停在用户拖到的位置,
            // 看起来像"设置生效了", 而实际转速可能被 clamp 过
            drafts[fan.id] = nil
        }
    }
}

private struct FanRow: View {
    let fan: FanInfo
    @Binding var draft: Double
    let isPending: Bool
    let onApply: (Int) -> Void
    let onAuto: () -> Void

    /// 设备没上报上下限时给个能拖起来的兜底范围, 免得滑杆锁死在 0...0
    private var low: Double { fan.minRPM > 0 ? fan.minRPM : 800 }
    private var high: Double { fan.maxRPM > low ? fan.maxRPM : low + 1000 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(fan.name).font(.subheadline.weight(.medium))
                if fan.forced {
                    Text("手动")
                        .font(.caption2)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                }
                Spacer()
                if isPending {
                    ProgressView().controlSize(.mini)
                }
                Text("\(Int(fan.rpm)) RPM")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Slider(value: $draft, in: low...high, step: 100)
                .disabled(isPending)

            HStack {
                Text("目标 \(Int(draft)) RPM")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Spacer()
                Button("自动") { onAuto() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isPending || !fan.forced)
                Button("应用") { onApply(Int(draft)) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(isPending)
            }
        }
        .padding(.vertical, 2)
    }
}
