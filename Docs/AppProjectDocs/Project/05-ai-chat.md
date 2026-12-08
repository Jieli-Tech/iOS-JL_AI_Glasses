# 05 AI 对话与音频链路

> 所属层：业务流程层 ｜ 相关文档：[03 设备信息与能力配置](03-device-info-config.md)、[07 拍照、录像、录音与大文件回读](07-av-control.md)、[09 大数据通道](09-bigdata.md)、[11 音频与视频工具](11-media-toolkit.md)

AI 对话是 AI 眼镜的主业务链路，涉及 **对话协商、设备拾音、Opus 解码、云端 ASR/LLM/TTS、文本/TTS 下发、拍照理解**。本文按“设备侧 → App 侧 → 云端”的顺序说明。

---

## 5.1 角色与链路

| 角色 | 职责 |
|------|------|
| 眼镜设备 | 唤醒/按键触发、采麦、Opus 编码上传、状态机、播放 TTS（可选）、拍照 |
| App | 接受/拒绝进入、控制录音、解码/编码、ASR、LLM、TTS、文本与音频下发、图片理解 |
| 云端 | 语音识别、对话生成、图片理解、语音合成 |

```mermaid
flowchart LR
    Dev[眼镜设备] -->|Opus 音频| Dec[JLOpusDecoder]
    Dec --> ASR[云端 ASR]
    ASR --> LLM[LLM]
    LLM -->|文本| BigData[BigData 文本下发]
    LLM -->|工具调用| Photo[拍照/录像/录音]
    LLM --> TTS[云端 TTS]
    TTS -->|PCM| Enc[JLOpusEncoder]
    Enc -->|Opus| BigDataTTS[BigData TTS 下发]
    BigData --> Dev
    BigDataTTS --> Dev
    TTS -->|A2DP/本地| Player[JLAudioUnitPlayer]
```

---

## 5.2 前置条件

1. 设备连接就绪（`cmdTargetFeatureResult` + `cmdGetSystemInfo(.COMMON)` 成功）。
2. 设备配置支持 AI 对话：

```swift
let cfg = JLDeviceConfig.share().deviceGetAIGlassesConfig(withUUID: uuid)
let supported = cfg?.aiFunc?.supported == true && cfg?.aiFunc?.supportChat == true
```

> 配置尚未返回时主工程按“放行”处理，由实际命令回包兜底。

3. 大数据通道可用（文本/TTS 依赖）。
4. 设备未在录音/录像（麦克风/摄像头互斥）。

---

## 5.3 `JLAIChatManager`

### 5.3.1 状态

```objc
typedef NS_ENUM(UInt8, JLAIChatState) {
    JLAIChatStateIdle       = 0,
    JLAIChatStateWaiting    = 1,
    JLAIChatStateRecording  = 2,
    JLAIChatStateProcessing = 3,
    JLAIChatStateUploading  = 4,
    JLAIChatStatePlaying    = 5,
    JLAIChatStateCapturing  = 6,
};
```

| 状态 | 含义 | App 动作 |
|------|------|----------|
| `Idle` | 空闲/已退出 | 清理会话与音频 |
| `Waiting` | 等待用户说话 | 准备开麦；恢复本地播报 |
| `Recording` | 设备拾音中 | 暂停本地播报；接收音频 |
| `Processing` | 云端处理中 | 展示处理中；可延长看门狗 |
| `Uploading` | 上传大文件 | 展示上传进度 |
| `Playing` | 正在播报 | 设备播放时展示；本地播放时控制播放器 |
| `Capturing` | 正在拍照 | 等待资源信息并回读 |

### 5.3.2 进入/退出

