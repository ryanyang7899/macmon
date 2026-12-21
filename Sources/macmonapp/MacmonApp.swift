//
//  MacmonApp.swift
//  macmonapp 入口: 菜单栏常驻 + 按需打开的设置窗口
//
//  行为:
//  - 启动不打开设置窗口 (macOS 15+ suppressed; 更早系统由 accessory 策略隐藏)
//  - 默认不占 Dock (accessory); 打开设置窗口时出现 Dock 图标, 关闭即消失
//  - 关闭设置窗口后 App 仍在后台运行, 菜单栏图标常驻
//

import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 启动即为 accessory: 不占 Dock, 菜单栏图标照常显示
        NSApp.setActivationPolicy(.accessory)
        // SwiftUI Window 场景启动时会自动创建主窗口: 立即关掉,
        // 之后由菜单栏"设置…"按需打开 (openWindow 会重新显示)
        DispatchQueue.main.async {
            NSApp.windows
                .filter { $0.title == "macmon 监控" }
                .forEach { $0.orderOut(nil) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false   // 关闭设置窗口后继续后台运行 (采集推送不停)
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 退出前把本机风扇交还系统自动控制, 避免转速被锁死
        AppModel.shutdownFanControl()
    }
}

@main
struct MacmonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        // 菜单栏常驻入口 (window 样式: 渲染完整 SwiftUI 视图, 支持图表)
        MenuBarExtra {
            MenuBarView(model: model)
        } label: {
            // 菜单栏标题不能写成 Label(title, systemImage:) —— 在 macOS 26/27 上
            // MenuBarExtra 会把 Label 渲染成"只有图标"的模板图, 百分比文字整个丢掉
            // (菜单栏只剩一个图标)。拆成 HStack 后图标和文字都能显示,
            // monospacedDigit 让数字变化时宽度不抖。
            // 显示什么 (或关闭) 在设置页「状态栏常驻显示」里选。
            HStack(spacing: 4) {
                Image(systemName: model.statusSymbol)
                if !model.statusLabel.isEmpty {
                    Text(model.statusLabel).monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)

        // 设置窗口: 启动时由 AppDelegate 立即收起, 由菜单栏"设置…"按钮按需打开
        settingsWindow

        // 窗口模式: 监控内容显示为标准窗口, 可固定置顶 (仅由"窗口模式"按钮打开, 不随启动创建)
        monitorWindow
    }

    /// 设置窗口: 启动时由 AppDelegate 立即收起, 由菜单栏"设置…"按钮按需打开
    private var settingsWindow: some Scene {
        Window("macmon 监控", id: "main") {
            MainView(model: model)
        }
        .windowResizability(.contentMinSize)
    }

    /// 窗口模式: 把菜单栏弹窗的监控内容显示为标准桌面窗口, 可固定置顶
    private var monitorWindow: some Scene {
        Window("实时监控", id: "monitor") {
            MonitorWindowView(model: model)
        }
        .windowResizability(.contentMinSize)
    }
}
