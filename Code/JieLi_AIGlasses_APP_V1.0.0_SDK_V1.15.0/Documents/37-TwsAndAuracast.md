# TWS 与 Auracast

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[JLTwsHealthManagerDemo](41-JLTwsHealthManagerDemo.md)、[JLAuracastDoc](42-JLAuracastDoc.md)

本篇是 TWS 耳机管理与 Auracast（广播音频接收/发射）的模块参考与能力速查。相关能力适用于所有具备对应能力的杰理设备形态（TWS 耳机、音箱、Dongle、手表、眼镜等），不限于眼镜。完整可运行的示例场景与回调时序说明见 [JLTwsHealthManagerDemo](41-JLTwsHealthManagerDemo.md) 与 [JLAuracastDoc](42-JLAuracastDoc.md)。

## 模块总览

| 能力域 | 核心管理器 | 获取方式 | 职责 |
|---|---|---|---|
| TWS 管理 | `JL_TwsManager` | `manager.mTwsManager`（`JL_ManagerM` 属性） | TWS 耳机基础控制：电量、名称、按键、灯光、MIC、工作模式、ANC、设备广播、一拖二 |
| TWS 能力集 | `JLTwsSupportFuncs` | `twsManager.supports` | TWS 扩展能力位查询（ANC/游戏模式/一拖二等） |
| TWS 健康采集 | `JLTwsHealthManager` | 独立实例化（传入 `JL_ManagerM`） | 心率、血氧、步数监测与全天心率同步 |
| Auracast 接收 | `JLAuracastManager` | 独立实例化（传入 `JL_ManagerM`） | 扫描广播、维护广播列表、添加/移除播放源 |
| Auracast 发射 | `JLAuracastLancerManager` | 独立实例化（传入 `JL_ManagerM`） | 发射端登录、广播发射设置读取/下发、设备控制 |

前置要求：

1. 已建立设备连接并持有 `JL_ManagerM`（见 [02-CoreConcepts](02-CoreConcepts.md) 会话模型一节）。
2. **能力位前置检查**：
   - Auracast 功能：连接后通过 `JLDeviceConfig` 对应形态的配置模型（`JLDeviceConfigTws` / `JLDeviceConfigDongle` / `JLDeviceConfigSoundBox` 等）查询 `isSupportAuracast`、`isSupportReceiveAuracast`、`isSupportLancerAuracast`，详见 [JLDeviceConfig](31-JLDeviceConfig.md)。
   - TWS 扩展功能：读取 `JL_TwsManager.supports`。
   - TWS 健康能力：通过 `cmdGetHealthConfigWithResult:` 查询 `JLTwsHealthConfig`。

---

## TWS 管理（JL_TwsManager）

### 获取与代理

```objc
JL_TwsManager *tws = manager.mTwsManager;
tws.delegate = self;    // JL_TwsManagerDelegate（@optional）
```

| 代理回调 | 时机 |
|---|---|
| `twsManager:didUpdateAncMode:` | ANC 模式更新（设备主动推送或 APP 设置后） |

### 扩展能力集（JLTwsSupportFuncs）

`tws.supports` 由 SDK 在设备信息同步后填充，业务侧只读：

| 能力位 | 说明 |
|---|---|
| `isSupportAnc` | 是否支持 ANC 功能 |
| `isSupportGameMode` | 是否支持游戏模式 |
| `isSupportAutoAnc` | 是否支持自适应 ANC |
| `isSupportSmartPickFree` | 是否支持智能免摘 |
| `isSupportSceneNoiseReduction` | 是否支持场景降噪 |
| `isSupportNoiseDetection` | 是否支持风噪检测 |
| `isSupportVocalBoostMode` | 是否支持人声增强模式 |
| `isSupportDragWithMore` | 固件是否支持「一拖二」开关功能 |

### 运行状态属性

