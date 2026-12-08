# 穿戴与健康（手表/手环）

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[JLDeviceConfig](31-JLDeviceConfig.md)

本篇介绍穿戴框架（Watch 模块）：面向手表/手环类设备的运动健康数据请求、健康设置项同步、天气推送、运动过程数据同步，以及 NFC 卡片与 eSIM 信息等扩展能力。

## 穿戴框架总览

穿戴框架与 [02-CoreConcepts](02-CoreConcepts.md) 中「功能 Manager 从命令中心取用」的模式不同：`JLWearable` 等核心控制器**不挂在 `JL_ManagerM` 的属性树上**，而是独立实例化（单例或自建对象），调用接口时通过 `withEntity:` 传入目标设备的 `JL_EntityM` 来定位会话。设备下发的数据由实体接收后经内部通知分发至各控制器，自行解析后回调给业务层。

| 类 | 实例方式 | 职责 |
|---|---|---|
| `JLWearable` | 全局单例 `sharedInstance` | 运动健康数据请求、健康设置项查询/写入、天气推送、传感器 log |
| `JLWearSync` | 全局单例 `share` | 运动过程状态同步（开始/暂停/继续/结束、实时数据），模型化回调 |
| `JLWearSyncCustom` | 自行实例化 | 运动同步的自定义扩展版，回调返回原始数据模型，供自行解析 |
| `JL_NFC` | 自行实例化（需传入实体与文件句柄） | NFC 卡片信息同步、增删改、默认卡设置 |
| `JLeSimManager` | 自行实例化 | eSIM 信息下发与设备推送接收 |
| `JLwSettingModel` 及其子类 | 数据模型 | 健康设置项的载体，见「设置项同步」 |
| `JLSportDataModel` 及其子类 | 数据模型 | 运动健康数据的载体，见「运动健康数据模型体系」 |
| `JLDialInfoExtentedModel` | 数据模型 | 表盘拓展信息（屏幕形状/尺寸/多媒体能力） |

设备「支持哪些穿戴功能」由设备配置信息描述，动手前先检查对应能力位（如运动健康域的 `JLDeviceHealthFuncModel`、功能选项域的 `spSyncWeather`、`spDialInfoExtend` 等），详见 [JLDeviceConfig](31-JLDeviceConfig.md)。

## 快速接入流程

以「请求实时心率与步数」为例：

```objc
// 1. 获取穿戴框架单例
JLWearable *wearable = [JLWearable sharedInstance];

// 2. 通过 Block 属性接收对应数据（也可走代理，见下文）
wearable.heartRate = ^(JL_SDM_HeartRate *heartRate) {
    // 实时/静息/最大心率
};
wearable.moveStep = ^(JL_SDM_MoveSteps *ms) {
    // 步数、热量、距离
};

// 3. 组装请求模型（父类数组 + 多态，按需选择请求内容）
NSMutableArray<JLSportDataModel *> *reqModels = [NSMutableArray new];
[reqModels addObject:[JL_SDM_HeartRate requireRealTime:YES Resting:YES Max:YES]];
[reqModels addObject:[JL_SDM_MoveSteps require:YES distance:YES calories:YES]];

// 4. 发起请求，传入目标设备实体
[wearable w_requestSportData:reqModels withEntity:entity];
```

要点：

1. **先设回调，再发请求**：Block 属性与 `JL_WatchProtocol` 代理是并行的两条回调通道，解析成功后两者都会被调用，按需选用。
2. **请求模型即请求内容**：每个 `JL_SDM_*` 子类都提供类工厂方法声明「本次要什么数据」，通过多态装进同一个数组一次发出。
3. **多设备按实体隔离**：所有接口都以 `withEntity:` 定位设备，多设备场景不要混用实体。

## 运动健康数据模型体系（JL_SDM_*）

