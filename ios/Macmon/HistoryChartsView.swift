//
//  HistoryChartsView.swift
//  历史曲线。服务端按点路径取值并抽稀到 3000 点, 这里直接画。
//

import SwiftUI
import Charts
import MacmonAPI

struct HistoryChartsView: View {
    let deviceName: String
    let section: MetricSection

    @EnvironmentObject private var monitor: MonitorStore
    @State private var hours = 6
    @State private var response: HistoryResponse?
    @State private var isLoading = false

    private static let ranges = [1, 6, 24]

    var body: some View {
        List {
            Section {
                Picker("时间范围", selection: $hours) {
                    ForEach(Self.ranges, id: \.self) { value in
                        Text(value == 24 ? "24 小时" : "\(value) 小时").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }

            if isLoading && response == nil {
                Section { ProgressView().frame(maxWidth: .infinity) }
            } else if let response, response.series.isEmpty {
                Section {
                    Text("这段时间没有数据。可能是设备离线, 或历史留存窗口已经把它们清掉了。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(section.charts) { spec in
                    Section(spec.title) {
                        SeriesChart(spec: spec, points: response?.series ?? [])
                            .frame(height: 170)
                            .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: hours) { await load() }
        .refreshable { await load(maxAge: 0) }
    }

    private func load(maxAge: TimeInterval? = nil) async {
        isLoading = true
        defer { isLoading = false }
        response = await monitor.history(device: deviceName,
                                         hours: hours,
                                         paths: section.historyPaths,
                                         maxAge: maxAge)
    }
}

private struct SeriesChart: View {
    let spec: ChartSpec
    let points: [HistoryPoint]

    var body: some View {
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                ForEach(spec.paths, id: \.self) { path in
                    if let value = point.value(path) {
                        LineMark(
                            x: .value("时间", Date(timeIntervalSince1970: Double(point.ts))),
                            y: .value(spec.title, value)
                        )
                        .foregroundStyle(by: .value("系列", spec.name(path)))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 1.6))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let raw = value.as(Double.self) {
                        Text(MetricFormat.axis(raw, spec.unit))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        // 单条曲线时图例只是噪音, 标题已经写明了画的是什么
        .chartLegend(spec.paths.count > 1 ? Visibility.visible : Visibility.hidden)
    }
}
