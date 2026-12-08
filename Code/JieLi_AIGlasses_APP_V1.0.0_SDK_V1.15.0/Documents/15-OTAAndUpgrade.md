# OTA 与升级概览

> 所属层：业务流程层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[30-ConnectionReference](30-ConnectionReference.md)

本篇是升级类业务的统一入口说明，覆盖固件 OTA、固件包资源更新、设备端配置资源同步、表盘升级与 4G 模组升级，适用于眼镜/手表/TWS/音箱/Dongle 全形态设备。各业务的接口细节由 JL_OTALib 库文档（`JL_OTALib.docc/JL_OTALib.md`）与对应模块文档承载，本篇聚焦「选通道 → 前置检查 → 发起升级 → 处理回连与失败」的完整链路。

## 一、升级方式总览

| 升级业务 | 承载模块 | 适用场景 |
|---|---|---|
| 固件 OTA | `JL_OTAManager`（JL_OTALib） | 设备固件版本迭代；单/双备份由设备能力决定，流程自动区分 |
| 固件包资源更新 | `JL_OTAManager` 的资源升级模式（`otaSourceMode`） | 字体、提示音、UI 资源随固件包一起更新或单独更新 |
| 设备端配置资源 | `JL_SmallFileManager` | 联系人、天气、运动/心率/睡眠等小体量数据的写入与读取 |
| 表盘升级 | `JLDialUnitMgr`（JLDialUnit）+ `JLFlashOpMgr` | 手表表盘安装、删除、切换与自定义背景 |
| 4G 模组升级 | `JL4GUpgradeManager` | 带 4G 模组设备的模组固件升级 |

升级文件可随 App 内置或由服务端下发；服务端方案使用 `JLOTAFile` 凭授权 key/code 获取版本与下载地址，并支持 MD5 校验下载。

## 二、涉及模块速查表

| 类 / 模块 | 所属库 | 获取方式 | 职责 |
|---|---|---|---|
| `JL_OTAManager` | JL_OTALib | `manager.mOTAManager`（会话内）或 `+getOTAManager`（独立接入） | OTA 升级状态机、进度回调、回连策略 |
| `JLOTAFile` | JL_OTALib | 自行实例化 | 从服务器获取 OTA 升级文件 |
| `JLOtaReConnectOption` | JL_OTALib | `+defaultOption` | 内置回连的回连参数（服务/通道 UUID、认证开关等） |
| `JLOtaCustom` | JL_OTALib | `initWithDelegate:OtaManager:` | 升级通道上的自定义命令收发 |
| `JL_SmallFileManager` | JL_BLEKit | `manager.mSmallFileManager` | 设备端小文件（配置资源）增删改查 |
| `JLDialUnitMgr` | JLDialUnit | `initWithManager:completion:` | 表盘文件列表、写入设备、当前表盘管理 |
| `JLFlashOpMgr` | JL_BLEKit | `JLDialUnitMgr.currentFlaghOpMgr` | 设备 Flash 读写与表盘操作的底层接口 |
| `JL4GUpgradeManager` | JL_BLEKit | `+share` | 4G 模组信息获取与模组升级 |
| `JL_ManagerM` | JL_BLEKit | `entity.mCmdManager` | 命令中心：自动接线升级数据通道与连接状态通知 |

## 三、升级前置检查

### 3.1 会话就绪

- 实体连接回调为 `JL_EntityM_StatusPaired`（认证完成）后才可发起升级，连接过程见 [30-连接参考](30-ConnectionReference.md)。
- 会话内使用时，命令中心已自动为 `mOTAManager` 填好 `mBLE_UUID`、`mBLE_NAME` 与命令序号，并接管了升级数据通道与连接/断开通知；业务侧**不要**再覆盖其 `delegate`，进度一律通过 `Result` Block 获取。

### 3.2 查询设备 OTA 信息（必须第一步）

`cmdTargetFeature` 在所有情况下都必须执行，而且是连上（认证完成）后的第一步；待其属性填充后再发起升级：

```objc
JL_OTAManager *ota = entity.mCmdManager.mOTAManager;
[ota cmdTargetFeature];
// 属性就绪后读取：
// ota.version / ota.versionFirmware      设备版本号 / 版本信息
// ota.otaPartition                       单备份 / 双备份（决定是否涉及回连）
// ota.otaStatus                          正常升级 / 强制升级
// ota.otaSourceMode                      资源升级模式支持情况
// ota.isSupportReuseSpaceOTA             是否支持复用空间升级
// ota.isSupportExpand                    是否支持升级扩展功能
```