所有运动健康数据模型继承自 `JLSportDataModel`（含 `dev_uuid` 设备 UUID、`rqData` 请求内容数据、`funcMask` 功能掩码）。各子类成对提供「请求构造」与「结果承载」能力，统一由 `JLWearable` 收发。

| 模型 | 数据内容 | 代表属性 | 请求构造方法 |
|---|---|---|---|
| `JL_SDM_HeartRate` | 心率 | `realTime` 实时、`resting` 静息、`max` 最大、`singleRate` 单次测量值、`isSingle` | `requireRealTime:Resting:Max:`、`requireSingle` |
| `JL_SDM_AirPressure` | 大气压强 | `realTime`、`max`、`min` | `requireRealTime:min:Max:` |
| `JL_SDM_Altitude` | 海拔高度 | `realTime`、`max`、`min`（float） | `requireRealTime:min:Max:` |
| `JL_SDM_MoveSteps` | 运动步数 | `rtStep` 步数、`calories` 热量（千卡）、`distance` 距离（0.01 公里） | `require:distance:calories:` |
| `JL_SDM_Stress` | 压力 | `stress` | `require` |
| `JL_SDM_OxSaturation` | 血氧饱和度 | `staturation`、`max`、`min`、`singleStaturation`、`isSingle` | `require`、`requireByBit:` |
| `JL_SDM_TrainLoad` | 训练负荷 | `load` | `require` |
| `JL_SDM_MaxOxg` | 最大摄氧量 | `max` | `require` |
| `JL_SDM_RecTime` | 运动恢复时间 | `hour`、`min` | `require` |
| `JL_SDM_SportMessage` | 运动信息 | `sportPattern`、`distance`、`startTime`、`endTime`、`xkcal`、`speed` | `requireModel:distance:start:end:kcal:speed:`、`requireAll` |

说明：

- 每个模型另有 `responseData:subMask:` 类方法，供 SDK 内部解析回复数据，业务层无需调用。
- `JL_SDM_HeartRate` 与 `JL_SDM_OxSaturation` 支持「单次测量」：`requireSingle` 触发一次即时测量，结果带 `isSingle` 标记；这与「连续测量心率/血氧」设置项（见「设置项同步」）不同，前者是一次性请求，后者是长期监测策略。
- `JL_SDM_OxSaturation` 的 `requireByBit:` 接受 `JLOxSaturationType`（当前值/最大/最小/单次测量），可按位组合同时请求多项。
- `JL_SDM_SportMessage.sportPattern` 为 `JL_SportPattern`（跑步/爬山/游泳）。

### JLWearable 的回调通道

| 通道 | 形式 | 覆盖范围 |
|---|---|---|
| Block 属性 | `heartRate` / `airPressure` / `alititude` / `moveStep` / `stress` / `oxStaturation` / `trainLoad` / `maxOxg` / `rectime` / `sportMsg` / `logMsg` | 十类运动健康数据 + 传感器 log |
| `JL_WatchProtocol` 代理 | `jlWatchHeartRate:`、`jlWatchAirPressure:`、`jlWatchAltitude:`、`jlWatchMoveSteps:`、`jlWatchStress:`、`jlWatchOxsaturation:`、`jlWatchTrainLoad:`、`jlWatchMaxOxg:`、`jlWatchRecTime:`、`jlWatchSportMessage:` 等 | 同上，另有设置项回调与 `jlWatchUnDefineData:subMask:Type:` 兜底回调 |

代理为 `@optional`，通过 `w_addDelegate:` 注册、`w_removeDelegate:` 移除、`w_removeAll` 全部移除。无法归入已知模型的数据会走 `jlWatchUnDefineData:subMask:Type:` 兜底回调。

### 传感器 log

请求设备传感器原始记录用于问题分析：

```objc
[[JLWearable sharedInstance] w_transportLog:JL_WATCH_LOG_MASK_Acceleration | JL_WATCH_LOG_MASK_HeartRate_BloodOxy
                                 withEntity:entity];
```

