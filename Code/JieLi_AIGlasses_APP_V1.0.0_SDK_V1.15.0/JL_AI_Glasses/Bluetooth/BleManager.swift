//
//  BleManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import CoreBluetooth
import RxRelay
import RxSwift
import JLLogHelper
import JL_BLEKit
import JL_AdvParse

/// 连接状态变更事件
typealias ConnectionStateEvent = (uuid: String, status: JL_EntityM_Status)

class BleManager: NSObject {

    lazy var centerManager: CBCentralManager = {
        let manager = CBCentralManager(delegate: self, queue: nil)
        return manager
    }()

    var currentPeripheral: CBPeripheral?

    /// 已连接设备节点（UUID -> BleDeviceNode）
    private var deviceNodes: [String: BleDeviceNode] = [:]

    /// 已连接设备列表
    var connectedDevices: [JL_EntityM] {
        return deviceNodes.values.map { $0.entity }
    }

    /// 扫描发现的设备
    var discoverDevices: [JL_EntityM] = []

    /// 设备连接限制开关：true=单设备模式(默认), false=多设备模式
    var isSingleDeviceMode: Bool = true

    /// 最大同时连接数（根据模式动态调整）
    var maxConnections: Int {
        return isSingleDeviceMode ? 1 : 5
    }

    /// 当前活跃设备 UUID
    var activeDeviceUUID: String?

    static let shared = BleManager()

    /// 扫描到设备回调
    var onDevicesUpdated: (([JL_EntityM]) -> Void)?

    // MARK: - RxSwift 连接状态监听

    private let connectionStateSubject = PublishSubject<ConnectionStateEvent>()

    /// RxSwift 连接状态 Observable
    var connectionStateObservable: Observable<ConnectionStateEvent> {
        return connectionStateSubject.asObservable()
    }

    private let activeDeviceSubject = PublishSubject<String>()

    /// RxSwift 活跃设备变更 Observable
    var activeDeviceObservable: Observable<String> {
        return activeDeviceSubject.asObservable()
    }

    /// 设备信息准备就绪 Subject
    private let deviceInfoReadySubject = PublishSubject<String>()

    /// RxSwift 设备信息准备就绪 Observable
    var deviceInfoReadyObservable: Observable<String> {
        return deviceInfoReadySubject.asObservable()
    }

    /// 当前活跃设备的 AI 对话实例（无活跃设备或未就绪时为 nil）
    private let activeChatRelay = BehaviorRelay<ChatManager?>(value: nil)

    var currentChatManager: ChatManager? {
        return activeChatRelay.value
    }

    /// RxSwift 活跃设备 AI 对话实例变更 Observable
    var currentChatManagerObservable: Observable<ChatManager?> {
        return activeChatRelay.asObservable()
    }

    /// 通知连接状态变更
    private func notifyConnectionState(uuid: String, status: JL_EntityM_Status) {
        JLLogManager.logLevel(.DEBUG, content: "通知连接状态变更: UUID=\(uuid), status=\(status), 当前设备节点数: \(deviceNodes.count)")
        deviceNodes[uuid]?.connectionState = status
        // 连接出结果后手动意图结束，自动回连恢复可用。
        // 链接层的瞬时失败（connectFail/pairTimeout/disconnectOk）不结束手动会话，
        // 继续走重试/系统回连，避免用户点击后立刻看到「连接失败」。
        switch status {
        case .paired, .pairFail:
            if manualConnectUUID == uuid {
                manualConnectUUID = nil
                stopManualConnectWatchdog()
            }
        default:
            break
        }
        connectionStateSubject.onNext((uuid: uuid, status: status))
    }

    /// 连接选项：启用跨传输桥接（CTKD），允许 BR/EDR 与 BLE 链路共享密钥，
    /// 设备走经典蓝牙音频通道时可复用 BLE 配对结果，无需二次配对
    private let connectOptions: [String: Any] = [
        CBConnectPeripheralOptionEnableTransportBridgingKey: true
    ]

    // MARK: - 兼容 API（单设备模式）

    /// 当前活跃设备（单设备模式）
    var currentDevice: JL_EntityM? {
        guard let uuid = activeDeviceUUID else { return nil }
        return deviceNodes[uuid]?.entity
    }

    /// AssistManager（当前活跃设备的，兼容旧 API）
    var assistManager: JL_Assist? {
        guard let uuid = activeDeviceUUID else { return nil }
        return deviceNodes[uuid]?.assistManager
    }

    /// 设备模型（当前活跃设备）
    var deviceModel: JLModel_Device? {
        guard let uuid = activeDeviceUUID else { return nil }
        return deviceNodes[uuid]?.deviceModel
    }

    /// 设备电量（当前活跃设备，0-9）
    var deviceBattery: UInt {
        guard let uuid = activeDeviceUUID else { return 0 }
        return deviceNodes[uuid]?.battery ?? 0
    }

    // MARK: - 多设备 API

    /// 获取所有已连接设备的 UUID
    func connectedDeviceUUIDs() -> [String] {
        return Array(deviceNodes.keys)
    }

    /// 获取指定设备的节点
    func node(for uuid: String) -> BleDeviceNode? {
        return deviceNodes[uuid]
    }

    /// 获取指定设备的 AssistManager
    func assistManager(for uuid: String) -> JL_Assist? {
        return deviceNodes[uuid]?.assistManager
    }

    /// 获取指定设备的电量
    func battery(for uuid: String) -> UInt? {
        return deviceNodes[uuid]?.battery
    }

    /// 获取指定设备的设备信息
    func deviceInfo(for uuid: String) -> JLModel_Device? {
        return deviceNodes[uuid]?.deviceModel
    }

    /// 设置当前活跃设备
    func setActiveDevice(_ uuid: String) {
        guard let node = deviceNodes[uuid] else {
            JLLogManager.logLevel(.ERROR, content: "[BleManager] 设置活跃设备失败: 设备未连接 \(uuid)")
            return
        }
        let name = node.entity.mPeripheral?.name ?? node.entity.mItem
        let oldUUID = activeDeviceUUID
        let oldName = oldUUID.flatMap { deviceNodes[$0]?.entity.mPeripheral?.name ?? deviceNodes[$0]?.entity.mItem } ?? "nil"
        activeDeviceUUID = uuid
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 设置活跃设备: \(oldName) -> \(name)")
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 设备节点状态: 名称=\(name), mPeripheral=\(node.entity.mPeripheral != nil ? "有" : "无"), isReady=\(node.isReady), battery=\(node.battery)")
        activeDeviceSubject.onNext(uuid)
        activeChatRelay.accept(node.chatManager)
    }

    /// 获取所有设备电量
    func getAllBatteries() -> [(uuid: String, battery: UInt)] {
        return deviceNodes.compactMap { uuid, node in
            guard node.isReady else { return nil }
            return (uuid: uuid, battery: node.battery)
        }
    }

    // MARK: - 自动连接状态

    /// 自动连接是否正在执行
    private(set) var isAutoConnecting = false

    /// 单设备模式下是否已成功连接（用于控制按顺序回连）
    private var hasAutoConnectedSuccessfully = false

    /// 自动连接超时计时器
    private var autoConnectTimer: Timer?

    /// 主动断开中的设备 UUID（主动断开不触发自动回连）
    private var intentionalDisconnectUUIDs: Set<String> = []

    /// 本轮自动连接中已失败的设备 UUID（避免扫描回调对同一设备反复发起连接）
    private var autoConnectFailedUUIDs: Set<String> = []

    /// 自动回连重试计时器
    private var reconnectTimer: Timer?

    /// 自动回连已重试次数
    private var reconnectAttempt = 0

    /// 自动回连退避时间（秒），长度即最大重试次数
    /// 蓝牙开关刚恢复时设备可能仍处于旧链路释放中，短间隔重试会连续失败，需覆盖更长时间
    private let reconnectDelays: [TimeInterval] = [2.0, 4.0, 8.0, 15.0, 30.0, 30.0]

    /// 自动连接流程代号：stopAutoConnect 之后丢弃仍在异步执行的回调
    private var autoConnectGeneration = 0

    /// 历史设备名称集合（用于名称匹配，iOS UUID 跨会话不稳定）
    private var historyDeviceUUIDs: Set<String> = []

    /// 历史设备列表（按最后连接时间排序，用于单设备模式顺序回连）
    private var historyDevicesOrdered: [JL_EntityM] = []