```objc
/// SDK 主动进入
- (void)chatEnter:(JL_ManagerM *)manager
        sessionId:(uint8_t)sessionId
          timeout:(uint16_t)timeout
           config:(nullable JLAIChatConfig *)config
           result:(nullable JL_CMD_RESPOND)result;

/// 查询当前状态
- (void)chatGetState:(JL_ManagerM *)manager
              result:(void(^)(JL_CMDStatus status, JLAIChatStatus * _Nullable status))result;

/// 主动退出
- (void)chatExit:(JL_ManagerM *)manager result:(nullable JL_CMD_RESPOND)result;

/// 回复设备进入请求
- (void)replyEnterMode:(JL_ManagerM *)manager
                accept:(BOOL)accept
                config:(nullable JLAIChatConfig *)cfg
                result:(nullable JL_CMD_RESPOND)result;

/// 回复设备退出请求
- (void)replyExitMode:(JL_ManagerM *)manager result:(nullable JL_CMD_RESPOND)result;

/// 传输操作起止通知（必须成对）
- (void)notifyTransferAction:(JLAIChatAction)action
                       start:(BOOL)start
                     manager:(JL_ManagerM *)manager
                      result:(nullable JL_CMD_RESPOND)result;
```

### 5.3.3 代理

```objc
@protocol JLAIChatManagerDelegate <NSObject>
- (void)aiChatManager:(JLAIChatManager *)mgr
 didRequestEnterWithSessionId:(uint8_t)sessionId
               config:(JLAIChatConfig *)config;

- (void)aiChatManager:(JLAIChatManager *)mgr
 didRequestExitWithReason:(JLAIChatExitReason)reason;

- (void)aiChatManager:(JLAIChatManager *)mgr
       didChangeState:(JLAIChatStatus *)status;
@end
```

### 5.3.4 对话配置

```objc
@interface JLAIChatConfig : NSObject
@property (assign) BOOL needAsrText;    // 下发识别文本
@property (assign) BOOL needAnswerText; // 下发应答文本
@property (assign) BOOL needTTS;        // 需要语音播报
@property (assign) BOOL ttsToDevice;    // YES 设备播放 / NO App 本地播放
@property (readonly) uint8_t rawValue;
@end
```

主工程默认协商：

```swift
let cfg = JLAIChatConfig(asrText: true,
                         answerText: true,
                         needTTS: true,
                         ttsToDevice: true)
```

> `ttsToDevice` 决定 TTS 走向：设备播放走 Opus + 大数据；App 播放走 `JLAudioUnitPlayer` + A2DP。

### 5.3.5 退出原因

| 原因 | 含义 | 处理 |
|------|------|------|
| `Manual` | 主动退出 | 正常收尾 |
| `Timeout` | 超时 | 提示并清理 |
| `RecordFail` | 录音失败 | 提示重试 |
| `NoResource` | 资源缺失 | 提示并清理 |
| `Network` | 网络异常 | 提示重试 |
| `Auth` | 鉴权失败 | 引导重新扫码/登录 |
| `Cloud` | 云服务错误 | 提示稍后重试 |
| `SessionMismatch` | 会话 ID 不匹配 | 丢弃旧会话 |

---

## 5.4 会话生命周期

### 5.4.1 设备发起（主路径）

```mermaid
sequenceDiagram
    participant Dev as 设备
    participant Mgr as JLAIChatManager
    participant Bridge as ChatDeviceBridge
    participant Coord as ChatSessionCoordinator

    Dev->>Mgr: 请求进入（sessionId + config）
    Mgr->>Bridge: didRequestEnterWithSessionId
    Bridge->>Coord: .requestEnter
    Coord->>Coord: 能力/忙闲/录制门禁
    alt 接受
        Coord->>Bridge: replyEnter(accept: true, config)
        Bridge->>Mgr: replyEnterMode
        Dev-->>Mgr: 状态 Waiting
        Mgr->>Bridge: didChangeState(.waiting)
        Bridge->>Coord: .stateChanged
        Coord->>Bridge: startDeviceAudio(params)
        Bridge->>Dev: 开始录音
        Dev-->>Bridge: Opus 音频流
        Bridge->>Coord: .audioData
        Coord->>Coord: 解码 → ASR → LLM → TTS
        Coord->>Bridge: sendAIText / sendTTSAudio
        Coord->>Bridge: notifyAction(start/end)
        Bridge->>Dev: 文本/TTS
        Dev-->>Mgr: 状态 Playing / Waiting
    else 拒绝
        Coord->>Bridge: replyEnter(accept: false)
    end
```

