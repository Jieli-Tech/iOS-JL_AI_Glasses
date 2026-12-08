# 连接细节参考

> 所属层：模块参考层 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md) ｜ 相关文档：[JLBLEKitDoc 快速开始](01-JLBLEKitDoc.md)、[JLDeviceConfig](31-JLDeviceConfig.md)、[JL_AdvParse](44-JL_AdvParse.md)、[JL_HashPair](45-JL_HashPair.md)

本篇是连接链路的 API 级参考，聚焦「扫描 → 连接 → 会话就绪 → 多设备 → 重连/断开」全流程中每个类的具体接口用法。会话模型、事件模式等概念性内容见 [02-架构与核心概念](02-CoreConcepts.md)，本篇不再重复。

读完本篇你将能够：

1. 用 `JL_BLEMultiple` 完成设备扫描、过滤与连接，并正确处理各类连接状态回调。
2. 用 `JL_Assist` 以自定义服务 UUID / 自建蓝牙管理器的方式接入设备。
3. 理解 `JL_EntityM` 与 `JL_ManagerM` 的会话关系，连接成功后正确取用命令通道。
4. 用 `JLConnectWaySwitcher` 在 BLE / 经典蓝牙 / GATT Over BR/EDR 之间切换通讯方式。
5. 按 UUID 隔离管理多台设备，并实现历史设备回连与安全断开。

## 一、类职责总览

| 类 | 所属层次 | 职责 | 典型入口 |
|---|---|---|---|
| `JL_BLEMultiple` | 扫描与多设备管理 | 蓝牙扫描、设备过滤、连接/断开调度、历史记录管理 | `scanStart`、`connectEntity:Result:` |
| `JL_Assist` | 自定义接入 | 自建蓝牙管理器时承接 CoreBluetooth 回调，产出命令中心 | `assistUpdateState:` 等转发方法 |
| `JL_EntityM` | 设备实体 | 承载一台设备的全部会话信息（外设、地址、电量、认证状态） | `mCmdManager`、`mUUID` |
| `JL_ManagerM` | 命令中心 | 会话内所有业务 Manager 的持有者，命令打包与系统信息 | `getDeviceModel`、`cmdGetSystemInfo:Result:` |
| `JLConnectWaySwitcher` | 通讯方式切换 | 在 BLE / SPP / GATT Over BR/EDR 间切换 | `communicationWithManager:Mode:Result:` |
| `JL_FunctionBaseManager` | 业务 Manager 基类 | 各功能 Manager 的公共基类，关联设备模型与命令中心 | `deviceModel`、`centerManagerM` |
| `JLModel_Device` | 设备信息模型 | 连接后由设备信息填充的数据模型 | `getDeviceModel` |
| `JLModelCardInfo` / `JLModelDevFunc` | 子模型 | 存储卡信息 / 设备功能支持位 | 见「模型字段速查」 |

## 二、连接全流程

### 1. 配置并启动扫描（JL_BLEMultiple）

`JL_BLEMultiple` 直接实例化即可使用，连接前的关键配置集中在扫描前完成：

```objc
#import <JL_BLEKit/JL_BLEKit.h>

JL_BLEMultiple *multiple = [[JL_BLEMultiple alloc] init];

/*--- 设备过滤与认证 ---*/
multiple.BLE_FILTER_ENABLE = YES;                       // 开启广播过滤（只保留杰理设备）
multiple.bleDeviceTypeArr  = @[@(JL_DeviceTypeTWS),
                               @(JL_DeviceTypeWatch)];  // 只关注的目标设备类型
multiple.allowEmptyBleName = NO;                        // 不允许广播名为空的设备
multiple.authEnable        = YES;                       // 开启设备认证
multiple.authKey           = pairedKeyData;             // 配对码（NSData）
multiple.emableHash        = YES;                       // hash 适配配置，默认开启
multiple.enableTransportBridging = YES;                 // CTKD 连接参数（Transport Bridging），默认开启

/*--- 连接参数 ---*/
multiple.BLE_TIMEOUT = 5;                               // 连接超时时间（秒）

/*--- 扫描池参数（可选，均有默认值）---*/
multiple.maxDiscoverDevices = 30;                       // 扫描列表上限
multiple.minRSSIThreshold   = -90;                      // 最小信号强度阈值（dBm）
multiple.maxEntityPoolSize  = 50;                       // 对象池最大保留设备数
multiple.maxEntityCacheTime = 300;                      // 设备缓存时间（秒）
multiple.minScanInterval    = 1.0;                      // 最小扫描间隔（秒）

/*--- 启动扫描 ---*/
[multiple scanStart];
```

