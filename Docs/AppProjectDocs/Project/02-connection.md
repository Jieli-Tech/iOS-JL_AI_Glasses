# 02 扫描、连接与认证

> 所属层：连接层 ｜ 相关文档：[01 接入与架构](01-architecture.md)、[03 设备信息与能力配置](03-device-info-config.md)、[14 状态码与错误处理](14-status-errors.md)

本工程采用**外部蓝牙管理**：`CBCentralManager` 由 App 持有，`JL_Assist` 只负责协议通道。本文说明 AI 眼镜过滤、iOS 系统回连接管、多设备节点与认证失败处理。

---

## 2.1 涉及类

| 类 | 作用 |
|----|------|
| `CBCentralManager` | 系统蓝牙扫描与连接 |
| `JLDevicesAdv` / `JLAdvParse` | 解析广播包，识别 AI 眼镜 |
| `JL_EntityM` | 单台设备的模型（UUID、广播数据、RSSI、Manager） |
| `JL_Assist` | CoreBluetooth 与 SDK 的协议适配 |
| `JL_ManagerM` | 设备命令中心，由 `JL_Assist.mCmdManager` 持有 |
| `JL_HashPair` | 认证实现（由 `JL_Assist` 内部调用） |

---

## 2.2 广播过滤：只保留 AI 眼镜

`JL_AdvParse` 提供两套解析入口：

```objc
/// 解析完整广播字典
+ (NSDictionary *)bluetoothAdvData:(NSDictionary *)advertData RSSI:(NSNumber *)rssi;

/// 解析 ManufacturerData 为设备模型
+ (JLDevicesAdv *__nullable)advertDataToModel:(NSData *)basicData;
+ (JLDevicesAdv *__nullable)advertDataHexStrToModel:(NSString *)basicHexStr;
```

`JLDevicesAdv` 关键字段：

| 字段 | 类型 | 说明 |
|------|------|------|
| `uid` | `uint16_t` | 客户唯一标识 |
| `pid` | `uint16_t` | 产品唯一标识 |
| `type` | `JL_DeviceType` | 设备类型，AI 眼镜为 `JL_DeviceTypeAIGlasses` |
| `version` | `uint8_t` | 协议版本 |
| `variableData` | `NSData *` | 可变数据段 |

主工程过滤逻辑（[BleManager.swift](../../../../JL_AI_Glasses/Bluetooth/BleManager.swift)）：

```swift
private func isAIGlassesDevice(_ advertisementData: [String: Any]) -> Bool {
    guard let mfrData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else {
        return false
    }
    let model = JLDevicesAdv.advertData(toModel: mfrData)
    return model?.type == .aiGlasses
}
```

要点：

1. **必须有 ManufacturerData**。系统已连接设备通过 `retrieveConnectedPeripherals` 返回时没有广播数据，此路径不能做类型判断，需等 `didDiscover` 或历史记录兜底。
2. **先过滤再建 `JL_EntityM`**，避免把耳机/音箱加入扫描列表。
3. 广播解析只用于识别与展示，不参与连接后的能力判断；能力以 [03 设备配置](03-device-info-config.md) 为准。

---

## 2.3 `JL_EntityM`：设备模型

`JL_EntityM` 是连接层与业务层之间的设备句柄。常用字段：

| 字段 | 说明 |
|------|------|
| `mUUID` | iOS 分配的设备 UUID（跨会话不稳定） |
| `mPeripheral` | 当前 `CBPeripheral` |
| `mAdvData` | 广播原始数据 |
| `mRSSI` | 信号强度 |
| `mItem` | 设备显示名（可由历史记录恢复） |
| `mType` | `JL_DeviceType` |
| `mUID` / `mPID` | 客户/产品标识 |
| `mEdr` / `mBleAddr` | EDR 地址 / BLE 地址（OTA、回连用） |
| `mCmdManager` | 该设备的 `JL_ManagerM` |
| `mConnectWay` | `BLE` / `SPP` / `ATT` |
| `mIsAuth` | 是否完成认证（替代已弃用的 `mBLE_IS_PAIRED`） |
| `mScene` | 弹窗场景（未连接/已连接/回连中/不可连接） |