### 5.4.2 App 发起

App 需要主动开启对话（如 AI 页面按钮）时：

```swift
chatManager.chatEnter(manager,
                      sessionId: nextSessionId(),
                      timeout: 30,
                      config: cfg) { status, _, _ in
    // 进入结果
}
```

进入成功后仍需等待设备推送 `Waiting` 再开麦。

### 5.4.3 状态驱动规则

主工程 `ChatSessionCoordinator` 的核心规则：

1. **收到 `Waiting` 才开麦**；同一轮内设备重复 `Waiting` 不重复开麦（`shouldReopenMic`）。
2. **`Recording` 时暂停本地播报**，避免回声被识别。
3. **`Processing` 时保持 `cloudProcessing` 的 START 状态**，收到云端结果后 END。
4. **`Playing` 时**：
   - 设备播放：等待设备回 `Waiting`；
   - 本地播放：播放结束后再决定重开麦或退出。
5. **`Capturing` 时**：等待资源信息，按 `operation` 过滤拍照资源。
6. **sessionId 变化**视为旧会话被打断：停止 TTS、结束当前轮、提示用户。

### 5.4.4 退出

```swift
// App 主动退出
chatManager.chatExit(manager, result: nil)

// 设备请求退出
func aiChatManager(_ mgr: JLAIChatManager,
                   didRequestExitWith reason: JLAIChatExitReason) {
    mgr.replyExitMode(manager, result: nil)
    // 清理 ASR/TTS/播放器
}
```

退出前必须停止录音、取消文件回读、结束所有未闭合的 action。

---

## 5.5 设备拾音 `JLDevAudioManager`

### 5.5.1 接口

```objc
- (instancetype)initWithManager:(JL_ManagerM *_Nullable)manager;

- (JL_SpeakType)cmdCheckRecordStatus;

- (void)cmdStartRecord:(JL_ManagerM *)manager
                Params:(JLRecordParams *)params
                Result:(JL_CMD_RESPOND __nullable)result;

- (void)cmdStopRecord:(JL_ManagerM *)manager
               Reason:(JLSpeakDownReason)reason
               Result:(JL_CMD_RESPOND __nullable)result;

- (void)cmdStopRecord:(JL_ManagerM *)manager
               Reason:(JLSpeakDownReason)reason
          SpeechHelper:(JLSpeechRecognition *)schr
               Result:(JL_CMD_RESPOND __nullable)result;

/// 设备主动发起时的同意/拒绝
- (void)cmdAllowSpeak;
- (void)cmdRejectSpeak;
```

### 5.5.2 代理

```objc
@protocol JLDevAudioManagerDelegate <NSObject>
- (void)devAudioManager:(JLDevAudioManager *)manager Audio:(NSData *)data;
- (void)devAudioManager:(JLDevAudioManager *)manager StartByDeviceWithParam:(JLRecordParams *)param;
- (void)devAudioManager:(JLDevAudioManager *)manager StopByDeviceWithParam:(JLSpeechRecognition *)param;
- (void)devAudioManager:(JLDevAudioManager *)manager Status:(JL_SpeakType)status;
@end
```

### 5.5.3 录音参数

```objc
@interface JLRecordParams : NSObject
@property (assign) JL_SpeakDataType mDataType;     // 推荐 OPUS
@property (assign) JLSpeakDownReason mVadWay;      // VAD 方式
@property (assign) JLRecordSampleRate mSampleRate; // 8K / 16K
@property (strong) JLSpeechRecognition *speechRecognit;
@end

@interface JLSpeechRecognition : NSObject
@property (assign) BOOL sendText;    // 下发识别文本
@property (assign) BOOL sendAIText;  // 下发 AI 文本
@property (assign) BOOL needPlayTTS; // 播放 TTS
@end
```