### 3.3 外置 Flash 设备

当设备需要挂载外置 Flash 才能正常升级时，先执行 `cmdSystemFunction` 查询设备系统状态；其余设备无需执行。

### 3.4 运行时状态与业务提示映射

以下状态在升级过程中由回调返回，业务侧按语义给出提示：

| 回调状态 | 业务提示 |
|---|---|
| `JL_OTAResultLowPower` | 设备电压低，提示充电后再升级 |
| `JL_OTAResultFailSameVersion` | 已是相同版本，无需升级 |
| `JL_OTAResultFailTWSDisconnect` | TWS 耳机未连接，引导连接另一只耳机 |
| `JL_OTAResultFailNotInBin` | 耳机未在充电仓，引导放入充电仓 |
| `JL_OTAResultFailedConnectMore` | 当前固件多台设备连接，请手动断开另一台设备 |
| `JL_OTAResultStatusIsUpdating` | 设备已在升级中，等待其完成 |

## 四、固件 OTA 流程

### 4.1 获取升级文件

```objc
JLOTAFile *otaFile = [[JLOTAFile alloc] init];
[otaFile cmdGetOtaFileKey:key
                     Code:code
                   Result:^(JL_OTAUrlResult result, NSString *version, NSString *url, NSString *explain) {
    // Success：version / url / explain 可用，下载 url 得到本地升级文件
    // Fail / DownloadFail：提示获取或下载失败
}];
// 服务端提供 MD5 时，改用 cmdGetOtaFileKey:Code:hash:Result: 做校验下载
```

### 4.2 会话内直驱（双备份典型路径）

```objc
JL_OTAManager *ota = entity.mCmdManager.mOTAManager;
NSData *otaData = [NSData dataWithContentsOfFile:otaFilePath];

[ota cmdOTAData:otaData
         Result:^(JL_OTAResult result, float progress) {
    switch (result) {
        case JL_OTAResultPreparing: /* 准备中 */                  break;
        case JL_OTAResultPrepared:  /* 准备完成 */                 break;
        case JL_OTAResultUpgrading: /* 传输中，progress 更新进度 UI */ break;
        case JL_OTAResultReboot:    /* 设备重启中 */                break;
        case JL_OTAResultSuccess:   /* 成功，重启后验证版本 */        break;
        default:                    /* 失败与回连状态，见下文 */      break;
    }
}];
```

说明：

1. 双备份升级全程不断开，完成后设备自动重启。
2. `progress` 为浮点进度（乘以 100 即百分比）；`otaLength` / `otaSent` 可用于展示「总大小 / 已传输」。
3. 单备份设备会在升级中主动断开并回调回连状态，处理方式见「升级中的连接问题」。

### 4.3 单备份内置回连（推荐）

`cmdUpgrade:Option:Result:` 由 SDK 内部完成回连，业务侧只处理结果：

```objc
JLOtaReConnectOption *option = [JLOtaReConnectOption defaultOption];
// 设备使用非默认服务/通道 UUID 或需要认证时，按需修改 option 的对应属性
[ota cmdUpgrade:otaData
         Option:option
         Result:^(JL_OTAResult result, float progress) {
    // 状态与进度同上，无需自行处理回连
}];
```

使用该接口时以 `Result` 回调为准，不要依赖 delegate 回调。

### 4.4 扫描管理器便捷入口

使用 `JL_BLEMultiple` 管理连接时，可用其封装入口：内部读取本地升级文件发起升级，并自动处理 UUID 回连与 MAC 地址回连（设置地址后重新扫描）：

```objc
[multiple otaFuncWithEntityM:entity
                withFilePath:otaFilePath
                      Result:^(JL_OTAResult result, float progress) {
    // 状态与进度同上
}];
```

MAC 地址回连方式依赖设备 BLE 地址，必要时提前设置：

```objc
[multiple setOtaReconnectBleAddr:entity.mBleAddr];
```

### 4.5 取消、重启与状态复位

```objc
[ota cmdOTACancelResult:nil];   // 取消升级
[ota cmdRebootDevice];          // 重启设备
[ota resetOTAManager];          // 复位升级管理器（重试前）
```

## 五、资源/表盘升级流程

### 5.1 固件包资源更新（JL_OTAManager）

通过 `otaSourceMode` 指定本次升级的内容范围，再按固件 OTA 流程发起：