掩码为 `JL_WATCH_LOG_MASK`（加速度、心率与血氧），可按位组合；结果经 `logMsg` Block 或代理回调 `jlWatchWatchLog:with:` 返回，类型为 `JL_WATCH_LOG_TYPE`。

## 设置项同步

健康设置项以 `JLwSettingModel` 为基类，`JLWearable` 负责查询与写入，结果经 `JL_WatchProtocol` 代理回调。

| 方法 | 用途 | 结果接收 |
|---|---|---|
| `w_InquireDeviceFuncWith:withEntity:` | 查询设备设置项，参数为 `JL_WATCH_SETTING`，支持按位组合查询多项 | 对应的 `jlWatchSet...` 代理回调 |
| `w_SettingDeviceFuncWith:withEntity:result:` | 批量写入设置项，参数为 `JLwSettingModel` 数组 | Block 返回 `JL_CB_Status`（是否成功），详情经代理回调刷新 |

设置子模型与代理回调对照：

| 设置子模型 | 代理回调 |
|---|---|
| `JLSensorFuncModel` 传感器功能 | `jlWatchSetSensorFunc:` |
| `JLSedentaryRmdModel` 久坐提醒 | `jlWatchSetSedentaryRmd:` |
| `JLConsequentHeartRateModel` 连续测量心率 | `jlWatchSetConsequentHeartRate:` |
| `JLExerciseHeartRateRemindModel` 运动心率提醒 | `jlWatchSetExerciseHeartRateRemind:` |
| `JLAutoPressureModel` 压力自动检测 | `jlWatchSetAutoPressure:` |
| `JLSleepMonitorModel` 睡眠监测 | `jlWatchSetSleepMonitor:` |
| `JLFallDetectionModel` 跌倒监测 | `jlWatchSetFallDetectionModel:` |
| `JLWristLiftDetectionModel` 抬腕监测 | `jlWatchSetWristLiftDetectionModel:` |
| `JLPersonInfoModel` 个人信息 | `jlWatchSetPersonInfoModel:` |
| `JLDisconnectRemindModel` 蓝牙断开提醒 | `jlWatchSetDisconnectRemindModel:` |
| `JLEmergencyContactModel` 紧急联系人 | `jlWatchSetEmergencyContactModel:` |
| `JLOxygenSturationRemindModel` 血氧测量提醒 | `jlWatchSetOxygenSturationRemindModel:` |
| （全部设置项） | `jlWatchSetAllFunc:`（返回 `JLwSettingModel` 数组） |

公共辅助类型：

- `WatchRemindType`：提醒方式（亮屏/震动/打电话，抬腕监测不支持打电话）。
- `WatchConsequentType`：连续心率测量模式（智能/实时）。
- `WatchOxygenMsmType`：连续血氧测量模式（智能/定时）。
- `WatchSwitchType`：监测开关类型（关闭/全天开启/自定义时间）。
- `WatchTimer`：时间点（时/分），用于自定义时段。

以个人信息为例：

```objc
// 查询：传入 JL_WATCH_SETTING 枚举，可按位组合
[[JLWearable sharedInstance] w_InquireDeviceFuncWith:JL_WATCH_SETTING_PERSONAL_INFO
                                          withEntity:entity];
// 结果走代理：- (void)jlWatchSetPersonInfoModel:(JLPersonInfoModel *)model;

// 修改回调返回的 model 后写回（字段：height 身高 cm / weight 体重 kg / birthDay 生日 / gender 性别）
JLPersonInfoModel *person = /* 来自 jlWatchSetPersonInfoModel: 回调，或用 initWith:height:weight:gener: 构造 */;
person.height = 175;
person.weight = 65;
[[JLWearable sharedInstance] w_SettingDeviceFuncWith:@[ person ]
                                          withEntity:entity
                                              result:^(BOOL succeed) {
    // 写入回执
}];
```