主工程：

```swift
let params = JLRecordParams()
params.mDataType = .OPUS
if let rate = JLRecordSampleRate(rawValue: 0x10) { // 16K
    params.mSampleRate = rate
}
params.mVadWay = .normal
let speech = JLSpeechRecognition()
speech.sendText = cfg?.needAsrText ?? false
speech.sendAIText = cfg?.needAnswerText ?? false
speech.needPlayTTS = cfg?.needTTS ?? false
params.speechRecognit = speech
audioManager.cmdStartRecord(manager, params: params, result: nil)
```

### 5.5.4 双实例与共享

- `JLDevAudioManager(manager:)`：每个设备独立实例，推荐。
- `shareDevAudioManager:WithManager:`：单例，兼容旧代码；多设备会串音，不要使用。

主工程 [ChatDeviceBridge.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/Pipeline/ChatDeviceBridge.swift) 绑定设备时创建独立实例，断开时置 nil。

### 5.5.5 设备主动开麦

设备可能自行开麦（按键/唤醒），此时 App 不应再发开始命令：

```swift
func devAudioManager(_ manager: JLDevAudioManager,
                     startByDeviceWithParam param: JLRecordParams) {
    // 只建立 ASR 订阅，不重复 cmdStartRecord
}
```

主工程用 `startASRForDeviceOpenMic()` 区分该路径。

---

## 5.6 音频编解码 `JLAudioUnitKit`

### 5.6.1 默认格式

```objc
+ (JLOpusFormat *)defaultFormats;
```

默认值：

| 参数 | 值 |
|------|----|
| 采样率 | 16000 |
| 声道 | 1 |
| 帧长 | 20ms |
| 数据大小 | 40 字节 |
| 帧 PCM 大小 | 320 字节 |
| 带头部 | YES |

### 5.6.2 解码设备音频

```swift
let decoder = JLOpusDecoder(decoder: .defaultFormats(), delegate: self)
decoder.opusDecoderInputData(opusData)

func opusDecoder(_ decoder: JLOpusDecoder, data: Data?, error: Error?) {
    guard let pcm = data else { return }
    // 送 ASR
}
```

### 5.6.3 编码下发 TTS

```swift
let encoder = JLOpusEncoder(format: .defaultJL(), delegate: self)
encoder.opusEncodeData(pcmData)

func opusEncoder(_ encoder: JLOpusEncoder, data: Data?, error: Error?) {
    guard let opus = data else { return }
    // 累积后通过 BigData 下发
}
```

> `defaultJL()` 是**无头**配置，适合设备端按固定帧长解析；`defaultFormats()` 带头部，适合文件解码。两者不要混用。

### 5.6.4 PCM 播放

```swift
var fmt = AudioStreamBasicDescription()
fmt.mSampleRate = 16000
fmt.mFormatID = kAudioFormatLinearPCM
fmt.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
fmt.mBitsPerChannel = 16
fmt.mChannelsPerFrame = 1
fmt.mBytesPerFrame = 2
fmt.mBytesPerPacket = 2
fmt.mFramesPerPacket = 1
let player = JLAudioUnitPlayer(pcmFormat: fmt)
player.play()
player.appendPCMData(pcm)
player.endPCMStream()
```

详见 [11 音频与视频工具](11-media-toolkit.md)。

---

## 5.7 文本与 TTS 下发

### 5.7.1 载荷

```objc
+ (NSData *)packAITextType:(JLBDTTextType)textType
                  supplier:(JLBDTSupplier)supplier
                      text:(NSString *)text;

+ (NSData *)packTTSAudio:(NSData *)audio;
```

文本类型：

| 类型 | 含义 |
|------|------|
| `JLBDTTextTypeAsr` | 语音识别文本 |
| `JLBDTTextTypeAnswer` | AI 应答文本 |
| `JLBDTTextTypeError` | 错误提示 |

供应商：

