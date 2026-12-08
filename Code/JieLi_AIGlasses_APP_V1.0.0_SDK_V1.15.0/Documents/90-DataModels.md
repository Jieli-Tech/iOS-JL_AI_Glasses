# 附录：跨模块常用数据模型字段速查

> 所属层：附录 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md)

本篇汇总库内各业务模块高频使用的数据模型（`JL_Model` 目录）关键字段，按功能域分组，便于跨模块开发时快速查阅。字段名、类型与含义均取自对应头文件声明；已标记废弃（deprecated）的字段不再收录，请改用各功能 Manager 上的替代属性。枚举类型的成员含义见 [91-状态与错误码汇总](91-StatusAndErrors.md)。

**阅读约定**

- 「类型」列写的是头文件中的声明类型；标注 `readonly` 的为只读属性。
- 含义列文字优先取自头文件注释；少量无注释字段按字段名给出功能名称级说明。
- 模型在多数场景下由对应 Manager 持有并自动更新，App 侧以 KVO / 回调读取为主，不要手动构造后回写设备。

---

## 一、设备信息域

对应模块文档：[30-连接细节参考](30-ConnectionReference.md)、[JLDeviceConfig](31-JLDeviceConfig.md)

### JLModel_Device（设备信息主模型）

头文件：`JL_Model/JLModel_Device.h`。连接成功后由命令通道填充，通过 `getDeviceModel` / `outputDeviceModel` 获取。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mBLE_UUID` | `NSString` | 设备 UUID |
| `versionProtocol` | `NSString` | 协议版本 |
| `versionFirmware` | `NSString` | 固件版本 |
| `versionUBoot` | `NSString` | uboot 版本 |
| `getMtu` | `NSInteger` | 单包固件最大发送值，APP 单次能收到最大的值 |
| `sendMtu` | `NSInteger` | 单包固件最大接收值（MaxMtu），APP 单次可发送最大值 |
| `sdkType` | `JL_SDKType` | SDK 类型 |
| `battery` | `NSUInteger` | 电量（系统电量） |
| `isBatteryCharging` | `BOOL` | 是否在充电 |
| `isSyncVoice` | `BOOL` | 是否支持音量同步 |
| `lowBattery` | `NSInteger` | 最低允许升级资源/OTA 电量 |
| `currentVol` | `NSUInteger` | 当前音量（系统音量） |
| `mediaVol` | `NSUInteger` | 媒体音量 |
| `callVol` | `NSUInteger` | 通话音量 |
| `maxVol` | `NSUInteger` | 最大音量 |
| `btAddr` | `NSString` | 经典蓝牙地址 |
| `bleAddr` | `NSString` | BLE 蓝牙地址 |
| `isSupportGOE` | `BOOL` | 是否支持 GATT Over BR/EDR |
| `isUseGOE` | `BOOL` | 是否优先使用 GATT Over BR/EDR |
| `license` | `NSString` | 平台序列号 |
| `platform` | `JL_DevicePlatform` | 平台类型（图灵、Deepbrain） |
| `btStatus` | `JL_DeviceBTStatus` | 经典蓝牙状态 |
| `currentFunc` | `JL_FunctionCode` | 当前处于的模式 |
| `funcOnlineStatus` | `uint8_t` | USB、SD、LineIn、网络电台是否在线 |
| `deviceFuncs` | `JLModelDevFunc` | 设备功能模式支持（见下表） |
| `usbVid` | `uint16_t` | USB VID（支持 PC 从机模式时，拓展区中包含此字段） |
| `usbPid` | `uint16_t` | USB PID（支持 PC 从机模式时，拓展区中包含此字段） |
| `pidvid` | `NSString` | 厂商 ID |
| `authKey` | `NSString` | 授权 Key |
| `proCode` | `NSString` | 授权 Code |
| `bootLoaderType` | `JL_BootLoader` | 是否下载 BootLoader |
| `otaBleAllowConnect` | `JL_OtaBleAllowConnect` | OTA 是否允许 BLE 连接 |
| `bleOnly` | `JL_BLEOnly` | 是否仅支持 BLE |
| `fasheEnable` | `JL_FasheEnable` | 是否支持发射模式 |
| `fasheType` | `JL_FasheType` | 当前是否为发射模式 |
| `md5Type` | `JL_MD5Type` | 是否支持 MD5 固件校验 |
| `gameType` | `JL_GameType` | 是否为游戏模式 |
| `isSupportGameModel` | `BOOL` | 是否支持游戏模式 |
| `searchType` | `JL_SearchType` | 是否支持查找设备 |
| `karaokeType` | `JL_KaraokeType` | 是否支持卡拉 OK |
| `karaokeEQType` | `JL_KaraokeEQType` | 是否禁止 APP 调节设备音效 |
| `flashType` | `JL_FlashType` | 是否外挂 Flash |
| `ancType` | `JL_AncType` | 是否支持 ANC |
| `audioFileType` | `JL_AudioFileType` | 是否支持音频文件传输功能 |
| `isSupportLog` | `BOOL` | 是否支持日志获取 |
| `isSupportDhaFitting` | `BOOL` | 是否支持辅听设置 |
| `dhaFitInfo` | `DhaFittingInfo` | 验配信息交互：版本、通道数、通道频率 |
| `dhaFitSwitch` | `DhaFittingSwitch` | 验配中断/开启的对象，仅限于监听 |
| `dhaFittingList` | `NSArray<NSNumber *>` | 通道增益值数组，先左耳后右耳，个数与验配信息中返回的一致 |
| `isSupportDevConfigInfo` | `BOOL` | 是否支持获取设备配置信息 |
| `isSupportAutoANC` | `BOOL` | 是否支持自适应 ANC |
| `isSupportMultiChannelVolume` | `BOOL` | 是否支持多通道音量（媒体音量 + 通话音量） |
| `pitchLow` | `int` | 低音 |
| `pitchHigh` | `int` | 高音 |
| `flashInfo` | `JLModel_Flash` | 外挂 Flash 信息 |
| `devPinMultiplex` | `BOOL` | 设备信息中指明，外部 SD 卡/U 盘引脚是否被复用 |
| `currentFileHandleType` | `JL_FileHandleType` | 当前文件传输句柄 |
| `currentCardType` | `JL_CardType`（readonly） | 当前文件所存放的位置 |
| `fileSubcontractTransferCrc16Type` | `JL_FileSubcontractTransferCrc16Type` | 文件分包传输是否支持 CRC16 方式 |
| `readFileInNewWayType` | `JL_ReadFileInNewWayType` | 是否以新的方式读取固件文件 |
| `smallFileWayType` | `JL_SmallFileWayType` | 是否小文件方式传输 |
| `cardInfo` | `JLModelCardInfo` | 设备存储信息（卡信息，见下） |
| `errReason` | `NSString` | 错误原因 |
| `fmtxPoint` | `uint16_t` | 发射频点 |
| `mTWS_Mode` | `uint8_t` | TWS 发射状态：普通模式 / 发射模式 |
| `mTWS_Status` | `uint8_t` | TWS 发射连接状态：未连接 / 已连接 |
| `mTWS_Addr` | `NSString` | 发射模式中，连接的外设地址 |
| `mAncModeCurrent` | `JLModel_ANC` | 当前 ANC 的模式 |
| `mAncModeArray` | `NSMutableArray` | ANC 模式数组 |
| `mCallType` | `JL_CALLType` | 通话状态（空闲 / 通话中） |
| `reverberationTypes` | `NSArray` | 混响所支持的类型 |
| `reverberationSwitchState` | `int` | 混响的开关 |
| `depthValue` | `int` | 深度值 |
| `intensityValue` | `int` | 混响度值 |
| `dynamicLimiterValue` | `int` | 混响幅值 |
| `typeSupport` | `NSString` | 目录浏览文件类型（所支持解码音频格式） |
| `lineInStatus` | `JL_LineInStatus` | LineIn 状态 |
| `fmStatus` | `JL_FMStatus` | FM 状态 |
| `fmMode` | `JL_FMMode` | FM 频段范围 |
| `currentFm` | `JLModel_FM` | 当前 FM |
| `fmArray` | `NSArray` | FM 列表 |
| `customizeInfo` | `NSData` | 自定义版本信息 |
| `ID3_Title` | `NSString` | 歌曲标题 |
| `ID3_Artist` | `NSString` | 歌手 |
| `ID3_AlBum` | `NSString` | 专辑 |
| `ID3_Genre` | `NSString` | 流派 |
| `ID3_Number` | `uint8_t` | 曲目序号 |
| `ID3_Total` | `uint16_t` | 曲目总数 |
| `ID3_Time` | `uint32_t` | 歌曲总时长 |
| `ID3_CurrentTime` | `uint32_t` | 当前播放时间 |
| `ID3_Status` | `uint8_t` | 播放状态（播放 / 暂停） |

> 已废弃字段（OTA 状态类、旧存储句柄、旧 EQ/播放/闹钟/灯光/卡拉 OK 属性等）不再列出，分别改用 `JL_OTAManager`、`JLModelCardInfo`、`JL_SystemEQ`、`JLDevPlayerCtrl`、`JL_AlarmClockManager`、`JL_LightManager`、`JL_SoundCardManager` 等对应 Manager。

### JLModelDevFunc（设备功能支持位）

头文件：`JL_Model/JLModelDevFunc.h`，来源 `device.deviceFuncs`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `currentModel` | `uint8_t` | 当前模式 |
| `isSupportEDR` | `BOOL` | 设备是否支持蓝牙（EDR） |
| `isSupportDevMusic` | `BOOL` | 设备是否支持音乐模式 |
| `isSupportDevRTC` | `BOOL` | 设备是否支持 RTC |
| `isSupportDevLineIn` | `BOOL` | 设备是否支持 LineIn |
| `isSupportDevFm` | `BOOL` | 设备是否支持 FM |
| `isSupportDevLight` | `BOOL` | 设备是否支持氛围灯 |
| `isSupportDevFMTX` | `BOOL` | 设备是否支持 FMTX |
| `isSupportDevEQ` | `BOOL` | 设备是否支持 EQ |
| `isSupportSPDIF` | `BOOL`（readonly） | 设备是否支持 SPDIF |
| `isSupportPCServer` | `BOOL`（readonly） | 设备是否支持 PC Server |
| `isShowOfflineFunc` | `BOOL` | 是否显示不在线的 USB、SD、LineIn 功能 |
| `isSupportUSB` | `BOOL` | 设备是否持有 USB |
| `isSupportSD0` | `BOOL` | 设备是否持有 SD0 |
| `isSupportSD1` | `BOOL` | 设备是否持有 SD1 |
| `isSupportNetRadio` | `BOOL` | 设备是否支持网络电台 |

### JLModel_BT（蓝牙外设信息）

头文件：`JL_Model/JLModel_BT.h`。常用于充电仓扫描外设场景。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mBtType` | `uint32_t` | 蓝牙设备类型 |
| `mBtAddress` | `NSData`（可空） | 蓝牙地址 |
| `mBtRssi` | `uint8_t` | 信号强度 |
| `mBtName` | `NSString`（可空） | 蓝牙名称 |