`JLwSettingModel` 携带 `type`（`WatchSettingFunc`，指示设置项类别）与 `value`（设置内容数据），`deviceID` 标识所属设备；各子类负责各自内容段的结构化字段，业务层直接操作子类即可，序列化由基类 `beData` 完成。

## 天气与功能消息推送

天气推送给穿戴设备显示：

```objc
JL_MSG_Weather *weather = [[JL_MSG_Weather alloc] init];
weather.province    = @"广东省";
weather.city        = @"珠海市";
weather.code        = JLWeatherTypeSunny;      // JLWeatherType 天气编码
weather.temperature = 28;                       // 温度
weather.humidity    = 65;                       // 湿度
weather.direction   = JLWindDirectionTypeEast;  // JLWindDirectionType 风向
weather.wind        = 3;                        // 风力
weather.date        = [NSDate date];            // 时间

[[JLWearable sharedInstance] w_syncWeather:weather
                                withEntity:entity
                                    result:^(BOOL succeed) {
    // 推送回执
}];
```

- `JLWeatherType` 覆盖晴、多云、各类雨雪雾沙尘等常见天气；`JLWindDirectionType` 覆盖八方风向与无风向。
- `JL_MSG_Func` 是消息推送的基础类型，`FuncMsgType` 枚举划分了消息方向（位置/天气/通知）；天气推送即通过 `w_syncWeather:withEntity:result:` 完成，推送前建议确认设备配置的功能选项能力位 `spSyncWeather`。

## 运动数据同步（JLWearSync）

用于「运动进行中」的联动：App 读取设备运动状态、控制开始/暂停/继续/结束，并周期获取实时运动数据。

### 状态流转与接口对照

| 动作 | 接口 | 即时 Block 回调 | 协议回调（`JLWearSyncProtocol`） |
|---|---|---|---|
| 读取运动信息 | `w_requireSportInfoWith:Block:` | `JLWearSyncInfoModel` | `jlWearSyncSportInfo:With:` |
| 开始运动 | `w_SportStart:With:Block:` | `JL_CB_Status` | `jlWearSyncStartMotionWith:` |
| 暂停运动 | `w_SportPauseWith:Block:` | `JL_CB_Status` | `jlWearSyncStatusPauseWith:` |
| 继续运动 | `w_SportContinueWith:Block:` | `JL_CB_Status` | `jlWearSyncStatusContiuneWith:` |
| 结束运动 | `w_SportFinishWith:` | 无 | `jlWearSyncStopMotion:With:`（返回 `JLWearSyncFinishModel`） |
| 请求实时数据 | `w_requireRealTimeSportInfoWith:` | 无 | `jlWearSyncRealTimeData:With:`（返回 `JLWearSyncRealTimeModel`） |

运动信息既可经 Block 也可经协议回调接收；运动既可由 App 发起结束，也可能由设备端结束，两种来源统一通过 `jlWearSyncStopMotion:With:` 通知业务层。

### 典型流程

```objc
JLWearSync *sync = [JLWearSync share];
[sync addProtocol:self];   // 遵循 JLWearSyncProtocol

// 1. 读取运动信息：判断设备是否处于运动中，并获取设备建议的实时数据读取间隔
[sync w_requireSportInfoWith:entity
                       Block:^(JLWearSyncInfoModel *infoModel) {
    // infoModel.status 为运动状态；infoModel.interval 为建议间隔（ms）
}];

// 2. 开始运动（type 为运动类型，如户外跑步/室内跑步，见头文件说明）
[sync w_SportStart:type With:entity Block:^(BOOL succeed) { }];

// 3. 周期请求实时数据
[sync w_requireRealTimeSportInfoWith:entity];
// 回调：- (void)jlWearSyncRealTimeData:(JLWearSyncRealTimeModel *)model With:(JL_EntityM *)entity;

// 4. 暂停 / 继续
[sync w_SportPauseWith:entity Block:^(BOOL succeed) { }];
[sync w_SportContinueWith:entity Block:^(BOOL succeed) { }];

// 5. 结束运动，结果经协议回调 jlWearSyncStopMotion:With: 返回
[sync w_SportFinishWith:entity];
```