| 属性 | 类型 | 说明 |
|---|---|---|
| `electricity` | `TwsElectricity` | 耳机与充电仓电量 |
| `edrName` | `NSString` | 设备名称 |
| `keySettings` | `NSArray` | 按键功能设置 |
| `ledScen` / `ledEffect` | `int` | 灯光场景类型 / 灯光效果类型 |
| `micMode` | `int` | 设备麦克风通道（空或 0 视为不支持） |
| `workMode` | `int` | 工作模式（空或 0 视为不支持） |
| `vid` / `uid` / `pid` | `uint16_t` | 供应商 / 厂商 / 产品 ID |
| `linkTime` | `uint32_t` | 连接时长 |
| `earEntryDection` | `uint8_t` | 入耳检测（0 不支持 / 1 关闭 / 2 打开） |
| `deviceLanguage` | `NSString` | 设备语言类型（`zh` / `en`） |
| `ancModels` | `NSArray` | ANC 模式数组 |
| `mAncModeCurrent` | `JLModel_ANC`（可空） | 当前 ANC 模式，支持 KVO 监听 |
| `headSetInfoDict` | `NSDictionary` | 耳机信息字典（变化频繁，不建议作为唯一判断依据） |
| `dragWithMore` | `BOOL`（只读） | 一拖二开关状态 |

电量模型 `TwsElectricity`：

| 属性 | 说明 |
|---|---|
| `isChargingLeft` / `isChargingRight` / `isChargingCenter` | 左耳 / 右耳 / 充电仓是否充电中 |
| `powerLeft` / `powerRight` / `powerCenter` | 左耳 / 右耳 / 充电仓电量 |

### 控制接口

| 接口 | 功能 |
|---|---|
| `cmdHeadsetEdrName:` | 设置设备名称 |
| `cmdHeadsetKeySettingKey:Action:Function:` | 按键功能设置（左/右耳 × 单击/双击 × 功能项，取值用 `JL_HeadsetButtonSettingKey` / `JL_HeadsetButtonSettingAction` / `JL_HeadsetButtonSettingFunction` 枚举成员） |
| `cmdHeadsetLedSettingScene:Effect:` | 灯光设置（场景与效果，取值用 `JL_HeadsetScene` / `JL_HeadsetLedEffect` 枚举成员） |
| `cmdHeadsetMicSettingMode:Result:` | 麦克风通道设置（`JL_HeadsetMicSettingMode`） |
| `cmdHeadsetWorkSettingMode:` | 工作模式设置（`JL_HeadsetWorkingMode`：普通/游戏） |
| `cmdHeadsetTimeSetting:` | 同步系统时间（传入当前 `NSDate`） |
| `cmdHeadsetGetAdvFlag:Result:` | 按需获取设备信息（`JL_HeadsetAdviceFlag` 位标志：电量、名称、按键、LED、MIC、工作模式、产品信息、连接时长、入耳检测、语言、ANC 模式） |
| `cmdHeadsetAdvEnable:` | 开启/关闭设备广播通知 |
| `cmdSetFMTX:` | 设置发射频点 |
| `cmdHeadsetAncArray:` | 设置耳机 ANC 模式列表 |
| `cmdSetANC:` | 设置耳机 ANC 模式 |
| `cmdGetDeviceInfoListResult:` | 获取设备已连接手机列表（一拖二） |
| `cmdBindDeviceInfo:phone:result:` | 通知设备绑定手机地址与名称（一拖二） |
| `setDragWithMore:phoneBleAddr:result:` | 一拖二开关（地址取自 `cmdGetDeviceInfoListResult:` 回调） |

### 通知

| 通知名 | 说明 |
|---|---|
| `kJL_MANAGER_ANC_MODE_UPDATE` | ANC 模式更新（设备主动推送或查询响应） |
| `kJL_MANAGER_HEADSET_ADV` | 设备广播通知（电量、名称等状态上报） |
| `kJL_MANAGER_HEADSET_SET_ERR` | 设置命令成功/错误回复（如游戏模式导致设置失效、名称超长等） |
| `kJL_MANAGER_HEADSET_TIPS` | 广播同步后需要主机配合的动作提示 |
| `kJL_MULIT_NAME_LIST` | 设备上传一拖二设备信息列表 |