对应模块文档：[14-设备设置与控制](14-DeviceSettings.md)（充电仓场景）

### JLModel_Headset（TWS 耳机与充电仓状态）

头文件：`JL_Model/JLModel_Headset.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mCharging_L` | `BOOL` | 左耳是否在充电 |
| `mCharging_R` | `BOOL` | 右耳是否在充电 |
| `mCharging_C` | `BOOL` | 充电仓是否在充电 |
| `mPower` | `uint8_t` | 整机电量 |
| `mPower_L` | `uint8_t` | 左耳电量 |
| `mPower_R` | `uint8_t` | 右耳电量 |
| `mPower_C` | `uint8_t` | 充电仓电量 |
| `mLedScene` | `uint8_t` | 灯光场景 |
| `mLedEffect` | `uint8_t` | 灯光效果 |
| `mKeyLR` | `uint8_t` | 按键左右耳配置 |
| `mKeyAction` | `uint8_t` | 按键动作 |
| `mKeyFunction` | `uint8_t` | 按键功能 |
| `mMicMode` | `uint8_t` | 麦克风模式 |
| `mWorkMode` | `uint8_t` | 工作模式 |
| `mEdr` | `NSString` | 经典蓝牙地址 |

对应模块文档：[37-TWS 与 Auracast](37-TwsAndAuracast.md)

