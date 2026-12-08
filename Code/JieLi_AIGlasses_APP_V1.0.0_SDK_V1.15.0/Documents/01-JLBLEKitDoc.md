# JL_BLEKit 快速开始

> 所属层：引导层 ｜ 前置阅读：无 ｜ 相关文档：[02-架构与核心概念](02-CoreConcepts.md)

## SDK 架构

JL_BLEKit 是基于 iOS CoreBluetooth 框架与杰理 RCSP 协议实现的设备通信库，配套杰理 AC69x 系列蓝牙芯片，覆盖设备连接、音乐控制、设备设置、文件管理、音视频控制、AI 能力等业务。

分层结构：

```
┌─────────────────────────────────────────────┐
│  App 业务层（眼镜/手表/TWS/音箱/Dongle 应用）    │
├─────────────────────────────────────────────┤
│  功能 Manager 层                              │
│  JL_FileManager / JLAVControlManager /        │
│  JLAIChatManager / JLPublicSetting /          │
│  JLDeviceConfig / JL_BigDataManager / ...     │
├─────────────────────────────────────────────┤
│  命令中心层                                    │
│  JL_ManagerM（命令收发/超时/分发）              │
│  JL_EntityM（设备实体：外设/通道/电量/状态）     │
├─────────────────────────────────────────────┤
│  传输层                                       │
│  JL_Assist（自定义蓝牙接入助手）                │
│  CoreBluetooth（系统 BLE 栈）                  │
└─────────────────────────────────────────────┘
```

- **JL_Assist**：自定义蓝牙接入助手，管理服务/特征通道、设备认证，并持有 `mCmdManager`（命令中心）。
- **JL_EntityM**：设备实体，承载外设对象、UUID、电量、广播数据、连接状态等；每个实体对应一个 `mCmdManager`。
- **JL_ManagerM**：命令中心，所有功能 Manager 的挂载点，负责命令打包收发、超时管理与事件分发。
- **功能 Manager**：按业务划分（文件、音视频、公共设置、配置、大数据……），从 `JL_ManagerM` 获取后调用。

## 接入流程

### 支持环境

- iOS 15.0 及以上
- Xcode 15.0 及以上

### 依赖库导入

| 库 | 用途 |
|---|---|
| `JL_BLEKit.framework` | 蓝牙功能库 |
| `JL_OTALib.framework` | OTA 升级业务库 |
| `JL_AdvParse.framework` | 设备广播包解析业务库 |
| `JL_HashPair.framework` | 设备认证业务库 |

### 必要权限

Info.plist 添加蓝牙权限：

```xml
<key>NSBluetoothPeripheralUsageDescription</key>
<string>蓝牙权限</string>
<key>NSBluetoothAlwaysUsageDescription</key>
<string>蓝牙权限</string>
```

### Xcode 设置

库内包含扩展类属性，需在 Build Settings 的 `Other Linker Flags` 添加 `-ObjC`。

## 初始化

推荐使用自定义蓝牙管理方式接入，涉及类：

- `JL_Assist`：自定义蓝牙接入助手
- `JL_EntityM`：蓝牙设备实体
- `JLLogManager`：日志收集
- `JL_BLECharacteristic`：蓝牙特征

完整初始化示例（Swift）：