创建方式：

```swift
let entity = JL_EntityM()
entity.mUUID = peripheral.identifier.uuidString
entity.setBleItem(peripheral.name ?? "")
entity.setBlePeripheral(peripheral)
entity.mAdvData = manufacturerData
entity.mRSSI = rssi
```

> 不要直接给 `mPeripheral` 赋值，使用 `setBlePeripheral(_:)`，内部会同步 UUID 等派生字段。

---

## 2.4 `JL_Assist` 生命周期

`JL_Assist` 必须与 `CBPeripheralDelegate` 的每个回调一一对应：

| CoreBluetooth 回调 | `JL_Assist` 方法 |
|--------------------|------------------|
| `centralManagerDidUpdateState` | `assistUpdate(_ state: CBManagerState)` |
| `didDiscoverCharacteristicsFor` | `assistDiscoverCharacteristics(for:peripheral:)` |
| `didUpdateNotificationStateFor` | `assistUpdate(_:peripheral:result:)` |
| `didUpdateValueFor` | `assistUpdateValue(for:)` |
| `didDisconnectPeripheral` | `assistDisconnectPeripheral(_:)` |
| `didWriteValueFor` / `didIsReadyForWrite` | `assistDidReady()` |

主工程实现（[BleManager.swift](../../../../JL_AI_Glasses/Bluetooth/BleManager.swift)）：

```swift
func peripheral(_ peripheral: CBPeripheral,
                didDiscoverCharacteristicsFor service: CBService,
                error: Error?) {
    guard let node = deviceNodes[peripheral.identifier.uuidString] else { return }
    node.assistManager.assistDiscoverCharacteristics(for: service, peripheral: peripheral)
}

func peripheral(_ peripheral: CBPeripheral,
                didUpdateNotificationStateFor characteristic: CBCharacteristic,
                error: Error?) {
    guard let node = deviceNodes[peripheral.identifier.uuidString] else { return }
    node.assistManager.assistUpdate(characteristic, peripheral: peripheral) { isAuth in
        if isAuth {
            // 认证成功 → 查询设备信息
        } else {
            // 认证失败 → 主动断开，禁止自动重连
        }
    }
}
```

### 2.4.1 认证

- 开启方式：`assistManager.mAuthEnable = true`。
- 自定义密钥：`assistManager.mAuthKey`（16 字节）；为 `nil` 时使用默认密钥。
- 认证结果通过 `assistUpdate(_:peripheral:)` 的 `isAuth` 回调返回。
- 认证失败**不要重试**：重试无法通过，且会反复占用连接名额。主工程会标记 `intentionalDisconnectUUIDs` 并主动断开。

`JL_HashPair` 不直接出现在业务代码中，由 `JL_Assist` 内部调用；App 只需要正确处理 `isAuth`。

### 2.4.2 认证成功后的初始化

```swift
// 1. 绑定 entity
assistManager.mCmdManager.mEntity = entity

// 2. 查询基础能力
assistManager.mCmdManager.cmdTargetFeatureResult { state, _, _ in
    guard state == .success else { return }

    // 3. 拉取完整系统信息
    assistManager.mCmdManager.cmdGetSystemInfo(.COMMON) { state, _, _ in
        guard state == .success else { return }
        // 4. 标记就绪、落库、请求设备配置
    }
}
```

> `cmdTargetFeatureResult` 是后续所有业务的前提，连接后必须执行一次。详见 [03 设备信息与能力配置](03-device-info-config.md)。

---

## 2.5 连接状态

`JL_EntityM_Status` 是主工程 UI 与回连策略的唯一状态源：

