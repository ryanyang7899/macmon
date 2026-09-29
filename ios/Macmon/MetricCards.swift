//
//  MetricCards.swift
//  详情页的实时卡片: 主值 + 迷你趋势 + 几行明细, 点进去看历史曲线。
//

import SwiftUI

struct MetricCardLink: View {
    let section: MetricSection
    let deviceName: String
    let live: SectionLive

    var body: some View {
        NavigationLink(value: HistoryTarget(device: deviceName, section: section)) {
            MetricCard(section: section, live: live)
        }
    }
}

/// 历史曲线页的路由值
struct HistoryTarget: Hashable {
    let device: String
    let section: MetricSection
}

struct MetricCard: View {
    let section: MetricSection
    let live: SectionLive

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: section.symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(section.title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(live.headline)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Spacer(minLength: 0)
                if live.spark.count > 1 {
                    Sparkline(values: live.spark)
                        .frame(width: 90, height: 30)
                }
            }

            if !live.caption.isEmpty {
                Text(live.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if !live.rows.isEmpty {
                VStack(spacing: 3) {
                    ForEach(Array(live.rows.enumerated()), id: \.offset) { _, row in
                        HStack {
                            Text(row.label)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(row.value)
                                .monospacedDigit()
                        }
                        .font(.caption)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// 极简折线: 只画形状, 不带坐标轴 —— 卡片上空间不够, 细节留给历史页
struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let bounds = Self.bounds(values)
            let span = bounds.max - bounds.min
            let stepX = values.count > 1 ? geo.size.width / CGFloat(values.count - 1) : 0

            Path { path in
                for (index, value) in values.enumerated() {
                    // span 为 0 (一条直线) 时画在中线, 否则除零得到 NaN, Path 会整条消失
                    let ratio = span > 0 ? (value - bounds.min) / span : 0.5
                    let point = CGPoint(x: CGFloat(index) * stepX,
                                        y: geo.size.height * (1 - CGFloat(ratio)))
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            .stroke(Color.accentColor.opacity(0.85),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }

    static func bounds(_ values: [Double]) -> (min: Double, max: Double) {
        guard let first = values.first else { return (0, 0) }
        var low = first
        var high = first
        for value in values {
            low = Swift.min(low, value)
            high = Swift.max(high, value)
        }
        return (low, high)
    }
}
