# 01 接入与架构

> 所属层：接入层 ｜ 相关文档：[02 扫描、连接与认证](02-connection.md)、[13 日志与调试](13-logging.md)

本文说明 JL_AI_Glasses 采用的接入方式与分层结构。

---

## 1.1 运行环境

| 项 | 值 | 说明 |
|----|----|------|
| 主 Target | `JL_AI_Glasses` | UIKit + Swift，最低 iOS 15.0 |
| 包管理 | CocoaPods + 本地子工程 | `Podfile` 中 `platform :ios, '15.0'` |
| 蓝牙库 | `JL_BLEKit.xcodeproj` | 通过工程引用，按 scheme 产出各 framework |
| Xcode | 15.0 及以上 | 与 SDK 要求一致 |

> `AGENTS.md` 中历史最低版本写的是 iOS 13.0；当前工程实际构建配置（`IPHONEOS_DEPLOYMENT_TARGET`）为 **15.0**，与 SDK 要求一致。

---

## 1.2 框架依赖

主工程嵌入以下 framework / xcframework：

| 框架 | 工程路径 | 用途 |
|------|----------|------|
| `JL_BLEKit.framework` | `JL_BLEKit/JL_BLEKit.xcodeproj` | 设备通信与业务管理器 |
| `JL_AdvParse.framework` | 同上 | 广播包解析 |
| `JL_HashPair.framework` | 同上 | 设备认证 |
| `JL_OTALib.framework` | 同上 | 固件升级 |
| `JLLogHelper.framework` | 同上 | 日志 |
| `JLDialUnit.framework` | 同上 | 表盘/文件与存储 |
| `JLAudioUnitKit.xcframework` | `Frameworks/JLAudioUnitKit.xcframework` | Opus 编解码、PCM 播放 |
| `JLVideoTool.xcframework` | `Frameworks/JLVideoTool.xcframework` | 视频信息、缩略图、解码/转码 |
| `JLBmpConvertKit.framework` | `JL_BLEKit/JL_BLEKit.xcodeproj` | 图片转换（当前未使用） |

---

## 1.3 必要配置

### 1.3.1 权限

`Info.plist` 必须包含：

```xml
<key>NSBluetoothPeripheralUsageDescription</key>
<string>蓝牙权限</string>
<key>NSBluetoothAlwaysUsageDescription</key>
<string>蓝牙权限</string>
```

### 1.3.2 链接参数

- `Build Settings → Other Linker Flags` 添加 `-ObjC`（SDK 包含分类属性，缺失会导致运行时方法未找到）。
- 动态库全部勾选 **Embed & Sign**。
- `JL_BLEKit`、`JLBmpConvertKit` 需要系统 `libz.tbd`；`JLBmpConvertKit` 还依赖 `IMGKit.xcframework`、`libpng.xcframework`。

### 1.3.3 工程入口

| 入口 | 说明 |
|------|------|
| `JL_AI_Glasses/AppDelegate.swift` | 启动日志配置、网络预热、蓝牙权限回调 |
| `JL_AI_Glasses/MainViewController.swift` | 主容器、Tab、PC 从机模式监听 |
| `JL_AI_Glasses/Bluetooth/BleManager.swift` | 蓝牙连接总控 |
| `JL_AI_Glasses/Bluetooth/BleDeviceNode.swift` | 单设备节点，持有独立 `JL_Assist` |

---

## 1.4 两种蓝牙管理模式

SDK 支持两种接入方式：

| 模式 | 入口 | 特点 | 本工程 |
|------|------|------|--------|
| **内部蓝牙管理** | `JL_BLEMultiple` | SDK 自己扫描、连接、回连 | 未使用 |
| **外部蓝牙管理** | `JL_Assist` + 开发者自己的 `CBCentralManager` | 连接策略、过滤、回连完全由 App 控制 | **已使用** |

主工程选择外部管理的直接原因：

1. 需要按广播包类型只保留 AI 眼镜；
2. 需要处理 iOS 系统级回连（`retrieveConnectedPeripherals`、`CBConnectionEvent`）；
3. 需要单设备/多设备模式切换、手动连接与自动回连互斥；
4. 需要在同一进程内为每台设备维护独立的 `JL_Assist` 与 `JL_ManagerM`。

### 1.4.1 外部管理模式的数据流

```mermaid
flowchart LR
    CB[CBCentralManager] -->|发现/连接/回调| BM[BleManager]
    BM -->|节点管理| Node[BleDeviceNode]
    Node --> Assist[JL_Assist]
    Assist --> Manager[JL_ManagerM]
    Manager --> Biz[各业务 Manager]
    Manager -->|回包/通知| Assist
    Assist --> Node
    Node --> BM
    BM --> UI[RxSwift / UI]
```

`JL_Assist` 是协议适配层：把 CoreBluetooth 的服务发现、特征值读写、通知与断开事件转成 SDK 内部事件。App 不需要自己拼包。

### 1.4.2 默认服务与特征通道

`JL_Assist` 默认值如下，设备未做定制时无需手动赋值：

| 属性 | 默认值 | 用途 |
|------|--------|------|
| `mService` | `AE00` | 主服务 |
| `mRcsp_W` | `AE01` | 命令写 |
| `mRcsp_R` | `AE02` | 命令通知 |
| `mStreamWrite` | `AE03` | 流数据写 |
| `mStreamNotify` | `AE04` | 流数据通知 |