扫描控制三件套：`scanStart` 开始、`scanContinue` 继续搜索、`scanStop` 停止。`versionOfSDK` 可获取当前 SDK 版本号。

#### 连接参数：Transport Bridging（CTKD）

`JL_BLEMultiple` 在 iOS 13.0 及以上连接设备时，默认会携带 `CBConnectPeripheralOptionEnableTransportBridgingKey`，用于支持 CTKD 协议的设备建立 GATT over EDR 链路。

部分设备/固件不支持该连接参数，表现为连接无响应或直接失败。此时可将开关置为 `NO`，SDK 将只保留 `CBConnectPeripheralOptionNotifyOnDisconnectionKey`：

```objc
multiple.enableTransportBridging = NO;   // 关闭 CTKD 连接参数，兼容不支持该参数的设备
```

| 属性 | 默认值 | 说明 |
|---|---|---|
| `enableTransportBridging` | `YES` | `YES` 时连接携带 `CBConnectPeripheralOptionEnableTransportBridgingKey`；`NO` 时不携带。修改后在下次搜索/连接时生效，对已建立的连接无影响 |

> 提示：该参数仅作用于 `JL_BLEMultiple` 的 SDK 蓝牙连接（`connectEntity:Result:`、`connectEntityWithAdvMac:Result:`、`connectEntityForMac:Result:`）。使用 `JL_Assist` 自建蓝牙管理器时，连接参数由业务侧自行传入，不受此开关控制。

### 2. 处理扫描结果（通知驱动）

`JL_BLEMultiple` 通过 `NSNotification` 广播扫描与连接事件，业务侧在扫描前注册监听：

| 通知名 | 触发时机 | 携带对象（`object`） |
|---|---|---|
| `kJL_BLE_M_FOUND` | 发现设备列表有更新 | `blePeripheralArr`（全部已发现实体） |
| `kJL_BLE_M_FOUND_SINGLE` | 新发现一台设备 | 新发现的 `JL_EntityM` |
| `kJL_BLE_M_ON` | 蓝牙开启 | `NSNumber` |
| `kJL_BLE_M_OFF` | 蓝牙关闭（含不支持/未授权等） | `NSNumber` |
| `kJL_BLE_M_ENTITY_CONNECTED` | 连接成功 | `CBPeripheral` |
| `kJL_BLE_M_ENTITY_DISCONNECTED` | 连接断开 | `CBPeripheral` |
| `kJL_BLE_M_EDR_CHANGE` | 经典蓝牙输出通道变化 | — |
| `kJL_BLE_M_SAVE_BLEADDR` | 存储经典蓝牙地址 | — |
| `kJL_BLE_M_ANCS_UPDATE` | 设备 ANCS 权限变更 | — |

```objc
[[NSNotificationCenter defaultCenter] addObserver:self
                                         selector:@selector(onFoundSingle:)
                                             name:kJL_BLE_M_FOUND_SINGLE
                                           object:nil];

- (void)onFoundSingle:(NSNotification *)note {
    JL_EntityM *entity = note.object;
    // 按 mUUID 去重后展示到设备列表
}
```

Swift 侧等价写法：

```swift
NotificationCenter.default.addObserver(forName: NSNotification.Name(kJL_BLE_M_FOUND_SINGLE),
                                       object: nil, queue: .main) { note in
    guard let entity = note.object as? JL_EntityM else { return }
    // 更新设备列表 UI
}
```

### 3. 建立连接与状态回调

扫描列表中选中目标实体后发起连接，结果通过 `JL_EntityM_STATUS_BK` 回调返回：