### 代码示例

```objc
JL_TwsManager *tws = manager.mTwsManager;

// 1. 能力集检查：按能力位决定 UI 入口
JLTwsSupportFuncs *support = tws.supports;
if (support.isSupportAnc) { /* 展示 ANC 设置入口 */ }
if (support.isSupportDragWithMore) { /* 展示一拖二开关入口 */ }

// 2. 拉取全部设备信息，回执后 electricity / edrName 等属性被填充
[tws cmdHeadsetGetAdvFlag:JL_HeadsetAdviceFlagAll Result:^(NSDictionary * _Nullable dict) {
    NSLog(@"设备信息：%@", dict);
}];

// 3. 读取电量
TwsElectricity *electricity = tws.electricity;
NSLog(@"左耳：%d 右耳：%d 仓：%d", electricity.powerLeft, electricity.powerRight, electricity.powerCenter);

// 4. 设置 ANC 模式（模式对象从 ancModels 中选取）
JLModel_ANC *ancModel = tws.ancModels.firstObject;
if (ancModel) {
    [tws cmdSetANC:ancModel];
}

// 5. 灯光设置：已连接场景 + 蓝灯常亮（枚举成员传参，勿手写数值）
[tws cmdHeadsetLedSettingScene:JL_HeadsetSceneConnected Effect:JL_HeadsetLedEffectBlueLightOn];

// 6. 一拖二：先取手机地址，再设置开关
[tws cmdGetDeviceInfoListResult:^(JL_CMDStatus status, NSArray<JLTWSAddrNameInfo *> * _Nullable phoneInfos) {
    JLTWSAddrNameInfo *phone = phoneInfos.firstObject;
    if (!phone) { return; }
    [tws setDragWithMore:YES phoneBleAddr:phone.phoneEdrAddr result:^(JL_CMDStatus status) {}];
}];
```

> 说明：`JLTWSAddrNameInfo` 的具体定义以 `JLModel_ANC.h` 为准（含 `isBind`、`phoneEdrAddr`、`phoneName`）。

---

## TWS 健康数据采集（JLTwsHealthManager）

### 初始化

健康管理器为**独立实例化**（不是 `JL_ManagerM` 的属性），继承自 `ECOneToMorePtl`，支持一对多代理分发：

```objc
// 禁用无参 init，必须传入命令中心与代理
JLTwsHealthManager *health = [[JLTwsHealthManager alloc] init:manager delegate:self];
// 一对多代理（可选）：[health addDelegate:xxx]; [health removeDelegate:xxx];
```

### 能力配置（JLTwsHealthConfig）

通过 `cmdGetHealthConfigWithResult:` 查询，判断设备支持的采集项：

| 能力位 | 说明 |
|---|---|
| `isSupportOnceHeartRate` | 是否支持单次心率采集 |
| `isSupportAllDayHeartRate` | 是否支持全天心率采集 |
| `isSupportOnceBloodOxygen` | 是否支持单次血氧采集 |
| `isSupportAllDayStep` | 是否支持全天步数采集 |

### 操作类型（JLTwsHealthOpType）

统一通过 `twsHealthOpActionWithType:result:` 控制采集动作：

| 枚举成员 | 功能 |
|---|---|
| `JLTwsHealthOpTypeStartHeartRate` / `JLTwsHealthOpTypeCancelHeartRate` | 开启 / 取消心率监测 |
| `JLTwsHealthOpTypeStartBloodOxygen` / `JLTwsHealthOpTypeCancelBloodOxygen` | 开启 / 取消血氧监测 |
| `JLTwsHealthOpTypeStartStep` / `JLTwsHealthOpTypeCancelStep` | 开启 / 取消步数监测 |
| `JLTwsHealthOpTypeStartDailyHeartSync` / `JLTwsHealthOpTypeEndDailyHeartSync` | 开启 / 结束全天心率同步 |