---

## 二、文件与存储域

对应模块文档：[32-文件与存储](32-FileAndStorage.md)

### JLModel_File（文件/目录条目）

头文件：`JL_Model/JLModel_File.h`。文件浏览结果的基本单元。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `fileType` | `JL_BrowseType` | 浏览条目类型（文件夹 / 文件） |
| `cardType` | `JL_CardType` | 存储设备类型 |
| `fileClus` | `uint32_t` | 文件簇号 |
| `fileIndex` | `uint16_t` | 文件索引 |
| `fileHandle` | `NSString` | 文件句柄 |
| `fileName` | `NSString` | 文件名 |
| `folderName` | `NSString` | 文件夹名 |
| `pathData` | `NSData`（可空） | 路径数据 |

### JLCardInfo（单个存储器在线信息）

头文件：`JL_Model/JLModelCardInfo.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `type` | `uint8_t` | 存储类型（USB / SD0 / SD1 / Flash / LineIn / Flash2 / Flash3 / ReservedArea，见 `JL_CardType`） |
| `isOnline` | `BOOL` | 是否在线 |
| `handle` | `NSData` | 文件句柄 |

### JLModelCardInfo（存储卡信息）

头文件：`JL_Model/JLModelCardInfo.h`，来源 `device.cardInfo`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `version` | `uint8_t` | 版本信息 |
| `cardArray` | `NSArray`（readonly） | 存储卡在线数组 |
| `cardInfos` | `NSArray<JLCardInfo *>` | 卡在线数组信息 |
| `usbOnline` | `BOOL` | USB 在线状态 |
| `sd0Online` | `BOOL` | SD0 在线状态 |
| `sd1Online` | `BOOL` | SD1 在线状态 |
| `lineInOnline` | `BOOL` | LineIn 在线状态 |
| `flashOnline` | `BOOL` | Flash 在线状态 |
| `flash2Online` | `BOOL` | Flash2 在线状态 |
| `flash3Online` | `BOOL` | Flash3 在线状态 |
| `reservedAreaOnline` | `BOOL` | ReservedArea 在线状态 |
| `isComplex` | `BOOL` | 是否处于设备复用状态 |
| `usbHandle` | `NSData` | USB 句柄 |
| `sd0Handle` | `NSData` | SD0 句柄 |
| `sd1Handle` | `NSData` | SD1 句柄 |
| `flashHandle` | `NSData` | Flash 句柄 |
| `flash2Handle` | `NSData` | Flash2 句柄 |
| `flash3Handle` | `NSData` | Flash3 句柄 |
| `reservedAreaHandle` | `NSData` | ReservedArea 句柄 |

常用方法：`hasStorageCard`（是否具备存储卡在线）、`getCardHandle:`（按 `JL_CardType` 获取存储卡句柄）。

### JLModel_Flash（外挂 Flash 信息）

头文件：`JL_Model/JLModel_Flash.h`，来源 `device.flashInfo` 与 `JL_FlashOperateManager`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mFlashSize` | `uint32_t` | Flash 大小 |
| `mFatfsSize` | `uint32_t` | FAT 系统大小 |
| `mFlashType` | `JL_FlashSystemType` | 系统类型（FATFS / RCSP） |
| `mFlashStatus` | `uint8_t` | 系统当前状态（正常 / 异常） |
| `mFlashVersion` | `uint16_t` | Flash 版本 |
| `mFlashReadMtu` | `uint16_t` | 读数 MTU |
| `mFlashWriteMtu` | `uint16_t` | 写数 MTU |
| `mFlashCluster` | `uint16_t` | 扇区大小 |
| `mFlashMatchVersion` | `NSString` | 手表兼容列表 |
| `mScreenWidth` | `uint16_t` | 屏幕宽度 |
| `mScreenHeight` | `uint16_t` | 屏幕高度 |