| 值 | 含义 | 主工程处理 |
|----|------|-----------|
| `JL_EntityM_StatusBleOFF` | 蓝牙关闭/不可用 | 清理全部节点，通知 UI |
| `JL_EntityM_StatusConnectFail` | 连接失败 | 移除节点，按退避重连 |
| `JL_EntityM_StatusConnecting` | 正在连接 | UI 显示连接中 |
| `JL_EntityM_StatusConnectRepeat` | 重复连接 | 忽略重复请求 |
| `JL_EntityM_StatusConnectTimeout` | 连接超时 | 移除节点，重试 |
| `JL_EntityM_StatusConnectRefuse` | 连接被拒 | 停止本轮重试 |
| `JL_EntityM_StatusPairFail` | 认证失败 | 断开并禁止自动重连 |
| `JL_EntityM_StatusPairTimeout` | 认证超时 | 断开，等待下一轮 |
| `JL_EntityM_StatusPaired` | 已认证 | 进入设备初始化 |
| `JL_EntityM_StatusMasterChanging` | 主从切换 | 等待，不重复连接 |
| `JL_EntityM_StatusDisconnectOk` | 已断开 | 清理并决定是否回连 |
| `JL_EntityM_StatusNull` | 实体为空 | 视为无效请求 |

连接状态机：

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Connecting: connect(peripheral)
    Connecting --> Connected: didConnect
    Connected --> Authenticating: 发现特征并开启通知
    Authenticating --> Initializing: isAuth = true
    Authenticating --> Failed: isAuth = false
    Initializing --> Ready: 设备信息成功
    Initializing --> Failed: 设备信息失败
    Ready --> Disconnected: 系统断开
    Ready --> Disconnected: 主动断开
    Connecting --> Failed: 连接失败/超时
    Failed --> Idle: 清理节点
    Disconnected --> Idle: 清理节点
    Disconnected --> Connecting: 退避重连
```

---

## 2.6 iOS 回连策略（主工程重点）

iOS 的系统回连与 App 主动连接存在竞态。主工程按以下顺序处理，避免“设备已被系统连上，但 App 没有协议通道”。

### 2.6.1 触发来源

| 来源 | 触发点 | 处理 |
|------|--------|------|
| 扫描 | `scan()` | 同时调用 `retrieveConnectedPeripherals(withServices:)` 拉系统已连接设备 |
| 系统连接事件 | `connectionEventDidOccur(.peerConnected)` | 延迟 0.5s 后接管协议通道 |
| App 回前台 | `didBecomeActiveNotification` | 补一次系统设备检查 + 主动回连 |
| 蓝牙上电 | `centralManagerDidUpdateState(.poweredOn)` | 启动系统回连轮询（5s × 24） |
| 意外断开 | `didDisconnectPeripheral` | 按 `[2,4,8,15,30,30]` 秒退避重连 |

### 2.6.2 接管流程

```mermaid
flowchart TD
    A[收到系统已连接设备/连接事件] --> B{已解除配对?}
    B -- 是 --> Z[跳过]
    B -- 否 --> C{已有协议节点?}
    C -- 是 --> Z
    C -- 否 --> D{在当前用户历史记录中?}
    D -- 否 --> Z
    D -- 是 --> E{单设备模式且已有节点?}
    E -- 是 --> Z
    E -- 否 --> F[创建 Entity + Node]
    F --> G{peripheral.state == connected?}
    G -- 是 --> H[直接 discoverServices 接管]
    G -- 否 --> I[connect 并等待 didConnect]
    H --> J[认证 → 初始化]
    I --> J