### 查询与轮询接口

| 接口 | 功能 |
|---|---|
| `cmdGetHealthConfigWithResult:` | 查询健康能力配置 |
| `cmdCheckSensorStatus:` | 查询各传感器开关状态 |
| `queryRealStep` | 查询一次实时步数 |
| `loopQueryRealStep:` | 按间隔轮询实时步数（固件一般要求轮询间隔不超过 5 分钟，如 `[health loopQueryRealStep:4 * 60]`） |
| `cancelLoopQueryRealStep` | 取消轮询 |

### 传感器状态属性

| 属性 | 说明 |
|---|---|
| `heartRateSensorStatus` | 心率传感器（YES 检测中 / NO 关闭） |
| `bloodOxygenSensorStatus` | 血氧传感器（YES 检测中 / NO 关闭） |
| `stepSensorStatus` | 步数传感器（YES 检测中 / NO 关闭） |
| `inEarSensorStatus` | 入耳检测（YES 入耳 / NO 出耳） |

### 数据模型

| 模型 | 字段 | 说明 |
|---|---|---|
| `JLTwsHeartRateModel` | `avgHeartRate` / `restHeartRate` / `maxHeartRate` / `onceHeartRate` | 实时 / 静息 / 最大 / 单次测量心率 |
| `JLTwsSpO2Model` | `avgSpO2` / `maxSpO2` / `minSpO2` / `onceSpO2` | 血氧饱和度均值 / 最大 / 最小 / 单次测量 |
| `JLTwsStepModel` | `realTimeStep` / `distance` / `calorie` | 实时步数 / 距离（单位 0.01 公里）/ 热量（单位千卡） |
| `JLTwsHealthHeartRateModel` | `heartRateList` | 全天心率小文件分片数组（`NSArray<NSData *>`），需按小文件格式解析后使用 |

### 代理回调（JLTwsHealthManagerDelegate）

**必需方法**（协议中位于 `@optional` 之前，实现类必须提供）：

| 回调 | 说明 |
|---|---|
| `twsHealthConfigModel:` | 上报心率、血氧、步数能力配置 |
| `twsHealthSensorStatus:bloodOxygenStatus:stepStatus:inEarSensorStatus:` | 上报各传感器状态（含入耳） |

**可选方法**：

| 回调 | 说明 |
|---|---|
| `twsHealthHeartRate:` | 实时心率数据 |
| `twsHealthBloodOxygen:` | 实时血氧数据 |
| `twsHealthStep:` | 实时步数数据 |
| `twsHealthDailyHeartRate:` | 全天心率分片数据 |
| `twsHealthStartHeartRate` / `twsHealthCancelHeartRate` | 设备侧心率监测开启 / 取消事件 |
| `twsHealthStartBloodOxygen` / `twsHealthCancelBloodOxygen` | 设备侧血氧监测开启 / 取消事件 |
| `twsHealthStartStep` / `twsHealthCancelStep` | 设备侧步数监测开启 / 取消事件 |
| `twsHealthStartDailyHeartSync` / `twsHealthEndDailyHeartSync` | 设备侧全天心率同步开始 / 结束事件 |

### 代码示例

```objc
// 能力查询 → 开启心率 → 接收数据 → 停止（完整场景见 JLTwsHealthManagerDemo）
[health cmdGetHealthConfigWithResult:^(JLTwsHealthConfig * _Nullable mode, NSError * _Nullable error) {
    if (error || !mode.isSupportOnceHeartRate) { return; }
    [health twsHealthOpActionWithType:JLTwsHealthOpTypeStartHeartRate result:^(NSError * _Nullable error) {}];
}];

- (void)twsHealthHeartRate:(JLTwsHeartRateModel *)heartRate {
    NSLog(@"实时心率：%ld", (long)heartRate.avgHeartRate);
}
```

