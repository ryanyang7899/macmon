//
//  Models.swift
//  Agent 上报的遥测快照 (ProbeResult) —— 平台中立。
//
//  这份定义同时被 macOS 端 (采集/上报/菜单栏) 和 iOS 端 (远程监看) 使用,
//  所以只能依赖 Foundation: 不能出现 IOKit / SMC / CoreWLAN。
//  采集逻辑在 MacmonCore, 这里只放"数据长什么样"。
//
//  每个类型都手写了 public init: 编译器合成的成员值初始化器是 internal,
//  MacmonCore 是另一个 target, 用不了。手写 init 也顺带成了防漂移的闸门 ——
//  加字段而忘了改 init, MacmonCore 的调用点会立刻编译失败, 不会静默丢数据。
//

import Foundation

/// 筛选 SMC 风扇 key: F 开头 (FNum, F0Ac, F0Mn, F0Mx ...)
public func isFanKey(_ key: String) -> Bool {
    key.hasPrefix("F") && key.count >= 2
}

public struct ProbeResult: Codable {
    public var device: DeviceInfo
    public var cpu: CPUResult
    public var memory: MemoryResult
    public var disk: DiskResult
    public var network: NetworkResult
    public var gpu: [GPUResult]
    public var battery: BatteryResult
    public var temps: [String: Double]
    public var fans: [String: Double]
    /// 风扇控制能力上报: 远端据此判断"被监控设备是否装了辅助组件"。
    /// 旧版本 macmon 不带这个字段, 解码后为 nil。
    public var fanControl: FanCapability?

    public init(device: DeviceInfo, cpu: CPUResult, memory: MemoryResult, disk: DiskResult,
                network: NetworkResult, gpu: [GPUResult], battery: BatteryResult,
                temps: [String: Double], fans: [String: Double], fanControl: FanCapability?) {
        self.device = device
        self.cpu = cpu
        self.memory = memory
        self.disk = disk
        self.network = network
        self.gpu = gpu
        self.battery = battery
        self.temps = temps
        self.fans = fans
        self.fanControl = fanControl
    }

    /// 本机是否具备远程风扇控制条件
    public struct FanCapability: Codable {
        /// 是否已安装 macmonhelper (root 组件)
        public var helper: Bool
        /// 组件协议版本, 与 App 期望不一致时提示更新
        public var version: String

        public init(helper: Bool, version: String) {
            self.helper = helper
            self.version = version
        }
    }

    public struct DeviceInfo: Codable {
        public var model: String
        public var chip: String
        public var os: String
        public var uptimeSeconds: Double
        public var cores: Int
        public var perfCores: Int?
        public var effCores: Int?
        /// 本机首选 IP (优先 Tailscale 100.x, 否则局域网 IP)。用于 server 识别设备来源,
        /// 因为 NAS 上 Tailscale 用户空间转发会把连接源 IP 改写成 127.0.0.1
        public var localIP: String?

        public init(model: String, chip: String, os: String, uptimeSeconds: Double, cores: Int,
                    perfCores: Int?, effCores: Int?, localIP: String?) {
            self.model = model
            self.chip = chip
            self.os = os
            self.uptimeSeconds = uptimeSeconds
            self.cores = cores
            self.perfCores = perfCores
            self.effCores = effCores
            self.localIP = localIP
        }
    }

    public struct CPUResult: Codable {
        public var usage: Double                 // 总占用 0~1
        public var usagePerCore: [Double]        // 每逻辑核占用 0~1
        public var eCoreUsage: Double?           // 效率核平均 (Apple Silicon, 近似)
        public var pCoreUsage: Double?           // 性能核平均 (Apple Silicon, 近似)
        public var systemLoad: Double
        public var userLoad: Double
        public var idleLoad: Double
        public var load: [Double]
        public var freqMHz: Int64?
        public var temp: Double?

        public init(usage: Double, usagePerCore: [Double], eCoreUsage: Double?, pCoreUsage: Double?,
                    systemLoad: Double, userLoad: Double, idleLoad: Double, load: [Double],
                    freqMHz: Int64?, temp: Double?) {
            self.usage = usage
            self.usagePerCore = usagePerCore
            self.eCoreUsage = eCoreUsage
            self.pCoreUsage = pCoreUsage
            self.systemLoad = systemLoad
            self.userLoad = userLoad
            self.idleLoad = idleLoad
            self.load = load
            self.freqMHz = freqMHz
            self.temp = temp
        }
    }

    public struct MemoryResult: Codable {
        public var totalGB: Double
        public var usedGB: Double
        public var freeGB: Double
        public var activeGB: Double
        public var inactiveGB: Double
        public var wiredGB: Double
        public var compressedGB: Double
        public var purgeableGB: Double
        public var speculativeGB: Double
        public var externalGB: Double
        public var appGB: Double
        public var cacheGB: Double
        public var swapTotalGB: Double
        public var swapUsedGB: Double
        public var swapFreeGB: Double
        public var swapins: UInt64
        public var swapouts: UInt64
        public var pressureLevel: String