### JLModelFileStruct（文件结构变更通知）

头文件：`JL_Model/JLModelFileStruct.h`。当设备文件结构产生变化（增加、删除、修改文件）时由设备端主动推送。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `storageHandle` | `NSData` | 存储设备句柄 |
| `operation` | `uint8_t` | 操作类型（修改 / 删除 / 增加） |
| `cluster` | `uint32_t` | 文件簇号 |
| `filePath` | `NSString` | 文件路径 |

---

## 三、音频与录音域

对应模块文档：[33-音频与录音](33-AudioAndRecord.md)、[JLAVControlManager](13-JLAVControlManager.md)

### JLModel_SPEEX（录音/魔音配置）

头文件：`JL_Model/JLModel_SPEEX.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mSpeakType` | `JL_SpeakType` | 录音状态（开始 / 进行中 / 结束 / 结束失败） |
| `mDataType` | `JL_SpeakDataType` | 音频数据类型 |
| `mDownReason` | `JLSpeakDownReason` | 结束原因 |
| `mSampleRate` | `uint8_t` | 采样率 |
| `mVad` | `uint8_t` | 断句方（固件 / APP） |

### JLRecordParams（录音参数对象）

头文件：`JL_Model/JLModel_SPEEX.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mDataType` | `JL_SpeakDataType` | 音频类型 |
| `mVadWay` | `JLSpeakDownReason` | VAD 方式 |
| `mSampleRate` | `JLRecordSampleRate` | 采样率 |
| `speechRecognit` | `JLSpeechRecognition` | 语音助手配置参数 |