### 同步数据模型

| 模型 | 内容 |
|---|---|
| `JLWearSyncInfoModel` | 运动信息：`sportType` 运动类型、`status` 运动状态（`WatchSportStatus`）、`sportID` 运动标识、`hasGPS` 是否含 GPS、`heartRateType` 心率模式（`WatchHeartRateType`）、`interval` 建议实时数据读取间隔（ms） |
| `JLWearSyncRealTimeModel` | 实时数据：`sportStep` 步数、`distance` 距离（0.01 公里）、`exerciseTime` 时长（秒）、`speed` 速度（0.01 公里/小时，倒数为配速）、`calories` 热量（千卡）、`cadence` 步频（步/分钟）、`stride` 步幅（厘米）、`statusType` 运动强度（`WatchExerciseIntensityType`）、`heartRate` 实时心率 |
| `JLWearSyncFinishModel` | 结束信息：`endTime` 结束时间、`recyleTime` 恢复时间（时：分文本）、`sportId` 运动记录文件标识、`fileSize` 记录文件大小、`durationArray` 各运动强度持续时长（`JLWatchExerciseIntens`：`type` + `duration`） |

实时回调频率一般以 `JLWearSyncInfoModel.interval`（设备建议值）为准；如需调整，SDK 提供 `pr_setTimeInterval:With:`（间隔单位 ms），属内部调整接口，通常无需调用。

### JLWearSyncCustom（自定义扩展）

`JLWearSyncCustom` 与 `JLWearSync` 接口同名同义，差异在于：

- 需自行实例化，通过 `delegate` 属性（遵循 `JLWearSyncCustomPtl`）接收回调；
- 回调返回的是**基础数据模型**：`jlWearSyncSportInfo:` 返回 `JLWearSyncDataModel`、`jlWearSyncStopMotion:` 返回 `JLWearSyncFinishDataModel`、`jlWearSyncRealTimeData:` 返回 `JLWearSyncRealTimeData`，均以 `basicData` 原始数据呈现，适合需要自行扩展解析的业务；
- `w_requireSportInfoWith:Block:` 的 Block 参数相应为 `JL_CB_SyncSportDataInfo`（`JLWearSyncDataModel`）。

## NFC 与 eSIM

### NFC（JL_NFC）

管理设备上的 NFC 卡片信息（如门禁卡别名、默认卡、卡片文件）。初始化需传入设备实体与文件管理句柄类型：

```objc
JL_NFC *nfc = [[JL_NFC alloc] initWith:entity FileHandler:handler];

// 同步设备上的 NFC 信息列表
[nfc w_syncNfcStart:^(UInt8 result, NSArray<NfcModel *> *models) { }];

// 修改别名/时间戳（未提供的 key 不参与修改）
[nfc w_modifyNfc:@{ @"nickname": @"公司门禁卡" } WithID:cardID];

// 删除卡片
[nfc w_deleteNfc:model];

// 默认卡查询与设置
[nfc w_getNfcDefaultCard:^(UInt16 result) { }];
[nfc w_setNfcDefalutCard:model result:^(BOOL result) { }];
```

数据模型：

- `NfcModel`：卡片头部信息，`idCard` 卡片标识、`nfcFileName` 数据文件名、`nickName` 别名（UTF-8，最长 26 字符）、`updateTime` 更新时间戳等；`initMSGModels:` 用于解析列表数据。
- `NfcFileModel`：卡片文件模型，`nfcData` 卡片数据、`length` 数据长度。

