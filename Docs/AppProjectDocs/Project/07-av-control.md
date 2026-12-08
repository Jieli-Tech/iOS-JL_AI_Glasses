# 07 拍照、录像、录音与大文件回读

> 所属层：业务流程层 ｜ 相关文档：[05 AI 对话与音频链路](05-ai-chat.md)、[08 文件浏览与录音同步](08-file-transfer.md)、[14 状态码与错误处理](14-status-errors.md)

`JLAVControlManager` 统一管理 AI 眼镜的**拍照、录像、录音**，并负责拍照/录像结束后的**大文件回读**。

---

## 7.1 初始化与订阅

```objc
/// 推荐：同一 JL_ManagerM 返回同一实例
+ (instancetype)sharedManagerWithManager:(JL_ManagerM *)manager;

/// 单页面模式
- (instancetype)initWithManager:(JL_ManagerM *)manager;

/// 多订阅者
- (void)addDelegate:(id<JLAVControlProtocol>)delegate;
- (void)removeDelegate:(id<JLAVControlProtocol>)delegate;
```

主工程：

```swift
let av = JLAVControlManager.sharedManager(withManager: manager)
av.addDelegate(self)
```

| 页面/服务 | 订阅用途 |
|-----------|----------|
| `GlassesDeviceInitViewModel` | 配置、状态、设备停止请求、资源信息 |
| `ChatDeviceBridge` | AI 对话中的拍照与资源回读 |
| `CameraSettingViewController` | 录像配置读写 |
| `DeviceVideoRecordService` | 录像控制 |
| `DeviceAudioRecordService` | 录音控制 |

> 多页面共用时用 `sharedManagerWithManager:` + `addDelegate:`；弱引用，订阅者释放后自动移除。

---

## 7.2 回调协议

```objc
@protocol JLAVControlProtocol <NSObject>
@optional

/// 资源信息（拍照/录像完成后）
- (void)avControlManager:(JLAVControlManager *)mgr
    didReceiveResourceInfo:(JLAVCaptureModel *)model;

/// 设备主动请求拍照
- (void)avControlManager:(JLAVControlManager *)mgr
    didReceiveCaptureRequestFromDevice:(uint8_t)opSN
                             sessionId:(uint8_t)sessionId;

/// 录像状态变化
- (void)avControlManager:(JLAVControlManager *)mgr
    videoRecordStatusChanged:(JLAVRecordStatus *)status;

/// 设备请求停止录像
- (void)avControlManager:(JLAVControlManager *)mgr
    didReceiveVideoRecordStopRequest:(uint8_t)sessionId
                              reason:(JLAVRecordStopReason)reason;

/// 录音状态变化
- (void)avControlManager:(JLAVControlManager *)mgr
    audioRecordStatusChanged:(JLAVRecordStatus *)status;

/// 设备请求停止录音
- (void)avControlManager:(JLAVControlManager *)mgr
    didReceiveAudioRecordStopRequest:(uint8_t)sessionId
                              reason:(JLAVRecordStopReason)reason;

/// 文件回读进度
- (void)avControlManager:(JLAVControlManager *)mgr
    fileReadWithResourceInfo:(JLAVCaptureModel *)model
                      result:(JL_FileContentResult)result
                        size:(uint32_t)size
                        data:(nullable NSData *)data
                    progress:(float)progress;
@end
```

所有方法均为 `@optional`，只实现需要的即可。

---

## 7.3 数据模型

### 7.3.1 `JLAVCaptureModel`

| 字段 | 说明 |
|------|------|
| `operation` | 触发操作：拍照/录像/录音文件 |
| `sessionId` | 会话 ID |
| `fileType` | 文件类型 |
| `storageHandler` | 存储句柄 |
| `cluster` | 簇号 |
| `fileSize` | 文件大小 |
| `crc` | CRC |
| `filePath` | 文件路径 |

> **必须按 `operation` 分流**：拍照、录像、录音结束都会推送资源信息，误吞会导致业务错乱。主工程常量在 `AVCaptureOperation`。

### 7.3.2 `JLAVRecordStatus`

| 字段 | 说明 |
|------|------|
| `sessionId` | 会话 ID |
| `state` | `Stopped` / `Recording` / `Paused`（暂停仅录像） |
| `duration` | 已录制时长（秒） |
| `stopReason` | 停止原因 |

### 7.3.3 配置

`JLAVVideoRecordConfig`：

| 字段 | 说明 |
|------|------|
| `minDuration` | 最短录制时长（秒），低于不生成文件 |
| `maxDuration` | 最长录制时长（秒），0 不限制 |
| `orientation` | 横向/纵向 |
| `locationEnabled` | 是否记录位置 |

`JLAVAudioRecordConfig`：

| 字段 | 说明 |
|------|------|
| `minDuration` | 最短录制时长 |
| `maxDuration` | 最长录制时长，0 不限制 |