```objc
[multiple connectEntity:entity
                 Result:^(JL_EntityM_Status status) {
    switch (status) {
        case JL_EntityM_StatusPaired:        /* 已配对，会话可用 */   break;
        case JL_EntityM_StatusConnecting:    /* 正在连接 */          break;
        case JL_EntityM_StatusConnectFail:   /* 连接失败 */          break;
        case JL_EntityM_StatusConnectTimeout:/* 连接超时 */          break;
        case JL_EntityM_StatusConnectRefuse: /* 被拒绝 */            break;
        case JL_EntityM_StatusPairFail:      /* 配对失败 */          break;
        case JL_EntityM_StatusPairTimeout:   /* 配对超时 */          break;
        case JL_EntityM_StatusMasterChanging:/* 正在主从切换 */      break;
        case JL_EntityM_StatusDisconnectOk:  /* 已断开成功 */        break;
        case JL_EntityM_StatusBleOFF:        /* 蓝牙未开启 */        break;
        default: break;
    }
}];
```

要点：

1. **`JL_EntityM_StatusPaired` 才代表会话完全可用**，此时 `entity.mIsAuth` 为 `YES`，实体与命令中心均已完成关联。
2. 配对/认证相关的开关与密钥也可在实体上单独设置：`mAuthEnable`、`mAuthKey`；是否已认证通过 `mIsAuth` 读取。
3. 实体的 `mRSSI`、`mType`、`mPower` 系列、充电状态系列（`isCharging` 等）在扫描与连接过程中持续更新，可直接用于列表展示。
4. 连接建立期间可通过 `BLE_IS_CONNECTING` 与 `connectingEntity` 查询「是否有设备正在连接」以及「当前正在连接的实体」。
5. **GATT Over BR/EDR 设备的连接时机**：这类设备的链路建立依赖系统经典蓝牙。设备重启（如改名后自动重启）会让经典蓝牙链路暂时断开，此时若立即发起连接会因链路未就绪而收不到连接回调。SDK 会在系统通知经典蓝牙链路恢复后，等待约 500ms 让链路就绪，再自动补发一次连接请求（每个连接周期最多一次）；等待期间不计入连接超时。业务侧无需额外处理，但**不要**在收到「已断开」通知的同一时刻密集重复调用 `connectEntity:Result:`，请以回调返回的状态为准决定是否重试。

```mermaid
sequenceDiagram
    participant App as 业务层
    participant SDK as JL_BLEMultiple
    participant OS as 系统蓝牙
    participant Dev as GATT Over BR/EDR 设备

    Dev->>OS: 重启，经典蓝牙链路断开
    SDK-->>App: 连接状态变更（已断开）
    App->>SDK: connectEntity:Result:
    SDK->>OS: connectPeripheral:
    Note over OS,Dev: 设备仍在重启，链路未就绪，连接无回调
    Dev->>OS: 重启完成，经典蓝牙链路恢复
    OS->>SDK: connectionEventDidOccur（PeerConnected）
    Note over SDK: 暂停连接计时
    SDK->>SDK: 等待 500ms，让链路就绪
    SDK->>OS: 补发 connectPeripheral:（仅一次，重新计满预算）
    OS->>SDK: didConnectPeripheral
    SDK->>Dev: 服务发现 / 通道准备 / 配对
    SDK-->>App: 回调 StatusPaired
```

### 4. 会话就绪：取用命令通道与设备信息

连接成功后，一切业务从实体的命令中心开始：

```objc
// 1. 取命令中心（一个实体对应一个命令中心）
JL_ManagerM *manager = entity.mCmdManager;

// 2. 查询设备信息，设备信息返回后 SDK 会填充设备模型
[manager cmdGetSystemInfo:JL_FunctionCodeBT Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 3. 读取设备模型（连接信息、版本、电量、能力位等都在这里）
JLModel_Device *device = [manager getDeviceModel];   // 原始模型
JLModel_Device *copy   = [manager outputDeviceModel];// 拷贝出的快照
```

说明：

