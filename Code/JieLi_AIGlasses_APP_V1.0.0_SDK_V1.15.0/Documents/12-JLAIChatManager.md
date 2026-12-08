[toc]

## AI 对话管理器使用

> 所属层：业务流程层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[33-AudioAndRecord](33-AudioAndRecord.md)、[JL_BigDataManager](35-JL_BigDataManager.md)

### **概述**

`JLAIChatManager` 提供 AI 对话模式的进入/退出协商、对话状态通报与传输操作通知能力，是 App 侧编排 AI 对话会话（拾音识别、应答下发、语音播报）的命令通道。

**主要功能：**
- 进入/退出 AI 对话模式（设备发起请求 → App 回复协商；App 也可主动退出）
- 对话状态通报（等待拾音/拾音/处理/上传/播报/拍照）
- 传输操作通知（包裹大数据/大文件传输的起止）
- 对话配置协商（文本下发、语音播报方式等能力位）

**角色与职责：**

| 角色 | 职责 |
|------|------|
| 用户 | 通过唤醒词或按键触发对话 |
| 眼镜设备 | 采麦拾音、推送录音数据、本地状态机、播放语音播报（可选） |
| App / JL_BLEKit | 会话编排：录音控制、语音识别、意图处理、文本/语音下发、状态响应 |
| 云服务 | 语音识别、对话应答、图像理解、语音合成 |

**核心类型：**

| 类型 | 说明 |
|----|------|
| `JLAIChatManager` | AI 对话管理器，对外唯一入口 |
| `JLAIChatManagerDelegate` | 回调协议（进入/退出请求、状态变化） |
| `JLAIChatConfig` | 对话配置（协商的文本/播报能力） |
| `JLAIChatStatus` | 会话状态（会话 ID + 状态） |
| `JLAIChatState` | 对话状态（7 种状态机） |
| `JLAIChatExitReason` | 退出原因（主动/超时/异常等） |
| `JLAIChatAction` | 传输操作行为（大数据 / 大文件 / 图片理解） |

------

## **前提条件**

对话入口必须先做能力判断——只有设备配置中 AI 功能的对话能力位开启时才启用（参见 `JLGlassesAIFunc`）：

```objc
JLModelDevFunc *devFunc = entity.mDevFunc;
if (!devFunc.aiFunc.supportChat) {
    // 设备不支持 AI 对话，隐藏/禁用对话入口
    return;
}
```

同时确保大数据传输通道可用（文本与语音下发依赖它，参见《JL_BigDataManager》）。

------

## **业务流程总览**

一次完整的 AI 对话会话分三个阶段：

```
[阶段一：进入] 设备唤醒 → 设备请求进入对话模式 → App 回复配置协商 → 双方就绪（等待说话）
[阶段二：对话] 拾音 → 识别 → 应答下发（文本/语音）→ 回到等待 → 循环
                └─ 拍照意图：拍照 → 文件读回 → 图像理解 → 应答下发
[阶段三：退出] 一轮应答完成由 App 判断继续（重复单轮）或主动退出 / 异常设备请求退出 → 双方确认空闲 → 收尾
```

状态机贯穿全程，设备每一步都会通报当前状态，App 按状态驱动 UI 与业务：

| 状态 | 说明 | App 侧建议动作 |
|------|------|--------------|
| `JLAIChatStateIdle` | 空闲（已退出） | 复位 UI、清理临时状态 |
| `JLAIChatStateWaiting` | 等待用户说话 | 就绪监听；恢复被暂停的播报 |
| `JLAIChatStateRecording` | 正在拾音 | 暂停本地播报；接收录音数据上传识别 |
| `JLAIChatStateProcessing` | 正在处理 | 展示文本下发进度 |
| `JLAIChatStateUploading` | 正在上传大文件 | 展示图片上传/识别进度 |
| `JLAIChatStatePlaying` | 正在播报 | 设备播放时展示播报中；本地播放时控制播放器 |
| `JLAIChatStateCapturing` | 正在拍照 | 等待拍照资源通知，进入大文件回读 |