> 配置对象的 `parseFromLTVData:` / `ltvData` 负责序列化，业务层不要手拼字节。

---

## 7.4 拍照

### 7.4.1 App 主动拍照

```objc
- (void)capturePhotoWithSessionId:(uint8_t)sessionId
                     deviceNumber:(nullable NSNumber *)deviceNumber
                         callBack:(JL_CMD_RESPOND)callBack;
```

流程：

```mermaid
sequenceDiagram
    participant App
    participant AV as JLAVControlManager
    participant Dev as 设备

    App->>AV: capturePhoto(sessionId)
    AV->>Dev: 拍照命令
    Dev-->>AV: 命令结果（仅表示已送达）
    Dev-->>AV: 资源信息（operation=photo）
    AV-->>App: didReceiveResourceInfo
    App->>AV: readFileWithResourceInfo
    AV-->>App: 文件分块
```

关键点：

1. `callBack` 只表示命令是否送达，**不代表拍照成功**；
2. 拍照结果以 `didReceiveResourceInfo` 为准；
3. 收到资源信息后调用 `readFileWithResourceInfo:result:` 回读；
4. 回读失败/取消必须调用 `cancelFileRead` 并结束业务状态。

### 7.4.2 设备主动拍照

```objc
- (void)replyCaptureResponseWithOpSN:(uint8_t)opSN result:(uint8_t)result;
```

- 收到 `didReceiveCaptureRequestFromDevice:sessionId:` 后必须回复；
- `result = 0` 表示接受；
- 同一请求只允许首个调用生效，避免重复回包；
- 接受后等待资源信息，流程同上。

---

## 7.5 录像

### 7.5.1 配置

```objc
- (void)getVideoRecordConfigWithCallBack:(JL_CMD_RESPOND)callBack;
- (void)setVideoRecordConfig:(JLAVVideoRecordConfig *)config callBack:(JL_CMD_RESPOND)callBack;
```

主工程 [CameraSettingViewController.swift](../../../../JL_AI_Glasses/Modules/Glasses/Views/CameraSet/CameraSettingViewController.swift) 的“录制时长”切换：

```swift
av.getVideoRecordConfig { status, _, data in
    guard status == .success,
          let data,
          let current = JLAVVideoRecordConfig.parse(fromLTVData: data) else { return }
    let config = JLAVVideoRecordConfig()
    config.minDuration = newValue
    config.maxDuration = current.maxDuration
    config.orientation = current.orientation
    config.locationEnabled = current.locationEnabled
    av.setVideoRecordConfig(config) { status, _, _ in
        // 处理结果
    }
}
```

> 设置前先读当前配置，保留不需要修改的字段，避免覆盖设备端其他设置。

### 7.5.2 控制

```objc
- (void)startVideoRecordWithSessionId:(uint8_t)sessionId
                         deviceNumber:(nullable NSNumber *)deviceNumber
                             callBack:(JL_CMD_RESPOND)callBack;

- (void)stopVideoRecordWithSessionId:(uint8_t)sessionId
                              reason:(JLAVRecordStopReason)reason
                            callBack:(JL_CMD_RESPOND)callBack;

- (void)pauseVideoRecordWithSessionId:(uint8_t)sessionId
                             callBack:(JL_CMD_RESPOND)callBack;

- (void)syncVideoRecordStatusWithCallBack:(JLAVSyncStatusBlock)callBack;
```

状态同步：

- 连接/页面进入时调用一次 `syncVideoRecordStatus`，恢复设备当前状态；
- 设备主动推送 `videoRecordStatusChanged`，App 以推送为准；
- 设备请求停止（超时/存储下线/IO 异常）时，`didReceiveVideoRecordStopRequest` 会带回原因。

### 7.5.3 主工程

[DeviceVideoRecordService.swift](../../../../JL_AI_Glasses/Modules/Glasses/ViewModel/DeviceVideoRecordService.swift)：

- 单一状态机 `idle → starting → recording → stopping`；
- 命令回调 + 设备状态双源，任一成功即收敛；
- 停止命令失败时回到 `recording`，等待设备状态或用户重试；
- 录像与录音互斥；
- 当前只由 AI 对话的 Function Calling 触发。

---

## 7.6 录音

### 7.6.1 配置

```objc
- (void)getAudioRecordConfigWithCallBack:(JL_CMD_RESPOND)callBack;
- (void)setAudioRecordConfig:(JLAVAudioRecordConfig *)config callBack:(JL_CMD_RESPOND)callBack;
```

### 7.6.2 控制