### JLSpeechRecognition（语音助手配置参数）

头文件：`JL_Model/JLModel_SPEEX.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `sendText` | `BOOL` | 是否下发识别文本 |
| `sendAIText` | `BOOL` | 是否下发 AI 文本 |
| `needPlayTTS` | `BOOL` | 是否播放 AI TTS 语音 |

### JLSpeechAiCloud（语音 AI 云数据）

头文件：`JL_Model/JLModel_SPEEX.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `version` | `uint8_t` | 版本信息 |
| `type` | `uint8_t` | 文本类型 |
| `vendorID` | `uint8_t` | 供应商 |
| `lenght` | `uint16_t` | 有效数据长度 |
| `playload` | `NSData` | 数据内容 |

### JLSpeechTTSSynthesis（TTS 语音合成数据）

头文件：`JL_Model/JLModel_SPEEX.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `version` | `uint8_t` | 版本信息 |
| `lenght` | `uint16_t` | 有效数据长度 |
| `playload` | `NSData` | 数据内容 |

### JLModel_EQ（EQ 配置）

头文件：`JL_Model/JLModel_EQ.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mMode` | `JL_EQMode` | EQ 模式（自然/摇滚/流行/经典/爵士/乡村/自定义/拉丁/舞蹈） |
| `mEqArray` | `NSArray`（可空） | EQ 频段参数数组 |

### JLModel_ANC（ANC 降噪）

头文件：`JL_Model/JLModel_ANC.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `mAncMode` | `JL_AncMode` | 耳机降噪模式（普通 / 降噪 / 通透） |
| `mAncMax_L` | `uint16_t` | 左耳最大增益 |
| `mAncCurrent_L` | `uint16_t` | 左耳当前增益 |
| `mAncMax_R` | `uint16_t` | 右耳最大增益 |
| `mAncCurrent_R` | `uint16_t` | 右耳当前增益 |