------

## **阶段一：进入对话模式**

进入对话模式**由设备发起**（用户在眼镜端说唤醒词或按键）。App 在收到请求后决定是否接受，并回传对话配置完成能力协商：

```objc
#pragma mark - JLAIChatManagerDelegate

// 设备请求进入 AI 对话模式（设备端唤醒词/按键触发）
- (void)aiChatManager:(JLAIChatManager *)mgr didRequestEnterWithSessionId:(uint8_t)sessionId config:(JLAIChatConfig *)config {
    // 按产品能力决定接受与否；sessionId 用于标识本轮会话，并回传对话配置
    JLAIChatConfig *cfg = [JLAIChatConfig configWithAsrText:YES
                                                 answerText:YES
                                                    needTTS:YES
                                                ttsToDevice:NO];
    [mgr replyEnterMode:device accept:YES config:cfg result:^(JL_CMDStatus s, uint8_t sn, NSData *d) {
        if (s == JL_CMDStatusSuccess) {
            // 协商完成，后续按 self.aiChat.effectiveConfig 分支处理文本与播报
        }
    }];
}
```

**配置协商说明**（`JLAIChatConfig`）：

| 属性 | 说明 |
|------|------|
| `needAsrText` | 是否把用户说话的识别文本下发给设备显示 |
| `needAnswerText` | 是否把对话应答文本下发给设备显示 |
| `needTTS` | 是否需要应答语音播报 |
| `ttsToDevice` | YES 语音由设备播放（经大数据通道下发）/ NO 由 App 本地播放 |

设备回复后，最终生效的配置以 `effectiveConfig` 为准——后续文本与播报分支一律依据它处理，不要依赖请求时的建议值。

接受请求后设备会推送 `WAITING` 状态，表示会话就绪、等待用户说话。设备同时启动了超时任务：一段时间内没有有效交互会自动请求退出（原因 `JLAIChatExitReasonTimeout`）。

------

## **阶段二：一轮对话**

### 1. 拾音与识别（RECORDING）

设备推送 `RECORDING` 状态后，App 侧启动录音链路：

```objc
- (void)aiChatManager:(JLAIChatManager *)mgr didChangeState:(JLAIChatStatus *)status {
    switch (status.state) {
        case JLAIChatStateRecording: {
            // 1. 暂停本地播报（避免抢音频）
            [self.ttsPlayer pause];
            // 2. 开启设备实时录音（复用现有实时录音/Opus 链路）
            // 3. 接收录音数据 → Opus 解码 → 上传云识别
            [self startAsrSession];
        } break;
        case JLAIChatStateWaiting: {
            // 一轮结束回到等待：恢复被暂停的播报
            [self.ttsPlayer resume];
        } break;
        case JLAIChatStateIdle: {
            // 会话结束：收尾
            [self stopAsrSession];
            [self.ttsPlayer stop];
            [self resetChatUI];
        } break;
        default:
            break;
    }
}
```

结束拾音有两条路径：
- App 侧拿到云识别的最终结果后，主动停止设备录音；
- 用户长时间不说话，设备侧超时主动停止。

### 2. 应答下发（普通对话）

云服务返回对话应答后，用传输操作通知把数据下发**包裹**起来（开始 → 传输 → 结束，必须成对）：