完整接入示例、各业务场景时序与全天心率分片处理见 [JLTwsHealthManagerDemo](41-JLTwsHealthManagerDemo.md)。

---

## Auracast

### 两个管理器的职责

| 管理器 | 角色 | 职责 |
|---|---|---|
| `JLAuracastManager` | 接收端 | 扫描 Auracast 广播、维护广播列表、添加/移除/查询当前播放源、获取设备状态 |
| `JLAuracastLancerManager` | 发射端（Lancer） | 登录验证与修改密码、读取/下发广播发射设置（名称、音频格式、加密、功率）、关机/重启/恢复出厂 |

两者均为**独立实例化**，传入 `JL_ManagerM`。`JLAuracastHandler` 为库内部的数据收发处理器，业务层一般无需直接使用。

### 能力前置

通过 `JLDeviceConfig` 对应形态配置模型查询能力位（TWS / Dongle / 音箱等配置模型均提供）：

| 能力位 | 说明 |
|---|---|
| `isSupportAuracast` | 是否支持 Auracast |
| `isSupportReceiveAuracast` | 是否支持接收端 Auracast |
| `isSupportLancerAuracast` | 是否支持发射端 Auracast |

详见 [JLDeviceConfig](31-JLDeviceConfig.md)。

### 接收端（JLAuracastManager）

属性：

| 属性 | 类型 | 说明 |
|---|---|---|
| `isScanning` | `BOOL` | 是否正在扫描 |
| `broadcastDataModels` | `NSMutableArray<JLBroadcastDataModel *>` | 搜索到的广播列表 |
| `devState` | `JLAuracastDevStateModel` | 设备状态 |
| `currentSource` | `JLBroadcastDataModel`（可空） | 当前播放源 |
| `delegate` | `id<JLAuracastManagerDelegate>` | 回调代理 |

方法：

| 方法 | 说明 |
|---|---|
| `auracastScanBroadcast:` | 扫描控制，参数 `JLAuracastScanType`（`Start` 开始 / `Stop` 停止 / `Query` 查询） |
| `auracastGetDevState` | 获取设备状态 |
| `addSourceToDev:result:` | 添加当前播放源（回执仅代表命令交互成功，是否真正开始收听以 `didUpdateCurrentSource` 回调为准） |
| `removeDevCurrentSource:` | 移除当前播放源 |
| `getCurrentOperationSource:` | 查询当前播放源 |
| `onDestory` | 销毁并释放内部监听 |

代理回调（均为 `@optional`）：

| 回调 | 说明 |
|---|---|
| `auracastManager:didUpdateSearchState:Error:` | 搜索状态变化（含错误：设备繁忙、收听过程中不允许扫描等，状态值参考 `JLAuracastScanState`：成功 / 正在搜索 / 禁止扫描 / 设备繁忙） |
| `auracastManager:didUpdateBroadcastList:` | 广播列表更新 |
| `auracastManager:didUpdateDeviceState:` | 设备状态更新 |
| `auracastManager:didUpdateCurrentSource:` | 当前播放源更新（可空） |

### 发射端（JLAuracastLancerManager）

| 方法 | 功能 |
|---|---|
| `loginVerify:Result:` | 登录验证（结果 `JLAuracastLancerLoginVerifyType`：成功 / 失败 / 已登录） |
| `changePassword:newPassword:Result:` | 修改密码（结果 `JLAuracastLancerChangePwdResult`：成功 / 旧密码错误 / 密码未变化 / 新密码长度不合法） |
| `auracastGetDevState` | 获取设备状态 |
| `getBroadcastLancerSetting` | 读取全部广播发射设置 |
| `getBroadcastLancerSetting:` | 按设置项类别读取单项设置（类别取值见头文件注释） |
| `setBroadcastName:` | 单独设置广播名称 |
| `setAudioFormatIndex:` | 单独设置音频格式序号（`JLBroadcastSetAudioFormat`） |
| `setEncryptEnabled:code:` | 单独设置加密开关与广播密钥（长度 16） |
| `setPowerLevel:` | 单独设置发射功率（1~10 档） |
| `setBroadcastLancerSetting:` | 一次性下发全部设置（来自 `settingMode` 或自行构建的模型） |
| `shoudown` / `restart` / `reset` | 关机 / 重启 / 恢复出厂设置 |
| `onDestory` | 销毁并释放内部监听 |