1. `getDeviceModel` 与 `outputDeviceModel` 分别返回原模型与拷贝模型；需要长期持有或跨线程比较时用拷贝版本。
2. 命令中心默认超时由 `defaultTimeout` 控制，超时的命令会以无响应状态回调，业务侧据此提示重试。
3. 系统信息查询存在「全获取」与「选择性获取」两组接口（`cmdGetSystemInfo:Result:` / `cmdGetSystemInfo:SelectionBit:Result:`），对应的结果收尾接口分别为 `cmdGetSystemInfoResult` / `cmdGetSystemInfoResult_1`，注意成对使用。
4. 「设备支持哪些功能」由设备配置决定，连接后请先通过 [JLDeviceConfig](31-JLDeviceConfig.md) 读取能力位再展示功能入口。
5. `JL_ManagerM` 上的系统级通知（如设备主动上报的系统信息）以字典外抛，键为 `kJL_MANAGER_KEY_UUID`（来源设备 UUID）与 `kJL_MANAGER_KEY_OBJECT`（外抛对象），多设备场景务必先按 UUID 分发。
6. 命令中心下的各功能 Manager（`mFileManager`、`mSystemEQ` 等）均继承自 `JL_FunctionBaseManager`，自带 `mBLE_UUID` / `mBLE_NAME` / `deviceModel` / `centerManagerM`，可据此追溯所属会话。

### 5. 切换连接方式（JLConnectWaySwitcher）

对支持多通讯方式的设备，可在当前会话上直接请求切换通讯方式，结果以 `Result` 回调返回：

| 通讯方式 | 枚举值 | 说明 |
|---|---|---|
| BLE | `JLCommunicationModeBle` | 低功耗蓝牙连接 |
| SPP | `JLCommunicationModeSpp` | 经典蓝牙连接 |
| GATT Over BR/EDR | `JLCommunicationModeGOE` | 经典蓝牙上的 GATT 连接 |

```objc
[JLConnectWaySwitcher communicationWithManager:manager
                                          Mode:JLCommunicationModeGOE
                                        Result:^(BOOL ret) {
    // ret 为 YES 表示切换成功
}];
```

设备是否支持 GATT Over BR/EDR 以设备信息为准（`JLModel_Device.isSupportGOE` / `isUseGOE`），切换前先检查能力位。实体当前所处的连接方式可通过 `mConnectWay`（`JLEntityConnectType`：BLE / SPP / ATT）读取。

### 6. 自定义服务 UUID 接入（JL_Assist）

当 App 需要自建 `CBCentralManager` / `CBPeripheral` 管理逻辑（例如已有一套蓝牙框架、或设备使用非默认的服务与通道 UUID）时，用 `JL_Assist` 承接：它不负责扫描与建连，只要求宿主把 CoreBluetooth 的回调转发进来，并在内部产出命令中心。

```objc
/*--- 1. 创建并按设备实际 UUID 配置 ---*/
JL_Assist *assist = [[JL_Assist alloc] init];
assist.mService     = @"<设备服务 UUID>";        // 服务号
assist.mRcsp_W      = @"<命令写通道 UUID>";      // 命令【写】通道
assist.mRcsp_R      = @"<命令读通道 UUID>";      // 命令【读】通道
assist.mStreamWrite = @"<流数据写通道 UUID>";    // 流数据写通道
assist.mStreamNotify= @"<流数据通知通道 UUID>";  // 流数据通知通道
assist.mAuthEnable  = YES;                       // 是否需要设备认证
assist.mAuthKey     = pairedKeyData;             // 设备认证密钥
```

```objc
/*--- 2. 在自建 centralManager / peripheral 的代理中转发回调 ---*/
- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    [self.assist assistUpdateState:central.state];
}

- (void)peripheral:(CBPeripheral *)peripheral didDiscoverServices:(NSError *)error {
    for (CBService *service in peripheral.services) {
        [self.assist assistDiscoverCharacteristicsForService:service Peripheral:peripheral];
    }
}

- (void)peripheral:(CBPeripheral *)peripheral didUpdateValueForCharacteristic:(CBCharacteristic *)characteristic error:(NSError *)error {
    [self.assist assistUpdateValueForCharacteristic:characteristic];
}

- (void)peripheral:(CBPeripheral *)peripheral didWriteValueForCharacteristic:(CBCharacteristic *)characteristic error:(NSError *)error {
    [self.assist assistDidReady];
}

- (void)peripheral:(CBPeripheral *)peripheral didDisconnectPeripheral:(NSError *)error {
    [self.assist assistDisconnectPeripheral:peripheral];
}
```