```swift
import JL_AdvParse
import JL_BLEKit
import JL_HashPair
import JL_OTALib
import UIKit
import CoreBluetooth

typealias DisconnectBlock = (String) -> Void

class BleManager: NSObject {
    /// 单例
    static let shared = BleManager()

    // 自定义蓝牙接入助手
    private let assist: JL_Assist = {
        let assist = JL_Assist()
        // 设备蓝牙服务
        assist.mService = "AE00"
        // 设备蓝牙特征写入
        assist.mRcsp_W = "AE01"
        // 设备蓝牙特征读取（通知）
        assist.mRcsp_R = "AE02"
        // 是否启用设备认证，默认开启；关闭需设备端以及其他端一同修改
        assist.mAuthEnable = true
        return assist
    }()

    /// 搜索到的设备
    private var devices: [JL_EntityM] = []

    /// 是否使用 GATT over EDR (att) 连接
    private var useAttConnect: Bool = false

    /// 当前连接的设备
    private var handleCbp: CBPeripheral?

    /// 设备的 mac 地址
    private var pMac: String?

    /// 用于连接的 UUID
    private var connectUUID: String?

    /// 用于连接的超时
    private var connectTimeoutBlock: ((Bool) -> Void)?
    /// 用于连接的超时的 ID
    private var connectTimeoutID: String = ""
    /// ATT 搜索到的设备
    private var discoverAttDevice: [String: CBPeripheral] = [:]
    /// 断开连接回调
    private var disConnectBlock: DisconnectBlock?

    /// 蓝牙中心管理
    lazy var centerManager: CBCentralManager = .init(delegate: self, queue: .main)

    /// 搜索到的设备
    var blesArray: [JL_EntityM] {
        return devices
    }
    /// 蓝牙状态
    dynamic var bleStatus: CBManagerState = .poweredOff

    /// 当前连接的设备
    var currentEntity: JL_EntityM? {
        assist.mCmdManager.mEntity
    }

    /// 当前连接的命令管理对象
    var currentCmdMgr: JL_ManagerM? {
        assist.mCmdManager
    }

    override init() {
        super.init()
        // 日志收集初始化
        JLLogManager.clearLog()
        JLLogManager.setLog(true, isMore: false, level: .DEBUG)
        JLLogManager.log(withTimestamp: true)
        JLLogManager.saveLog(asFile: true)
    }

    /// 设置是否启用设备认证
    /// 若关闭，需要多方一起关闭包括设备端跟安卓端
    /// - Parameter status: 设备认证开关
    func setPairEnable(_ status: Bool) {
        assist.mAuthEnable = status
    }

    /// 设置是否使用 GATT over EDR (att) 连接
    /// - Parameter status: GATT over EDR (att) 连接
    func setAttConnect(_ status: Bool) {
        useAttConnect = status
    }

    /// 开始搜索
    func startSearchBle() {
        // 启用 GATT over EDR 时需要先连接上设备的 EDR 否则会搜索不到
        if useAttConnect {
            devices.removeAll()
            // 这里使用的 UUID 是公版 SDK 中的默认值
            let uuid = "AE00"
            let cbuuid = CBUUID(string: uuid)
            let machingUUIDs = [CBConnectionEventMatchingOption.serviceUUIDs: [cbuuid]]
            centerManager.registerForConnectionEvents(options: machingUUIDs)
            centerManager.scanForPeripherals(withServices: nil, options: [CBConnectPeripheralOptionEnableTransportBridgingKey: true])
            return
        }
        devices.removeAll()
        centerManager.scanForPeripherals(withServices: nil, options: [CBConnectPeripheralOptionEnableTransportBridgingKey: true])
        JLLogManager.logLevel(.DEBUG, content: "startSearchBle")
    }

    /// 停止搜索
    func stopSearchBle() {
        centerManager.stopScan()
        JLLogManager.logLevel(.DEBUG, content: "stopSearchBle")
    }

    /// 连接设备
    /// - Parameter entity: 要连接的设备
    func connectEntity(_ entity: JL_EntityM) {
        if useAttConnect {
            centerManager.connect(entity.mPeripheral)
            return
        }
        stopSearchBle()
        centerManager.connect(entity.mPeripheral, options: [CBConnectPeripheralOptionEnableTransportBridgingKey: true])
    }

    func connectByUUID(_ uuid: String, _ peripheral: CBPeripheral? = nil, completion: ((Bool) -> Void)? = nil) {
        connectTimeoutID = TimerHelper.createTimer(timeOut: 10, completion: { [weak self] _ in
            completion?(false)
            self?.connectTimeoutBlock = nil
        })
        connectTimeoutBlock = completion
        JLLogManager.logLevel(.DEBUG, content: "reconnect uuid: \(uuid)")
        stopSearchBle()
        if let peripheral = peripheral {
            centerManager.connect(peripheral)
            return
        }
        connectUUID = uuid
        startSearchBle()
    }

    /// 重新连接
    /// 一般用于 OTA 的单备份升级回连
    /// - Parameter mac: 设备的 mac 地址
    func reConnectWithMac(_ mac: String) {
        pMac = mac
        startSearchBle()
    }

    /// 断开连接
    func disconnectEntity() {
        centerManager.cancelPeripheralConnection(BleManager.shared.handleCbp!)
    }

    func disconnectCurrentDev(_ block: DisconnectBlock? = nil) {
        disConnectBlock = block
        disconnectEntity()
    }

}

/// CBCentralManagerDelegate
/// 在自定义蓝牙连接时需要处理以下的内容
/// - centralManagerDidUpdateState: 蓝牙状态更新
/// - centralManager(_: connectionEventDidOccur event: CBConnectionEvent, for peripheral: CBPeripheral): 连接事件
/// - centralManager(_: didFailToConnect peripheral: CBPeripheral, error: Error?): 连接失败
/// - centralManager(_: didDisconnectPeripheral peripheral: CBPeripheral, error: Error?): 连接断开
/// - centralManager(_: didConnect peripheral: CBPeripheral): 连接成功
extension BleManager: CBCentralManagerDelegate {
    /// 蓝牙状态更新
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            startSearchBle()
        }
        assist.assistUpdate(central.state)
        bleStatus = central.state
    }

    /// 连接事件
    /// 此代理方法针对 GATT over EDR，当支持 ATT 连接的设备 EDR 连上或断开时都会触发
    func centralManager(_: CBCentralManager, connectionEventDidOccur event: CBConnectionEvent, for peripheral: CBPeripheral) {
        if event == .peerConnected {
            let newEntity = JL_EntityM()
            newEntity.mUUID = peripheral.identifier.uuidString
            newEntity.setBlePeripheral(peripheral)
            if peripheral.name != nil {
                if devices.contains(where: { $0.mPeripheral.name == peripheral.name }) {
                } else {
                    devices.append(newEntity)
                }
            }
            JLLogManager.logLevel(.DEBUG, content: "设备 EDR 已连接！")

            discoverAttDevice.updateValue(peripheral, forKey: peripheral.identifier.uuidString)

            if connectUUID == peripheral.identifier.uuidString {
                connectEntity(newEntity)
                connectUUID = nil
            }
        }
        if event == .peerDisconnected {
            discoverAttDevice.removeValue(forKey: peripheral.identifier.uuidString)
            JLLogManager.logLevel(.DEBUG, content: "设备断开连接,EDR 已断开！")
        }
    }

    func centralManager(_: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        devices.removeAll(where: { $0.mUUID == peripheral.identifier.uuidString })
        let newEntity = JL_EntityM()
        newEntity.mUUID = peripheral.identifier.uuidString
        newEntity.setBlePeripheral(peripheral)
        newEntity.mAdvData = advertisementData["kCBAdvDataManufacturerData"] as? Data ?? Data()
        let dict = JLAdvParse.bluetoothAdvData(advertisementData, rssi: rssi)
        newEntity.updateEntity(dict)

        if peripheral.name != nil {
            devices.removeAll(where: { $0.mPeripheral.identifier.uuidString == peripheral.identifier.uuidString })
            devices.append(newEntity)
        }

        if let connectUUID = connectUUID, connectUUID == peripheral.identifier.uuidString {
            connectEntity(newEntity)
            self.connectUUID = nil
            stopSearchBle()
            return
        }
        if pMac != nil {
            if let blead = advertisementData["kCBAdvDataManufacturerData"] as? Data {
                if JL_BLEAction.otaBleMacAddress(pMac!, isEqualToCBAdvDataManufacturerData: blead) {
                    stopSearchBle()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: DispatchWorkItem(block: {
                        self.centerManager.connect(peripheral, options: [CBConnectPeripheralOptionEnableTransportBridgingKey: true])
                        self.pMac = nil
                    }))
                }
            }
        }
    }

    func centralManager(_: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error _: Error?) {
        if peripheral.identifier.uuidString == currentEntity?.mUUID {
            disConnectBlock?(peripheral.identifier.uuidString)
            disConnectBlock = nil
        }
        assist.assistDisconnectPeripheral(peripheral)
        assist.mCmdManager.mEntity = nil
        handleCbp = nil
        JLLogManager.logLevel(.DEBUG, content: "设备断开连接！")
    }

    func centralManager(_: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error _: Error?) {
        JLLogManager.logLevel(.DEBUG, content: "设备连接失败！")
    }
}

/// CBPeripheralDelegate
/// 在自定义蓝牙连接时，需要处理以下内容
/// - peripheral(_: didDiscoverServices error: Error?): 发现服务
/// - peripheral(_: didDiscoverCharacteristicsFor service: CBService, error: Error?): 发现特征
/// - peripheral(_: didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?): 更新通知
extension BleManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices _: Error?) {
        for service in peripheral.services! {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error _: Error?) {
        assist.assistDiscoverCharacteristics(for: service, peripheral: peripheral)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error _: Error?) {
        if SettingInfo.getPairEnable() {
            // 自定义蓝牙连接时，连上设备后需要进行设备认证
            assist.assistUpdate(characteristic, peripheral: peripheral) { isPaired in
                if isPaired {
                    self.handleCbp = peripheral
                    self.initTargetFeature(peripheral: peripheral)
                } else {
                    self.centerManager.cancelPeripheralConnection(peripheral)
                    self.connectTimeoutBlock?(false)
                }
            }
        } else {
            // 不需要认证时，直接回调成功
            handleCbp = peripheral
            initTargetFeature(peripheral: peripheral)
        }
    }

    func peripheral(_: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error _: Error?) {
        // 自定义连接时设备更新数据过来，需要通过此方法传入 SDK 处理
        assist.assistUpdateValue(for: characteristic)
    }

    /// 初始化目标特性
    private func initTargetFeature(peripheral: CBPeripheral) {
        assist.mCmdManager.cmdTargetFeatureResult { state, _, _ in
            if state != .success {
                self.connectTimeoutBlock?(false)
                return
            }
            let entity = self.devices.first(where: { $0.mUUID == peripheral.identifier.uuidString }) ?? JL_EntityM()
            entity.setBlePeripheral(peripheral)
            self.assist.mCmdManager.mEntity = entity

            self.connectTimeoutBlock?(true)

            let isAtt = self.discoverAttDevice[self.handleCbp!.identifier.uuidString] == nil ? false : true
            JLLogManager.logLevel(.DEBUG, content: "discoverAttDevice:\(self.discoverAttDevice)")

            self.connectTimeoutBlock = nil
            TimerHelper.stopTimer(timerID: &self.connectTimeoutID)
        }
    }
}
```

