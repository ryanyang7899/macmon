//
//  SettingsView.swift
//  服务器地址 + 看板密码 + 刷新间隔。
//

import SwiftUI
import MacmonAPI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var monitor: MonitorStore

    @State private var serverURL = ""
    @State private var password = ""
    @State private var interval = 5.0
    @State private var status: Status = .idle
    @State private var didLoad = false

    private enum Status: Equatable {
        case idle
        case testing
        case ok(String)
        case failed(String)
    }

    private static let intervals: [Double] = [1, 2, 3, 5, 10, 30]

    var body: some View {
        Form {
            Section("服务器") {
                TextField("100.66.1.3:8080", text: $serverURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                SecureField("看板密码", text: $password)
            }

            Section("刷新") {
                Picker("实时刷新间隔", selection: $interval) {
                    ForEach(Self.intervals, id: \.self) { value in
                        Text(value < 1 ? "\(Int(value * 10) / 10) 秒" : "\(Int(value)) 秒").tag(value)
                    }
                }
            }

            Section {
                Button {
                    Task { await test() }
                } label: {
                    HStack {
                        Text("测试连接")
                        if status == .testing { Spacer(); ProgressView() }
                    }
                }
                .disabled(serverURL.isEmpty || password.isEmpty || status == .testing)

                Button("保存") { save() }
                    .disabled(serverURL.isEmpty || password.isEmpty)
            } footer: {
                switch status {
                case .idle:
                    Text("地址不写 http:// 也行, 会自动补上。")
                case .testing:
                    Text("正在连接…")
                case .ok(let message):
                    Text(message).foregroundStyle(.green)
                case .failed(let message):
                    Text(message).foregroundStyle(.red)
                }
            }

            Section {
                LabeledContent("密码存放位置", value: "Keychain")
            } footer: {
                Text("看板密码在服务器上是全权限 (能读所有历史、能删设备), 所以存在 Keychain 而不是设置里。"
                     + "服务器是明文 HTTP, 建议只在局域网或 Tailscale 内使用。")
            }
        }
        .navigationTitle("设置")
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !didLoad else { return }
        didLoad = true
        serverURL = settings.serverURL
        password = settings.password
        interval = settings.refreshInterval
    }

    private func save() {
        settings.serverURL = SettingsStore.normalize(serverURL)
        settings.setPassword(password)
        settings.refreshInterval = interval
        monitor.attach(settings)
        status = .ok("已保存")
    }

    /// 用输入框里的值直接建一个客户端试一次, 不落盘 ——
    /// 免得测通了但保存的是另一份配置
    private func test() async {
        status = .testing
        let normalized = SettingsStore.normalize(serverURL)
        guard let url = URL(string: normalized), url.host != nil else {
            status = .failed("服务器地址不合法")
            return
        }
        let client = MacmonClient(baseURL: url, credential: password)
        do {
            let devices = try await client.devices()
            let names = devices.map(\.name).joined(separator: "、")
            status = .ok(devices.isEmpty ? "连上了, 但服务器上还没有设备"
                                         : "连上了, \(devices.count) 台设备: \(names)")
        } catch {
            status = .failed(error.localizedDescription)
        }
    }
}
