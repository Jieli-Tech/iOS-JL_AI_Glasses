# 03 设备信息与能力配置

> 所属层：设备能力层 ｜ 相关文档：[02 扫描、连接与认证](02-connection.md)、[04 设备设置与控制](04-device-settings.md)、[14 状态码与错误处理](14-status-errors.md)

设备连接并认证成功后，必须先完成两步信息拉取，后续业务才能安全启用：

1. **基础能力**：`cmdTargetFeatureResult`（设备支持哪些功能）；
2. **完整状态**：`cmdGetSystemInfo(.COMMON)`（电量、音量、存储卡、当前模式等）。

AI 眼镜还需要第三步：**设备配置** `JLDeviceConfigAIGlasses`（AI 对话、翻译、视频、音频、文件管理等能力位）。

---

## 3.1 基础信息 `JLModel_Device`

通过 `JL_ManagerM.getDeviceModel()` / `outputDeviceModel()` 获取。

常用字段：

| 字段 | 类型 | 说明 |
|------|------|------|
| `mBLE_UUID` | `NSString` | 设备 UUID |
| `versionProtocol` | `NSString` | 协议版本 |
| `versionFirmware` | `NSString` | 固件版本 |
| `getMtu` / `sendMtu` | `NSInteger` | BLE 收发 MTU |
| `battery` | `NSUInteger` | 电量（0~9） |
| `isBatteryCharging` | `BOOL` | 是否充电 |
| `currentVol` / `maxVol` | `NSUInteger` | 当前/最大系统音量 |
| `mediaVol` / `callVol` | `NSUInteger` | 媒体/通话音量（多通道设备） |
| `btAddr` / `bleAddr` | `NSString` | EDR / BLE 地址 |
| `deviceFuncs` | `JLModelDevFunc` | 设备功能开关 |
| `currentFunc` | `JL_FunctionCode` | 当前功能模式 |
| `cardInfo` | `JLModelCardInfo` | 存储卡与句柄 |
| `currentFileHandleType` | `JL_FileHandleType` | 当前文件传输句柄 |
| `isSupportDevConfigInfo` | `BOOL` | 是否支持设备配置信息 |
| `isSupportMultiChannelVolume` | `BOOL` | 是否支持多通道音量 |
| `pcSlaveUSBOnline` | `BOOL` | PC 从机 USB 是否在线 |

`JLModelDevFunc` 常用开关：

| 字段 | 说明 |
|------|------|
| `isSupportEDR` | 是否支持经典蓝牙 |
| `isSupportDevMusic` | 音乐模式 |
| `isSupportDevRTC` | RTC |
| `isSupportDevLight` | 氛围灯 |
| `isSupportDevEQ` | EQ |
| `isSupportPCServer` | PC 从机模式 |
| `isSupportUSB` / `isSupportSD0` / `isSupportSD1` | 存储卡能力 |
| `isSupportSPDIF` | SPDIF |
| `currentModel` | 当前模式 |

---

## 3.2 查询接口

### 3.2.1 基础能力

```objc
/// 查询设备基础能力（必须）
- (void)cmdTargetFeatureResult:(JL_CMD_RESPOND __nullable)result;

/// 按位查询指定能力
- (void)cmdTargetFeature:(uint32_t)feature Result:(JL_CMD_RESPOND __nullable)result;
```

Swift（主工程）：

```swift
manager.cmdTargetFeatureResult { status, _, _ in
    guard status == .success else { return }
    // 继续拉取完整系统信息
}
```

### 3.2.2 系统信息

```objc
/// 全量获取
- (void)cmdGetSystemInfo:(JL_FunctionCode)function
                  Result:(JL_CMD_RESPOND __nullable)result;

/// 选择性地获取（按位）
- (void)cmdGetSystemInfo:(JL_FunctionCode)function
           SelectionBit:(uint32_t)bits
                 Result:(JL_CMD_RESPOND __nullable)result;
```

`JL_FunctionCode` 取值：

