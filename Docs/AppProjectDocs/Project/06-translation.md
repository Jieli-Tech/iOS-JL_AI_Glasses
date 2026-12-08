# 06 实时翻译

> 所属层：业务流程层 ｜ 相关文档：[05 AI 对话与音频链路](05-ai-chat.md)、[11 音频与视频工具](11-media-toolkit.md)、[14 状态码与错误处理](14-status-errors.md)

AI 眼镜的翻译业务分三类：

| 业务 | 入口 | 设备角色 | 主工程实现 |
|------|------|----------|-----------|
| 面对面翻译 | `JLTranslationSetModeTypeFaceToFaceTranslate` | 设备麦克风 + 手机麦克风双向 | `FaceToFaceTranslateEngine` |
| 同声翻译（录音翻译） | `RecordTranslate` / `Simultaneous` | 手机麦克风采集，设备播放 | `SimultaneousViewModel` |
| 录音翻译后处理 | 无实时模式 | 设备录音文件 → App 翻译 | `RecognitionEngine` / `TranslateHelper` |

---

## 6.1 核心类

| 类 | 作用 |
|----|------|
| `JLTranslationManager` | 翻译业务入口：初始化、模式切换、音频收发、销毁 |
| `JLTranslationManagerDelegate` | 模式变化、音频回调、错误、录音状态 |
| `JLTranslationManagerSimultaneousDelegate` | 同声翻译的从机、状态、异常 |
| `JLTranslateSetMode` | 翻译模式参数 |
| `JLTranslateAudio` | 翻译音频载荷（来源、类型、包计数、CRC、数据） |
| `JLTranslateSet` | 底层模式/缓存/TWS 交互（一般由 Manager 封装） |

---

## 6.2 初始化

```objc
- (instancetype)initWithDelegate:(id<JLTranslationManagerDelegate>)delegate
                         Manager:(JL_ManagerM *)manager
                          Result:(void(^)(BOOL success, NSError *_Nullable err))result;
```

主工程：

```swift
translationManager = JLTranslationManager(delegate: self, manager: manager) { success, error in
    if success {
        // 初始化成功，可以切模式
    } else {
        // 提示错误
    }
}
```

初始化成功只代表命令通道可用，**不代表设备支持翻译**。能力判断使用：

```objc
- (BOOL)trIsSupportTranslate;
- (BOOL)trIsPlayWithA2dp;
- (BOOL)trIsWorking;
- (BOOL)trIsSupportSimultaneousMode;
```

---

## 6.3 模式

`JLTranslateSetMode`：

```objc
@interface JLTranslateSetMode : NSObject
@property (assign) JLTranslateSetModeType modeType;
@property (assign) JL_SpeakDataType dataType; // 默认 OPUS
@property (assign) NSInteger channel;         // 默认 1
@property (assign) NSInteger sampleRate;      // 默认 16000
@end
```

模式枚举：

| 模式 | 说明 | 主工程 |
|------|------|--------|
| `Idle` | 空闲 | 退出后 |
| `OnlyRecord` | 仅录音 | 未使用 |
| `RecordTranslate` | 录音翻译 | 同声翻译页 |
| `CallTranslate` | 通话翻译 | 未使用 |
| `AudioTranslate` | 音频翻译 | 未使用 |
| `FaceToFaceTranslate` | 面对面翻译 | 面对面页 |
| `CallTranslateStereo` | 通话翻译立体声 | 未使用 |
| `CallRecord` | 通话录音 | 未使用 |
| `Simultaneous` | 同声翻译 | 接口保留 |

### 6.3.1 开始/退出

```objc
- (void)trStartTranslateMode:(JLTranslateSetMode *)mode
                       Block:(JLTranslationManagerSetBlock _Nullable)block;

- (void)trExitMode:(JLTranslationManagerSetBlock _Nullable)block;

- (void)trGetCurrentTranslationMode:(JLTranslationManagerGetBlock _Nullable)block;
```

`JLTranslationManagerSetBlock` 返回 `JLTranslateSetResultType`：

| 结果 | 含义 |
|------|------|
| `Success` | 成功 |
| `SameMode` | 已是该模式 |
| `ParamErr` | 参数错误 |
| `Call` | 通话中，无法切换 |
| `AudioPlaying` | 音频播放中 |
| `Busy` | 系统繁忙 |
| `Fail` | 操作失败 |

主工程：

```swift
let mode = JLTranslateSetMode()
mode.modeType = .faceToFaceTranslate
mode.channel = 1
mode.sampleRate = 16000
if let type = JL_SpeakDataType(rawValue: 0x02) { // OPUS
    mode.dataType = type
}
translationManager?.trStartTranslate(mode, block: { result, error in
    // result == .success
})
```

> Objective-C 头文件为 `trStartTranslateMode:Block:`；Swift 导入可能省略 `Mode` 后缀，以编译结果为准。

