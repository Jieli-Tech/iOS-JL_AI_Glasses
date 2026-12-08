[toc]

## 设备配置信息使用

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[36-WearableAndHealth](36-WearableAndHealth.md)、[37-TwsAndAuracast](37-TwsAndAuracast.md)

### **概述**

设备配置信息描述一款设备「支持哪些功能」，是所有业务功能的**能力开关来源**。App 在连接设备后应首先获取配置，再按配置决定展示哪些功能入口、启用哪些业务流程。

`JLDeviceConfig` 为统一入口，按设备形态提供四类配置模型：

| 配置模型 | 适用设备 | 说明 |
|----|------|------|
| `JLDeviceConfigModel` | 手表 | 必须功能、系统功能、功能选项、运动健康 |
| `JLDeviceConfigTws` | TWS 耳机 | 提示音替换、翻译、健康、Auracast、TWS 功能等 |
| `JLDeviceConfigDongle` | Dongle（Auracast 伴侣） | Auracast 收发、TWS 功能、重命名 |
| `JLDeviceConfigSoundBox` | 音箱 | Auracast 收发、TWS 功能、重命名 |
| `JLDeviceConfigAIGlasses` | 智能眼镜 | TWS、翻译、视频、音频、文件管理、大数据、AI 能力等 |

所有配置模型均继承自 `JLDeviceConfigBasic`（含设备类型、版本号、原始数据、所属设备 UUID）。

**核心类型：**

| 类型 | 说明 |
|----|------|
| `JLDeviceConfig` | 配置管理单例，统一查询入口 |
| `JLConfigPtl` | 配置推送代理（设备主动上报/查询结果） |
| `JLDeviceConfigBasic` | 配置基类（设备类型、版本、UUID） |
| `JLDeviceConfigModel` / `Tws` / `Dongle` / `SoundBox` / `AIGlasses` | 各形态设备配置模型 |
| `JLGlasses*Func` 系列 | 智能眼镜各功能域的能力位模型 |

------

## **快速开始**

### 1. 连接后获取配置

```objc
// 方式一：查询并回调（以智能眼镜为例）
[[JLDeviceConfig share] deviceAIGlassesGetConfig:manager result:^(JL_CMDStatus status, uint8_t sn, JLDeviceConfigAIGlasses *config) {
    if (status == JL_CMDStatusSuccess && config) {
        // 按配置分发功能入口
        [self applyGlassesConfig:config];
    }
}];
```

```objc
// 方式二：实现代理接收推送（设备主动上报或查询结果均会回调）
@interface AppDelegate () <JLConfigPtl>
@end

- (void)deviceAIGlassesConfigWith:(JLDeviceConfigAIGlasses *)configModel {
    // 配置变化（如固件功能变更）时刷新 UI
}
[[JLDeviceConfig share] addDelegate:self];
```

### 2. 多设备管理按 UUID 取缓存

```objc
// 多台设备在线时，通过设备 UUID 获取对应配置缓存
JLDeviceConfigAIGlasses *config = [[JLDeviceConfig share] deviceGetAIGlassesConfigWithUUID:uuidStr];
```

### 3. 按能力位 gating 功能入口

```objc
- (void)applyGlassesConfig:(JLDeviceConfigAIGlasses *)config {
    // 翻译入口：支持翻译功能才展示
    BOOL showTranslate = config.translationFunc.supported;

    // 拍照/录像入口
    BOOL showCamera = config.videoFunc.supported && config.videoFunc.supportPhoto;
    BOOL showRecord = config.videoFunc.supported && config.videoFunc.supportRecord;

    // 录音文件同步入口（音频功能域）
    BOOL showRecordFile = config.audioFunc.supportRecordFile;

    // AI 对话入口（AI 功能域）
    BOOL showAIChat = config.aiFunc.supported && config.aiFunc.supportChat;

    // 文件浏览/大文件传输（文件管理域）
    BOOL showFileBrowse = config.fileManagerFunc.supported && config.fileManagerFunc.supportFileBrowse;
    BOOL allowLargeFile = config.fileManagerFunc.supportLargeFileTransfer;

    // 大数据传输通道（文本/语音下发依赖）
    BOOL bigDataReady = config.bigDataFunc.supported;
}
```

**原则：任何功能入口在展示与调用前都必须检查对应能力位**，避免对不支持的设备发起无效命令。

------

## **智能眼镜配置参考（JLDeviceConfigAIGlasses）**

各功能域为可选节点，设备未上报时对应属性为 `nil`，使用前须判空。

### TWS 功能 `twsFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持 TWS 设备功能（前置条件：设备名称、弹窗快连、按键设置、灯效设置、工作模式等） |
| `supportRename` | 是否支持修改设备名（需 `supported` 为 YES 才生效） |
| `supportFactoryReset` | 是否支持恢复出厂设置（需 `supported` 为 YES 才生效） |

> 恢复出厂设置的能力位只代表设备允许该操作，实际下发仍走设备电源控制接口 `cmdDeviceFactoryResetResult:`。
> 调用前应同时校验 `twsFunc.supported && twsFunc.supportFactoryReset`。