同头文件中的 `JLTWSAddrNameInfo`（手机名/经典蓝牙地址信息）：

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `isBind` | `uint8_t` | 是否被绑定 |
| `phoneEdrAddr` | `NSData` | 手机蓝牙地址 |
| `phoneName` | `NSString` | 手机名称 |

### JLModelSpdif（SPDIF 音源状态）

头文件：`JL_Model/JLModelSpdif.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `playStatus` | `BOOL` | 是否正在播放 |
| `audioType` | `JLSpdifAudioType` | 音源（HDMI / 光纤 / 同轴） |

### JLModelPCServer（PC 从机模式状态）

头文件：`JL_Model/JLModelPCServer.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `playStatus` | `BOOL` | 是否正在播放 |
| `opType` | `JLPcServerOpType` | 操作类型（上一首 / 下一首） |

### TWS 音频功能模型

头文件：`JL_Model/JLModelNoiseDetection.h`、`JLModelSceneNoiseReduction.h`、`JLModelVocalBoost.h`、`JLModelSmartPickFree.h`。

| 模型 | 字段 | 类型 | 含义 |
| --- | --- | --- | --- |
| `JLModelNoiseDetection`（风噪检测） | `version` | `uint8_t` | 版本号 |
| | `status` | `uint8_t` | 风噪检测开关（关闭 / 开启） |
| `JLModelSceneNoiseReduction`（场景降噪） | `version` | `uint8_t` | 版本号 |
| | `scene` | `uint8_t` | 场景降噪模式（智能 / 轻度 / 均衡 / 深度） |
| `JLModelVocalBoost`（人声增强） | `version` | `uint8_t` | 版本号 |
| | `status` | `uint8_t` | 人声增强开关（关闭 / 开启） |
| `JLModelSmartPickFree`（智能免摘） | `version` | `uint8_t` | 版本号 |
| | `funcType` | `uint8_t` | 功能类型（设置开关 / 设置灵敏度 / 设置启动后关闭时间 / 获取全部参数） |
| | `funcStatus` | `BOOL` | 功能开关 |
| | `senivitiy` | `uint8_t` | 灵敏度（高 / 低） |
| | `autoInterval` | `uint8_t` | 启动后关闭时间（不自动关闭 / 短 / 标准 / 长） |

对应模块文档：[37-TWS 与 Auracast](37-TwsAndAuracast.md)、[JLDeviceConfig](31-JLDeviceConfig.md)（能力位判断）

### JLAutoConfigAnc（自适应降噪处理类）

头文件：`JL_Model/AutoConfigANC/JLAutoConfigAnc.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `status` | `BOOL` | 设备开启/关闭自适应降噪的状态 |

通过 `JLAutoConfigAncPtl` 代理监听配置过程：重新检测中（`autoConfigDidConfiging`）、失败（`autoConfigDidFailed`）、成功（`autoConfigDidSucceed`）、关闭（`autoConfigDidClose`）。

对应模块文档：[JLDeviceConfig](31-JLDeviceConfig.md)

---

## 四、辅听验配域

对应模块文档：[JLDeviceConfig](31-JLDeviceConfig.md)、[30-连接细节参考](30-ConnectionReference.md)

### DhaFittingInfo（辅听耳机信息）

头文件：`JL_Model/JLDhaFitting.h`，来源 `device.dhaFitInfo`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `version` | `uint8_t` | 版本号 |
| `ch_num` | `uint8_t` | 通道数 |
| `ch_freq` | `NSArray` | 通道频率组（通道对应的频率） |

### DhaFittingSwitch（验配开关监听对象）

头文件：`JL_Model/JLDhaFitting.h`，来源 `device.dhaFitSwitch`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `leftOn` | `BOOL` | 左耳开关 |
| `rightOn` | `BOOL` | 右耳开关 |

### DhaFittingData（辅听验配数据）

头文件：`JL_Model/JLDhaFitting.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `channel` | `DhaChannel` | 左右声道 |
| `leftOn` | `BOOL` | 左开关 |
| `rightOn` | `BOOL` | 右开关 |
| `reserved` | `uint8_t` | 保留位 |
| `freq` | `uint16_t` | 通道频率 |
| `gain` | `float` | 通道增益 |