```objc
// 1. 通知开始传输大数据
[self.aiChat notifyTransferAction:JLAIChatActionTransferData start:YES manager:device result:nil];

// 2. 按协商配置下发文本（AI 云数据载荷封装）
if (self.aiChat.effectiveConfig.needAsrText) {
    NSData *asrPayload = [JLBDTAIPayload packAITextType:JLBDTTextTypeAsr
                                               supplier:JLBDTSupplierJieli
                                                   text:asrText];
    [bdt writeData:device Type:3 Data:asrPayload];
}
if (self.aiChat.effectiveConfig.needAnswerText) {
    NSData *answerPayload = [JLBDTAIPayload packAITextType:JLBDTTextTypeAnswer
                                                  supplier:JLBDTSupplierJieli
                                                      text:answerText];
    [bdt writeData:device Type:3 Data:answerPayload];
}

// 3. 语音播报环节（needTTS 开启时）
if (self.aiChat.effectiveConfig.needTTS) {
    if (self.aiChat.effectiveConfig.ttsToDevice) {
        // 设备播放：语音数据经大数据通道下发，设备推送播报状态并自行播放
        NSData *ttsPayload = [JLBDTAIPayload packTTSAudio:ttsAudioData];
        [bdt writeData:device Type:4 Data:ttsPayload];
    } else {
        // 本地播放：App 播放器直接播放，设备不接收语音数据
        [self.ttsPlayer play:ttsAudioData];
    }
}

// 4. 通知结束传输
[self.aiChat notifyTransferAction:JLAIChatActionTransferData start:NO manager:device result:nil];
// 此后设备推送 WAITING，可进入下一轮
```

### 3. 拍照意图

对话意图命中"拍照"时，复用音视频控制的大文件回读能力（参见《JLAVControlManager》）：

```objc
// 1. 触发设备拍照（JLAVControlManager capturePhotoWithSessionId:...）
// 2. 收到拍照资源信息后，通知开始传输大文件
[self.aiChat notifyTransferAction:JLAIChatActionTransferFile start:YES manager:device result:nil];

// 3. 大文件读回设备端图片（此时设备推送 UPLOADING 状态）
[av readFileWithResourceInfo:model result:^(JL_FileContentResult r, uint32_t size, NSData *data, float p) {
    if (r == JL_FileContentResultSucceed && p >= 1.0) {
        // 4. 通知结束传输（结束后设备回到等待态）
        [self.aiChat notifyTransferAction:JLAIChatActionTransferFile start:NO manager:device result:nil];
        // 5. 通知图片理解开始（图片理解较耗时，需让设备端保持等待）
        [self.aiChat notifyTransferAction:JLAIChatActionImageUnderstanding start:YES manager:device result:nil];
        // 6. 图片上传云服务做图像理解，得到应答后走「应答下发」环节
        [self uploadImageForUnderstanding:data];
        // 7. 通知图片理解结束
        [self.aiChat notifyTransferAction:JLAIChatActionImageUnderstanding start:NO manager:device result:nil];
    }
}];
```

### 4. 会话延续与退出判断

协议不再区分「单轮/连续」模式，由 App 在每轮应答结束后自行判断是否继续：

```objc
// 状态回到 WAITING 表示本轮完成：App 判断继续则重复拾音→应答流程；否则主动退出
[self.aiChat chatExit:device result:^(JL_CMDStatus s, uint8_t sn, NSData *d) {}];
```

会话通过 **Session ID** 区分：新状态携带的会话 ID 变化，即代表旧会话/应答被取消或打断，App 应按新会话处理。

------

## **阶段三：退出对话模式**

两条退出路径：

**路径一：App 主动退出**（一轮应答完成不再继续或用户点击退出）——直接调用 `chatExit`。

**路径二：设备请求退出**（超时或异常）——App 在代理中回复确认：

```objc
// 设备请求退出（超时/录音失败/资源缺失/网络异常/鉴权失败/云服务错误）
- (void)aiChatManager:(JLAIChatManager *)mgr didRequestExitWithReason:(JLAIChatExitReason)reason {
    [mgr replyExitMode:device result:^(JL_CMDStatus s, uint8_t sn, NSData *d) {
        // 按 reason 决定是否给用户提示（如"网络异常导致对话结束"）
    }];
}
```

无论哪条路径，收到 `IDLE` 状态即视为会话结束，执行统一收尾：停止录音任务、停止/恢复播报、复位对话 UI、清理临时状态。