| 值 | 说明 |
|----|------|
| `JL_FunctionCodeBT` | 蓝牙 |
| `JL_FunctionCodeMUSIC` | 音乐 |
| `JL_FunctionCodeRTC` | 闹钟 |
| `JL_FunctionCodeLINEIN` | LineIn |
| `JL_FunctionCodeFM` | FM |
| `JL_FunctionCodeLIGHT` | 灯效 |
| `JL_FunctionCodeFMTX` | 发射频点 |
| `JL_FunctionCodeEQ` | EQ |
| `JL_FunctionCodeSPDIF` | SPDIF |
| `JL_FunctionCodePCServer` | PC 从机 |
| `JL_FunctionCodeCOMMON` | 通用 |

主工程示例（PC 从机状态轮询）：

```swift
// 查询 PC 从机 USB 在线状态
manager.cmdGetSystemInfo(.pcServer, selectionBit: UInt32(1 << 2)) { status, _, _ in
    // 读取 model.pcSlaveUSBOnline
}

// 查询当前设备模式
manager.cmdGetSystemInfo(.COMMON, selectionBit: UInt32(1 << 6)) { status, _, _ in
    // 读取 model.currentFunc
}
```

> `selectionBit` 的位含义属于接口参数，业务层按需组合即可；不确定时使用全量查询。

### 3.2.3 设备主动上报

设备会主动推送系统信息变化，通知名：

```objc
extern NSString *kJL_MANAGER_SYSTEM_INFO;
```

监听后重新读取 `getDeviceModel()` 即可，不要在主线程做重计算。

---

## 3.3 设备配置 `JLDeviceConfig`

### 3.3.1 入口

```objc
+ (instancetype)share;

/// 自动识别设备类型
- (void)deviceConfigGet:(JL_ManagerM *)manager result:(JLConfigBasicRsp)result;

/// 按类型查询
- (void)deviceAIGlassesGetConfig:(JL_ManagerM *)manager result:(JLConfigAIGlassesRsp)result;

/// 按 UUID 取缓存
- (JLDeviceConfigAIGlasses *_Nullable)deviceGetAIGlassesConfigWithUUID:(NSString *)uuidStr;

/// 是否已拿到真实配置
- (BOOL)deviceHasConfigWithUUID:(NSString *)uuidStr type:(JLDeviceConfigType)type;

/// 按类型取缓存（未拿到返回 nil，不做默认兜底）
- (JLDeviceConfigBasic *_Nullable)deviceGetConfigWithUUID:(NSString *)uuidStr type:(JLDeviceConfigType)type;
```

配置类型：

| 类型 | 说明 |
|------|------|
| `JLDeviceConfigTypeWatch` | 手表 |
| `JLDeviceConfigTypeTws` | TWS 耳机 |
| `JLDeviceConfigTypeSoundBox` | SoundBox |
| `JLDeviceConfigTypeDongle` | Dongle |
| `JLDeviceConfigTypeAIGlasses` | 智能眼镜 |

主工程：

```swift
if model.isSupportDevConfigInfo {
    JLDeviceConfig.share().deviceAIGlassesGet(manager) { status, sn, config in
        if status == .success, let config {
            // 缓存已按 UUID 写入，可直接使用 config
        }
    }
}
```

> Swift 侧方法名可能因 Clang 导入规则省略 `Config` 后缀，以实际编译结果为准；Objective-C 头文件签名为 `deviceAIGlassesGetConfig:result:`。

### 3.3.2 回调协议

```objc
@protocol JLConfigPtl <NSObject>
@optional
- (void)deviceConfigWith:(JLDeviceConfigModel *)configModel;
- (void)deviceTwsConfigWith:(JLDeviceConfigTws *)configModel;
- (void)deviceSoundBoxConfigWith:(JLDeviceConfigSoundBox *)configModel;
- (void)deviceAuracastConfigWith:(JLDeviceConfigDongle *)configModel;
- (void)deviceAIGlassesConfigWith:(JLDeviceConfigAIGlasses *)configModel;
@end
```

