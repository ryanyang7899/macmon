// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "macmon",
    // iOS 是为了 ios/ 下的客户端: 它只依赖 MacmonAPI (纯 Foundation),
    // 其余 target 链了 IOKit/CoreWLAN/SMC, iOS 编不了, 但 SwiftPM 只编被依赖到的 target,
    // 所以声明 .iOS 不会影响 macOS 侧的构建。
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [
        // 给 ios/Macmon.xcodeproj 用。必须显式声明 product, Xcode 才能在包依赖里看到它。
        .library(name: "MacmonAPI", targets: ["MacmonAPI"]),
    ],
    targets: [
        // 平台中立的共享层: 遥测数据模型 + 服务器 HTTP 客户端。
        // 只能依赖 Foundation —— macOS 采集代码在 MacmonCore, iOS 用不到。
        .target(
            name: "MacmonAPI",
            path: "Sources/MacmonAPI"
        ),
        // 核心采集/推送库: CLI 与 GUI App 共用
        .target(
            name: "MacmonCore",
            dependencies: ["MacmonAPI"],
            path: "Sources/MacmonCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("CoreWLAN"),
            ]
        ),
        // CLI 工具 (后台 Agent / 单次探针)
        .executableTarget(
            name: "macmon",
            dependencies: ["MacmonCore"],
            path: "Sources/macmon",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("CoreWLAN"),
            ]
        ),
        // root 特权 helper: 以 LaunchDaemon 常驻, 通过 XPC 提供风扇控制
        .executableTarget(
            name: "macmonhelper",
            dependencies: ["MacmonCore"],
            path: "Sources/macmonhelper",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("Security"),
            ]
        ),
        // macOS 菜单栏 App
        .executableTarget(
            name: "macmonapp",
            dependencies: ["MacmonCore"],
            path: "Sources/macmonapp",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("CoreWLAN"),
            ]
        ),
    ]
)