断开连接时复位本地状态：

```objc
// 设备断连回调中
[self.aiChat resetState];
```

------

## **接口参考**

### JLAIChatManager

| 方法 | 说明 |
|------|------|
| `chatEnter:sessionId:timeout:config:result:` | App 主动进入 AI 对话模式（指定会话 ID） |
| `chatGetState:result:` | 查询设备当前会话状态（返回 `JLAIChatStatus`） |
| `chatExit:result:` | App 主动退出 AI 对话模式 |
| `replyEnterMode:accept:config:result:` | 回复设备进入对话模式的请求（accept 为 NO 表示拒绝） |
| `replyExitMode:result:` | 回复设备退出对话模式的请求 |
| `notifyTransferAction:start:manager:result:` | 通知传输操作状态，须成对调用（开始/结束） |
| `resetState` | 复位本地状态缓存（断连时调用） |

**属性：**

| 属性 | 类型 | 说明 |
|------|------|------|
| `currentState` | `JLAIChatState` | 本地缓存的状态 |
| `currentSessionId` | `uint8_t` | 当前会话 ID（v1.0.4 起，以最新状态通报为准） |
| `effectiveConfig` | `JLAIChatConfig *` | 进入模式后协商生效的配置 |

### JLAIChatConfig

| 属性 | 类型 | 说明 |
|------|------|------|
| `needAsrText` | `BOOL` | 是否下发识别文本给设备 |
| `needAnswerText` | `BOOL` | 是否下发应答文本给设备 |
| `needTTS` | `BOOL` | 是否需要应答语音播报 |
| `ttsToDevice` | `BOOL` | YES 语音由设备播放 / NO 由 App 本地播放 |

------

## **与大数据传输配合**

对话会话中的文本与语音通过大数据通道下发（参见《JL_BigDataManager》），载荷使用 `JLBDTAIPayload` 封装。

**AI 云数据解析结果（`parseAIData:` 返回字典）：**

| Key | 类型 | 说明 |
|-----|------|------|
| `textType` | `NSNumber` | 文本类型（识别文本 / 应答文本 / 错误提示） |
| `supplier` | `NSNumber` | 供应商 |
| `text` | `NSString` | UTF-8 文本内容 |

**传输操作通知包裹顺序（必须成对）：**

```objc
// 1. 传输开始
[mgr notifyTransferAction:JLAIChatActionTransferData start:YES manager:device result:nil];
// 2. 大数据/大文件传输...
// 3. 传输结束
[mgr notifyTransferAction:JLAIChatActionTransferData start:NO manager:device result:nil];
```

------

## **注意事项**

1. **进入对话模式由设备发起**（唤醒词或按键），App 在 `didRequestEnterWithSessionId:config:` 中回复；会话 ID 由设备指定，`effectiveConfig` 以设备最终生效的配置为准，文本/播报分支按其处理。
2. **语音播报不重复播放**：`ttsToDevice == YES` 时音频经大数据通道交由设备播放；`NO` 时由 App 本地播放。拾音状态期间必须暂停本地播报，回到等待状态后再恢复。
3. **传输通知必须成对**：`notifyTransferAction` 的开始/结束须严格包裹一次传输，否则设备状态机可能停留在处理中。
4. **退出时机**：应答下发完成、状态回到 `WAITING` 之后再发退出（或决定继续下一轮），避免打断设备收尾。
5. **超时双保险**：设备侧有会话超时任务，App 侧也应为识别/云服务请求设置超时，超时按网络异常路径收尾。
6. **数据格式区分**：AI 云数据（文本）与语音播报数据的载荷封装不同（`packAITextType` / `packTTSAudio`），不要混用。
7. **设备繁忙容错**：回复结果为繁忙或操作进行中时，App 侧应提示并避免重复下发。
8. **能力前置判断**：对话入口应通过设备配置信息中 AI 功能的 `supportChat` 能力位做 gating（参见 `JLGlassesAIFunc`）。