> 如果固件改过 UUID，需要在创建 `JL_Assist` 后重新赋值。

---

## 1.5 初始化顺序

```mermaid
sequenceDiagram
    participant App as AppDelegate
    participant BM as BleManager
    participant CB as CBCentralManager
    participant Node as BleDeviceNode
    participant Assist as JL_Assist
    participant Mgr as JL_ManagerM

    App->>App: 配置 JLLogManager
    App->>BM: BleManager.shared（首次访问）
    BM->>CB: init(delegate:)
    CB-->>BM: centralManagerDidUpdateState(.poweredOn)
    BM->>BM: startAutoConnect() / scan()
    Note over BM: 发现设备并匹配历史记录
    BM->>Node: 创建节点（持有 JL_Assist）
    Node->>Assist: JL_Assist()；mAuthEnable = true
    BM->>CB: connect(peripheral)
    CB-->>BM: didConnect
    BM->>CB: discoverServices(nil)
    CB-->>BM: didDiscoverCharacteristics
    BM->>Assist: assistDiscoverCharacteristics(for:peripheral:)
    CB-->>BM: didUpdateNotificationState
    BM->>Assist: assistUpdate(characteristic, peripheral:) { isAuth }
    alt 认证成功
        BM->>Mgr: cmdTargetFeatureResult
        Mgr-->>BM: 设备基础能力
        BM->>Mgr: cmdGetSystemInfo(.COMMON)
        Mgr-->>BM: 设备完整状态
        BM->>BM: isReady = true
        BM->>Node: startAIChatSession()
        BM->>BM: 请求 JLDeviceConfig 能力配置
    else 认证失败
        BM->>CB: cancelPeripheralConnection
    end
```

要点：

1. **认证成功不是就绪**。只有 `cmdTargetFeatureResult` 与 `cmdGetSystemInfo(.COMMON)` 都成功，才把节点标记为 `isReady`。
2. 设备信息成功后才创建设备级 AI 会话（`ChatManager`），避免在能力未确认时接受设备请求。
3. 若 `JLModel_Device.isSupportDevConfigInfo == true`，继续请求 `JLDeviceConfigAIGlasses` 能力配置；配置未回来前，AI/翻译等入口按“放行 + 命令兜底”处理，避免误拒。

对应实现：[BleManager.swift](../../../../JL_AI_Glasses/Bluetooth/BleManager.swift) 的 `initDeviceNode(_:peripheral:)`。

---

## 1.6 主工程分层

| 层 | 目录 | 职责 |
|----|------|------|
| 连接层 | `JL_AI_Glasses/Bluetooth/` | 扫描、连接、认证、回连、设备节点 |
| 设备能力层 | `Modules/Glasses/ViewModel/` | 设备初始化、录音/录像服务、存储、OTA 页面状态 |
| 对话编排层 | `TransferHelper/ChatManager/` | 设备事件桥接、ASR/LLM/TTS 管线、Function Calling |
| 翻译层 | `Modules/Glasses/FaceToFaceTranslation/`、`SimultaneousInterpretation/`、`TransferHelper/AST/` | 面对面、同声、录音翻译 |
| 媒体层 | `Modules/Album/`、`Bluetooth/DeviceFile/` | 设备文件下载、OPUS 解码、相册/视频播放 |
| 数据层 | `DataBase/` | 设备历史、会话、翻译记录 |
| 展示层 | `Modules/`、`Basics/` | UIKit + RxSwift + SnapKit |

---

## 1.7 多设备模型

主工程默认单设备模式，可通过 `BleManager.isSingleDeviceMode` 切换为多设备（最多 5 台）。

- **每台设备**：独立 `JL_EntityM`、独立 `JL_Assist`、独立 `JL_ManagerM`、独立 `ChatManager`。
- **活跃设备**：`activeDeviceUUID` 唯一；UI 与翻译/对话默认操作活跃设备。
- **能力缓存**：`JLDeviceConfig` 按设备 UUID 缓存，业务层必须用带 UUID 的查询接口，不能用无 UUID 的全局对象。
- **设备历史**：`DeviceDatabaseManager` 按当前登录用户隔离；切换用户时清空回连缓存。

详见 [02 扫描、连接与认证](02-connection.md)。

---

## 1.8 线程与回调约定

| 来源 | 线程 | 处理建议 |
|------|------|----------|
| `JLLogManager` | 调用线程 | 可在任意线程调用 |
| `JL_Assist` 回调 | CoreBluetooth 回调队列（主队列，工程中 `queue: nil`） | 直接更新状态即可 |
| `JL_ManagerM` 命令回调 | SDK 内部队列 | 切主线程后再更新 UI |
| `JLAVControlManager` 回调 | SDK 内部队列 | 切主线程 |
| `JLAudioUnitKit` 编解码回调 | `JLOpusFormat.callBackQueue` / 默认主线程 | 大文件解码建议自定义串行队列 |
| `JLVideoTool` 缩略图 | 内部队列 | 回调后切主线程更新 UI |

主工程统一用 `DispatchQueue.main.async` 或 `observe(on: MainScheduler.instance)` 收口。

---

## 1.9 相关文档

- 连接细节：[02 扫描、连接与认证](02-connection.md)
- 设备能力：[03 设备信息与能力配置](03-device-info-config.md)
- 日志配置：[13 日志与调试](13-logging.md)