---

## 6.4 音频收发

### 6.4.1 代理

```objc
@protocol JLTranslationManagerDelegate <NSObject>
- (void)onInitSuccess:(NSString *)uuid;
- (void)onModeChange:(NSString *)uuid Mode:(JLTranslateSetMode *)mode;
- (void)onReceiveAudioData:(NSString *)uuid AudioData:(JLTranslateAudio *)data;
- (void)onError:(NSString *)uuid Error:(NSError *)err;

@optional
- (void)isOnCalling:(BOOL)isCalling UUID:(NSString *)uuid;
- (void)onSendAudioQueueOver:(NSString *)uuid;
- (void)onReceiveRecordStatus:(NSString *)uuid Status:(JL_SpeakType)status;
@end
```

### 6.4.2 音频模型

`JLTranslateAudio`：

| 字段 | 说明 |
|------|------|
| `sourceType` | 来源：文件/设备麦克风/手机麦克风/eSCO/A2DP |
| `audioType` | 编码：PCM/SPEEX/OPUS/MSBC/JLA_V2 |
| `count` | 包计数，倒序，0 为结束包 |
| `crc` | 音频 CRC |
| `len` | 数据长度 |
| `data` | 音频数据 |

### 6.4.3 回写译文

```objc
/// 普通翻译：写回主机
- (void)trWriteAudio:(JLTranslateAudio *)audio TranslateData:(NSData *)audioData;

/// 同声翻译：写回从机
- (void)trWriteAudioToSlave:(JLTranslateAudio *)audio TranslateData:(NSData *)audioData;

/// 无交互式下发（按 20ms/42byte JLA_V2 估算播放时长）
- (void)trWriteAudioV2:(JLTranslateAudio *)audio TranslateData:(NSData *)audioData;

/// 发送队列就绪
- (void)trSendIsRelay;
```

主工程（手机麦克风 → 设备）：

```swift
let audio = JLTranslateAudio()
if let source = JLTranslateAudioSourceType(rawValue: 2) {
    audio.sourceType = source // 手机麦克风
}
if let type = JL_SpeakDataType(rawValue: 0x02) {
    audio.audioType = type // OPUS
}
translationManager?.trWrite(audio, translate: opusData)
```

> 回写时必须携带**原音频的来源与类型**，否则设备无法匹配播放通道。

### 6.4.4 发送队列与流控

- 单包最大长度：`maxMtu`，默认 200；队列会按编码帧对齐（OPUS 40 字节、JLA_V2 42 字节）切包。
- BLE 发送窗口：设备主动推送的缓存额度优先；无推送时按发送队列节奏等待。
- `onSendAudioQueueOver`：队列排空/短暂播空，不代表翻译结束。
- 主从双链路（同声/左右耳）缓存独立，使用带 `fromManager` 的缓存回调区分来源。

---

## 6.5 面对面翻译

### 6.5.1 角色

| 方向 | 采集 | 播放 |
|------|------|------|
| 手机 → 眼镜 | 手机麦克风 | 眼镜扬声器 |
| 眼镜 → 手机 | 眼镜麦克风 | 手机扬声器 / A2DP |

### 6.5.2 流程

```mermaid
sequenceDiagram
    participant Phone as 手机
    participant TM as JLTranslationManager
    participant Dev as 眼镜
    participant Cloud as 翻译服务

    Phone->>TM: init
    Phone->>TM: trStartTranslateMode(.faceToFace)
    TM-->>Phone: onModeChange
    Dev->>TM: onReceiveAudioData(设备麦克风, OPUS)
    TM->>Phone: 解码 → 字幕
    Phone->>Cloud: 翻译设备侧语音
    Cloud-->>Phone: 译文 + TTS
    Phone->>TM: trWriteAudio(手机麦克风, OPUS)
    TM->>Dev: 播放译文
    Phone->>Phone: 本地播放手机侧译文
```

### 6.5.3 主工程实现

[FaceToFaceTranslateEngine.swift](../../../../JL_AI_Glasses/Modules/Glasses/FaceToFaceTranslation/ViewModels/FaceToFaceTranslateEngine.swift)：

1. 初始化 `JLTranslationManager`；
2. 设置 `modeType = .faceToFaceTranslate`、`channel = 1`、`sampleRate = 16000`、`dataType = OPUS`；
3. 同时初始化 `JLDevAudioManager` 接收设备实时录音；
4. 设备音频 → `JLOpusDecoder` → ASR/字幕；
5. 手机侧译文 → `JLOpusEncoder` → `trWrite`；
6. 设备侧译文在 App 本地播放；
7. 退出时 `trExitMode`，释放编解码器与音频会话。

### 6.5.4 音频来源区分

- `JLTranslateManagerDelegate.onReceiveAudioData`：翻译通道音频（设备麦克风）；
- `JLDevAudioManager.devAudioManager:Audio:`：实时录音通道音频。