添加卡片文件为「两段式」操作：`w_NfcAddCard:BeginAdd:` 回调实体后，走大数据传输通道写入卡片文件，传输完成后必须调用 `w_NfcEndAdd:` 收尾。大数据传输能力见 `JL_ManagerM` 的大文件接口，亦可参考 [JL_BigDataManager](35-JL_BigDataManager.md)。

### eSIM（JLeSimManager）

用于向设备下发 eSIM 信息并接收设备推送：

```objc
JLeSimManager *esim = [[JLeSimManager alloc] init];
esim.delegate = self;   // 遵循 JLEsimFinishDelegate，接收设备推送的 eSIM 信息

[esim sendToDev:manager Data:data Result:^(NSError * _Nullable err) {
    // 下发结果
}];
// 推送回调：- (void)jlEsimDidGetData:(uint8_t)version ESimData:(NSData *)data;
```

注意 `delegate` 属性声明为 `assign`，持有者需自行管理生命周期并在释放时置空，避免野指针。

## 表盘扩展模型（JLDialInfoExtentedModel）

描述设备表盘的屏幕与多媒体能力，用于表盘制作与预览前的适配判断（支持前提为功能选项能力位 `spDialInfoExtend`）：

```objc
JLDialInfoExtentedModel *dial = [[JLDialInfoExtentedModel alloc] initWithData:data Manager:manager];

// shape 屏幕形状（圆形/矩形/圆角矩形，取值见头文件说明）
if (dial.isSupportGif)  { /* 支持动图表盘 */ }
```

| 属性 | 说明 |
|---|---|
| `shape` | 屏幕形状：圆形/矩形/圆角矩形 |
| `radius` | 圆形半径 |
| `backgroundColor` | 背景色（默认 clear） |
| `size` | 屏幕尺寸，默认 240 × 240 |
| `isSupportMedias` / `maxFPS` / `maxDuration` | 是否支持多媒体（视频/GIF）及最大帧率、最大时长 |
| `isSupportAni` / `isSupportAvi` / `isSupportGif` | 分别支持 ani 动画、avi 视频、gif 动图 |

## 注意事项与常见问题

1. **能力位先行**：运动健康能力（健康监控、睡眠、心率提醒、传感器等）查看设备配置中的 `JLDeviceHealthFuncModel`；天气同步、表盘拓展等在 `JLDeviceExportFuncModel`。不支持的能力不要发起对应请求。详见 [JLDeviceConfig](31-JLDeviceConfig.md)。
2. **页面释放及时移除监听**：`JLWearable` 用 `w_removeDelegate:`，`JLWearSync` 用 `removeProtocol:`，避免已释放对象被回调。
3. **多设备会话隔离**：穿戴控制器多为全局单例，靠 `withEntity:` 区分设备；回调模型中的 `dev_uuid` / `deviceID` 可用于判断数据来源。
4. **单次测量 ≠ 持续监测**：`requireSingle`（心率）/`requireByBit:`（血氧单次）是一次性即时测量；「连续测量心率」「血氧测量提醒」是设置项，需走设置同步接口。
5. **回调可能不触发**：设备不支持对应数据或传感器关闭时，对应 Block/代理不会回调，业务侧应有超时与空态处理。
6. **运动结束的两个来源**：App 调 `w_SportFinishWith:` 与设备端自行结束，都会经 `jlWearSyncStopMotion:With:` 返回结束模型，UI 不要假设「结束一定由我发起」。
7. **实时数据频率**：以设备建议的 `interval` 为基准轮询 `w_requireRealTimeSportInfoWith:`，不要无间隔高频请求。
8. **NFC 添加必须收尾**：卡片文件传输完成后务必调用 `w_NfcEndAdd:`，否则设备侧流程不完整。
9. **命名差异逐字使用**：部分接口存在历史拼写（如 `w_setNfcDefalutCard:result:`、`jlWearSyncStatusContiuneWith:`、`alititude`、`oxStaturation`、`recyleTime`），编码时以头文件声明为准，避免编译错误。