连接成功后，即可通过 `currentCmdMgr`（`JL_ManagerM`）访问各功能 Manager 开展业务，参见[02-架构与核心概念](02-CoreConcepts.md)。

## 大文件传输（连接后示例）

- **1. 获取设备持有的所有存储句柄**

```swift
// 获取设备持有的所有存储句柄
BleManager.shared.currentCmdMgr?.cmdGetSystemInfo(.COMMON) { [weak self] _, _, _ in
    guard let self = self,
          let manager = BleManager.shared.currentCmdMgr else { return }
    let deviceModel = manager.getDeviceModel()
    let cardInfo = deviceModel.cardInfo
    // 检查存储句柄是否在线
    if cardInfo.reservedAreaOnline == true {
        // 设置存储句柄
        manager.mFileManager.setCurrentFileHandleType(.reservedArea)
    }
}
```

- **2. 大文件传输**

```swift
// 假设传一张图片过去
let filePath = Bundle.main.path(forResource: "a", ofType: "png")

// 准备环境
BleManager.shared.currentCmdMgr?.mFileManager.cmdPreEnvironment(.bigFileTransmission) { status, _, _ in
    if status == .success {
        // 开始传输
        let tmpFileName = self.tmpMiddlePath + (self.filePath as NSString).lastPathComponent
        BleManager.shared.currentCmdMgr?.mFileManager.cmdBigFileData(filePath, withFileName: tmpFileName, result: { result, progress in
            switch result {
            case .transferStart, .transferDownload:
                DispatchQueue.main.async {
                    // TODO: 更新进度
                }
            case .transferEnd:
                // 传输结束
                break
            default:
                // 其他异常情况处理
                break
            }
        })
    }
}
```

更多文件操作细节参见[32-文件与存储](32-FileAndStorage.md)。