注册方式：`[JLDeviceConfig share].delegate = self`。多设备场景下回调模型带 `mbleIdentifyStr`，用它区分设备。

---

## 3.4 AI 眼镜能力位

`JLDeviceConfigAIGlasses` 按功能域拆分：

| 属性 | 类型 | 说明 |
|------|------|------|
| `twsFunc` | `JLGlassesTwsFunc` | TWS 能力 |
| `translationFunc` | `JLGlassesTranslationFunc` | 翻译能力 |
| `chipInfo` | `JLGlassesChipInfo` | 芯片信息 |
| `videoFunc` | `JLGlassesVideoFunc` | 视频/拍照能力 |
| `audioFunc` | `JLGlassesAudioFunc` | 音频/录音/EQ/ANC 能力 |
| `fileManagerFunc` | `JLGlassesFileManagerFunc` | 文件管理能力 |
| `bigDataFunc` | `JLGlassesBigDataFunc` | 大数据通道能力 |
| `aiFunc` | `JLGlassesAIFunc` | AI 能力 |

### 3.4.1 TWS

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持 TWS 功能（前置条件） |
| `supportRename` | 是否支持修改设备名 |
| `supportFactoryReset` | 是否支持恢复出厂设置 |

> `supportRename` / `supportFactoryReset` 必须在 `supported == true` 时才有意义。

### 3.4.2 翻译

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持翻译 |
| `useA2DP` | 翻译播报是否走 A2DP |
| `supportOpusStereo` | 是否支持通话翻译 Opus 立体声 |
| `sendAudioWithText` | 音视频翻译是否同时下发报文音频 |
| `supportSimultaneous` | 是否支持同声翻译 |

### 3.4.3 视频

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持视频功能（前置条件） |
| `supportPhoto` | 是否支持拍照 |
| `supportRecord` | 是否支持录像 |
| `supportStreamMedia` | 是否支持流媒体 |

### 3.4.4 音频

配置区 1：

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持音频功能（前置条件） |
| `supportEQ` | 音效调节 |
| `supportRecord` | 录音 |
| `supportKaraoke` | 魔音/卡拉 OK |
| `supportANC` | 降噪 |
| `supportHearingAssist` | 辅听 |
| `supportAutoANC` | 自适应 ANC |

配置区 2：

| 字段 | 说明 |
|------|------|
| `supportSmartPickFree` | 智能免摘 |
| `supportSceneNoiseReduction` | 场景降噪 |
| `supportWindNoiseDetection` | 风噪检测 |
| `supportVocalBoost` | 人声增强 |
| `supportMultiSceneTuning` | 多场景调音（与多通道音量相关） |
| `supportRecordFile` | 录音文件功能 |

### 3.4.5 文件管理

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持文件管理 |
| `supportFileBrowse` | 文件浏览 |
| `supportReadLrc` | 读取 LRC 歌词 |
| `supportLargeFileTransfer` | 大文件传输 |
| `supportSmallFileTransfer` | 小文件传输 |
| `supportResourceUpdate` | 资源更新 |
| `supportReplaceTipsVoice` | 提示音替换 |

### 3.4.6 大数据

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持大数据传输 |
| `supportReadDeviceDesc` | 是否支持读取设备描述信息 |

### 3.4.7 AI

| 字段 | 说明 |
|------|------|
| `supported` | 是否支持 AI 功能（前置条件） |
| `supportCloud` | AI 云服务 |
| `supportDial` | AI 表盘 |
| `supportChat` | AI 对话 |

---

## 3.5 能力门禁规则（主工程）

AI 眼镜的能力位不是“有就用”，而是“前置条件 + 子能力”两级判断：