代理回调（均为 `@optional`）：

| 回调 | 说明 |
|---|---|
| `lancerManager:didUpdateSetting:` | 发射设置读取结果（读取接口的应答走此回调） |
| `lancerManager:didUpdateDeviceState:` | 设备状态更新 |

### 状态与数据模型

**JLBroadcastDataModel（广播数据模型）**

| 属性 | 类型 | 说明 |
|---|---|---|
| `broadcastName` | `NSString` | 广播名称 |
| `broadcastID` | `NSData` | 广播 ID |
| `features` | `uint8_t` | 广播特性位 |
| `encrypted` | `BOOL` | 是否加密 |
| `advertiserAddress` | `NSData` | 广播地址原始数据 |
| `advertiserAddressString` | `NSString` | 广播地址字符串 |
| `broadcastKey` | `NSData` | 广播密钥（16 字节） |
| `syncState` | `JLBroadcastSyncState` | 同步状态（`Idle` / `Syncing` / `Success`；为空闲时结合 `errorCode` 判断） |
| `errorCode` | `JLBroadcastErrorCode` | 错误码（名称 / 地址 / ID / 密钥 / 同步失败 / 同步超时 / 同步丢失等） |
| `ltvData` | `NSData` | LTV 编码数据（`toLTVData` 可将模型按 LTV 规则编码） |

**JLAuracastDevStateModel（设备状态模型）**

| 属性 | 类型 | 说明 |
|---|---|---|
| `loginState` | `JLAuracastLoginState` | 登录状态（`JLAuracastLoginStateLogin` 已登录 / `JLAuracastLoginStateLogout` 已登出） |

**JLAuracastLancerSettingMode（发射设置模型）**

| 属性 | 类型 | 说明 |
|---|---|---|
| `broadcastName` | `NSString` | 广播名称 |
| `audioFormatIndex` | `JLBroadcastSetAudioFormat` | 音频格式 |
| `encryptEnabled` | `BOOL` | 是否加密 |
| `broadcastCode` | `NSData`（可空） | 广播加密密码（长度 16） |
| `powerLevel` | `uint8_t` | 发射功率设置 |

### 音频格式速查（JLBroadcastSetAudioFormat）

| 枚举成员 | 采样率 |
|---|---|
| `JLBroadcastSetAudioFormat8_1` / `JLBroadcastSetAudioFormat8_2` | 8 kHz |
| `JLBroadcastSetAudioFormat16_1_1` / `JLBroadcastSetAudioFormat16_2_1` | 16 kHz |
| `JLBroadcastSetAudioFormat24_1_1` / `JLBroadcastSetAudioFormat24_2_1` | 24 kHz |
| `JLBroadcastSetAudioFormat32_1_1` / `JLBroadcastSetAudioFormat32_2_1` | 32 kHz |
| `JLBroadcastSetAudioFormat441_1_1` / `JLBroadcastSetAudioFormat441_2_1` | 44.1 kHz |
| `JLBroadcastSetAudioFormat48_1` / `JLBroadcastSetAudioFormat48_2` | 48 kHz |

各格式的帧间隔、包长、码率等完整规格见 `JLAuracastLancerSettingMode.h` 中枚举注释。

### 流程示例

**接收端：扫描并收听一个广播**