| 模式 | 含义 |
|---|---|
| `JLSourcesExtendModeDisable` | 不启用资源升级 |
| `JLSourcesExtendModeNormal` | 固件与资源一起升级 |
| `JLSourcesExtendModeSourceOnly` | 只升级资源 |
| `JLSourcesExtendModeFirmwareOnly` | 只升级固件程序 |

```objc
ota.otaSourceMode = JLSourcesExtendModeSourceOnly;
[ota cmdUpgrade:resData
         Option:[JLOtaReConnectOption defaultOption]
         Result:^(JL_OTAResult result, float progress) { }];
```

资源升级中回调 `JL_OTAResultReconnectUpdateSource`（需重连设备以更新资源）时，按回连流程处理后再继续。

### 5.2 设备端配置资源同步（JL_SmallFileManager）

```objc
JL_SmallFileManager *sf = manager.mSmallFileManager;

// 查询：按类型列出设备端已有文件
[sf cmdSmallFileQueryType:type
                   Result:^(NSArray<JLModel_SmallFile *> *array) { }];

// 新增 / 更新（回调含分包进度）
[sf cmdSmallFileNew:data Type:type Result:^(JL_SmallFileOperate status, float progress, uint16_t fileID) { }];
[sf cmdSmallFileUpdate:file Data:data Result:^(JL_SmallFileOperate status, float progress) { }];

// 删除
[sf cmdSmallFileDelete:file Result:^(JL_SmallFileOperate status) { }];
```

说明：

1. 操作状态以 `JL_SmallFileOperate` 为准（操作中/成功/失败/超量/CRC 错误/超时），失败时按语义提示并重试。
2. `*Sync` 系列为同步等待版本，与普通版本二选一使用。
3. 文件类型超出内置枚举时，可按 `JL_SmallFileType` 的可扩展约定传入自定义类型。

### 5.3 表盘升级（JLDialUnitMgr）

```objc
JLDialUnitMgr *dial = [[JLDialUnitMgr alloc] initWithManager:manager
                                                  completion:^(NSError * _Nullable error) { }];

// 空间检查
[dial getRemainingSpace:^(int freeSize, NSError * _Nullable error) { }];

// 写入表盘文件到设备（state：成功 / 传输中 / 失败；progress 0 ~ 100）
[dial updateFileToDevice:fileHandleType
                    Data:dialData
                FilePath:dialPath
              completion:^(int state, double progress, NSError * _Nullable error) { }];

// 设为当前表盘
[dial dialSetCurrent:model Completion:^(BOOL state, NSError * _Nullable error) { }];
```

配套能力：分页获取文件列表（`getFileList:count:completion:`）、删除单个/多个表盘（`deleteFile:getFileList:Completion:` / `deleteFiles:Completion:`）、查询当前表盘（`dialGetCurrent:`）、激活与重置自定义背景（`dialActiveCustomBackground:Completion:` / `dialResetCustomBackground:`）。表盘写入的底层 Flash 操作由 `JLFlashOpMgr` 承接，常规业务不直接调用。

### 5.4 4G 模组升级（JL4GUpgradeManager）

```objc
JL4GUpgradeManager *g4 = [JL4GUpgradeManager share];
g4.delegate = self;

// 第一步：获取模组信息（结果同时填充 g4.g4Model）
[g4 cmdGetDevice4GInfo:manager result:^(JL_CMDStatus status, JLPublic4GModel * _Nullable model) { }];

// 第二步：发起升级 / 取消
[g4 cmdStartUpgrade4G:manager Data:g4Data];
[g4 cmdCancel4GUpgrade:manager];
```

进度与结果经 `JL4GUpgradeDelegate` 回调：`jl4GUpgradeResult:Status:Progress:Code:error:`（状态含开始/传输中/设备处理中/完成）与 `jl4GGetDeviceInfo:`（模组信息更新）。

## 六、升级中的连接问题

### 重连

| 回调状态 | 含义 | 处理 |
|---|---|---|
| `JL_OTAResultReconnect` | 需按 UUID 方式回连 | 用保存的设备 UUID 重新连接（回连路径见 [30-连接参考](30-ConnectionReference.md)），回连成功后按 `otaStatus` 决定是否用 `cmdOtaDataIIResult:` 续传 |
| `JL_OTAResultReconnectWithMacAddr` | 需按 MAC 地址方式回连 | 确认已设置 `bleAddr`（或 `setOtaReconnectBleAddr:`）后走扫描回连 |
| `JL_OTAResultReconnectUpdateSource` | 资源更新需回连 | 同 UUID 回连处理 |

回连纪律：