```objc
/*--- 3. 通道就绪回调（通知使能结果即配对/认证结果）---*/
- (void)peripheral:(CBPeripheral *)peripheral didUpdateNotificationStateForCharacteristic:(CBCharacteristic *)characteristic error:(NSError *)error {
    [self.assist assistUpdateCharacteristic:characteristic
                                 Peripheral:peripheral
                                     Result:^(BOOL isPaired) {
        if (isPaired) {
            // 认证通过，取命令中心开始业务
            JL_ManagerM *manager = self.assist.mCmdManager;
        }
    }];
}
```

要点：

1. `assistUpdateCharacteristic:Peripheral:Result:` 的 `Result` 回调携带配对/认证结果（`JL_Assist_BK`），是自定义接入路径上判断「会话可用」的时机。
2. 若设置了 `mDelegate`（`JL_AssistDelegate`），发出的数据都会经 `assistDidWriteData:`（可选实现 `assistDidWriteStreamData:`）回调交由宿主自行发送，内部不再处理。
3. `mLimitMtu` / `mMaxMtu` 用于收发分包控制；`mLogData` 开启裸数据打印，仅排障时使用。
4. Swift 完整接入示例参见 [JLBLEKitDoc 快速开始](01-JLBLEKitDoc.md)。

## 三、多设备管理（UUID 隔离）

库内的多设备原则：**一台设备 = 一个 `JL_EntityM` = 一个 `JL_ManagerM`**，以 `mUUID` 为主键隔离。

1. **会话集合**：`JL_BLEMultiple.blePeripheralArr`（已发现）、`bleConnectedArr`（已连接）分别保存多台实体；已连接的 ATT 设备单独在 `bleAttDevices` 中。
2. **主键与查找**：实体的 `mUUID` 来自系统外设标识；通过 `makeEntityWithUUID:` 可按 UUID 直接构造/获取实体，用于无扫描的直连场景。
3. **按 UUID 分发通知**：命令中心外抛的通知字典中带 `kJL_MANAGER_KEY_UUID`，多设备页面应先取 UUID 再路由到对应会话。
4. **配置按会话隔离**：设备模型（`getDeviceModel`）、存储句柄、能力位缓存等都挂在各自命令中心下，跨设备不可混用；页面切换设备时重新获取。
5. **连接互斥**：扫描管理器以单一实体跟踪连接过程（`BLE_IS_CONNECTING` / `connectingEntity`），同一时刻只应对一台设备发起连接流程。
6. **对象池**：`maxEntityPoolSize` / `maxEntityCacheTime` 控制历史实体保留数量与时长，避免长期扫描导致对象堆积。

## 四、重连与断开

### 历史设备回连

库提供三条回连路径，按已知信息选择：

```objc
/*--- 路径一：按历史 UUID 回连（推荐，可附带是否继续搜索）---*/
[multiple getEntityWithSearchUUID:historyUuid
                    SearchStatus:YES
                          Result:^(JL_EntityM *entity) {
    if (entity) {
        [multiple connectEntity:entity Result:^(JL_EntityM_Status status) {}];
    }
}];

/*--- 路径二：按设备 Mac 地址回连 ---*/
[multiple connectEntityForMac:macAddress Result:^(JL_EntityM_Status status) {}];

/*--- 路径三：按广播报中的蓝牙地址回连（要求数据结构为杰理标准格式）---*/
[multiple connectEntityWithAdvMac:advMac Result:^(JL_EntityM_Status status) {}];
```

回连出的实体 `isFrom_HISTROY` 为 `YES`；`updateHistoryRename:withUuid:` 用于把用户改名同步进历史记录。**删除绑定设备后调用 `cleanHistoryDeviceCache` 清理历史**，否则历史回连可能出现信息为空。

### 断开连接

```objc
[multiple disconnectEntity:entity
                    Result:^(JL_EntityM_Status status) {
    // JL_EntityM_StatusDisconnectOk 表示已断开成功
}];
```

断开与异常断开的注意事项：

1. 无论是主动断开还是蓝牙关闭导致的被动断开，都会收到 `kJL_BLE_M_ENTITY_DISCONNECTED`（携带 `CBPeripheral`），可结合 `kJL_BLE_M_OFF` 区分「设备断开」与「蓝牙被关」。
2. 蓝牙关闭时库会释放全部已连接实体并复位连接标志，业务侧应在此时清空会话 UI 状态。
3. 断开后应清理该会话上的代理与通知监听、终止进行中的传输任务（文件、录音、大数据等），再决定是否回连。
4. OTA 期间的断开重连由 `otaFuncWithEntityM:withFilePath:Result:` 流程与 `setOtaReconnectBleAddr:` 负责，业务侧不要在 OTA 过程中手动断开。