---

## 五、时间与闹钟域

对应模块文档：[14-设备设置与控制](14-DeviceSettings.md)、[33-音频与录音](33-AudioAndRecord.md)（系统时间）

### JLModel_RTC（设备时间/闹钟）

头文件：`JL_Model/JLModel_RTC.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `rtcYear` | `uint16_t` | 年 |
| `rtcMonth` | `uint8_t` | 月 |
| `rtcDay` | `uint8_t` | 日 |
| `rtcHour` | `uint8_t` | 时 |
| `rtcMin` | `uint8_t` | 分 |
| `rtcSec` | `uint8_t` | 秒 |
| `rtcEnable` | `BOOL` | RTC 使能 |
| `rtcMode` | `uint8_t` | RTC 循环模式（按位指示重复日期，零值表示只响一次） |
| `rtcIndex` | `uint8_t` | RTC 索引 |
| `rtcName` | `NSString` | 名称 |
| `ringInfo` | `RTC_RingInfo` | 自定义闹铃内容（取自设备音乐浏览所获得的句柄及簇号） |
| `RingData` | `NSData` | 闹铃数据 |

### JLModel_AlarmSetting（闹钟设置）

头文件：`JL_Model/JLModel_AlarmSetting.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `index` | `uint8_t` | 闹钟索引 |
| `isCount` | `uint8_t` | 是否可以设置闹铃次数 |
| `count` | `uint8_t` | 闹铃次数 |
| `isInterval` | `uint8_t` | 是否可以设置时间间隔 |
| `interval` | `uint8_t` | 时间间隔 |
| `isTime` | `uint8_t` | 是否可以设置时间长度 |
| `time` | `uint8_t` | 时间长度 |

### JLModel_Ring（默认铃声）

头文件：`JL_Model/JLModel_Ring.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `index` | `uint8_t` | 默认铃声序号 |
| `name` | `NSString` | 默认铃声名称 |

### RTC_RingInfo（闹铃信息）

头文件：`JL_Model/RTC_RingInfo.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `type` | `uint8_t` | 铃声类型（设备默认 / 多媒体选取） |
| `dev` | `uint8_t` | 设备索引（设备默认铃声时保留，多媒体选取时为所选设备） |
| `clust` | `uint32_t` | 闹铃文件簇号（设备默认铃声时对应 `JLModel_Ring` 的序号，多媒体选取时为所选闹铃文件簇号） |
| `len` | `uint8_t` | 铃声名称长度 |
| `data` | `NSData` | 铃声名称 |

---

## 六、FM 域

对应模块文档：[33-音频与录音](33-AudioAndRecord.md)

### JLModel_FM（FM 频道）

头文件：`JL_Model/JLModel_FM.h`。

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `fmChannel` | `uint8_t` | 频道序号 |
| `fmFrequency` | `uint16_t` | 频率 |

---

## 收录说明

- **收录范围**：`JL_Model/` 目录下 24 个头文件中的公开模型类与关键字段，按「设备信息 / 文件与存储 / 音频与录音 / 辅听验配 / 时间与闹钟 / FM」六个功能域组织。
- **排除原则**：
  1. 头文件中以 `__deprecated_msg` / `__attribute__((deprecated))` 标记的字段与方法一律不收录；
  2. 仅内部使用、未在公开头文件暴露的成员不收录；
  3. 字段含义中的取值、格式等协议细节一律不写，仅保留功能名称级描述，枚举语义见 [91-状态与错误码汇总](91-StatusAndErrors.md)。