两条通道可能同时存在，主工程用 `isDeviceAudioIgnored` 在设备停止说话时忽略残留包。

---

## 6.6 同声翻译 / 录音翻译

### 6.6.1 角色

- 手机麦克风采集用户说话；
- 云端实时翻译；
- 译文 TTS 通过 **A2DP** 或 **Opus 回写** 到设备播放；
- 设备不推送音频（`onReceiveAudioData` 为空）。

### 6.6.2 流程

```mermaid
flowchart LR
    Mic[手机麦克风] --> ASR[实时 ASR]
    ASR --> Trans[翻译]
    Trans --> TTS[TTS PCM]
    TTS -->|A2DP 可用| A2DP[JLAudioUnitPlayer]
    TTS -->|A2DP 不可用| Enc[JLOpusEncoder]
    Enc -->|trWriteAudio| Dev[设备播放]
```

### 6.6.3 主工程实现

[SimultaneousViewModel.swift](../../../../JL_AI_Glasses/Modules/Glasses/SimultaneousInterpretation/ViewModels/SimultaneousViewModel.swift)：

1. `JLTranslationManager` 初始化；
2. 模式设为 `.recordTranslate`；
3. `JLOpusEncoder(format: .defaultJL())` 负责编码；
4. `JLAudioUnitPlayer` 负责 A2DP PCM 播放；
5. `trIsPlayWithA2dp()` 为 true 时走本地播放，否则编码后 `trWrite`；
6. 退出时 `trExitMode` + `trDestory`。

### 6.6.4 同声翻译专用接口

```objc
- (BOOL)trIsSupportSimultaneousMode;
- (void)trEnterSimultaneousMode:(void (^)(BOOL success, NSError *_Nullable error))completion;
- (void)trExitSimultaneousMode:(void (^)(void))completion;
- (void)trPauseSimultaneousMode:(void (^)(BOOL success, NSError *_Nullable error))completion;
- (void)trResumeSimultaneousMode:(void (^)(BOOL success, NSError *_Nullable error))completion;
```

同声翻译代理：

| 方法 | 说明 |
|------|------|
| `simultaneousStateChanged:` | 状态变化 |
| `slaveDidReady:` | 从机就绪 |
| `slaveDidDisconnect:error:` | 从机断开 |
| `simultaneousDidFail:` | 同声异常 |
| `didReceiveSlaveAudio:` | 从机音频 |
| `didReceiveSlaveRecordStatus:` | 从机录音状态 |

从机回连：

- `isSlaveReconnecting == true`：SDK 正在回连，成功后会再次 `slaveDidReady`；
- `false`：不会再有回连，状态最终收敛到 Idle；
- 每个同声会话只自动回连一次，不无限重试。

---

## 6.7 编解码选择

| 编码 | 使用场景 | 参数 |
|------|----------|------|
| OPUS | 主工程全部实时链路 | 16K / 单声道 / 20ms / 40 字节 |
| JLA_V2 | 设备端兼容/低带宽 | 20ms / 42 字节 |
| PCM | 调试/本地播放 | 16K / 16bit / 单声道 |
| SPEEX / MSBC | 旧设备兼容 | 接口保留 |

编解码参数与性能建议见模块头文件；主工程只需要 OPUS。

---

## 6.8 错误与状态

| 现象 | 可能原因 | 处理 |
|------|----------|------|
| `init` 成功但模式切换失败 | 通话中/音频播放中/设备忙 | 先退出通话/播放，再重试 |
| 设备无声音 | 未携带原 `JLTranslateAudio` 类型 | 回写时保留 `sourceType` / `audioType` |
| 声音卡顿 | 单包过大/发送过快 | 调整 `maxMtu`，等待缓存额度 |
| 面对面只有单向 | 设备麦克风通道未开或 App 未订阅 `JLDevAudioManager` | 检查两条音频通道 |
| 退出后仍有声音 | 未 `trExitMode` / 未停止播放器 | 退出时完整清理 |
| 同声从机断开 | TWS 分离失败/从机离线 | 根据 `isSlaveReconnecting` 判断是否等待回连 |

---

## 6.9 其他翻译模式

SDK 还提供以下翻译模式：

- 录音模式翻译；
- 现场听译；
- 通话翻译；
- 通话翻译立体声；
- 音视频翻译；
- 通话录音模式；
- 面对面翻译（左耳 + 右耳）。

主工程当前只落地 **面对面翻译** 与 **录音翻译（同声）**。接入其他模式时，优先复用 `JLTranslationManager`，不要直接调用底层 `JLTranslateSet`。

---

## 6.10 相关文档

- 音频编解码：[11 音频与视频工具](11-media-toolkit.md)
- AI 对话：[05 AI 对话与音频链路](05-ai-chat.md)
- 错误码：[14 状态码与错误处理](14-status-errors.md)