```objc
- (void)startAudioRecordWithSessionId:(uint8_t)sessionId
                         deviceNumber:(nullable NSNumber *)deviceNumber
                             callBack:(JL_CMD_RESPOND)callBack;

- (void)stopAudioRecordWithSessionId:(uint8_t)sessionId
                              reason:(JLAVRecordStopReason)reason
                            callBack:(JL_CMD_RESPOND)callBack;

- (void)syncAudioRecordStatusWithCallBack:(JLAVSyncStatusBlock)callBack;
```

> 这里的“录音”是**设备端录音文件**，与 AI 对话的实时拾音（`JLDevAudioManager`）不同。前者落盘到设备存储，后者实时上传给 App。

### 7.6.3 主工程

[DeviceAudioRecordService.swift](../../../../JL_AI_Glasses/Modules/Glasses/ViewModel/DeviceAudioRecordService.swift)：

- 会话 ID 分配器：1~255，跳过 0，录音/录像共用；
- 录音与录像互斥；
- 设备主动停止时按 `JLAVRecordStopReason` 分流文案；
- 录音结束后触发设备文件同步（见 [08](08-file-transfer.md)）；
- AI 对话发起录音时复用对话 sessionId。

---

## 7.7 大文件回读

```objc
- (void)readFileWithResourceInfo:(JLAVCaptureModel *)model
                          result:(JL_FILE_CONTENT_BK)result;

- (void)cancelFileRead;
```

`JL_FILE_CONTENT_BK`：

```objc
typedef void(^JL_FILE_CONTENT_BK)(JL_FileContentResult result,
                                  uint32_t size,
                                  NSData *__nullable data,
                                  float progress);
```

结果枚举：

| 结果 | 含义 |
|------|------|
| `Start` | 开始 |
| `Reading` | 分块数据 |
| `End` | 完成，`data` 为累计完整数据 |
| `Cancel` | 已取消 |
| `Fail` | 失败 |
| `Null` | 文件不存在 |
| `DataError` | 数据错误 |
| `CrcFail` | CRC 失败 |

内部流程：

```mermaid
flowchart LR
    A[资源信息] --> B[匹配存储句柄]
    B --> C[设置传输句柄]
    C --> D[按簇号读取]
    D --> E[分块回调]
    E --> F{结果}
    F -- End --> G[完成]
    F -- Cancel/Fail/CrcFail --> H[清理并通知]
```

主工程在 `ChatDeviceBridge.readResource(_:)` 中订阅 `fileReadWithResourceInfo`，并在取消/失败时调用 `cancelFileRead()`。

---

## 7.8 会话 ID 规则

| 规则 | 说明 |
|------|------|
| 范围 | 0~255 |
| 分配 | 主工程 `RecordSessionIdAllocator` 从 1 开始，255 后回绕 |
| 复用 | AI 对话拍照/录像/录音优先复用对话 sessionId |
| 关联 | 命令、状态回调、资源信息、文件回读必须使用同一 sessionId |
| 冲突 | 录音与录像共用 ID 空间，避免撞号 |

---

## 7.9 互斥与状态收敛

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Starting: start
    Starting --> Recording: 命令成功/设备状态
    Starting --> Idle: 失败
    Recording --> Stopping: stop
    Stopping --> Idle: 命令成功/设备停止
    Stopping --> Recording: 停止失败
    Recording --> Idle: 设备请求停止
```

规则：

1. **录音与录像互斥**：同一时间只能有一个占用麦克风。
2. **AI 对话与录制互斥**：设备麦克风被对话占用时，不允许开始录制；反之对话进入请求应拒绝。
3. **拍照不占用麦克风**，但会占用摄像头；AI 对话中的拍照必须先结束云端处理段。
4. **设备主动停止**：超时/存储下线/IO 异常都可能触发，App 必须处理 `didReceive...StopRequest`。
5. **断开清理**：设备断开时重置录制状态，避免下次连接显示“录制中”。

---

## 7.10 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 拍照命令成功但没有资源信息 | 设备繁忙/资源缺失 | 监听资源信息与退出原因，超时清理 |
| 读到错误的文件 | 未按 `operation` 过滤 | 校验 `model.operation` |
| 录像状态不更新 | 只信命令回调，未订阅状态 | 订阅 `videoRecordStatusChanged` + 同步 |
| 停止命令失败后状态卡住 | 未回到录像态 | 失败时恢复 `recording`，等待设备推送 |
| 录音文件与实时录音混淆 | 两个不同通道 | 设备文件用 `JLAVControlManager`，实时用 `JLDevAudioManager` |
| 多页面重复处理资源信息 | 各自创建 manager | 统一用 `sharedManagerWithManager:` |
| 文件回读内存过大 | 忽略了分块 | `Reading` 时写文件，`End` 再校验大小 |

---

## 7.11 相关文档

- AI 对话拍照：[05 AI 对话与音频链路](05-ai-chat.md)
- 设备文件同步：[08 文件浏览与录音同步](08-file-transfer.md)
- 错误码：[14 状态码与错误处理](14-status-errors.md)