```

关键实现：

- `handleSystemConnectedPeripheral(_:source:)`
- `startPeripheralSession(_:source:)`
- `schedulePeerConnectHandling(for:)`
- `startSystemReconnectPolling()`

### 2.6.3 为什么需要“延迟接管”

`.peerConnected` 到达时，系统链路刚建立，立即 `connect` / `discoverServices` 失败率高。主工程固定延迟 `peerConnectHandlingDelay = 0.5s` 再处理。

### 2.6.4 手动连接与自动回连互斥

| 状态 | 行为 |
|------|------|
| 用户点击连接 | 设置 `manualConnectUUID`，停止自动回连与扫描计时 |
| 手动连接中 | 自动回连让位；系统回连仍可接管 |
| 手动连接成功/失败 | `paired` / `pairFail` 后清除 `manualConnectUUID` |
| 手动连接看门狗 | 120s 未出结果 → 以 `pairTimeout` 收尾 |
| 配对看门狗 | 15s 未完成认证 → 主动断开并按超时处理 |

> 两个看门狗职责不同：手动连接看门狗保护“用户点击到出结果”的 UI 会话；配对看门狗保护“单次 BLE 连接”的协议阶段。

### 2.6.5 解除配对后的抑制

解除配对时先调用 `suppressSystemReconnect(uuid:)`，再断开并删库；否则系统会依据历史把设备重新拉回。该抑制仅内存态，App 重启后失效，需引导用户去系统设置忽略设备。

---

## 2.7 多设备管理

主工程用 `BleDeviceNode` 隔离每台设备：

```swift
class BleDeviceNode {
    let entity: JL_EntityM
    let assistManager: JL_Assist
    var connectionState: JL_EntityM_Status = .null
    var isReady = false
    var rssi = -100
    private(set) var chatManager: ChatManager?
}
```

| 能力 | 单设备模式 | 多设备模式 |
|------|-----------|-----------|
| 最大连接数 | 1 | 5 |
| 连接新设备 | 先断开当前设备 | 直接新增节点 |
| 自动回连顺序 | 按最后连接时间逐个尝试，成功即停 | 并行匹配历史设备 |
| 活跃设备 | 唯一 | 唯一，可切换 |
| AI 会话 | 每节点一个 | 每节点一个 |

实现入口：

- `BleManager.isSingleDeviceMode`
- `BleManager.setActiveDevice(_:)`
- `BleDeviceNode.startAIChatSession()` / `stopAIChatSession()`

---

## 2.8 CTKD / Transport Bridging

连接参数默认携带：

```swift
private let connectOptions: [String: Any] = [
    CBConnectPeripheralOptionEnableTransportBridgingKey: true
]
```

作用：BLE 与经典蓝牙共享配对结果，设备走 A2DP 音频时无需二次配对。

- 设备/固件不支持时可能表现为连接失败或无响应，可关闭该参数。
- `JL_BLEMultiple` 内部模式对应属性为 `enableTransportBridging`。

---

## 2.9 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 扫描不到 AI 眼镜 | 广播无 ManufacturerData，或类型不匹配 | 检查 `JLDevicesAdv.type`；系统已连接设备等 `didDiscover` |
| 反复连接失败 | 蓝牙刚上电链路未稳定 | 延迟 0.5s 再连接；启用系统回连轮询 |
| 连接成功但无数据 | 未调用 `assistDiscoverCharacteristics` 或未开启通知 | 逐项核对 `JL_Assist` 回调 |
| 认证一直失败 | 密钥不一致/设备已解绑 | 检查 `mAuthKey`；失败后不要重试 |
| 断线后不自动回连 | 被标记为主动断开/解除配对 | 检查 `intentionalDisconnectUUIDs`、`unpairedSuppressedUUIDs` |
| 同一设备出现两个节点 | 系统回连与扫描同时创建 | 以 `mUUID` 去重，先查 `deviceNodes` |
| iOS UUID 变化后历史匹配失败 | iOS UUID 跨会话不稳定 | 使用 `mUID`/名称/历史记录多级匹配 |

---

## 2.10 相关文档

- 设备初始化与能力：[03 设备信息与能力配置](03-device-info-config.md)
- 状态码：[14 状态码与错误处理](14-status-errors.md)
- 主工程实现：[BleManager.swift](../../../../JL_AI_Glasses/Bluetooth/BleManager.swift)、[BleDeviceNode.swift](../../../../JL_AI_Glasses/Bluetooth/BleDeviceNode.swift)