1. 升级期间不要手动断开连接，也不要发起其他传输业务；单备份升级中途断开属预期行为，不要按普通断连处理。
2. 使用 `cmdUpgrade:Option:Result:` 时回连由 SDK 内部完成，业务侧不要重复发起连接。
3. 外部回连路径下，回连成功后检查 `otaStatus`：为强制升级状态时用 `cmdOtaDataIIResult:` 续传，不要用新数据重新发起。

### 超时

```objc
[ota cmdTimeOut:5];       // 指令超时时间，默认 5 秒
[ota maxLostCount:10];    // 最大丢包次数，默认 10
[ota logSendData:YES];    // 排障时开启发送数据日志
```

回调 `JL_OTAResultFailCmdTimeout`（升级过程指令超时）通常是链路不稳定：缩短通信距离、避开干扰后重试；排障阶段可临时调小超时快速暴露问题。

### 失败重试

1. 先按结果状态定位原因：文件类（`JL_OTAResultFailErrorFile` / `JL_OTAResultFailVerification` / `JL_OTAResultFailKey`）、版本类（`JL_OTAResultFailUboot` / `JL_OTAResultFailSameVersion`）、过程类（`JL_OTAResultFailFlash` / `JL_OTAResultFailLenght` / `JL_OTAResultFailCmdTimeout`）。
2. `resetOTAManager` 复位状态机 → 重新 `cmdTargetFeature` → 再次发起升级。
3. 设备进入异常态时可先 `cmdRebootDevice`，无效再用 `cmdRebootForceDevice`。
4. 文件类失败优先重新获取升级文件，并用 MD5 校验下载确认完整性。

## 七、注意事项

1. **单通道占用**：同一会话同一时间只执行一条升级业务；升级期间暂停文件同步、大数据传输等高吞吐操作。
2. **UI 状态机**：按「准备中 → 准备完成 → 传输中（进度） → 重启 → 成功/失败」组织界面，回连状态单列展示；`JL_OTAResultCancel`（升级取消）单独处理。
3. **多设备隔离**：每个会话各持有一套 Manager，升级前确认使用的是目标 UUID 会话的 `mOTAManager`。
4. **回调归属**：会话模式下 `mOTAManager.delegate` 由命令中心内部持有，业务侧通过 `Result` Block 获取进度；仅独立接入（`+getOTAManager` 自建数据通道）时才自行实现 delegate。
5. **升级后刷新**：升级完成并重连后重新查询设备信息与能力位，固件升级后能力可能变化，功能入口需重新评估。
6. **版本记录**：`+logSDKVersion` 可获取 OTA 库版本，问题反馈时连同升级日志一并收集。

## 八、常见问题

**Q1：`cmdOTAData:Result:` 与 `cmdUpgrade:Option:Result:` 该选哪个？**
双备份设备两者皆可；单备份设备优先 `cmdUpgrade:Option:Result:`（内置回连，免去外部回连策略）。需要完全自控回连流程时才用 `cmdOTAData:Result:` 并自行处理回连状态。

**Q2：进度一直不动 / 卡在准备中？**
确认 `cmdTargetFeature` 已执行且属性已填充；检查是否与其他传输业务并发；开启日志观察是否指令超时；必要时 `resetOTAManager` 后重试。

**Q3：回连成功后如何继续升级？**
内置回连接口无需干预；外部回连路径下，回连成功后检查 `otaStatus`，为强制升级状态时用 `cmdOtaDataIIResult:` 续传。

**Q4：MAC 地址回连失败？**
确认升级前已设置 `otaManager.bleAddr`（或 `setOtaReconnectBleAddr:`）；该方式依赖广播解析库 JL_AdvParse，开启设备认证时依赖 JL_HashPair，请确认对应库已集成（参见 [JL_AdvParse](44-JL_AdvParse.md)、[JL_HashPair](45-JL_HashPair.md)）。

**Q5：表盘写入失败？**
先 `getRemainingSpace` 确认剩余空间充足；确认写入句柄与目标存储匹配；失败后删除残留文件（`deleteFile:getFileList:Completion:`）再重试。

**Q6：4G 升级没有回调？**
必须先 `cmdGetDevice4GInfo:result:` 获取模组信息，再 `cmdStartUpgrade4G:Data:`；进度与结果经 `JL4GUpgradeDelegate` 回调，取消用 `cmdCancel4GUpgrade:`。

**Q7：固件与资源能同时升级吗？**
可以，`otaSourceMode` 设为 `JLSourcesExtendModeNormal` 即可；只更新其中之一则使用对应的 only 模式。