| 类型 | 含义 |
|------|------|
| `JLBDTSupplierJieli` | 杰理 |
| `JLBDTSupplierXunFei` | 科大讯飞 |
| `JLBDTSupplierDoubao` | 豆包 |

### 5.7.2 发送

```swift
let payload = JLBDTAIPayload.packAITextType(.answer, supplier: .jieli, text: answer)
let bigData = JL_BigData()
bigData.mType = 3          // AI 云数据
bigData.mData = payload
manager.mBigDataManager.cmdInputBigData(bigData)
```

```swift
let payload = JLBDTAIPayload.packTTSAudio(opusData)
let bigData = JL_BigData()
bigData.mType = 4          // TTS 语音合成
bigData.mData = payload
bigData.sendCompletion = { status in
    // 发送完成
}
manager.mBigDataManager.cmdInputBigData(bigData)
```

### 5.7.3 action 包裹

文本/TTS/文件回读都必须用 `notifyTransferAction` 包裹，且 **START/END 成对**：

| action | 用途 |
|--------|------|
| `JLAIChatActionTransferData` | 文本、TTS 数据 |
| `JLAIChatActionTransferFile` | 大文件（图片） |
| `JLAIChatActionCloudProcessing` | 云端耗时处理（语义/图片理解） |

主工程实现：`deliverAnswer(turn:decision:)`、`readPhotoResource(_:)`。

> 漏发 END 会导致设备一直等待，最终以超时退出会话。

---

## 5.8 拍照理解

### 5.8.1 流程

```mermaid
sequenceDiagram
    participant Coord as Coordinator
    participant AV as JLAVControlManager
    participant Dev as 设备
    participant File as 文件回读

    Coord->>Coord: 结束 cloudProcessing START
    Coord->>Dev: 等待状态回到 Waiting
    Coord->>AV: capturePhoto(sessionId)
    AV-->>Dev: 拍照命令
    Dev-->>AV: 资源信息（operation=photo）
    AV-->>Coord: didReceiveResourceInfo
    Coord->>Coord: notifyAction(.transferFile, start)
    Coord->>AV: readFileWithResourceInfo
    AV-->>Coord: 文件分块
    Coord->>Coord: notifyAction(.transferFile, end)
    Coord->>Coord: 图片上传/理解
```

### 5.8.2 主工程规则

1. **拍照前先结束云端处理段**：否则设备可能进入 `Capturing` 后以“资源缺失”退出。
2. **只认 `operation == .photo` 的资源**：录像/录音结束也会推资源信息，必须过滤。
3. **文件回读失败要发送 `cancelFileRead` 并结束 action**。
4. **图片上传用 `Uploading` 状态**展示进度。
5. 设备主动请求拍照时，先 `replyCaptureResponse`，再等待资源信息。

实现位置：`ChatSessionCoordinator.capturePhotoImage()`、`performCapturePhotoCommand()`、`readPhotoResource(_:)`。

---

## 5.9 主工程管线

| 文件 | 职责 |
|------|------|
| [ChatManager.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/ChatManager.swift) | 对外入口，绑定设备、启动/停止 |
| [ChatDeviceBridge.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/Pipeline/ChatDeviceBridge.swift) | 所有 BLEKit 调用的唯一封装 |
| [ChatSessionCoordinator.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/Pipeline/ChatSessionCoordinator.swift) | 会话状态机、ASR/LLM/TTS 编排 |
| [ChatDeviceAudioSource.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/Audio/ChatDeviceAudioSource.swift) | 设备 Opus → PCM |
| [ChatTTSSink.swift](../../../../JL_AI_Glasses/TransferHelper/ChatManager/TTS/ChatTTSSink.swift) | PCM → Opus → BigData / 本地播放 |
| [DeviceAudioRecordService.swift](../../../../JL_AI_Glasses/Modules/Glasses/ViewModel/DeviceAudioRecordService.swift) | AI 录音文件（非实时） |
| [DeviceVideoRecordService.swift](../../../../JL_AI_Glasses/Modules/Glasses/ViewModel/DeviceVideoRecordService.swift) | 设备录像 |