## 五、模型字段速查

> 仅列出当前版本可用的字段；已标记废弃的旧字段（OTA 状态、存储句柄、EQ、播放、闹钟、灯光等）不再列出，请分别改用 `JL_OTAManager`、`JLModelCardInfo` 及各功能 Manager。

### JLModel_Device（设备信息模型，由 `getDeviceModel` 获取）

| 分组 | 字段 | 说明 |
|---|---|---|
| 身份与版本 | `mBLE_UUID` | 设备 UUID |
| | `versionProtocol` / `versionFirmware` / `versionUBoot` | 协议 / 固件 / uboot 版本 |
| | `sdkType` | SDK 类型（`JL_SDKType`，含 TWS/手表/音箱/Dongle 等） |
| | `pidvid` / `platform` / `license` | 厂商 ID / 平台类型 / 平台序列号 |
| | `authKey` / `proCode` | 授权 Key / 授权 Code |
| | `customizeInfo` | 自定义版本信息 |
| 连接与传输 | `btAddr` / `bleAddr` | 经典蓝牙地址 / BLE 地址 |
| | `getMtu` / `sendMtu` | 单包收 / 发的最大字节数 |
| | `isSupportGOE` / `isUseGOE` | 是否支持 / 优先使用 GATT Over BR/EDR |
| | `btStatus` | 经典蓝牙状态 |
| | `isSyncVoice` | 是否支持音量同步 |
| 电量与音量 | `battery` / `isBatteryCharging` | 系统电量 / 是否充电中 |
| | `lowBattery` | 允许升级资源的最低电量 |
| | `currentVol` / `mediaVol` / `callVol` / `maxVol` | 当前 / 媒体 / 通话 / 最大音量 |
| 功能状态 | `currentFunc` | 当前所处模式（`JL_FunctionCode`） |
| | `funcOnlineStatus` | USB、SD、LineIn、网络电台在线状态 |
| | `deviceFuncs` | 设备功能支持位（`JLModelDevFunc`，见下） |
| | `mCallType` | 通话状态（`JL_CALLType`） |
| | `gameType` / `isSupportGameModel` | 游戏模式状态 / 支持位 |
| | `searchType` / `karaokeType` / `karaokeEQType` | 查找设备 / 卡拉OK / 音效调节支持位 |
| | `flashType` / `ancType` / `audioFileType` | 外挂Flash / ANC / 音频文件传输支持位 |
| | `isSupportLog` / `isSupportDhaFitting` | 日志获取 / 辅听验配支持位 |
| | `isSupportDevConfigInfo` / `isSupportAutoANC` / `isSupportMultiChannelVolume` | 设备配置信息 / 自适应ANC / 多通道音量支持位 |
| | `otaBleAllowConnect` / `bleOnly` / `bootLoaderType` / `md5Type` | OTA 相关能力描述 |
| | `fasheEnable` / `fasheType` | 发射模式支持位 / 当前状态 |
| | `typeSupport` | 目录浏览所支持的音频解码格式 |
| 存储 | `cardInfo` | 存储卡信息（`JLModelCardInfo`，见下） |
| | `currentFileHandleType` / `currentCardType` | 当前文件传输句柄类型 / 存放位置 |
| | `fileSubcontractTransferCrc16Type` / `readFileInNewWayType` / `smallFileWayType` | 文件传输方式支持位 |
| | `flashInfo` / `devPinMultiplex` | 外挂Flash 信息 / 引脚复用标志 |
| 其他 | `errReason` | 错误原因 |
| | `pitchLow` / `pitchHigh` | 低音 / 高音 |
| | `dhaFitInfo` / `dhaFitSwitch` / `dhaFittingList` | 验配信息 / 开关 / 通道增益数组 |

### JLModelCardInfo（存储卡信息，`device.cardInfo`）