        public init(totalGB: Double, usedGB: Double, freeGB: Double, activeGB: Double,
                    inactiveGB: Double, wiredGB: Double, compressedGB: Double, purgeableGB: Double,
                    speculativeGB: Double, externalGB: Double, appGB: Double, cacheGB: Double,
                    swapTotalGB: Double, swapUsedGB: Double, swapFreeGB: Double,
                    swapins: UInt64, swapouts: UInt64, pressureLevel: String) {
            self.totalGB = totalGB
            self.usedGB = usedGB
            self.freeGB = freeGB
            self.activeGB = activeGB
            self.inactiveGB = inactiveGB
            self.wiredGB = wiredGB
            self.compressedGB = compressedGB
            self.purgeableGB = purgeableGB
            self.speculativeGB = speculativeGB
            self.externalGB = externalGB
            self.appGB = appGB
            self.cacheGB = cacheGB
            self.swapTotalGB = swapTotalGB
            self.swapUsedGB = swapUsedGB
            self.swapFreeGB = swapFreeGB
            self.swapins = swapins
            self.swapouts = swapouts
            self.pressureLevel = pressureLevel
        }
    }

    public struct VolumeResult: Codable {
        public var path: String
        public var name: String
        public var totalGB: Double
        public var freeGB: Double

        public init(path: String, name: String, totalGB: Double, freeGB: Double) {
            self.path = path
            self.name = name
            self.totalGB = totalGB
            self.freeGB = freeGB
        }
    }

    public struct DiskResult: Codable {
        public var volumes: [VolumeResult]
        public var readBps: Double
        public var writeBps: Double

        public init(volumes: [VolumeResult], readBps: Double, writeBps: Double) {
            self.volumes = volumes
            self.readBps = readBps
            self.writeBps = writeBps
        }
    }

    public struct NetworkResult: Codable {
        public var interface: String?
        public var status: Bool
        public var rxBps: Double
        public var txBps: Double
        public var rxTotalBytes: UInt64
        public var txTotalBytes: UInt64
        public var localIP: String?
        public var wifiRateMbps: Double?

        public init(interface: String?, status: Bool, rxBps: Double, txBps: Double,
                    rxTotalBytes: UInt64, txTotalBytes: UInt64, localIP: String?,
                    wifiRateMbps: Double?) {
            self.interface = interface
            self.status = status
            self.rxBps = rxBps
            self.txBps = txBps
            self.rxTotalBytes = rxTotalBytes
            self.txTotalBytes = txTotalBytes
            self.localIP = localIP
            self.wifiRateMbps = wifiRateMbps
        }
    }

    public struct GPUResult: Codable {
        public var model: String
        public var ioClass: String
        public var utilization: Double?          // 0~1
        public var renderUtilization: Double?
        public var tilerUtilization: Double?
        public var temperature: Double?
        public var coreClockMHz: Double?
        public var memoryClockMHz: Double?
        public var poweredOffByAGC: Bool?

        public init(model: String, ioClass: String, utilization: Double?, renderUtilization: Double?,
                    tilerUtilization: Double?, temperature: Double?, coreClockMHz: Double?,
                    memoryClockMHz: Double?, poweredOffByAGC: Bool?) {
            self.model = model
            self.ioClass = ioClass
            self.utilization = utilization
            self.renderUtilization = renderUtilization
            self.tilerUtilization = tilerUtilization
            self.temperature = temperature
            self.coreClockMHz = coreClockMHz
            self.memoryClockMHz = memoryClockMHz
            self.poweredOffByAGC = poweredOffByAGC
        }
    }

    public struct BatteryResult: Codable {
        public var present: Bool
        public var powerSource: String
        public var isCharging: Bool
        public var chargePercent: Double
        public var timeToEmptyMinutes: Int?
        public var timeToFullMinutes: Int?
        public var cycles: Int?
        public var maxCapacity: Int?
        public var designedCapacity: Int?
        public var health: Int?
        public var voltage: Double?
        public var amperage: Int?
        public var temperature: Double?
        public var batteryPower: Double?
        public var adapterPower: Double?
        public var acAdapterWatts: Int?

        public init(present: Bool, powerSource: String, isCharging: Bool, chargePercent: Double,
                    timeToEmptyMinutes: Int?, timeToFullMinutes: Int?, cycles: Int?,
                    maxCapacity: Int?, designedCapacity: Int?, health: Int?, voltage: Double?,
                    amperage: Int?, temperature: Double?, batteryPower: Double?,
                    adapterPower: Double?, acAdapterWatts: Int?) {
            self.present = present
            self.powerSource = powerSource
            self.isCharging = isCharging
            self.chargePercent = chargePercent
            self.timeToEmptyMinutes = timeToEmptyMinutes
            self.timeToFullMinutes = timeToFullMinutes
            self.cycles = cycles
            self.maxCapacity = maxCapacity
            self.designedCapacity = designedCapacity
            self.health = health
            self.voltage = voltage
            self.amperage = amperage
            self.temperature = temperature
            self.batteryPower = batteryPower
            self.adapterPower = adapterPower
            self.acAdapterWatts = acAdapterWatts
        }
    }
}
