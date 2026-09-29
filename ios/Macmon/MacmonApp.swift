//
//  MacmonApp.swift
//  macmon iOS 客户端: 远程监看 + 风扇控制。
//
//  数据全部来自 NAS 上的 macmon-server, App 不直接连被监控机器
//  (它们在 NAT 后面, 而且 iOS 也没法跑采集)。
//

import SwiftUI

@main
struct MacmonApp: App {
    @StateObject private var settings = SettingsStore()
    @StateObject private var monitor = MonitorStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(monitor)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var tab = Tab.devices

    private enum Tab { case devices, settings }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                DeviceListView()
            }
            .tabItem { Label("设备", systemImage: "cpu") }
            .tag(Tab.devices)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("设置", systemImage: "gearshape") }
            .tag(Tab.settings)
        }
        // 首次启动还没填服务器地址时直接落到设置页,
        // 否则用户看到的是一个空列表, 还得自己找设置在哪
        .onAppear {
            if !settings.isConfigured { tab = .settings }
        }
    }
}