    /// 系统已回连、等待协议接管的设备 UUID
    private var systemReconnectPendingUUIDs: Set<String> = []

    /// 系统回连事件已排队、等待延迟接管协议通道的设备 UUID
    private var pendingPeerConnectUUIDs: Set<String> = []

    /// 系统回连事件到协议接管的延迟（秒）
    ///
    /// `.peerConnected` 回调到达时系统层链路尚未稳定，立即 connect/discoverServices
    /// 容易失败，固定延迟一小段时间再接管。
    private let peerConnectHandlingDelay: TimeInterval = 0.5

    /// 用户手动连接意图：从点击「连接」到出结果期间，自动回连让位
    private var manualConnectUUID: String?

    /// 是否处于手动连接会话中（UI 据此保持「连接中」，不因瞬时失败提前报错）
    var isManualConnecting: Bool {
        return manualConnectUUID != nil
    }

    /// 手动连接会话看门狗
    private var manualConnectWatchdog: Timer?

    /// 手动连接最长等待时间（秒）
    ///
    /// 蓝牙开关重开后 iOS 恢复旧链路可能需要 1 分钟以上，
    /// 这段时间内保持「连接中」，由重试/系统回连接管，避免用户看到失败。
    private let manualConnectTimeout: TimeInterval = 120.0

    /// 蓝牙刚上电后链路稳定所需时间（秒）
    private let connectSettleDelay: TimeInterval = 0.5

    /// 最近一次蓝牙上电时间（systemUptime）
    private var bluetoothPoweredOnAt: TimeInterval = 0

    /// 上电稳定期内延后执行的连接任务（按设备 UUID）
    private var pendingConnectWorkItems: [String: DispatchWorkItem] = [:]

    /// 系统回连轮询：蓝牙重开后 iOS 可能仍在恢复旧链路，此期间 App 主动 connect 会连续失败，
    /// 需要轮询系统已连接设备，等系统把链路恢复后立即接管
    private var systemReconnectPollTimer: Timer?

    /// 系统回连轮询次数
    private var systemReconnectPollCount = 0

    /// 系统回连轮询间隔（秒）
    private let systemReconnectPollInterval: TimeInterval = 5.0

    /// 系统回连轮询最大次数（5s × 24 = 2 分钟）
    private let systemReconnectPollMaxCount = 24

    /// 已解除配对、需要抑制系统回连的设备 UUID
    ///
    /// 设备被系统层持有（用户尚未在系统设置里忽略）时，系统回连逻辑会依据数据库历史
    /// 把它重新拉回并再次写库，表现为「解除配对后页面没刷新」。
    /// 解除配对时先登记到此处，堵住「断开 → 删库」之间的竞态窗口。
    ///
    /// 仅内存态：App 重启即失效（重启后由提示引导用户去系统设置忽略设备）。
    private var unpairedSuppressedUUIDs: Set<String> = []

    /// 配对看门狗超时时间（秒）
    private let pairingWatchdogInterval: TimeInterval = 15.0
    /// 配对看门狗：连接/认证迟迟没有结果时兜底置为失败，避免 UI 永久停留在「配对中」
    private var pairingWatchdog: Timer?
    /// 看门狗监听的设备 UUID
    private var pairingWatchdogUUID: String?
    /// 自动连接完成回调
    var onAutoConnectCompleted: (() -> Void)?