### 翻译功能 `translationFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持翻译功能 |
| `useA2DP` | 是否使用 A2DP 播报 |
| `supportOpusStereo` | 是否支持通话翻译立体声 |
| `sendAudioWithText` | 音视频翻译是否随文本下发音频 |
| `supportSimultaneous` | 是否支持同声传译 |

### 芯片信息 `chipInfo`

| 属性 | 说明 |
|------|------|
| `chipFlag` | 芯片标识 |
| `chipName` | 芯片名称 |

### 视频功能 `videoFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持视频功能（前置条件） |
| `supportPhoto` | 是否支持拍照 |
| `supportRecord` | 是否支持录像 |
| `supportStreamMedia` | 是否支持流媒体 |

### 音频功能 `audioFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持音频功能（前置条件） |
| `supportEQ` | 音效调节 |
| `supportRecord` | 录音功能 |
| `supportKaraoke` | 魔音（卡拉OK） |
| `supportANC` | 降噪 |
| `supportHearingAssist` | 辅听 |
| `supportAutoANC` | 自适应降噪 |
| `supportSmartPickFree` | 智能免摘 |
| `supportSceneNoiseReduction` | 场景降噪 |
| `supportWindNoiseDetection` | 风噪检测 |
| `supportVocalBoost` | 人声增强 |
| `supportMultiSceneTuning` | 多场景调音 |
| `supportRecordFile` | 录音文件功能 |

### 文件管理功能 `fileManagerFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持文件管理（前置条件） |
| `supportFileBrowse` | 文件浏览 |
| `supportReadLrc` | 读取歌词 |
| `supportLargeFileTransfer` | 大文件传输 |
| `supportSmallFileTransfer` | 小文件传输 |
| `supportResourceUpdate` | 资源更新 |
| `supportReplaceTipsVoice` | 提示音替换 |

### 大数据传输功能 `bigDataFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持大数据传输 |
| `supportReadDeviceDesc` | 是否支持读取设备描述信息 |

### AI 功能 `aiFunc`

| 属性 | 说明 |
|------|------|
| `supported` | 是否支持 AI 功能（前置条件） |
| `supportCloud` | 是否支持 AI 云服务 |
| `supportDial` | 是否支持 AI 表盘 |
| `supportChat` | 是否支持 AI 对话（对话入口 gating，参见《JLAIChatManager》） |

------

## **其他形态配置参考**

### 手表（`JLDeviceConfigModel`）

| 功能域 | 模型 | 典型能力位 |
|------|------|-----------|
| 必须功能 | `JLDeviceBasicFuncModel` | OTA、资源更新、表盘增删/切换/预览 |
| 系统功能 | `JLDeviceSystemFuncModel` | 屏幕设置、震动强度、勿扰、断开提醒 |
| 功能选项 | `JLDeviceExportFuncModel` | 联系人、音乐文件、闹钟、天气/信息同步、AI 云、4G、流媒体 |
| 运动健康 | `JLDeviceHealthFuncModel` | 健康监控、睡眠、心率、血氧、海拔、GPS 等传感器能力 |

### TWS 耳机（`JLDeviceConfigTws`）

典型能力位：提示音替换、语音翻译（含同传/立体声）、耳机健康、Auracast 收发、心跳机制、TWS 功能（弹窗快连/按键/灯效等）、重命名、恢复出厂设置。

| 属性 | 说明 |
|------|------|
| `isSupportTwsFunc` | 是否支持 TWS 设备功能（前置条件） |
| `isSupportRename` | 是否支持修改设备名（需 `isSupportTwsFunc` 为 YES） |
| `isSupportFactoryReset` | 是否支持恢复出厂设置（需 `isSupportTwsFunc` 为 YES） |

> 恢复出厂设置实际下发走设备电源控制接口 `cmdDeviceFactoryResetResult:`，
> 调用前应同时校验 `isSupportTwsFunc && isSupportFactoryReset`。

### Dongle / 音箱（`JLDeviceConfigDongle` / `JLDeviceConfigSoundBox`）

典型能力位：Auracast 接收/发射、TWS 功能、重命名。

------

## **代理回调汇总**

| 回调 | 触发时机 |
|------|---------|
| `deviceConfigWith:` | 手表配置推送 |
| `deviceTwsConfigWith:` | TWS 配置推送 |
| `deviceSoundBoxConfigWith:` | 音箱配置推送 |
| `deviceAuracastConfigWith:` | Dongle 配置推送 |
| `deviceAIGlassesConfigWith:` | 智能眼镜配置推送 |

------

## **注意事项**

1. **连接后先取配置**：业务页面创建前应确保配置已就绪；未获取到配置时（对应模型为 `nil`）默认隐藏相关入口。
2. **节点判空**：各功能域均为可选，访问子属性前先判断父节点是否为 `nil`。
3. **能力位是唯一依据**：不要以设备型号、连接方式等推测能力，一切以配置模型属性为准。
4. **配置可能更新**：通过 `JLConfigPtl` 代理接收推送，收到后刷新功能入口（如固件升级后能力变化）。
5. **多设备隔离**：多设备同时在线时，配置按设备 UUID 缓存隔离，取用时传入正确 UUID。
