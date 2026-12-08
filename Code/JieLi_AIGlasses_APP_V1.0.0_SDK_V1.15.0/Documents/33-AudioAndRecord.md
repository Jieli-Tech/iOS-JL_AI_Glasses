# 音频与录音

> 所属层：模块参考层 ｜ 前置阅读：[02-架构与核心概念](02-CoreConcepts.md) ｜ 相关文档：[JLTranslationManager](16-JLTranslationManager.md)、[JLAIChatManager](12-JLAIChatManager.md)、[JLAVControlManager](13-JLAVControlManager.md)、[JLDevAudioManagerDemo](40-JLDevAudioManagerDemo.md)

本篇覆盖实时录音链路与音频系统设置：设备录音控制、音频数据接收、EQ、音量、系统时间、声卡与Speex 降噪。

## 实时录音（JLDevAudioManager）

设备端麦克风录音的统一管理入口（新类，内部转发至 `JL_SpeexManager`，旧代码可平滑迁移）：

```objc
// 获取单例（按设备关联）
JLDevAudioManager *audio = [JLDevAudioManager shareDevAudioManager:self WithManager:manager];
audio.delegate = self;

// 发起录音：params 配置采样格式/编码等录音参数
[audio cmdStartRecord:manager Params:params Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];

// 停止录音：reason 为结束原因（含 VAD 类型）
[audio cmdStopRecord:manager Reason:reason Result:^(JL_CMD_RESPOND result) {}];

// 设备主动发起录音时的响应
[audio cmdAllowSpeak];    // 同意（设备播放提示音后开始）
[audio cmdRejectSpeak];   // 拒绝
```

代理回调：

| 回调 | 时机 |
|---|---|
| `devAudioManager:Audio:` | 持续回调录音数据分片 |
| `devAudioManager:StartByDeviceWithParam:` | 设备端主动开始录音 |
| `devAudioManager:StopByDeviceWithParam:` | 设备端主动结束录音 |
| `devAudioManager:Status:` | 录音状态变化（`JL_SpeakType`） |

录音数据为设备编码后的音频帧，业务侧解码后可接入识别/翻译/AI 对话链路（参见对应业务流程文档）。

## 魔音/降噪（JL_SpeexManager）

Speex 魔音（变声）处理管理器，按 `JLModel_SPEEX` 配置读写；`JL_ManagerM.mSpeexManager` 已标记废弃，请使用 `JL_SpeexManager shareSpeexManager` 方式获取。

## 系统均衡器（JL_SystemEQ）

```objc
JL_SystemEQ *eq = manager.mSystemEQ;

// 读取当前 EQ（模式/类型/频段数组/自定义数组/默认预设）
[eq cmdGetSystemEQ:^(JL_EQMode mode, NSArray *array) {}];

// 设置 EQ 模式与参数（params 传 nil 使用预设模式）
[eq cmdSetSystemEQ:JL_EQModeNormal Params:params];
```

核心属性：`eqMode`（模式）、`eqType`（类型）、`eqArray`（当前频段增益）、`eqCustomArray`（自定义）、`eqDefaultArray`（预设 `JLModel_EQ` 数组）、`eqFrequencyArray`（频点）。

## 系统音量（JL_SystemVolume）

```objc
[manager.mSystemVolume cmdSetSystemVolume:12 Result:^(JL_CMDStatus status, uint8_t sn, NSData *d) {}];
```

## 系统时间（JL_SystemTime）

```objc
JL_SystemTime *st = manager.mSystemTime;

// 设备当前时间（查询系统信息后由 SDK 填充）
JLModel_RTC *rtc = st.rtc;

// 设置设备时间（逐字段）
[st cmdSetSystemYear:2026 Month:9 Day:2 Hour:12 Minute:0 Second:0];
```

`cmdSetSystemTime:`（NSDate 版本）已废弃，使用逐字段版本。

## 声卡（JL_SoundCardManager）

声卡类设备的模式与参数管理，从 `manager.mSoundCardManager` 获取；能力位由设备配置决定，具体接口参见 `JL_SoundCardManager.h` 与《JLDevAudioManagerDemo》。

## 设备播放器（关联阅读）

设备端音乐播放控制（播放/暂停/切歌/快进快退/播放模式）由 `JLDevPlayerCtrl` 提供，详见 [14-设备设置与控制](14-DeviceSettings.md)。

## 注意事项

1. **录音生命周期**：`JLDevAudioManager` 为单例，切换设备时重新以新 `JL_ManagerM` 获取并更新 delegate。
2. **音频焦点**：开始录音前暂停 App 侧播放/播报，避免回声与抢占；结束后再恢复。
3. **数据背压**：录音数据回调频率高，处理线程勿做重活；解码器释放不得在数据回调内进行。
4. **能力位前置**：EQ/降噪/录音功能先查设备配置对应能力位再启用 UI。