| 功能 | 门禁条件 | 实现 |
|------|----------|------|
| AI 对话 | `aiFunc.supported && aiFunc.supportChat` | `ChatDeviceBridge.supportsAIChat()` |
| 拍照 | `videoFunc.supported && videoFunc.supportPhoto` | `ChatDeviceBridge.supportsPhotoCapture()` |
| 录像 | `videoFunc.supported && videoFunc.supportRecord` | `DeviceVideoRecordService.refreshSupport()` |
| 录音文件 | `audioFunc.supported && audioFunc.supportRecordFile` | `DeviceAudioRecordService.refreshSupport()` |
| 翻译 | `translationFunc.supported` | `JLTranslationManager.trIsSupportTranslate()` |
| 同声翻译 | `translationFunc.supported && translationFunc.supportSimultaneous` | `trIsSupportSimultaneousMode()` |
| 文件同步 | `fileManagerFunc.supported && fileManagerFunc.supportFileBrowse` | `DeviceFileBrowser` 前置检查 |
| 大数据 AI | `bigDataFunc.supported` | `ChatDeviceBridge` 发送前检查 |

**配置未返回时的处理**：

- AI 对话/拍照：主工程按“放行”处理，由实际命令回包兜底，避免配置回调晚于设备请求导致误拒。
- 录音/录像：默认 `isSupported = true`，配置返回后修正。
- 文件浏览：必须等设备信息就绪，否则无法拿到存储句柄。

---

## 3.6 存储卡信息

`JLModel_Device.cardInfo`（`JLModelCardInfo`）：

| 字段 | 说明 |
|------|------|
| `cardArray` / `cardInfos` | 在线卡数组（`JLCardInfo`） |
| `usbOnline` / `sd0Online` / `sd1Online` | 各卡在线状态 |
| `flashOnline` / `flash2Online` / `flash3Online` | Flash 在线状态 |
| `lineInOnline` | LineIn 在线状态 |
| `usbHandle` / `sd0Handle` / `sd1Handle` / `flashHandle` | 各卡句柄 |
| `isComplex` | 是否复用存储 |
| `hasStorageCard` | 是否至少有一张卡在线 |
| `getCardHandle:` | 按 `JL_CardType` 取句柄 |

主工程录音文件同步默认访问 **SD1**，不可用时回退 **FLASH**：

```swift
static let primaryBrowseCardType: JL_CardType = .SD_1
static let fallbackBrowseCardType: JL_CardType = .FLASH
```

详见 [08 文件浏览与录音同步](08-file-transfer.md)。

---

## 3.7 初始化时序

```mermaid
sequenceDiagram
    participant BM as BleManager
    participant Mgr as JL_ManagerM
    participant Dev as JLModel_Device
    participant Cfg as JLDeviceConfig
    participant UI as 业务层

    BM->>Mgr: cmdTargetFeatureResult
    Mgr-->>BM: 基础能力
    BM->>Mgr: cmdGetSystemInfo(.COMMON)
    Mgr-->>BM: 完整状态
    BM->>Dev: getDeviceModel()
    BM->>UI: deviceInfoReady(uuid)
    alt isSupportDevConfigInfo
        BM->>Cfg: deviceAIGlassesGetConfig(manager)
        Cfg-->>Cfg: 按 UUID 缓存
        Cfg-->>UI: 能力配置可用
    end
    UI->>UI: 按能力位启用/隐藏入口
```

---

## 3.8 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| `deviceFuncs` 全为 false | 未调用 `cmdTargetFeatureResult` | 连接后必须先查询 |
| 电量/音量不更新 | 只查了基础能力，没查 `.COMMON` | 补 `cmdGetSystemInfo(.COMMON)` |
| 能力配置为 nil | 设备不支持 `isSupportDevConfigInfo`，或查询失败 | 入口按“放行 + 命令兜底”处理 |
| 多设备配置串台 | 使用了无 UUID 的全局配置 | 用 `deviceGetAIGlassesConfigWithUUID:` |
| 配置是空对象但非 nil | 使用了带默认兜底的旧接口 | 用 `deviceHasConfigWithUUID:type:` 判断真实性 |

---

## 3.9 相关文档

- 连接与认证：[02 扫描、连接与认证](02-connection.md)
- 设置类命令：[04 设备设置与控制](04-device-settings.md)
- 文件与存储：[08 文件浏览与录音同步](08-file-transfer.md)