### 5.9.1 互斥关系

设备麦克风/摄像头同一时间只能被一个业务占用：

```mermaid
flowchart TD
    A[AI 对话] -->|占用麦克风| R[录音/录像]
    A -->|占用摄像头| P[拍照]
    R -->|互斥| A
    P -->|互斥| A
```

- AI 对话与设备录音/录像互斥；
- 录音与录像互斥；
- 设备正在录制时，AI 对话的进入请求应拒绝；
- AI 对话中请求录像/录音，应先结束对话再启动录制。

主工程用 `DeviceRecordGate.isDeviceRecording` 与 `ChatSessionCoordinator.handleEnterRequest` 双重判断。

### 5.9.2 会话 ID

| 场景 | sessionId 来源 |
|------|----------------|
| 设备发起 | 设备分配，App 原样使用 |
| App 发起 | `nextSessionId()`，0~255 循环 |
| 拍照 | 复用当前对话 sessionId |
| 设备录音/录像 | 优先复用当前对话 sessionId，否则自增 |

> sessionId 必须贯穿“命令 → 状态回调 → 资源信息 → 文件回读”，否则无法区分多轮会话。

---

## 5.10 完整时序

```mermaid
sequenceDiagram
    participant User as 用户
    participant Dev as 眼镜
    participant SDK as JL_BLEKit
    participant App as ChatManager
    participant Cloud as ASR/LLM/TTS

    User->>Dev: 唤醒/按键
    Dev->>SDK: 请求进入
    SDK->>App: requestEnter
    App->>SDK: replyEnter(accept)
    Dev->>SDK: Waiting
    App->>SDK: startRecord(OPUS/16K)
    User->>Dev: 说话
    Dev->>SDK: Opus 音频
    SDK->>App: audioData
    App->>App: Opus → PCM
    App->>Cloud: ASR
    Cloud-->>App: 文本
    App->>Cloud: LLM
    Cloud-->>App: 应答/工具调用
    alt 普通应答
        App->>SDK: notifyAction(.transferData, start)
        App->>SDK: sendAIText(ASR/Answer)
        App->>SDK: sendTTSAudio(Opus)
        App->>SDK: notifyAction(.transferData, end)
    else 拍照
        App->>SDK: notifyAction(.cloudProcessing, end)
        App->>SDK: capturePhoto
        SDK-->>App: 资源信息
        App->>SDK: readFile
        SDK-->>App: 图片数据
        App->>Cloud: 图片理解
    end
    SDK->>Dev: 播报
    Dev->>SDK: Waiting
    App->>App: 决定继续/退出
```

---

## 5.11 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 设备请求进入被拒 | 能力不支持/忙/录制中/session 重复 | 检查 gating 与 `sdkPhase` |
| 进入后没有声音 | 未等 `Waiting` 就开麦，或 VAD 未触发 | 等状态再开麦；检查录音参数 |
| ASR 识别到设备播报 | 本地 VAD 未静音 | 播报期间 `suppressLocalVAD` |
| 设备一直等待后超时 | action 未成对、TTS 发送失败 | 检查所有 START 是否有 END |
| 拍照导致会话退出 | 未先结束 `cloudProcessing` | 按 5.8 流程调整顺序 |
| 图片识别失败 | 资源 operation 未过滤，读到录像/录音 | 校验 `model.operation == .photo` |
| 多设备串音 | 使用了 `shareDevAudioManager` 单例 | 改为每设备独立 `JLDevAudioManager` |
| TTS 无法播放 | `ttsToDevice=false` 但未激活 A2DP | 激活音频会话或改为设备播放 |

---

## 5.12 相关文档

- 设备能力：[03 设备信息与能力配置](03-device-info-config.md)
- 拍照/录像/回读：[07 拍照、录像、录音与大文件回读](07-av-control.md)
- 大数据：[09 大数据通道](09-bigdata.md)
- 音频工具：[11 音频与视频工具](11-media-toolkit.md)