    /// 蓝牙权限被拒绝回调
    var onBluetoothPermissionDenied: (() -> Void)?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(currentUserDidChange),
            name: DeviceDatabaseManager.currentUserDidChange,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        handleSystemConnectedPeripherals(source: "App 回到前台")
        // 控制中心关闭蓝牙不会让 CBCentralManager 变成 poweredOff，
        // 只靠 poweredOn 回调无法覆盖这种场景；回到前台时补一次主动回连。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.attemptReconnectFromForeground()
        }
    }

    @objc private func currentUserDidChange(_ notification: Notification) {
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 当前用户变更，清理回连缓存")
        stopAutoConnect()
        resetReconnectState()
        historyDeviceUUIDs.removeAll()
        historyDevicesOrdered.removeAll()
        systemReconnectPendingUUIDs.removeAll()
        pendingPeerConnectUUIDs.removeAll()
        intentionalDisconnectUUIDs.removeAll()
        autoConnectFailedUUIDs.removeAll()
        manualConnectUUID = nil
        stopManualConnectWatchdog()
        cancelPendingConnectWorkItems()
        stopSystemReconnectPolling()
        hasAutoConnectedSuccessfully = false
    }

    // MARK: - 手动连接意图

    /// 用户点击「连接」时调用：立即中止自动回连，避免自动连接继续争抢设备
    ///
    /// 只中断「后续」的自动连接流程；已经发起的那次 BLE 连接不取消，
    /// 由 issueConnect 的上电稳定延迟保证其成功率，取消反而会引入回调竞态。
    /// - Returns: `true` 表示设备已就绪，无需再发起连接
    @discardableResult
    func beginManualConnect(uuid: String) -> Bool {
        manualConnectUUID = uuid
        cancelReconnectTimer()
        stopAutoConnect()
        autoConnectFailedUUIDs.removeAll()
        intentionalDisconnectUUIDs.remove(uuid)
        startManualConnectWatchdog(uuid: uuid)
        // 蓝牙开关重开后系统恢复旧链路需要时间，保持扫描并轮询系统连接状态
        stopSystemReconnectPolling()
        startSystemReconnectPolling()
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 手动连接开始: \(uuid)，已中止自动回连")

        guard let node = deviceNodes[uuid],
              node.connectionState == .paired || node.isReady else {
            return false
        }
        setActiveDevice(uuid)
        notifyConnectionState(uuid: uuid, status: .paired)
        return true
    }

    /// 结束手动连接意图（页面超时等未产生连接状态事件的场景）
    func endManualConnect(uuid: String? = nil) {
        guard let current = manualConnectUUID else { return }
        if let uuid = uuid, uuid != current { return }
        manualConnectUUID = nil
        stopManualConnectWatchdog()
    }

    /// 手动连接看门狗：超时后结束会话并通知 UI
    private func startManualConnectWatchdog(uuid: String) {
        stopManualConnectWatchdog()
        let timer = Timer(timeInterval: manualConnectTimeout, repeats: false) { [weak self] _ in
            guard let self = self, self.manualConnectUUID == uuid else { return }
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 手动连接超时: \(uuid)")
            self.manualConnectUUID = nil
            self.manualConnectWatchdog = nil
            self.notifyConnectionState(uuid: uuid, status: .pairTimeout)
        }
        manualConnectWatchdog = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopManualConnectWatchdog() {
        manualConnectWatchdog?.invalidate()
        manualConnectWatchdog = nil
    }

    // MARK: - 自动连接

    /// 启动自动连接流程
    /// 1. 检查蓝牙权限 2. 并行启动扫描+检索系统已连接设备 3. 匹配历史设备并连接 4. RSSI排序选活跃设备
    func startAutoConnect() {
        guard !isAutoConnecting else { return }

        // 未登录时不自动连接设备（双重校验：Token + 用户 ID）
        guard TokenManager.shared.isLoggedIn,
              let userId = DeviceDatabaseManager.shared.currentUserId,
              userId != 0 else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 用户未登录，跳过自动连接 (isLoggedIn=\(TokenManager.shared.isLoggedIn), userId=\(DeviceDatabaseManager.shared.currentUserId.map(String.init) ?? "nil"))")
            return
        }

        isAutoConnecting = true
        autoConnectGeneration += 1
        let generation = autoConnectGeneration
        autoConnectFailedUUIDs.removeAll()

        let auth = checkBluetoothAuthorization()
        switch auth {
        case .allowedAlways:
            break
        case .denied, .restricted:
            JLLogManager.logLevel(.ERROR, content: "蓝牙权限被拒绝")
            onBluetoothPermissionDenied?()
            isAutoConnecting = false
            return
        case .notDetermined:
            JLLogManager.logLevel(.DEBUG, content: "蓝牙权限未确定，等待用户授权")
        @unknown default:
            break
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let historyDevices = DeviceDatabaseManager.shared.queryAll()
            let uuids = Set(historyDevices.map { $0.mUUID })
            DispatchQueue.main.async {
                // 手动连接 / 蓝牙不可用会调用 stopAutoConnect，此时旧任务必须作废，
                // 否则它仍会重新开扫描并把回连扫描打断。
                guard self.isAutoConnecting, self.autoConnectGeneration == generation else {
                    JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动连接任务已失效，丢弃")
                    return
                }
                guard DeviceDatabaseManager.shared.currentUserId == userId else {
                    JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动连接期间用户已变更，丢弃旧用户历史设备")
                    return
                }
                self.historyDeviceUUIDs = uuids
                self.historyDevicesOrdered = historyDevices
                self.hasAutoConnectedSuccessfully = false
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动连接: 历史设备 \(uuids.count) 台, 单设备模式=\(self.isSingleDeviceMode)")
                if self.isSingleDeviceMode && !historyDevices.isEmpty {
                    let deviceNames = historyDevices.map { $0.mItem }.joined(separator: ", ")
                    JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动连接顺序: [\(deviceNames)]")
                }
                if uuids.isEmpty {
                    self.scheduleAutoConnectTimeout(delay: 6.0)
                } else {
                    self.scheduleAutoConnectTimeout(delay: 10.0)
                    // 等待 BLE 上电后再扫描（若已上电则直接扫描）
                    if self.centerManager.state == .poweredOn {
                        self.scan()
                    }
                }
            }
        }
    }

    func checkBluetoothAuthorization() -> CBManagerAuthorization {
        // TODO(iOS27): 可考虑移除 iOS 15 以下兼容分支
        if #available(iOS 13.1, *) {
            return CBCentralManager.authorization
        }
        return .allowedAlways
    }

    func stopAutoConnect() {
        autoConnectGeneration += 1
        isAutoConnecting = false
        hasAutoConnectedSuccessfully = false
        autoConnectTimer?.invalidate()
        autoConnectTimer = nil
        stopScan()
    }

    // MARK: - 设备类型过滤

    /// 判断广播数据是否来自 AI 眼镜设备
    /// 通过 JL_AdvParse framework 解析 ManufacturerData，校验设备类型为 AI 眼镜
    private func isAIGlassesDevice(_ advertisementData: [String: Any]) -> Bool {
        guard let mfrData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else {
            return false
        }
        let model = JLDevicesAdv.advertData(toModel: mfrData)
        return model?.type == .aiGlasses
    }

    // MARK: - 扫描

    func scan() {
        guard centerManager.state == .poweredOn else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙未开启，跳过扫描")
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 开始扫描: isAutoConnecting=\(isAutoConnecting), 当前节点数=\(deviceNodes.count)")
        if !isAutoConnecting {
            discoverDevices = []
        }
        let uuid = "AE00"
        let cbuuid = CBUUID(string: uuid)
        let machingUUIDs = [CBConnectionEventMatchingOption.serviceUUIDs: [cbuuid]]
        centerManager.registerForConnectionEvents(options: machingUUIDs)
        centerManager.scanForPeripherals(withServices: nil, options: [CBConnectPeripheralOptionEnableTransportBridgingKey: true])
        let connectedDevs = retrieveSystemConnectedDevices()
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 扫描: 发现系统已连接设备\(connectedDevs.count)台")
        handleSystemConnectedPeripherals(connectedDevs, source: "扫描")
        for dev in connectedDevs {
            let uuid = dev.identifier.uuidString
            let devName = dev.name ?? "Unknown"
            // 过滤掉已通过我们SDK连接的设备
            if deviceNodes[uuid] != nil {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 扫描: \(devName)已存在节点，跳过")
                continue
            }
            // 系统已连接设备无广播数据，无法判断设备类型，等待 didDiscover 回调过滤
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 扫描: 发现系统设备\(devName)，等待广播数据判断设备类型")
            let entity = JL_EntityM()
            entity.mUUID = uuid
            entity.setBleItem(devName)
            entity.setBlePeripheral(dev)
            if !discoverDevices.contains(where: { $0.mUUID == uuid }) {
                discoverDevices.append(entity)
            }
        }
        // 通知UI更新设备列表（包括系统已连接的设备）
        if !discoverDevices.isEmpty {
            onDevicesUpdated?(discoverDevices)
        }
        if !isAutoConnecting {
            // 手动连接给足设备广播时间，避免刚上电时设备还没广播就停止扫描
            let scanDuration: TimeInterval = manualConnectUUID != nil ? 10.0 : 3.0
            DispatchQueue.main.asyncAfter(deadline: .now() + scanDuration, execute: DispatchWorkItem(block: {
                self.stopScan()
            }))
        }
        JLLogManager.logLevel(.DEBUG, content: "开始扫描")
    }

    func stopScan() {
        // 蓝牙已关闭时调用 stopScan 会触发 CoreBluetooth API MISUSE，直接跳过
        guard centerManager.state == .poweredOn else {
            JLLogManager.logLevel(.DEBUG, content: "蓝牙未开启，跳过停止扫描")
            return
        }
        centerManager.stopScan()
        JLLogManager.logLevel(.DEBUG, content: "停止扫描")
    }

    // MARK: - 连接管理

    /// 发起 BLE 连接请求
    ///
    /// 蓝牙刚上电时链路尚未稳定，立即 connect 失败率偏高，自动延后到稳定期结束。
    private func issueConnect(to peripheral: CBPeripheral, uuid: String) {
        let now = ProcessInfo.processInfo.systemUptime
        let remaining = bluetoothPoweredOnAt > 0
            ? max(0, connectSettleDelay - (now - bluetoothPoweredOnAt))
            : 0
        guard remaining > 0 else {
            centerManager.connect(peripheral, options: connectOptions)
            startPairingWatchdog(uuid: uuid)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙刚上电，延后 \(Int(remaining * 1000))ms 连接: \(peripheral.name ?? uuid)")
        pendingConnectWorkItems[uuid]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.pendingConnectWorkItems.removeValue(forKey: uuid)
            guard self.centerManager.state == .poweredOn,
                  self.deviceNodes[uuid] != nil else {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 延迟连接已失效: \(peripheral.name ?? uuid)")
                return
            }
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 正在连接(延迟完成): \(peripheral.name ?? uuid)")
            self.centerManager.connect(peripheral, options: self.connectOptions)
            self.startPairingWatchdog(uuid: uuid)
        }
        pendingConnectWorkItems[uuid] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    /// 取消所有延后连接任务
    private func cancelPendingConnectWorkItems() {
        pendingConnectWorkItems.values.forEach { $0.cancel() }
        pendingConnectWorkItems.removeAll()
    }

    /// 连接设备（创建 BleDeviceNode -> BLE 连接）
    func connect(to entity: JL_EntityM) {
        let uuid = entity.mUUID
        let deviceName = entity.mPeripheral?.name ?? entity.mItem

        // 该入口由手动流程调用（自动回连走 tryAutoConnect），标记手动意图让自动回连让位
        manualConnectUUID = uuid

        // 节点已存在说明该设备正在连接或已连接：直接忽略，
        // 避免自动回连与手动连接、或用户连点按钮时重复发起连接。
        if let node = deviceNodes[uuid] {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 忽略重复连接请求: \(deviceName) 节点已存在, state=\(node.connectionState.rawValue)")
            if node.connectionState == .paired || node.isReady {
                setActiveDevice(uuid)
            }
            return
        }

        // 手动连接时终止自动连接流程，避免 isAutoConnecting 残留影响回调处理
        resetReconnectState()
        autoConnectFailedUUIDs.removeAll()
        intentionalDisconnectUUIDs.remove(uuid)
        stopAutoConnect()
        // 单设备模式：先断开当前已连接的设备
        if isSingleDeviceMode && !deviceNodes.isEmpty {
            let currentDevice = deviceNodes.values.first?.entity
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 单设备模式: 先断开当前设备 \(currentDevice?.mPeripheral?.name ?? "Unknown")，再连接 \(deviceName)")
            if let current = currentDevice {
                disconnect(current)
            }
        }

        guard deviceNodes.count < maxConnections else {
            JLLogManager.logLevel(.ERROR, content: "[BleManager] 连接数已达上限: \(maxConnections)")
            return
        }
        let node = BleDeviceNode(entity: entity)
        node.connectionState = .connecting
        deviceNodes[uuid] = node
        setActiveDevice(uuid)
        guard let peripheral = entity.mPeripheral else {
            JLLogManager.logLevel(.ERROR, content: "[BleManager] 连接失败: \(deviceName) peripheral为nil")
            clearActiveDeviceIfNeeded(uuid)
            deviceNodes.removeValue(forKey: uuid)
            notifyConnectionState(uuid: uuid, status: .connectFail)
            return
        }
        issueConnect(to: peripheral, uuid: uuid)
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 正在连接: \(deviceName)")
    }

    /// 断开设备（主动断开，不触发自动回连）
    func disconnect(_ entity: JL_EntityM) {
        JLLogManager.logLevel(.DEBUG, content: "开始断开设备: \(entity.mUUID), 当前设备节点数: \(deviceNodes.count)")
        guard let node = deviceNodes[entity.mUUID] else {
            JLLogManager.logLevel(.DEBUG, content: "设备未在节点列表中: \(entity.mUUID)")
            return
        }
        intentionalDisconnectUUIDs.insert(entity.mUUID)
        pendingConnectWorkItems[entity.mUUID]?.cancel()
        pendingConnectWorkItems.removeValue(forKey: entity.mUUID)
        stopChatForNode(node)
        clearActiveDeviceIfNeeded(entity.mUUID)
        guard let peripheral = node.entity.mPeripheral else {
            JLLogManager.logLevel(.ERROR, content: "断开设备失败: peripheral 为 nil, UUID:\(entity.mUUID)")
            deviceNodes.removeValue(forKey: entity.mUUID)
            intentionalDisconnectUUIDs.remove(entity.mUUID)
            return
        }
        centerManager.cancelPeripheralConnection(peripheral)
        node.entity.setBleItem(peripheral.name ?? "")
        DeviceDatabaseManager.shared.insertOrUpdate(node.entity)
        deviceNodes.removeValue(forKey: entity.mUUID)
        JLLogManager.logLevel(.DEBUG, content: "断开连接完成: \(peripheral.name ?? entity.mUUID), 剩余设备节点数: \(deviceNodes.count), 当前活跃设备: \(activeDeviceUUID ?? "nil")")
    }

    // MARK: - AI 对话实例生命周期

    /// 启动节点对应的 AI 对话实例（连接就绪后调用）
    private func startChatForNode(_ node: BleDeviceNode) {
        node.startAIChatSession()
        if node.uuid == activeDeviceUUID {
            activeChatRelay.accept(node.chatManager)
        }
    }

    /// 回收节点对应的 AI 对话实例（断开/切换时调用）
    private func stopChatForNode(_ node: BleDeviceNode) {
        node.stopAIChatSession()
        if node.uuid == activeDeviceUUID {
            activeChatRelay.accept(nil)
        }
    }

    /// 断开所有已连接设备（退出登录时调用）
    func disconnectAll() {
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 断开所有设备, 当前节点数=\(deviceNodes.count)")
        stopAutoConnect()
        resetReconnectState()
        autoConnectFailedUUIDs.removeAll()
        let allDevices = connectedDevices
        for entity in allDevices {
            disconnect(entity)
        }
        deviceNodes.removeAll()
        activeDeviceUUID = nil
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 所有设备已断开")
    }

    /// 发送命令到指定设备
    func sendCommand(to uuid: String, command: (JL_ManagerM) -> Void) {
        guard let node = deviceNodes[uuid] else {
            JLLogManager.logLevel(.ERROR, content: "设备未连接: \(uuid)")
            return
        }
        command(node.assistManager.mCmdManager)
    }

    /// 设备显示名称
    static func displayName(for entity: JL_EntityM) -> String {
        return entity.mPeripheral?.name ?? entity.mUUID
    }

    /// 检查设备是否仍在系统蓝牙连接中
    /// 系统层仍保持连接的、本工程设备的 UUID 列表
    ///
    /// 与 `connectedDevices`（App 内存节点）不同：设备可能只被系统持有而 App 并无节点，
    /// 解除配对后的「去系统设置忽略设备」判定必须以系统层为准。
    func systemHeldDeviceUUIDs() -> [String] {
        retrieveSystemConnectedDevices().map { $0.identifier.uuidString }
    }

    // MARK: - 蓝牙可用性

    /// 蓝牙是否可用（已开启且已授权）
    var isBluetoothReady: Bool {
        centerManager.state == .poweredOn
    }

    /// 蓝牙不可用的原因；可用时为 nil
    ///
    /// `unknown` / `resetting` 属于上电瞬态，按「未开启」处理，由 UI 引导用户检查开关。
    var bluetoothUnavailableReason: BluetoothUnavailableReason? {
        switch centerManager.state {
        case .poweredOn:
            return nil
        case .unauthorized:
            return .unauthorized
        case .unsupported:
            return .unsupported
        default:
            return .poweredOff
        }
    }

    // MARK: - 系统回连抑制

    /// 解除配对后抑制该设备的系统回连
    ///
    /// 必须在断开连接之前调用：`disconnect(_:)` 内部会先把设备写回数据库，
    /// 若此时系统回连逻辑命中历史记录，设备会被重新拉起。
    func suppressSystemReconnect(uuid: String) {
        unpairedSuppressedUUIDs.insert(uuid)
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 抑制系统回连: \(uuid)")
    }

    /// 取消系统回连抑制（重新配对 / 连接成功时调用）
    func resumeSystemReconnect(uuid: String) {
        guard unpairedSuppressedUUIDs.remove(uuid) != nil else { return }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 取消系统回连抑制: \(uuid)")
    }

    // MARK: - 私有方法

    private func retrieveSystemConnectedDevices() -> [CBPeripheral] {
        let cbuuid = CBUUID(string: "AE00")
        return centerManager.retrieveConnectedPeripherals(withServices: [cbuuid])
    }

    /// 系统层已回连的设备需要由 App 重新走协议连接，才能建立数据通道并刷新页面状态。
    private func handleSystemConnectedPeripherals(source: String) {
        let connectedDevs = retrieveSystemConnectedDevices()
        handleSystemConnectedPeripherals(connectedDevs, source: source)
    }

    private func handleSystemConnectedPeripherals(_ peripherals: [CBPeripheral], source: String) {
        guard !peripherals.isEmpty else { return }
        guard centerManager.state == .poweredOn else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: 蓝牙未开启")
            return
        }
        guard TokenManager.shared.isLoggedIn,
              let userId = DeviceDatabaseManager.shared.currentUserId,
              userId != 0 else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: 用户未登录，跳过")
            return
        }
        for peripheral in peripherals {
            handleSystemConnectedPeripheral(peripheral, source: source)
        }
    }

    private func handleSystemConnectedPeripheral(_ peripheral: CBPeripheral, source: String) {
        let uuid = peripheral.identifier.uuidString
        let deviceName = peripheral.name ?? "Unknown"
        // 已解除配对的设备不再自动回连，避免「解除后又自己连上」
        guard !unpairedSuppressedUUIDs.contains(uuid) else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: \(deviceName)已解除配对，抑制回连")
            return
        }
        if deviceNodes[uuid] != nil {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: \(deviceName)已建立协议连接，跳过")
            return
        }
        guard let historyDevice = findHistoryDevice(uuid: uuid) else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: \(deviceName)不在历史设备中，跳过")
            return
        }
        if isSingleDeviceMode && !deviceNodes.isEmpty {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: 单设备模式已有协议连接，跳过\(deviceName)")
            return
        }
        guard deviceNodes.count < maxConnections else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: 连接数已达上限，跳过\(deviceName)")
            return
        }

        let entity = JL_EntityM()
        entity.mUUID = uuid
        entity.setBleItem(historyDevice.mItem.isEmpty ? deviceName : historyDevice.mItem)
        entity.setBlePeripheral(peripheral)
        entity.mAdvData = historyDevice.mAdvData
        entity.mRSSI = historyDevice.mRSSI
        if !discoverDevices.contains(where: { $0.mPeripheral?.identifier.uuidString == uuid }) {
            discoverDevices.append(entity)
        }
        onDevicesUpdated?(discoverDevices)
        connectSystemReconnectedDevice(entity: entity, peripheral: peripheral, source: source)
    }

    private func findHistoryDevice(uuid: String) -> JL_EntityM? {
        return DeviceDatabaseManager.shared.query(uuid: uuid)
    }

    private func connectSystemReconnectedDevice(entity: JL_EntityM, peripheral: CBPeripheral, source: String) {
        let deviceName = peripheral.name ?? entity.mItem
        let node = BleDeviceNode(entity: entity)
        node.rssi = entity.mRSSI.intValue
        node.connectionState = .connecting
        deviceNodes[entity.mUUID] = node
        // 系统层已经接管该设备，取消待执行的重连重试
        cancelReconnectTimer()
        if isAutoConnecting && isSingleDeviceMode {
            hasAutoConnectedSuccessfully = true
        }
        if activeDeviceUUID == nil {
            activeDeviceUUID = entity.mUUID
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: 开始协议回连 \(deviceName), state=\(peripheral.state.rawValue)")

        if peripheral.state == .connected {
            startPeripheralSession(peripheral, source: "系统回连")
        } else {
            systemReconnectPendingUUIDs.insert(entity.mUUID)
            issueConnect(to: peripheral, uuid: entity.mUUID)
        }
    }

    private func startPeripheralSession(_ peripheral: CBPeripheral, source: String) {
        let uuid = peripheral.identifier.uuidString
        let deviceName = peripheral.name ?? uuid
        systemReconnectPendingUUIDs.remove(uuid)
        autoConnectFailedUUIDs.remove(uuid)
        currentPeripheral = peripheral
        peripheral.delegate = self
        peripheral.discoverServices(nil)
        // 协议通道接管后同样需要配对看门狗兜底（系统回连路径不会经过 didConnect）
        startPairingWatchdog(uuid: uuid)
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[\(source)]: 接管协议通道 \(deviceName)")
        notifyConnectionState(uuid: uuid, status: .paired)
    }

    // MARK: - 蓝牙不可用

    /// 蓝牙被关闭/权限被收回时清理连接态并刷新 UI
    /// iOS 在蓝牙关闭时不会回调 didDisconnectPeripheral，只会回调 centralManagerDidUpdateState，
    /// 必须在这里主动清理，否则设备节点残留会让 UI 一直停留在「已连接」
    private func handleBluetoothUnavailable(reason: String) {
        // 无论有无设备节点，都必须先停掉自动连接与配对看门狗，
        // 否则蓝牙在「自动连接进行中但尚未发现设备」时关闭会残留 isAutoConnecting
        stopAutoConnect()
        stopPairingWatchdog()
        resetReconnectState()
        intentionalDisconnectUUIDs.removeAll()
        autoConnectFailedUUIDs.removeAll()
        manualConnectUUID = nil
        stopManualConnectWatchdog()
        bluetoothPoweredOnAt = 0
        cancelPendingConnectWorkItems()
        stopSystemReconnectPolling()

        guard !deviceNodes.isEmpty || activeDeviceUUID != nil || !discoverDevices.isEmpty else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙不可用(\(reason)): 无连接态需要清理")
            // 即使没有连接节点也要广播：正在扫描/配对中的 UI 依赖该事件收尾，否则会停在「连接中」
            notifyConnectionState(uuid: "", status: .bleOFF)
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙不可用(\(reason)): 开始清理 \(deviceNodes.count) 个设备节点")

        let uuids = Array(deviceNodes.keys)

        // 回收 AI 会话并持久化设备信息（此时 peripheral 仍在，名称可正确落库）
        for uuid in uuids {
            guard let node = deviceNodes[uuid] else { continue }
            stopChatForNode(node)
            node.entity.setBleItem(node.entity.mPeripheral?.name ?? "")
            DeviceDatabaseManager.shared.insertOrUpdate(node.entity)
        }

        // 先清空连接态再广播：订阅方普遍以 connectedDevices.isEmpty 判定「是否还有连接」，
        // 必须让它们在回调里看到已清空的状态，否则 UI 不会切换为未连接。
        // 配对流程的实体解析有 pendingPairEntity 兜底，不依赖此处残留节点。
        deviceNodes.removeAll()
        activeDeviceUUID = nil
        currentPeripheral = nil
        discoverDevices = []
        systemReconnectPendingUUIDs.removeAll()
        pendingPeerConnectUUIDs.removeAll()
        hasAutoConnectedSuccessfully = false
        activeChatRelay.accept(nil)

        for uuid in uuids {
            notifyConnectionState(uuid: uuid, status: .bleOFF)
        }
        if uuids.isEmpty {
            // 只有扫描列表没有连接节点时，也需要一条事件让扫描/配对 UI 收尾
            notifyConnectionState(uuid: "", status: .bleOFF)
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙不可用(\(reason)): 清理完成")
    }

    /// 蓝牙恢复后按需恢复自动回连
    /// - Returns: 是否已启动自动回连（未启动时调用方可自行做一次普通扫描）
    @discardableResult
    private func resumeAutoConnectIfNeeded() -> Bool {
        guard deviceNodes.isEmpty else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙恢复: 已有连接，跳过自动回连")
            return false
        }
        guard manualConnectUUID == nil else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙恢复: 手动连接待处理，跳过自动回连")
            return false
        }
        guard !isAutoConnecting else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙恢复: 自动连接已在进行中，跳过")
            return true
        }
        guard TokenManager.shared.isLoggedIn,
              let userId = DeviceDatabaseManager.shared.currentUserId,
              userId != 0 else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙恢复: 用户未登录，跳过自动回连")
            return false
        }
        guard hasReconnectCandidate else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙恢复: 无历史设备，跳过自动回连")
            return false
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 蓝牙恢复: 开始自动回连")
        startAutoConnect()
        return true
    }

    // MARK: - 主动回连（断线 / 回到前台）

    /// 是否存在可回连的历史设备（排除已解除配对、正在抑制回连的设备）
    private var hasReconnectCandidate: Bool {
        guard TokenManager.shared.isLoggedIn,
              let userId = DeviceDatabaseManager.shared.currentUserId,
              userId != 0 else {
            return false
        }
        return DeviceDatabaseManager.shared.queryAll().contains { !unpairedSuppressedUUIDs.contains($0.mUUID) }
    }

    /// 取消自动回连重试并重置计数（连接成功 / 主动连接 / 蓝牙不可用时调用）
    private func resetReconnectState() {
        cancelReconnectTimer()
        reconnectAttempt = 0
    }

    /// 只取消待执行的自动回连重试，保留重试计数
    private func cancelReconnectTimer() {
        reconnectTimer?.invalidate()
        reconnectTimer = nil
    }

    /// 安排一次自动回连重试
    ///
    /// 用于系统层断开（控制中心关闭蓝牙、设备关机、超出范围等）后主动恢复连接。
    /// 按退避时间重试，次数用尽后停止，避免无限扫描。
    private func scheduleReconnectRetry() {
        guard reconnectTimer == nil else { return }
        guard reconnectAttempt < reconnectDelays.count else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动回连: 已达最大重试次数，停止")
            return
        }
        guard centerManager.state == .poweredOn else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动回连: 蓝牙未开启，等待 poweredOn")
            return
        }
        guard deviceNodes.isEmpty else { return }
        guard hasReconnectCandidate else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动回连: 无历史设备，跳过")
            return
        }

        let delay = reconnectDelays[reconnectAttempt]
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.reconnectTimer = nil
            self.attemptAutoReconnect()
        }
        reconnectTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动回连: \(delay)s 后执行第 \(reconnectAttempt + 1) 次重试")
    }

    /// 执行一次主动回连
    private func attemptAutoReconnect() {
        guard centerManager.state == .poweredOn else { return }
        guard deviceNodes.isEmpty else {
            resetReconnectState()
            return
        }
        guard !isAutoConnecting else {
            // 当前自动连接尚未结束，交由 handleAutoConnectTimeout 继续安排重试
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动回连: 自动连接进行中，等待其结束")
            return
        }
        guard reconnectAttempt < reconnectDelays.count else { return }
        guard hasReconnectCandidate else { return }
        reconnectAttempt += 1
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动回连: 开始第 \(reconnectAttempt) 次回连")
        startAutoConnect()
    }

    /// App 回到前台时补一次主动回连
    ///
    /// 控制中心关闭蓝牙不会产生 poweredOff，只能依赖断线回调或回前台补漏。
    private func attemptReconnectFromForeground() {
        guard centerManager.state == .poweredOn,
              deviceNodes.isEmpty,
              !isAutoConnecting,
              manualConnectUUID == nil else { return }
        guard hasReconnectCandidate else { return }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] App 回到前台: 主动回连")
        reconnectAttempt = 0
        attemptAutoReconnect()
        startSystemReconnectPolling()
    }

    /// 开始轮询系统已连接设备
    ///
    /// 蓝牙开关重开后，iOS 会花较长时间恢复之前的链路；这期间 App 主动 connect 会立即失败。
    /// 轮询 `retrieveConnectedPeripherals` 只查系统连接状态、不触发扫描，开销很低。
    private func startSystemReconnectPolling() {
        guard systemReconnectPollTimer == nil else { return }
        guard centerManager.state == .poweredOn else { return }
        guard hasReconnectCandidate else { return }
        systemReconnectPollCount = 0
        let timer = Timer(timeInterval: systemReconnectPollInterval, repeats: true) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }
            // 有设备真正就绪才停止轮询；连接重试期间存在临时节点时仍需继续等系统链路
            let hasReadyDevice = self.deviceNodes.values.contains { $0.isReady || $0.connectionState == .paired }
            guard self.centerManager.state == .poweredOn, !hasReadyDevice else {
                self.stopSystemReconnectPolling()
                return
            }
            self.systemReconnectPollCount += 1
            guard self.systemReconnectPollCount <= self.systemReconnectPollMaxCount else {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连轮询: 超时停止")
                self.stopSystemReconnectPolling()
                return
            }
            self.handleSystemConnectedPeripherals(source: "系统回连轮询")
        }
        systemReconnectPollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连轮询: 启动(每\(systemReconnectPollInterval)s)")
    }

    private func stopSystemReconnectPolling() {
        systemReconnectPollTimer?.invalidate()
        systemReconnectPollTimer = nil
        systemReconnectPollCount = 0
    }

    // MARK: - 配对看门狗

    /// 启动配对看门狗：CoreBluetooth 的 connect 不会超时，设备不可达时可能既不回调成功也不回调失败
    private func startPairingWatchdog(uuid: String) {
        stopPairingWatchdog()
        pairingWatchdogUUID = uuid
        let timer = Timer(timeInterval: pairingWatchdogInterval, repeats: false) { [weak self] _ in
            guard let self = self, self.pairingWatchdogUUID == uuid else { return }
            self.failPairing(uuid: uuid)
        }
        pairingWatchdog = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    /// 停止配对看门狗（uuid 为空时无条件停止）
    private func stopPairingWatchdog(uuid: String? = nil) {
        if let uuid = uuid, pairingWatchdogUUID != uuid {
            return
        }
        pairingWatchdog?.invalidate()
        pairingWatchdog = nil
        pairingWatchdogUUID = nil
    }
    /// 配对兜底失败：断开连接、清理节点并通知超时
    private func failPairing(uuid: String) {
        JLLogManager.logLevel(.ERROR, content: "[BleManager] 配对超时: \(uuid)")
        stopPairingWatchdog()
        // 主动取消连接，避免断开回调被当成「意外断开」立刻触发回连
        intentionalDisconnectUUIDs.insert(uuid)
        autoConnectFailedUUIDs.insert(uuid)
        if let peripheral = deviceNodes[uuid]?.entity.mPeripheral {
            centerManager.cancelPeripheralConnection(peripheral)
        }
        // 先通知再清理，保证订阅方仍能从节点中解析到设备实体
        notifyConnectionState(uuid: uuid, status: .pairTimeout)
        clearActiveDeviceIfNeeded(uuid)
        deviceNodes.removeValue(forKey: uuid)
        if isSingleDeviceMode && deviceNodes.isEmpty {
            hasAutoConnectedSuccessfully = false
        }
        scheduleReconnectRetry()
    }

    /// 调度自动连接超时
    private func scheduleAutoConnectTimeout(delay: TimeInterval) {
        autoConnectTimer?.invalidate()
        autoConnectTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.handleAutoConnectTimeout()
        }
    }

    /// 超时处理：停止扫描，按 RSSI 选择活跃设备
    private func handleAutoConnectTimeout() {
        stopScan()
        guard isAutoConnecting else { return }
        isAutoConnecting = false
        autoConnectTimer = nil

        let sortedNodes = deviceNodes.values.sorted { $0.rssi > $1.rssi }
        if let strongest = sortedNodes.first, strongest.connectionState == .paired {
            setActiveDevice(strongest.uuid)
            JLLogManager.logLevel(.DEBUG, content: "自动连接完成: 活跃设备 \(strongest.displayName) RSSI:\(strongest.rssi)")
        } else if !sortedNodes.isEmpty {
            JLLogManager.logLevel(.DEBUG, content: "自动连接: 设备未完全连接，保留当前活跃设备")
        }
        if !historyDeviceUUIDs.isEmpty && deviceNodes.isEmpty {
            JLLogManager.logLevel(.DEBUG, content: "自动连接: 未搜索到任何历史设备")
            // 本轮自动回连没有结果：按退避继续尝试，避免蓝牙刚恢复时设备尚未广播就永久放弃
            scheduleReconnectRetry()
        }
        onAutoConnectCompleted?()
    }

    /// 自动连接：按 mUUID 匹配历史设备并连接
    /// 单设备模式下按最后连接时间顺序尝试，成功一个即停止
    private func tryAutoConnect(entity: JL_EntityM) {
        let deviceName = entity.mPeripheral?.name ?? entity.mItem
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 设备=\(deviceName), isAutoConnecting=\(isAutoConnecting)")
        guard isAutoConnecting else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 不在自动连接模式，跳过")
            return
        }
        guard manualConnectUUID == nil || manualConnectUUID == entity.mUUID else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 手动连接其他设备中，跳过\(deviceName)")
            return
        }

        // 单设备模式：如果已经成功连接，不再尝试其他设备
        if isSingleDeviceMode && hasAutoConnectedSuccessfully {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 单设备模式已连接成功，跳过\(deviceName)")
            return
        }

        guard !entity.mUUID.isEmpty, findHistoryDevice(uuid: entity.mUUID) != nil else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: \(deviceName)不在当前用户历史记录中，跳过. userId=\(DeviceDatabaseManager.shared.currentUserId.map(String.init) ?? "nil")")
            return
        }
        guard deviceNodes[entity.mUUID] == nil else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: \(deviceName)节点已存在，跳过")
            return
        }
        guard !autoConnectFailedUUIDs.contains(entity.mUUID) else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: \(deviceName)本轮已连接失败，跳过")
            return
        }
        guard deviceNodes.count < maxConnections else {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 已达最大连接数\(maxConnections)，跳过")
            return
        }

        // 单设备模式：检查是否按顺序轮到该设备
        if isSingleDeviceMode && !historyDevicesOrdered.isEmpty {
            // 找到当前设备在历史列表中的索引
            guard let currentIndex = historyDevicesOrdered.firstIndex(where: { $0.mUUID == entity.mUUID }) else {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 未在历史列表中找到\(deviceName)")
                return
            }
            // 检查前面是否有未尝试连接的设备（即前面设备的节点不存在且未成功连接）
            for index in 0..<currentIndex {
                let priorDevice = historyDevicesOrdered[index]
                if deviceNodes[priorDevice.mUUID] == nil {
                    JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 单设备模式，\(deviceName)前面还有设备未连接，等待")
                    return
                }
            }
        }

        guard let peripheral = entity.mPeripheral else {
            JLLogManager.logLevel(.ERROR, content: "[BleManager] 自动连接失败: \(deviceName) peripheral为nil")
            return
        }

        let node = BleDeviceNode(entity: entity)
        node.rssi = entity.mRSSI.intValue
        node.connectionState = .connecting
        deviceNodes[entity.mUUID] = node
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 创建\(deviceName)节点，当前节点数=\(deviceNodes.count)")

        // 单设备模式：标记为已连接成功
        if isSingleDeviceMode {
            hasAutoConnectedSuccessfully = true
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 单设备模式，标记连接成功")
        }

        if activeDeviceUUID == nil {
            activeDeviceUUID = entity.mUUID
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] tryAutoConnect: 设置首个活跃设备: \(deviceName)")
        }
        issueConnect(to: peripheral, uuid: entity.mUUID)
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动连接: \(deviceName) RSSI:\(entity.mRSSI)")
    }

    /// 清理活跃设备引用（断开时调用）
    private func clearActiveDeviceIfNeeded(_ uuid: String) {
        JLLogManager.logLevel(.DEBUG, content: "清理活跃设备引用: 当前活跃设备 \(activeDeviceUUID ?? "nil"), 断开设备 \(uuid)")
        if activeDeviceUUID == uuid {
            if let otherUUID = deviceNodes.keys.first(where: { $0 != uuid }) {
                activeDeviceUUID = otherUUID
                JLLogManager.logLevel(.DEBUG, content: "活跃设备断开，自动切换到: \(otherUUID), 剩余设备数: \(deviceNodes.count - 1)")
            } else {
                activeDeviceUUID = nil
                JLLogManager.logLevel(.DEBUG, content: "活跃设备断开，无其他设备，设备节点清空")
            }
        } else {
            JLLogManager.logLevel(.DEBUG, content: "断开的不是活跃设备，活跃设备保持不变: \(activeDeviceUUID ?? "nil")")
        }
    }

    /// 设备初始化流程
    private func initDeviceNode(_ node: BleDeviceNode, peripheral: CBPeripheral) {
        node.assistManager.mCmdManager.mEntity = node.entity

        node.assistManager.mCmdManager.cmdTargetFeatureResult { state, _, _ in
            if state != .success {
                JLLogManager.logLevel(.ERROR, content: "设备初始化失败: \(node.entity.mUUID)")
                return
            }
            node.assistManager.mCmdManager.cmdGetSystemInfo(.COMMON) { [weak self] state, _, _ in
                if state == .success {
                    node.isReady = true
                    node.connectionState = .paired
                    // 设备真正就绪才算回连成功，复位重试计数；仅 BLE 连上就复位会让抖动设备无限重连
                    self?.resetReconnectState()
                    self?.autoConnectFailedUUIDs.remove(node.entity.mUUID)
                    node.entity.setBleItem(peripheral.name ?? "unKnow")
                    DeviceDatabaseManager.shared.insertOrUpdate(node.entity)
                    // 连接成功：解除此前可能存在的「已解除配对」回连抑制
                    self?.resumeSystemReconnect(uuid: node.entity.mUUID)
                    let deviceName = node.entity.mPeripheral?.name ?? node.entity.mUUID
                    JLLogManager.logLevel(.DEBUG, content: "设备信息已入库: \(deviceName)")
                    // 通知设备信息准备就绪
                    self?.deviceInfoReadySubject.onNext(node.entity.mUUID)
                    // 设备连接就绪：启动 AI 对话实例，开始监听设备进入请求
                    DispatchQueue.main.async {
                        self?.startChatForNode(node)
                    }
                    let model = node.entity.mCmdManager.getDeviceModel()
                    // 获取设备配置
                    if model.isSupportDevConfigInfo {
                        JLDeviceConfig.share().deviceAIGlassesGet(node.entity.mCmdManager) { status, sn, configModel in
                            if status == .success, let _ = configModel {
                                JLLogManager.logLevel(.DEBUG, content: "获取设备配置信息成功!")
                            }else{
                                JLLogManager.logLevel(.ERROR, content: "获取设备配置信息失败")
                            }
                        }
                    }
                } else {
                    JLLogManager.logLevel(.ERROR, content: "获取设备信息失败")
                }
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BleManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        for node in deviceNodes.values {
            node.assistManager.assistUpdate(central.state)
        }

        switch central.state {
        case .unknown:
            JLLogManager.logLevel(.DEBUG, content: " centralManagerDidUpdateState 未知")
        case .resetting:
            JLLogManager.logLevel(.DEBUG, content: " centralManagerDidUpdateState 重置")
        case .unsupported:
            JLLogManager.logLevel(.DEBUG, content: " centralManagerDidUpdateState 不支持")
        case .unauthorized:
            JLLogManager.logLevel(.DEBUG, content: " centralManagerDidUpdateState 未授权")
            handleBluetoothUnavailable(reason: "蓝牙权限被收回")
        case .poweredOff:
            JLLogManager.logLevel(.DEBUG, content: " centralManagerDidUpdateState 关闭")
            handleBluetoothUnavailable(reason: "蓝牙已关闭")
        case .poweredOn:
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] centralManagerDidUpdateState 开启, isAutoConnecting=\(isAutoConnecting), isScanning=\(centerManager.isScanning)")
            bluetoothPoweredOnAt = ProcessInfo.processInfo.systemUptime
            cancelPendingConnectWorkItems()
            // 蓝牙恢复后上一轮的断开/失败标记全部失效
            resetReconnectState()
            intentionalDisconnectUUIDs.removeAll()
            autoConnectFailedUUIDs.removeAll()
            if manualConnectUUID != nil {
                // 用户已点击连接：只继续扫描，等手动流程连接，自动回连让位
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 手动连接待处理，跳过自动回连")
                if !centerManager.isScanning {
                    scan()
                }
            } else if !resumeAutoConnectIfNeeded() {
                // 蓝牙恢复：优先尝试自动回连（内部会启动扫描）；未回连时才做一次普通扫描。
                // 必须先判断再扫描，否则普通 scan() 会排出 3 秒自动停止，把回连扫描打断。
                scan()
            }
            // 自动连接模式：BLE 上电后确保已开始扫描
            if isAutoConnecting && !centerManager.isScanning {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 自动连接模式: BLE上电后开始扫描")
                scan()
            }
            // iOS 恢复旧链路期间 App 主动 connect 会连续失败，轮询系统连接状态作为兜底
            startSystemReconnectPolling()
        @unknown default:
            JLLogManager.logLevel(.DEBUG, content: " centralManagerDidUpdateState 未知")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        let uuid = peripheral.identifier.uuidString

        // 过滤掉已连接的设备（通过我们的SDK连接的，系统连接的不算）
        if deviceNodes[uuid] != nil {
            return
        }

        // 只保留 AI 眼镜设备，其他设备不回调（协议: 设备类型 0x07）
        guard isAIGlassesDevice(advertisementData) else {
            return
        }

        let newEntity = JL_EntityM()
        newEntity.mUUID = uuid
        let adData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        newEntity.mAdvData = adData ?? Data()
        newEntity.mRSSI = RSSI
        newEntity.setBlePeripheral(peripheral)
        if peripheral.name != nil {
            if !discoverDevices.contains(where: { $0.mPeripheral?.identifier.uuidString == uuid }) {
                discoverDevices.append(newEntity)
            }
        } else {
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "发现设备:\(peripheral.name ?? "")")
        onDevicesUpdated?(discoverDevices)

        // 自动连接模式：匹配历史设备
        if isAutoConnecting {
            tryAutoConnect(entity: newEntity)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let uuid = peripheral.identifier.uuidString
        let devName = peripheral.name ?? "Unknown"
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 已连接: \(devName), 当前节点数: \(deviceNodes.count)")

        // 已主动断开（解除配对 / 切换设备）的残余回调：立即断开，避免把设备重新拉起来。
        // 若节点已存在，说明这是后续新的连接请求，不能误杀。
        if deviceNodes[uuid] == nil, intentionalDisconnectUUIDs.remove(uuid) != nil {
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 已主动断开的设备回调连接成功，忽略并断开: \(devName)")
            central.cancelPeripheralConnection(peripheral)
            return
        }

        let entity: JL_EntityM

        if let existing = discoverDevices.first(where: { $0.mPeripheral?.identifier.uuidString == uuid }) {
            entity = existing
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 从发现列表获取: \(devName)")
        } else {
            entity = JL_EntityM()
            entity.mUUID = uuid
            entity.setBlePeripheral(peripheral)
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 创建新实体: \(devName)")
        }

        // 确保设备节点存在，并更新 entity 的 peripheral
        if deviceNodes[uuid] == nil {
            let node = BleDeviceNode(entity: entity)
            node.connectionState = .connecting
            deviceNodes[uuid] = node
            if activeDeviceUUID == nil {
                activeDeviceUUID = uuid
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 设置首个活跃设备: \(devName)")
            }
            JLLogManager.logLevel(.DEBUG, content: "创建设备节点: \(uuid), 总节点数: \(deviceNodes.count)")
        } else {
            // 节点已存在，确保 entity 有 mPeripheral
            if let node = deviceNodes[uuid], node.entity.mPeripheral == nil {
                node.entity.setBlePeripheral(peripheral)
                JLLogManager.logLevel(.DEBUG, content: "更新设备节点 peripheral: \(uuid)")
            }
            JLLogManager.logLevel(.DEBUG, content: "设备节点已存在: \(uuid)")
        }
        // BLE 已连上：本设备不再属于「本轮连接失败」，并取消待执行的回连重试
        autoConnectFailedUUIDs.remove(uuid)
        pendingConnectWorkItems.removeValue(forKey: uuid)
        cancelReconnectTimer()
        stopSystemReconnectPolling()

        // 更新节点 RSSI（从已发现的设备获取）
        if let discoverEntity = discoverDevices.first(where: { $0.mPeripheral?.identifier.uuidString == uuid }) {
            deviceNodes[uuid]?.rssi = discoverEntity.mRSSI.intValue
        }

        JLLogManager.logLevel(.DEBUG, content: "连接成功:\(peripheral)")
        startPeripheralSession(peripheral, source: "系统连接回调")
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
        let uuid = peripheral.identifier.uuidString
        let nsError = error as NSError?
        JLLogManager.logLevel(.ERROR, content: "连接失败:\(peripheral), error=\(error?.localizedDescription ?? "nil"), code=\(nsError?.code ?? -1), domain=\(nsError?.domain ?? "nil")")
        stopPairingWatchdog(uuid: uuid)
        // 先通知失败状态，保证订阅方仍能从节点中取到实体
        notifyConnectionState(uuid: uuid, status: .connectFail)
        // 无论手动配对还是自动回连，失败都要移除节点，否则残留节点会占用名额并让重试被跳过
        systemReconnectPendingUUIDs.remove(uuid)
        intentionalDisconnectUUIDs.remove(uuid)
        // 本轮自动连接不再对该设备重复发起（否则扫描回调会立刻重连形成死循环）
        autoConnectFailedUUIDs.insert(uuid)
        clearActiveDeviceIfNeeded(uuid)
        deviceNodes.removeValue(forKey: uuid)
        if isSingleDeviceMode && deviceNodes.isEmpty {
            hasAutoConnectedSuccessfully = false
        }
        // 意外失败后按退避主动重连
        scheduleReconnectRetry()
        // 连续 connect 失败时，iOS 很可能正在恢复旧链路；轮询系统连接状态等其完成后接管
        startSystemReconnectPolling()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?) {
        let uuid = peripheral.identifier.uuidString
        let disconnectError = error as NSError?
        JLLogManager.logLevel(.DEBUG, content: "系统回调-设备断开连接: \(uuid), error=\(error?.localizedDescription ?? "nil"), code=\(disconnectError?.code ?? -1)")
        // 主动断开（解除配对/切换设备）不进入自动回连
        let wasIntentional = intentionalDisconnectUUIDs.remove(uuid) != nil
        // 手动连接接管时作废的自动连接：不广播断开，避免手动流程误判失败
        let isManualTakeover = wasIntentional && manualConnectUUID == uuid
        stopPairingWatchdog(uuid: uuid)
        pendingConnectWorkItems.removeValue(forKey: uuid)

        if let node = deviceNodes[uuid] {
            stopChatForNode(node)
            node.assistManager.assistDisconnectPeripheral(peripheral)
            node.entity.setBleItem(peripheral.name ?? "")
            DeviceDatabaseManager.shared.insertOrUpdate(node.entity)
        }

        clearActiveDeviceIfNeeded(uuid)
        systemReconnectPendingUUIDs.remove(uuid)
        autoConnectFailedUUIDs.remove(uuid)
        deviceNodes.removeValue(forKey: uuid)
        JLLogManager.logLevel(.DEBUG, content: "系统回调-设备已移除，剩余节点数: \(deviceNodes.count)")
        if !isManualTakeover {
            notifyConnectionState(uuid: uuid, status: .disconnectOk)
        }

        // 系统层 / 控制中心关闭蓝牙、设备关机等导致的意外断开：主动回连
        guard !wasIntentional,
              !unpairedSuppressedUUIDs.contains(uuid),
              centerManager.state == .poweredOn else {
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[BleManager] 意外断开，安排主动回连: \(peripheral.name ?? uuid)")
        scheduleReconnectRetry()
    }

    func centralManager(_ central: CBCentralManager, connectionEventDidOccur event: CBConnectionEvent, for peripheral: CBPeripheral) {
        let uuid = peripheral.identifier.uuidString
        let deviceName = peripheral.name ?? uuid
        switch event {
        case .peerConnected:
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 监听系统回连: \(deviceName) 已连接")
            schedulePeerConnectHandling(for: peripheral)
        case .peerDisconnected:
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 监听系统回连: \(deviceName) 已断开")
            pendingPeerConnectUUIDs.remove(uuid)
            systemReconnectPendingUUIDs.remove(uuid)
        @unknown default:
            break
        }
    }

    /// 延迟接管系统回连设备
    ///
    /// `.peerConnected` 到达时链路处于「系统已连、协议通道未就绪」的瞬态，
    /// 立即 connect 失败率偏高，统一延后 `peerConnectHandlingDelay` 再处理。
    private func schedulePeerConnectHandling(for peripheral: CBPeripheral) {
        let uuid = peripheral.identifier.uuidString
        guard !pendingPeerConnectUUIDs.contains(uuid) else { return }
        pendingPeerConnectUUIDs.insert(uuid)
        let deviceName = peripheral.name ?? uuid
        DispatchQueue.main.asyncAfter(deadline: .now() + peerConnectHandlingDelay) { [weak self] in
            guard let self = self else { return }
            self.pendingPeerConnectUUIDs.remove(uuid)
            guard self.centerManager.state == .poweredOn else {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[系统连接事件]: 蓝牙未开启，跳过\(deviceName)")
                return
            }
            guard self.deviceNodes[uuid] == nil else {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[系统连接事件]: \(deviceName)已建立协议连接，跳过")
                return
            }
            guard !self.unpairedSuppressedUUIDs.contains(uuid) else {
                JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[系统连接事件]: \(deviceName)已解除配对，抑制回连")
                return
            }
            JLLogManager.logLevel(.DEBUG, content: "[BleManager] 系统回连处理[系统连接事件]: 延迟接管协议通道 \(deviceName)")
            self.handleSystemConnectedPeripherals([peripheral], source: "系统连接事件")
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BleManager: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        let uuid = peripheral.identifier.uuidString
        guard deviceNodes[uuid] != nil else {
            JLLogManager.logLevel(.ERROR, content: "未找到设备节点: \(uuid)")
            return
        }
        if let services = peripheral.services {
            for service in services {
                JLLogManager.logLevel(.DEBUG, content: "发现服务:\(service)")
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        let uuid = peripheral.identifier.uuidString
        guard let node = deviceNodes[uuid] else {
            JLLogManager.logLevel(.ERROR, content: "未找到设备节点: \(uuid)")
            return
        }
        node.assistManager.assistDiscoverCharacteristics(for: service, peripheral: peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?) {
        let uuid = peripheral.identifier.uuidString
        guard let node = deviceNodes[uuid] else {
            JLLogManager.logLevel(.ERROR, content: "未找到设备节点: \(uuid)")
            return
        }
        node.assistManager.assistUpdate(characteristic, peripheral: peripheral) { [weak self] pairState in
            guard let self = self else { return }
            if pairState {
                // 认证成功：配对进入终态，停止看门狗
                self.stopPairingWatchdog(uuid: uuid)
                self.initDeviceNode(node, peripheral: peripheral)
            } else {
                // 认证失败：通知上层，避免界面停留在「配对中」
                JLLogManager.logLevel(.ERROR, content: "[BleManager] 设备认证失败: \(uuid)")
                self.stopPairingWatchdog(uuid: uuid)
                // 认证失败不做自动回连（重试也无法通过认证），并主动断开避免残留连接
                self.intentionalDisconnectUUIDs.insert(uuid)
                self.autoConnectFailedUUIDs.insert(uuid)
                self.notifyConnectionState(uuid: uuid, status: .pairFail)
                self.clearActiveDeviceIfNeeded(uuid)
                self.deviceNodes.removeValue(forKey: uuid)
                self.centerManager.cancelPeripheralConnection(peripheral)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        let uuid = peripheral.identifier.uuidString
        guard let node = deviceNodes[uuid] else {
            JLLogManager.logLevel(.ERROR, content: "未找到设备节点: \(uuid)")
            return
        }
        node.assistManager.assistUpdateValue(for: characteristic)
    }
}