```objc
JLAuracastManager *recvMgr = [[JLAuracastManager alloc] initWithManager:manager];
recvMgr.delegate = self;

// 1. 开始扫描
[recvMgr auracastScanBroadcast:JLAuracastScanTypeStart];

// 2. 列表更新（循环回调）
- (void)auracastManager:(JLAuracastManager *)mgr didUpdateBroadcastList:(NSArray<JLBroadcastDataModel *> *)list {
    mgr.broadcastDataModels = [list mutableCopy];
}

// 3. 用户选择后：停止扫描 → 添加播放源 → 等待 didUpdateCurrentSource 确认
- (void)listen:(JLBroadcastDataModel *)chosen {
    [self.recvMgr auracastScanBroadcast:JLAuracastScanTypeStop];
    [self.recvMgr addSourceToDev:chosen result:^(JL_CMDStatus status, NSError * _Nullable error) {
        // 仅代表命令交互成功与否
    }];
}

// 4. 以此回调作为收听成功的判断依据
- (void)auracastManager:(JLAuracastManager *)mgr didUpdateCurrentSource:(JLBroadcastDataModel * _Nullable)source {
    NSLog(@"当前播放源：%@", source.broadcastName);
}
```

**发射端：登录 → 读取 → 下发设置**

```objc
JLAuracastLancerManager *sendMgr = [[JLAuracastLancerManager alloc] initWithManager:manager];
sendMgr.delegate = self;

// 1. 登录验证
[sendMgr loginVerify:@"******" Result:^(JLAuracastLancerLoginVerifyType status) {}];

// 2. 读取全部设置，应答走 lancerManager:didUpdateSetting:
[sendMgr getBroadcastLancerSetting];

// 3. 应答模型
- (void)lancerManager:(JLAuracastLancerManager *)mgr didUpdateSetting:(JLAuracastLancerSettingMode *)mode {
    // 展示 mode.broadcastName / audioFormatIndex / encryptEnabled / powerLevel
}

// 4. 修改后一次性下发
JLAuracastLancerSettingMode *setting = [JLAuracastLancerSettingMode new];
setting.broadcastName = @"DemoBroadcast";
setting.audioFormatIndex = JLBroadcastSetAudioFormat48_1;
setting.encryptEnabled = NO;
setting.powerLevel = 5;
[sendMgr setBroadcastLancerSetting:setting];
```

完整示例场景（含错误分支处理、扫描状态机与 UI 组织）见 [JLAuracastDoc](42-JLAuracastDoc.md)。

---

## 注意事项

1. **能力位前置**：TWS 与 Auracast 的功能入口必须先查询对应能力位再展示与调用，配置节点未上报时先判空（见 [JLDeviceConfig](31-JLDeviceConfig.md)）。
2. **回执语义**：`addSourceToDev:result:`、`removeDevCurrentSource:` 等接口的 Block 回执仅代表命令交互成功，业务结果一律以对应代理回调（如 `didUpdateCurrentSource`）为准。
3. **生命周期**：页面销毁或设备切换时，对独立实例化的管理器调用 `onDestory`，并移除代理与通知监听，避免重复回调。
4. **多设备会话**：每个设备会话各自实例化一套管理器，按 UUID 隔离，不可跨设备混用（见 [02-CoreConcepts](02-CoreConcepts.md)）。
5. **扫描约束**：收听广播过程中不允许扫描，设备繁忙时扫描会被拒绝；结合 `didUpdateSearchState:Error:` 做提示与重试。
6. **加密广播**：添加加密广播的播放源需持正确密钥（16 字节），密钥来源为广播数据模型中的 `broadcastKey` 或发射端配置的 `broadcastCode`。
7. **设置生效**：部分发射设置可能需要设备重启后生效，下发成功后按需提示用户重启（`restart`）。
8. **步数轮询**：实时步数轮询间隔不超过 5 分钟（固件要求），停止监测前先 `cancelLoopQueryRealStep`。
9. **全天心率分片**：`heartRateList` 为小文件分片数组，业务侧需按小文件格式解析后再持久化展示，解析能力参见库内小文件管理与配套协议文档。
