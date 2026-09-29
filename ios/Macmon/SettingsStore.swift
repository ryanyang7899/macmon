//
//  SettingsStore.swift
//  服务器地址 / 刷新间隔 (UserDefaults) + 看板密码 (Keychain)。
//

import Foundation
import MacmonAPI

@MainActor
final class SettingsStore: ObservableObject {
    private enum Key {
        static let serverURL = "macmon.serverURL"
        static let refreshInterval = "macmon.refreshInterval"
    }

    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: Key.serverURL) }
    }

    /// 实时刷新间隔 (秒)
    @Published var refreshInterval: Double {
        didSet { UserDefaults.standard.set(refreshInterval, forKey: Key.refreshInterval) }
    }

    @Published private(set) var password: String

    init() {
        let defaults = UserDefaults.standard
        serverURL = defaults.string(forKey: Key.serverURL) ?? ""
        let stored = defaults.double(forKey: Key.refreshInterval)
        refreshInterval = stored >= 1 ? stored : 5
        password = KeychainStore.read() ?? ""
    }

    func setPassword(_ new: String) {
        password = new
        KeychainStore.save(new)
    }

    var isConfigured: Bool { makeClient() != nil }

    /// 服务器地址没写协议时补 http:// —— 用户多半只会填 "100.66.1.3:8080"
    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("://") { return trimmed }
        return "http://" + trimmed
    }

    func makeClient() -> MacmonClient? {
        let normalized = Self.normalize(serverURL)
        guard !normalized.isEmpty, !password.isEmpty,
              let url = URL(string: normalized), url.host != nil else { return nil }
        return MacmonClient(baseURL: url, credential: password)
    }
}