| 字段 / 方法 | 说明 |
|---|---|
| `version` | 版本信息 |
| `cardArray` | 存储卡在线数组（只读） |
| `usbOnline` / `sd0Online` / `sd1Online` / `lineInOnline` | 各存储器在线状态 |
| `flashOnline` / `flash2Online` / `flash3Online` / `reservedAreaOnline` | 各 Flash 区在线状态 |
| `usbHandle` / `sd0Handle` / `sd1Handle` / `flashHandle` / `flash2Handle` / `flash3Handle` / `reservedAreaHandle` | 各存储器文件句柄 |
| `isComplex` | 是否处于设备复用状态 |
| `cardInfos` | 卡在线数组（元素类型 `JLCardInfo`：`type` / `isOnline` / `handle`） |
| `hasStorageCard` | 是否具备存储卡在线 |
| `getCardHandle:` | 按存储卡类型获取句柄 |

> 句柄会随存储器插拔变化，每次文件操作前重新获取（参见 [32-文件与存储](32-FileAndStorage.md)）。

### JLModelDevFunc（设备功能支持位，`device.deviceFuncs`）

| 字段 | 说明 |
|---|---|
| `currentModel` | 当前模式 |
| `isSupportEDR` | 是否支持蓝牙（EDR） |
| `isSupportDevMusic` / `isSupportDevRTC` / `isSupportDevLineIn` / `isSupportDevFm` | 音乐 / 闹钟 / LineIn / FM 支持位 |
| `isSupportDevLight` / `isSupportDevFMTX` / `isSupportDevEQ` | 氛围灯 / 发射频点 / EQ 支持位 |
| `isSupportSPDIF` / `isSupportPCServer` | SPDIF / PC Server 支持位（只读） |
| `isShowOfflineFunc` | 是否显示不在线的功能入口 |
| `isSupportUSB` / `isSupportSD0` / `isSupportSD1` / `isSupportNetRadio` | USB / SD0 / SD1 / 网络电台支持位 |

## 六、常见问题

**Q1：扫描不到目标设备？**
依次检查：`BLE_FILTER_ENABLE` 是否过滤掉了非杰理广播；`bleDeviceTypeArr` 是否包含了目标 `JL_DeviceType`；设备广播名是否为空而 `allowEmptyBleName` 为 `NO`；`minRSSIThreshold` 是否设置得过高；以及 `kJL_BLE_M_OFF` 是否提示蓝牙未开启。

**Q2：连接超时或被拒绝？**
先用 `BLE_TIMEOUT` 确认超时预算是否足够；`JL_EntityM_StatusConnectRefuse` 通常对应设备正被占用或正在回连，可结合实体的连接场景状态（`mScene` / `mWatchScene`）给出「设备占用 / 正在回连 / 需进入配对模式」等提示，再引导用户重试。

**Q3：配对/认证失败？**
确认 `authEnable`（或实体的 `mAuthEnable`）与设备端约定一致，`authKey` 为约定的配对码数据；认证算法相关的适配开关见 `emableHash`，配套说明参见 [JL_HashPair](45-JL_HashPair.md)。

**Q3-1：连接无响应、设备不支持 CTKD？**
SDK 连接默认携带 `CBConnectPeripheralOptionEnableTransportBridgingKey`。若设备/固件不支持该参数（连接无回调、长时间无响应），将 `enableTransportBridging` 置为 `NO` 后重新搜索连接。

**Q4：通知里拿到的是 `CBPeripheral`，怎么还原成实体？**
取 `peripheral.identifier.UUIDString` 后调用 `makeEntityWithUUID:` 获取实体，再经 `mCmdManager` 进入业务；多设备时先按 UUID 分发。

**Q5：多台设备数据串扰？**
检查是否把 A 设备的 `JL_ManagerM` 用在了 B 设备页面：设备模型、存储句柄、能力位都挂在各自命令中心下；系统级通知必须按字典里的 `kJL_MANAGER_KEY_UUID` 路由。

**Q6：切换连接方式失败？**
先确认设备信息中 `isSupportGOE` 为真；切换是向当前会话发起的请求，失败时以 `Result` 回调返回 `NO`，等待回调结果后再重试或继续其他业务。

**Q7：删除绑定设备后回连信息为空？**
调用 `cleanHistoryDeviceCache` 清理历史缓存后重新扫描绑定；改名过的设备记得用 `updateHistoryRename:withUuid:` 同步。
