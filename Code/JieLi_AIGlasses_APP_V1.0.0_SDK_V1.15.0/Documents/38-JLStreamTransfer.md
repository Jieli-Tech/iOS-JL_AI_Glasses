# JLStreamTransfer 流媒体传输模块开发指南

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[02-CoreConcepts](02-CoreConcepts.md)

## 1. 模块简介
`JLStreamTransfer` 是杰理蓝牙 SDK (`JL_BLEKit`) 中负责与设备端（如智能手表等）进行流媒体数据（如麦克风、摄像头）传输的模块。
它负责处理获取在线外设信息、协商并开启/停止流媒体传输通道，以及对底层分包接收的数据进行组装后向上层抛出完整的流媒体帧。同时支持 APP 向设备端推送流媒体数据，以及处理来自设备端的异常报告和主动请求。

**主要功能：**
- **接收模式**：APP 获取设备端的摄像头/麦克风数据
- **推送模式**：APP 向设备端推送视频/音频数据
- **JPEG 分帧发送优化**：首帧/头变化时单独发送 `0x01` Header，后续帧只发 `0x02` 裸数据，减少重复传输
- **设备主动请求**：处理设备端发起的开启/停止传输请求
- **异常处理**：接收和上报传输过程中的异常情况

涉及的核心文件：
- `JLStreamTransfer`: 传输管理与代理回调接口定义。
- `JLStreamDataModel`: 传输涉及到的配置、请求、响应及数据帧模型定义。

---

## 2. 快速开始

### 2.1 初始化

```objc
#import <JL_BLEKit/JL_BLEKit.h>
#import <JLLogHelper/JLLogHelper.h>

// 初始化传输管理器
self.streamTransfer = [[JLStreamTransfer alloc] initWithManager:self.bleManager];
self.streamTransfer.delegate = self;
```

### 2.2 典型使用流程

使用流媒体传输功能遵循以下标准流程：

**接收模式（APP 获取设备数据）：**
1. **获取设备信息** → 2. **发起接收请求** → 3. **接收数据** → 4. **停止传输**

**推送模式（APP 向设备推送数据）：**
1. **获取设备信息** → 2. **发起推送请求** → 3. **推送数据** → 4. **停止推送**

---

## 3. 使用示例

### 3.1 场景一：APP 主动获取设备端摄像头数据

此场景下，APP 请求设备端开启摄像头并向 APP 传输数据流。

> **⚠️ 重要提示**：发起传输前**必须先调用获取设备信息接口**，否则后续请求将因缺少必要配置数据而失败。

#### 步骤 1：获取设备外设信息

```objc
[self.streamTransfer getInfoWithResult:^(JL_CMDStatus status, JLStreamGetInfoResponseModel * _Nullable response) {
    if (status == JL_CMDStatusSuccess && response) {
        // 保存获取到的外设信息供后续使用
        self.devicePeripherals = response.peripherals;
        
        // 遍历查看设备支持的外设
        for (JLStreamPeripheralResponseModel *p in response.peripherals) {
            NSString *typeName = (p.type == JLStreamDataTypeCamera) ? @"摄像头" : @"麦克风";
            JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"发现外设: %@ (编号: %d)", typeName, p.number);
        }
    }
}];
```

#### 步骤 2：发起开启摄像头请求

```objc
- (void)startCameraStream {
    // 检查是否已获取外设信息
    if (!self.devicePeripherals || self.devicePeripherals.count == 0) {
        JLLogManager.logLevel(JLLOG_LEVEL_ERROR, content: @"请先获取设备外设信息");
        return;
    }
    
    // 查找摄像头外设
    for (JLStreamPeripheralResponseModel *p in self.devicePeripherals) {
        if (p.type == JLStreamDataTypeCamera) {
            // 创建摄像头请求
            JLStreamPeripheralRequestModel *cameraReq = [[JLStreamPeripheralRequestModel alloc] 
                initWithType:JLStreamDataTypeCamera 
                       index:1 
                      number:p.number 
                       codec:JLStreamCameraCodecTypeJPEG];
            
            // 使用设备建议的参数
            cameraReq.fps = p.fps;
            cameraReq.width = p.width;
            cameraReq.height = p.height;
            
            // 创建传输请求
            JLStreamStartTransferModel *startReq = [[JLStreamStartTransferModel alloc] 
                initWithExpectedMtu:512 
                        peripherals:@[cameraReq]];
            startReq.dir = 0; // 0: 请求对方开始传输 (APP 接收数据)
            
            // 发起请求
            [self.streamTransfer startTransferWithModel:startReq 
                                                 Result:^(JL_CMDStatus status, JLStreamStartResponseModel * _Nullable response) {
                if (status == JL_CMDStatusSuccess && response) {
                    JLStreamStartStatusModel *camStatus = response.statusList.firstObject;
                    if (camStatus.status == JLStreamTransferStatusSuccess) {
                        JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"摄像头开启成功，协商 MTU: %d", response.negotiatedMtu);
                    } else {
                        JLLogManager.logLevel(JLLOG_LEVEL_ERROR, content: @"摄像头开启失败，状态: %d", camStatus.status);
                    }
                }
            }];
            break;
        }
    }
}
```

#### 步骤 3：接收视频数据

```objc
#pragma mark - JLStreamTransferDelegate

- (void)streamTransfer:(JLStreamTransfer *)transfer 
   didRecevieCompleteModel:(JLStreamDataModel *)dataModel 
              peripheral:(JLStreamPeripheralResponseModel *)peripheral {
    
    if (peripheral.type == JLStreamDataTypeCamera) {
        NSData *jpegData = dataModel.payloadData;
        
        // 将 JPEG 数据转换为图片并显示
        UIImage *image = [UIImage imageWithData:jpegData];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.previewImageView.image = image;
        });
        
        JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"收到视频帧，大小: %lu 字节", (unsigned long)jpegData.length);
    }
}
```

#### 步骤 4：停止传输

```objc
- (void)stopCameraStream {
    JLStreamPeripheralRequestModel *stopReq = [[JLStreamPeripheralRequestModel alloc] 
        initWithType:JLStreamDataTypeCamera 
               index:1 
              number:1 
               codec:JLStreamCameraCodecTypeJPEG];
    
    [self.streamTransfer stopTransferWithModels:@[stopReq] 
                                         Result:^(JL_CMDStatus status) {
        JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"停止传输状态: %d", status);
    }];
}
```

---

### 3.2 场景二：APP 主动获取设备端麦克风数据

```objc
- (void)startMicrophoneStream {
    for (JLStreamPeripheralResponseModel *p in self.devicePeripherals) {
        if (p.type == JLStreamDataTypeMic) {
            JLStreamPeripheralRequestModel *micReq = [[JLStreamPeripheralRequestModel alloc] 
                initWithType:JLStreamDataTypeMic 
                       index:1 
                      number:p.number 
                       codec:0]; // PCM 编码
            
            // 解析支持的采样率（以第一个支持的为准）
            micReq.sr = [self getFirstSupportedSampleRate:p.sr];
            
            JLStreamStartTransferModel *startReq = [[JLStreamStartTransferModel alloc] 
                initWithExpectedMtu:512 
                        peripherals:@[micReq]];
            startReq.dir = 0;
            
            [self.streamTransfer startTransferWithModel:startReq Result:^(JL_CMDStatus status, JLStreamStartResponseModel * _Nullable response) {
                if (status == JL_CMDStatusSuccess) {
                    JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"麦克风开启成功");
                }
            }];
            break;
        }
    }
}

// 辅助方法：获取第一个支持的采样率
- (uint8_t)getFirstSupportedSampleRate:(uint32_t)srMask {
    for (int i = 0; i < 9; i++) {
        if (srMask & (1 << i)) {
            return i; // 返回采样率序号 0-8
        }
    }
    return 0; // 默认 8000Hz
}

// 接收音频数据
- (void)streamTransfer:(JLStreamTransfer *)transfer 
   didRecevieCompleteModel:(JLStreamDataModel *)dataModel 
              peripheral:(JLStreamPeripheralResponseModel *)peripheral {
    
    if (peripheral.type == JLStreamDataTypeMic) {
        NSData *audioData = dataModel.payloadData;
        // TODO: 播放或处理音频数据
        JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"收到音频数据，大小: %lu 字节", (unsigned long)audioData.length);
    }
}
```

---

### 3.3 场景三：设备端主动请求 APP 推流

此场景下，设备端（如手表）主动请求 APP 开启摄像头并向设备端推送数据。

```objc
#pragma mark - JLStreamTransferDelegate

// 接收设备端的开启请求
- (void)streamTransfer:(JLStreamTransfer *)transfer 
didReceiveStartTransferRequest:(JLStreamStartTransferModel *)request {
    
    if (request.dir == 1) { // 1: 设备要求 APP 推流
        for (JLStreamPeripheralRequestModel *p in request.peripherals) {
            if (p.type == JLStreamDataTypeCamera) {
                JLLogManager.logLevel(JLLOG_LEVEL_INFO, content: @"设备请求摄像头推流，期望 MTU: %d", request.expectedMtu);
                
                // 根据请求参数配置本地摄像头
                [self setupLocalCameraWithFPS:p.fps width:p.width height:p.height];
                
                // 开始采集并推流
                [self startCaptureAndPushStreamWithMtu:request.expectedMtu];
            }
        }
    }
}

// 接收设备端的停止请求
- (void)streamTransfer:(JLStreamTransfer *)transfer 
 didReceiveStopTransferRequest:(JLStreamStopTransferModel *)request {
    JLLogManager.logLevel(JLLOG_LEVEL_INFO, content: @"设备请求停止推流");
    [self stopLocalCameraCapture];
}
```

---

### 3.4 场景四：APP 主动推送视频数据到设备端

此场景下，APP 主动发起推送请求，将视频数据（如 JPEG 图片）推送到设备端显示。

#### 步骤 1：发起推送请求

```objc
- (void)startPushStreamToDevice {
    // 创建设备端期望的摄像头请求（dir=1 表示推送）
    JLStreamPeripheralRequestModel *cameraReq = [[JLStreamPeripheralRequestModel alloc] 
        initWithType:JLStreamDataTypeCamera 
               index:1 
              number:1 
               codec:JLStreamCameraCodecTypeJPEG];
    
    // 设置视频参数
    cameraReq.fps = 15;
    cameraReq.width = 320;
    cameraReq.height = 240;
    
    // 创建推送请求
    JLStreamStartTransferModel *pushReq = [[JLStreamStartTransferModel alloc] 
        initWithExpectedMtu:512 
                peripherals:@[cameraReq]];
    pushReq.dir = 1; // 1: APP 推送到设备端
    
    // 发起推送请求
    [self.streamTransfer startPushStreamWithModel:pushReq 
                                           Result:^(JL_CMDStatus status, JLStreamStartResponseModel * _Nullable response) {
        if (status == JL_CMDStatusSuccess && response) {
            JLStreamStartStatusModel *camStatus = response.statusList.firstObject;
            if (camStatus.status == JLStreamTransferStatusSuccess) {
                JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"推送会话建立成功，协商 MTU: %d", response.negotiatedMtu);
                // 开始采集视频并推送
                [self startVideoCaptureAndPush];
            } else {
                JLLogManager.logLevel(JLLOG_LEVEL_ERROR, content: @"推送会话建立失败，状态: %d", camStatus.status);
            }
        }
    }];
}
```

#### 步骤 2：推送视频数据（基础方式）

```objc
- (void)startVideoCaptureAndPush {
    // 使用定时器模拟视频帧采集
    self.captureTimer = [NSTimer scheduledTimerWithTimeInterval:0.1 
                                                          target:self 
                                                        selector:@selector(captureAndPushFrame) 
                                                        userInfo:nil 
                                                         repeats:YES];
}

- (void)captureAndPushFrame {
    // 获取一帧 JPEG 数据（示例：从摄像头或本地获取）
    NSData *jpegData = [self captureJPEGFrame];
    
    // 方式1：使用默认外设（第一个外设）
    NSError *error;
    BOOL success = [self.streamTransfer pushStreamData:jpegData error:&error];
    
    // 方式2：指定外设（当有多个外设时）
    // BOOL success = [self.streamTransfer pushStreamData:jpegData index:1 error:&error];
    
    if (!success) {
        JLLogManager.logLevel(JLLOG_LEVEL_ERROR, content: @"推送失败: %@", error.localizedDescription);
    }
}

#pragma mark - JLStreamTransferDelegate

/// 一帧数据发送完成回调
- (void)streamTransfer:(JLStreamTransfer *)transfer 
   didSendFrameWithSeq:(uint16_t)seq 
                 index:(uint8_t)index {
    JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"帧 %d (index:%d) 发送完成", seq, index);
}
```

#### 步骤 2（进阶）：JPEG 分帧发送（推荐用法）

JPEG 分帧发送的目标是：**首帧或头变化时发送 JPEG Header，后续帧只发送 JPEG 裸数据**，减少重复传输。

> ⚠️ **不要使用 `setJPEGHeaderData:forIndex:` + `pushStreamData:index:error:` 来实现这条链路。**
>
> 该组合会让 SDK 内部按“首帧 0x03 完整帧、后续 0x02 裸数据”发送，但接收端通常只在收到 `0x01` 头帧时缓存 Header；同时 SDK 跳过头时若仍按完整 JPEG 计算 `frameSize` / CRC，后续裸数据帧会因缺少头或 CRC 不匹配被丢弃，典型现象就是**设备只显示第一帧**。

正确的做法是在 App 层拆分 JPEG，并显式指定 `dataType`：

| dataType | 含义 | 使用场景 |
|----------|------|---------|
| `0x01` | 只有 JPEG Header | 首帧、Header 变化、设备报错后重新发头 |
| `0x02` | 只有 JPEG 裸数据 | 后续每一帧 |
| `0x03` | Header + 裸数据（完整 JPEG） | 不分帧模式、H264 整帧 |

##### 1. 拆分 JPEG Header / Body

使用 `JLVideoTool` 的 `JLJPEGEncoder`：

```objc
JLJPEGEncoder *encoder = [[JLJPEGEncoder alloc] init];
NSError *error = nil;
JLJPEGSeparatedData *separated = [encoder separateJPEGData:jpegData error:&error];

if (!separated || separated.headerData.length == 0 || separated.scanData.length == 0) {
    // 拆分失败时回退为完整帧，避免中断推流
    [self.streamTransfer pushStreamData:jpegData index:1 dataType:0x03 error:&error];
    return;
}
```

##### 2. 先发头，再发体

```objc
// cachedJPEGHeader 由上层维护；首帧或 Header 变化时发送 0x01
if (!self.cachedJPEGHeader ||
    ![self.cachedJPEGHeader isEqualToData:separated.headerData]) {
    self.cachedJPEGHeader = separated.headerData;
    [self.streamTransfer pushStreamData:separated.headerData
                                  index:1
                               dataType:0x01
                                  error:&error];
}

// 每一帧都发送裸数据
[self.streamTransfer pushStreamData:separated.scanData
                              index:1
                           dataType:0x02
                              error:&error];
```

##### 3. 异常恢复

收到设备异常报告后，清空上层 Header 缓存即可；下一帧会重新走 `0x01` 头 + `0x02` 体：

```objc
- (void)streamTransfer:(JLStreamTransfer *)transfer
 didReceiveErrorReport:(JLStreamErrorReportModel *)report {
    self.cachedJPEGHeader = nil;
}
```

##### 4. 数据流示意

```text
第 1 帧: [JPEG Header]  → dataType = 0x01
         [JPEG Body]    → dataType = 0x02
第 2 帧: [JPEG Body]    → dataType = 0x02
第 3 帧: [JPEG Body]    → dataType = 0x02
...
设备报错后：
下一帧: [JPEG Header]   → dataType = 0x01
         [JPEG Body]    → dataType = 0x02
```

> **为什么这样能避免只显示第一帧？**
>
> 每次 `pushStreamData:index:dataType:` 都是一次独立帧推送，SDK 会按当前 payload 计算 `frameSize` 和 CRC；Header 与 Body 不再依赖 SDK 内部的“跳过 header”逻辑，接收端也能按 `0x01` 缓存头、按 `0x02` 拼接裸数据。

> **多 payload 背压注意**：一个逻辑帧可能对应两次 push（`0x01` + `0x02`）。如果上层实现了“1 帧在途 + 最新帧邮箱”，必须等这两次 `didSendFrameWithSeq` 回调都完成，再释放 in-flight，否则会提前取下一帧。

> **接收侧同样要防止组包异常**：SDK 的 `JLStreamDataAssembler` 会按 `0x01` 缓存 JPEG Header、按 `0x02` 拼接裸数据；`didRecevieCompleteModel` 回调拿到的应是完整 JPEG。App 在送入播放器前仍需校验 SOI（`FF D8`）和 EOI（`FF D9`），异常帧计入丢帧数并丢弃。`didRecevieError` 属于组包/CRC 错误，按非致命处理，SDK 会自动通过 `0x37/0x03` 上报异常，设备应重发 `0x01` Header。

#### 步骤 3：停止推送

```objc
- (void)stopPushStream {
    // 停止采集
    [self.captureTimer invalidate];
    self.captureTimer = nil;
    
    // 停止推送会话
    [self.streamTransfer stopPushStreamWithIndices:@[@1] 
                                            Result:^(JL_CMDStatus status) {
        JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"停止推送状态: %d", status);
    }];
}
```

### 3.5 场景五：推送流媒体到设备端（完整流程）

此场景演示 APP 向设备端推送视频/音频数据的完整流程，包括设备能力检查、会话建立、数据推送和异常处理。

#### 推送流程概览

```
┌─────────┐     获取设备配置      ┌─────────┐
│   SDK   │ ──────────────────> │  DEVICE │
│ (APP端) │ <────────────────── │ (设备端) │
└─────────┘   回复配置信息        └─────────┘
     │                              │
     │ 检查 isSupportStreamingTransfer │
     │ (功能选项 Bit12)               │
     ▼                              ▼
┌─────────┐     获取外设信息      ┌─────────┐
│   SDK   │ ──────────────────> │  DEVICE │
│ (APP端) │ <────────────────── │ (设备端) │
└─────────┘   回复外设列表        └─────────┘
     │                              │
     │ 解析 LocalDevice 视频/音频配置  │
     ▼                              ▼
┌─────────┐    请求开始推送       ┌─────────┐
│   SDK   │ ──────────────────> │  DEVICE │
│ (APP端) │ <────────────────── │ (设备端) │
└─────────┘   回复协商结果        └─────────┘
     │                              │
     │ 开始推送数据 (AE03 通道)        │
     │ ──────────────────────────>  │
     │                              │
     │ 异常报告 (0x03)               │
     │ <──────────────────────────  │
     │                              │
     │ 停止推送 (0x02)               │
     │ ──────────────────────────>  │
     ▼                              ▼
```

#### 步骤 1：检查设备流媒体传输能力

在发起推送前，首先需要检查设备是否支持流媒体传输功能：

```objc
// 获取设备配置信息 (0xD9 命令)
// 检查功能选项 Bit12 是否支持流媒体传输
- (void)checkDeviceStreamingCapability {
    // 通过 JLDeviceConfig 获取设备配置
    // 检查 deviceConfig.funcOptions 的 Bit12
    // 若支持则继续，否则提示设备不支持
}
```

#### 步骤 2：获取设备外设信息

```objc
- (void)getDevicePeripheralsForPush {
    [self.streamTransfer getInfoWithResult:^(JL_CMDStatus status, JLStreamGetInfoResponseModel * _Nullable response) {
        if (status == JL_CMDStatusSuccess && response) {
            // 查找本机设备 (LocalDevice) 信息
            for (JLStreamPeripheralResponseModel *p in response.peripherals) {
                if (p.type == JLStreamDataTypeLocalDevice) {
                    // 检查视频配置
                    if (p.videoConfig && p.videoConfig.codec != 0) {
                        NSLog(@"设备支持视频显示: %dx%d@%dfps", 
                              p.videoConfig.width, p.videoConfig.height, p.videoConfig.fps);
                        self.targetWidth = p.videoConfig.width;
                        self.targetHeight = p.videoConfig.height;
                        self.targetFps = p.videoConfig.fps;
                        
                        // 检查支持的编码格式
                        if (p.videoConfig.codec & (1 << 0)) {
                            self.supportJPEG = YES;
                        }
                        if (p.videoConfig.codec & (1 << 1)) {
                            self.supportH264 = YES;
                        }
                    } else {
                        NSLog(@"设备不支持图像显示功能");
                    }
                    
                    // 检查音频配置
                    if (p.audioConfig && p.audioConfig.codec != 0) {
                        NSLog(@"设备支持音频播放");
                    } else {
                        NSLog(@"设备不支持音频播放功能");
                    }
                    break;
                }
            }
        }
    }];
}
```

#### 步骤 3：发起推送请求

```objc
- (void)startPushStreamWithCodec:(JLStreamCameraCodecType)codecType {
    // 创建设备端期望的摄像头请求（dir=1 表示推送）
    JLStreamPeripheralRequestModel *cameraReq = [[JLStreamPeripheralRequestModel alloc] 
        initWithType:JLStreamDataTypeCamera 
               index:1 
              number:1 
               codec:codecType];
    
    // 使用设备支持的参数
    cameraReq.fps = self.targetFps;
    cameraReq.width = self.targetWidth;
    cameraReq.height = self.targetHeight;
    
    // 创建推送请求
    JLStreamStartTransferModel *pushReq = [[JLStreamStartTransferModel alloc] 
        initWithExpectedMtu:4096 
                peripherals:@[cameraReq]];
    pushReq.dir = 1; // 1: APP 推送到设备端
    
    // 发起推送请求
    [self.streamTransfer startPushStreamWithModel:pushReq 
                                           Result:^(JL_CMDStatus status, JLStreamStartResponseModel * _Nullable response) {
        if (status == JL_CMDStatusSuccess && response) {
            JLStreamStartStatusModel *camStatus = response.statusList.firstObject;
            if (camStatus.status == JLStreamTransferStatusSuccess) {
                NSLog(@"推送会话建立成功，协商 MTU: %d", response.negotiatedMtu);
                
                // 根据编码格式启动不同的编码器
                if (codecType == JLStreamCameraCodecTypeJPEG) {
                    [self startJPEGPushWithMtu:response.negotiatedMtu];
                } else if (codecType == JLStreamCameraCodecTypeH264) {
                    [self startH264PushWithMtu:response.negotiatedMtu];
                }
            } else {
                NSLog(@"推送会话建立失败，状态: %d", camStatus.status);
            }
        }
    }];
}
```

#### 步骤 4：推送 JPEG 流媒体数据

```objc
- (void)startJPEGPushWithMtu:(uint16_t)mtu {
    // 启动 JPEG 编码器
    [self setupJPEGEncoderWithWidth:self.targetWidth height:self.targetHeight fps:self.targetFps];
    
    // 开始采集并推送
    self.pushTimer = [NSTimer scheduledTimerWithTimeInterval:(1.0/self.targetFps)
                                                        target:self
                                                      selector:@selector(captureAndPushJPEGFrame)
                                                      userInfo:nil
                                                       repeats:YES];
}

- (void)captureAndPushJPEGFrame {
    // 获取一帧 JPEG 数据
    NSData *jpegData = [self encodeJPEGFrame];
    
    NSError *error;
    BOOL success = [self.streamTransfer pushStreamData:jpegData index:1 error:&error];
    
    if (!success) {
        NSLog(@"推送失败: %@", error.localizedDescription);
    }
}
```

#### 步骤 5：推送 H264 流媒体数据

> **重要说明**：H264 帧数据发送时**不进行拆分**，直接一整帧发送，与 JPEG 的分帧优化方式不同。每帧 H264 数据都包含完整的 NALU 单元，SDK 会自动处理分包传输。

```objc
- (void)startH264PushWithMtu:(uint16_t)mtu {
    // 启动 H264 编码器
    [self setupH264EncoderWithWidth:self.targetWidth height:self.targetHeight fps:self.targetFps];
    
    // 开始采集并推送
    self.pushTimer = [NSTimer scheduledTimerWithTimeInterval:(1.0/self.targetFps)
                                                        target:self
                                                      selector:@selector(captureAndPushH264Frame)
                                                      userInfo:nil
                                                       repeats:YES];
}

- (void)captureAndPushH264Frame {
    // 获取一帧 H264 数据（完整的 H264 帧，包含所有 NALU）
    NSData *h264Data = [self encodeH264Frame];
    
    NSError *error;
    BOOL success = [self.streamTransfer pushStreamData:h264Data index:1 error:&error];
    
    if (!success) {
        NSLog(@"推送失败: %@", error.localizedDescription);
    }
}
```

> **H264 异常恢复建议**：收到设备异常报告后，先调用 `discardPendingFramesForIndex:` 丢弃该外设已排队的旧帧，再通知编码器将下一帧编码为 I 帧。这样设备收到的下一帧就是关键帧，不需要等待固定 I/P 间隔。

**H264 与 JPEG 发送方式对比：**

| 特性 | JPEG | H264 |
|------|------|------|
| 发送方式 | 支持分帧（App 层拆分） | 整帧发送，不拆分 |
| 第一帧 | `0x01` Header + `0x02` Body | 完整帧 |
| 后续帧 | `0x02` Body | 完整帧 |
| Header 处理 | 上层拆分并显式 push `0x01` | 不需要，整帧包含所有信息 |
| 异常处理 | 清空 Header 缓存，下一帧重发 `0x01` | 直接从下一帧完整数据开始 |

#### 步骤 6：处理异常报告

```objc
- (void)streamTransfer:(JLStreamTransfer *)transfer 
 didReceiveErrorReport:(JLStreamErrorReportModel *)report {
    
    NSString *reasonStr;
    switch (report.reason) {
        case JLStreamErrorReasonMissingHeader:
            reasonStr = @"缺失头数据";
            // 清空上层 Header 缓存，下一帧重新发 0x01 头帧
            break;
        case JLStreamErrorReasonDecodeFailed:
            reasonStr = @"解码失败";
            break;
        case JLStreamErrorReasonCRCCheckFailed:
            reasonStr = @"CRC校验失败";
            break;
        default:
            reasonStr = @"未知错误";
            break;
    }
    
    NSLog(@"收到异常报告: %@, index: %d, seq: %d", reasonStr, report.index, report.seq);
    
    // SDK 会自动抛弃当前帧；上层清空 Header 缓存，下一帧按 0x01 + 0x02 重发
    self.cachedJPEGHeader = nil;
    [self discardCurrentFrame];

    // H264：清空该外设已排队的旧帧，并通知编码器下一帧输出 I 帧
    if (self.isPushingH264) {
        [self.streamTransfer discardPendingFramesForIndex:report.index];
        [self requestEncoderKeyFrame];
    }
}
```

#### 步骤 7：停止推送

```objc
- (void)stopPushStream {
    // 停止采集定时器
    [self.pushTimer invalidate];
    self.pushTimer = nil;
    
    // 停止编码器
    [self stopEncoder];
    
    // 发送停止命令
    [self.streamTransfer stopPushStreamWithIndices:@[@1] 
                                            Result:^(JL_CMDStatus status) {
        NSLog(@"停止推送状态: %d", status);
    }];
}
```

### 3.6 异常处理

```objc
// 接收设备端的异常报告
- (void)streamTransfer:(JLStreamTransfer *)transfer 
 didReceiveErrorReport:(JLStreamErrorReportModel *)report {
    
    NSString *reasonStr;
    switch (report.reason) {
        case JLStreamErrorReasonMissingHeader:
            reasonStr = @"缺失头数据";
            break;
        case JLStreamErrorReasonDecodeFailed:
            reasonStr = @"解码失败";
            break;
        case JLStreamErrorReasonCRCCheckFailed:
            reasonStr = @"CRC校验失败";
            break;
        default:
            reasonStr = @"未知错误";
            break;
    }
    
    JLLogManager.logLevel(JLLOG_LEVEL_ERROR, content: @"收到异常报告: %@, 包序号: %d", reasonStr, report.seq);
    
    // 必须抛弃当前帧，从下一帧全新数据开始
    [self discardCurrentFrame];
}

// 主动上报异常
- (void)reportStreamError:(uint8_t)index seq:(uint16_t)seq reason:(JLStreamErrorReason)reason {
    JLStreamErrorReportModel *errorReport = [[JLStreamErrorReportModel alloc] 
        initWithIndex:index 
                  seq:seq 
               reason:reason];
    
    [self.streamTransfer reportErrorWithModel:errorReport 
                                       Result:^(JL_CMDStatus status) {
        JLLogManager.logLevel(JLLOG_LEVEL_DEBUG, content: @"上报异常状态: %d", status);
    }];
}

---

## 4. 核心概念说明

### 4.1 传输方向 (dir)

- **`dir = 0`**：APP 请求设备端开启外设，APP 接收数据（获取设备摄像头/麦克风数据）
- **`dir = 1`**：APP 向设备端推送数据（将手机摄像头/麦克风数据推送到设备）

### 4.2 传输模式

| 模式 | 发起方 | 数据流向 | 使用场景 |
|------|--------|----------|----------|
| **接收模式** | APP | 设备 → APP | APP 获取设备摄像头/麦克风数据 |
| **推送模式** | APP | APP → 设备 | APP 向设备推送视频/音频数据 |
| **设备请求接收** | 设备 | 设备 → APP | 设备主动请求 APP 开启接收 |
| **设备请求推送** | 设备 | APP → 设备 | 设备主动请求 APP 开启推送 |

### 4.3 MTU 协商机制

- APP 发起请求时指定 `expectedMtu`（期望 MTU）
- 设备端回复 `negotiatedMtu`（协商后的实际 MTU）
- **实际传输必须使用协商后的 MTU**，可能小于请求值
- 推送模式下，SDK 内部会根据协商的 MTU 自动分包发送

### 4.4 推送数据流程

**基础推送流程：**
1. **建立推送会话**：调用 `startPushStreamWithModel:Result:` 建立推送会话
2. **推送数据帧**：调用 `pushStreamData:error:` 或 `pushStreamData:index:error:` 推送数据
3. **内部分包发送**：SDK 自动将大数据帧按照协商 MTU 分包，通过 `AE03` 通道发送
4. **发送完成回调**：通过 `streamTransfer:didSendFrameWithSeq:index:` 通知上层发送完成
5. **异常处理**：收到设备端异常报告时，自动丢弃当前帧，从下一帧重新开始
6. **H264 异常恢复**：收到异常报告后调用 `discardPendingFramesForIndex:` 清空该外设待发帧，并通知编码器下一帧输出 I 帧，确保设备尽快恢复解码

**JPEG 分帧发送流程（推荐）：**
1. **建立推送会话**：调用 `startPushStreamWithModel:Result:` 建立推送会话
2. **拆分 JPEG**：用 `JLJPEGEncoder separateJPEGData:` 拆出 `headerData` / `scanData`
3. **首帧或 Header 变化**：调用 `pushStreamData:index:dataType:`，`dataType = 0x01`
4. **每一帧裸数据**：调用 `pushStreamData:index:dataType:`，`dataType = 0x02`
5. **不分帧 / H264**：完整数据，`dataType = 0x03`
6. **异常重置**：清空上层 Header 缓存，下一帧重新发送 `0x01` Header

### 4.5 外设类型

流媒体传输支持三种外设类型：

| 类型 | 值 | 说明 |
|------|-----|------|
| `JLStreamDataTypeMic` | 0x01 | 麦克风 - 音频输入设备 |
| `JLStreamDataTypeCamera` | 0x02 | 摄像头 - 视频输入设备 |
| `JLStreamDataTypeLocalDevice` | 0x03 | 本机设备 - 设备端显示/播放能力 |

#### 本机设备 (LocalDevice)

本机设备类型用于描述设备端的显示和播放能力，包含视频配置和音频配置：

**视频配置 (`JLStreamVideoConfig`)：**
| 属性 | 说明 |
|------|------|
| `codec` | 视频编码格式 (bit0: JPEG, bit1: H264) |
| `width` | 分辨率宽度 |
| `height` | 分辨率高度 |
| `fps` | 最大帧率 |

**音频配置 (`JLStreamAudioConfig`)：**
| 属性 | 说明 |
|------|------|
| `codec` | 音频编码格式 (bit0: PCM, bit1: SPEEX, bit2: OPUS, bit3: MSBC, bit4: JLA_V2) |
| `sampleRate` | 支持的采样率 (按BIT使能) |
| `channels` | 声道数 (bit0: 单声道, bit1: 多声道) |

> **注意**：若 `videoConfig` 为 nil 或 `videoConfig.codec == 0`，表示设备不支持图像显示功能；若 `audioConfig` 为 nil 或 `audioConfig.codec == 0`，表示设备不支持音频播放功能。

### 4.6 codec 和 sr 的 BIT 位定义

#### Mic 编码格式 (codec)
| BIT | 含义 |
|-----|------|
| 0 | PCM |
| 1 | SPEEX |
| 2 | OPUS |
| 3 | MSBC |
| 4 | JLA_V2 |

#### Mic 采样率 (sr)
| BIT | 采样率 |
|-----|--------|
| 0 | 8000 Hz |
| 1 | 11025 Hz |
| 2 | 12000 Hz |
| 3 | 16000 Hz |
| 4 | 22050 Hz |
| 5 | 24000 Hz |
| 6 | 32000 Hz |
| 7 | 44100 Hz |
| 8 | 48000 Hz |

#### Camera 编码格式 (codec)
| BIT | 含义 |
|-----|------|
| 0 | JPEG |
| 1 | H.264 |

---

## 5. 详细 API 参考

### 5.1 传输管理类 `JLStreamTransfer`

#### 初始化
```objc
- (instancetype)initWithManager:(JL_ManagerM *)manager;
```

#### 属性
| 属性 | 类型 | 说明 |
|------|------|------|
| `delegate` | `id<JLStreamTransferDelegate>` | 代理对象 |
| `currentStartRequest` | `JLStreamStartTransferModel *` | 当前生效的传输请求（只读） |
| `isPushingStream` | `BOOL` | 是否正在推送流媒体数据到设备端（只读） |
| `currentPushRequest` | `JLStreamStartTransferModel *` | 当前生效的推送流媒体请求（只读，dir=1） |

#### 方法

**获取设备外设信息**
```objc
- (void)getInfoWithResult:(JLStreamGetInfoBlock)Result;
```

**开启传输（接收方向，dir=0）**
```objc
- (void)startTransferWithModel:(JLStreamStartTransferModel *)model 
                        Result:(JLStreamStartTransferBlock)Result;
```

**开始推送流媒体（推送方向，dir=1）**
```objc
- (void)startPushStreamWithModel:(JLStreamStartTransferModel *)model 
                          Result:(JLStreamStartTransferBlock)Result;
```

**停止传输**
```objc
- (void)stopTransferWithModels:(NSArray<JLStreamPeripheralRequestModel*>*)models 
                        Result:(JLStreamStopTransferBlock)Result;
```

**停止推送流媒体**
```objc
- (void)stopPushStreamWithIndices:(NSArray<NSNumber *> *)indices 
                           Result:(JLStreamStopTransferBlock)Result;
```

**推送一帧流媒体数据（使用默认外设）**
```objc
- (BOOL)pushStreamData:(NSData *)streamData error:(NSError **)error;
```

**推送一帧流媒体数据（指定外设）**
```objc
- (BOOL)pushStreamData:(NSData *)streamData 
                 index:(uint8_t)index 
                 error:(NSError **)error;
```

**上报异常**
```objc
- (void)reportErrorWithModel:(JLStreamErrorReportModel *)model 
                      Result:(JLStreamTransferErrorBlock)Result;
```

**丢弃指定外设的待发帧**
```objc
- (void)discardPendingFramesForIndex:(uint8_t)index;
```
- 清空该外设已入队但尚未发送的所有帧，并中止该外设正在发送的帧。
- 不重置帧序号，后续帧继续按原序号递增。
- 适用于设备上报异常后需要从新的关键帧重新开始的场景，尤其是 H264 推流。

**设置 JPEG 头数据（旧版接口，不推荐用于 App 层分帧）**
```objc
- (void)setJPEGHeaderData:(NSData *)headerData forIndex:(uint8_t)index;
```
- 该接口会让 SDK 内部跳过 Header，发送端按“首帧 0x03、后续 0x02”处理。
- 为避免接收端缺少 `0x01` 头缓存，或跳头后 `frameSize` / CRC 与裸数据不一致，推荐在 App 层用 `separateJPEGData:` 拆分，再按 `dataType 0x01` / `0x02` 显式推送。
- 收到设备异常报告或停止推送后，会自动重置状态，下一帧会重新发送 header
- **注意**：header 数据需要上层提供，SDK 不负责从 JPEG 数据中提取

---

### 5.2 代理协议 `JLStreamTransferDelegate`

```objc
@protocol JLStreamTransferDelegate <NSObject>

@optional

/// 接收到完整的数据帧
- (void)streamTransfer:(JLStreamTransfer *)transfer 
   didRecevieCompleteModel:(JLStreamDataModel *)dataModel 
              peripheral:(JLStreamPeripheralResponseModel *)peripheral;

/// 接收数据异常
- (void)streamTransfer:(JLStreamTransfer *)transfer 
       didRecevieError:(NSError *)error;

/// 设备端请求开启传输
- (void)streamTransfer:(JLStreamTransfer *)transfer 
didReceiveStartTransferRequest:(JLStreamStartTransferModel *)request;

/// 设备端请求停止传输
- (void)streamTransfer:(JLStreamTransfer *)transfer 
 didReceiveStopTransferRequest:(JLStreamStopTransferModel *)request;

/// 接收到设备端的异常报告
- (void)streamTransfer:(JLStreamTransfer *)transfer 
 didReceiveErrorReport:(JLStreamErrorReportModel *)report;

/// 一帧流媒体数据的所有分包已全部发送完毕
- (void)streamTransfer:(JLStreamTransfer *)transfer 
   didSendFrameWithSeq:(uint16_t)seq 
                 index:(uint8_t)index;

@end
```

---

## 6. 数据模型详细定义

### 6.1 枚举定义

#### 外设类型
```objc
typedef NS_ENUM(uint8_t, JLStreamDataType) {
    JLStreamDataTypeMic = 0x01,         // 麦克风
    JLStreamDataTypeCamera = 0x02,      // 摄像头
    JLStreamDataTypeLocalDevice = 0x03  // 本机设备 
};
```

#### 音频采样率
```objc
typedef NS_ENUM(uint8_t, JLStreamAudioSampleRateType) {
    JLStreamAudioSampleRate8000  = 0x00,
    JLStreamAudioSampleRate11025 = 0x01,
    JLStreamAudioSampleRate12000 = 0x02,
    JLStreamAudioSampleRate16000 = 0x03,
    JLStreamAudioSampleRate22050 = 0x04,
    JLStreamAudioSampleRate24000 = 0x05,
    JLStreamAudioSampleRate32000 = 0x06,
    JLStreamAudioSampleRate44100 = 0x07,
    JLStreamAudioSampleRate48000 = 0x08
};
```

#### 摄像头编码格式
```objc
typedef NS_ENUM(uint8_t, JLStreamCameraCodecType) {
    JLStreamCameraCodecTypeJPEG = 0x00,
    JLStreamCameraCodecTypeH264 = 0x01
};
```

#### 传输状态
```objc
typedef NS_ENUM(uint8_t, JLStreamTransferStatus) {
    JLStreamTransferStatusSuccess = 0x00,
    JLStreamTransferStatusBusyOrFailed = 0x01,
    JLStreamTransferStatusNotSupport = 0x02
};
```

#### 异常原因
```objc
typedef NS_ENUM(uint8_t, JLStreamErrorReason) {
    JLStreamErrorReasonMissingHeader = 0x01,
    JLStreamErrorReasonDecodeFailed = 0x02,
    JLStreamErrorReasonUnknown = 0x03,
    JLStreamErrorReasonCRCCheckFailed = 0x04
};
```

#### 数据帧结构标志位
```objc
typedef NS_ENUM(uint8_t, JLStreamFrameDataType) {
    JLStreamFrameDataTypeHeaderOnly = 0x01,
    JLStreamFrameDataTypeDataOnly = 0x02,
    JLStreamFrameDataTypeHeaderAndData = 0x03,
    JLStreamFrameDataTypeMask = 0x03
};
```

---

### 6.2 数据帧模型

#### `JLStreamDataModel`
```objc
@interface JLStreamDataModel : NSObject

@property (nonatomic, assign) uint16_t opcode;          // 操作码
@property (nonatomic, assign) uint8_t dataType;         // 数据类型
@property (nonatomic, assign) uint16_t seq;             // 包序号
@property (nonatomic, assign) uint32_t offset;          // 数据偏移量
@property (nonatomic, assign) uint32_t frameSize;       // 帧总大小
@property (nonatomic, assign) uint32_t timestamp;       // 时间戳
@property (nonatomic, assign) uint16_t crc16;           // CRC16 校验值
@property (nonatomic, assign) uint8_t index;            // 外设索引
@property (nonatomic, strong) NSData *payloadData;      // 有效载荷数据
@property (nonatomic, assign, readonly) BOOL isLastPacket;

-(NSDate *) timestampDate;

@end
```

---

### 6.3 外设信息模型

#### `JLStreamVideoConfig`
```objc
@interface JLStreamVideoConfig : NSObject

@property (nonatomic, assign) uint32_t codec;   // 视频编码格式 (bit0: JPEG, bit1: H264)
@property (nonatomic, assign) uint16_t width;   // 分辨率宽度
@property (nonatomic, assign) uint16_t height;  // 分辨率高度
@property (nonatomic, assign) uint8_t fps;      // 最大帧率

@end
```

#### `JLStreamAudioConfig` 
```objc
@interface JLStreamAudioConfig : NSObject

@property (nonatomic, assign) uint32_t codec;       // 音频编码格式 (bit0: PCM, bit1: SPEEX, bit2: OPUS, bit3: MSBC, bit4: JLA_V2)
@property (nonatomic, assign) uint32_t sampleRate;  // 支持的采样率 (按BIT使能)
@property (nonatomic, assign) uint8_t channels;     // 声道数 (bit0: 单声道, bit1: 多声道)

@end
```

#### `JLStreamPeripheralResponseModel`
```objc
@interface JLStreamPeripheralResponseModel : NSObject

@property (nonatomic, assign) JLStreamDataType type;            // 外设类型 (0x01: Mic, 0x02: Camera, 0x03: LocalDevice)
@property (nonatomic, assign) uint8_t number;                   // 外设编号
@property (nonatomic, assign) uint32_t codec;                   // 编码格式（BIT位）
@property (nonatomic, assign) uint32_t sr;                      // 采样率（BIT位，Mic特有）
@property (nonatomic, assign) uint8_t fps;                      // 帧率（Camera特有）
@property (nonatomic, assign) uint16_t width;                   // 分辨率宽（Camera特有）
@property (nonatomic, assign) uint16_t height;                  // 分辨率高（Camera特有）
@property (nonatomic, strong, nullable) JLStreamVideoConfig *videoConfig;   // 视频配置 (LocalDevice特有)
@property (nonatomic, strong, nullable) JLStreamAudioConfig *audioConfig;   // 音频配置 (LocalDevice特有)

@end
```

#### `JLStreamGetInfoResponseModel`
```objc
@interface JLStreamGetInfoResponseModel : NSObject

@property (nonatomic, strong) NSArray<JLStreamPeripheralResponseModel *> *peripherals;

+ (instancetype _Nullable)modelWithData:(NSData *)data;

@end
```

---

### 6.4 传输请求/响应模型

#### `JLStreamPeripheralRequestModel`
```objc
@interface JLStreamPeripheralRequestModel : NSObject

@property (nonatomic, assign) JLStreamDataType type;    // 外设类型
@property (nonatomic, assign) uint8_t index;            // 自增序号
@property (nonatomic, assign) uint8_t number;           // 外设编号
@property (nonatomic, assign) uint8_t codec;            // 编码格式
@property (nonatomic, assign) uint8_t sr;               // 采样率序号（Mic）
@property (nonatomic, assign) uint8_t fps;              // 帧率（Camera）
@property (nonatomic, assign) uint16_t width;           // 宽（Camera）
@property (nonatomic, assign) uint16_t height;          // 高（Camera）

- (instancetype)initWithType:(JLStreamDataType)type 
                       index:(uint8_t)index 
                      number:(uint8_t)number 
                       codec:(uint8_t)codec;

- (NSData *)payloadData;

@end
```

#### `JLStreamStartTransferModel`
```objc
@interface JLStreamStartTransferModel : NSObject

@property (nonatomic, assign) uint8_t version;          // 版本号（0x00）
@property (nonatomic, assign) uint16_t expectedMtu;     // 期望MTU
@property (nonatomic, assign) uint8_t dir;              // 传输方向
@property (nonatomic, strong) NSArray<JLStreamPeripheralRequestModel *> *peripherals;

- (instancetype)initWithExpectedMtu:(uint16_t)mtu 
                        peripherals:(NSArray<JLStreamPeripheralRequestModel *> *)peripherals;

- (NSData *)payloadData;
+ (instancetype)modelWithData:(NSData *)data;

@end
```

#### `JLStreamStartResponseModel`
```objc
@interface JLStreamStartResponseModel : NSObject

@property (nonatomic, assign) uint16_t negotiatedMtu;   // 协商后的MTU
@property (nonatomic, strong) NSArray<JLStreamStartStatusModel *> *statusList;

+ (instancetype _Nullable)modelWithData:(NSData *)data;

@end
```

#### `JLStreamStartStatusModel`
```objc
@interface JLStreamStartStatusModel : NSObject

@property (nonatomic, assign) uint8_t index;                    // 外设序号
@property (nonatomic, assign) JLStreamDataType type;            // 外设类型
@property (nonatomic, assign) JLStreamTransferStatus status;    // 开启状态
@property (nonatomic, assign) uint8_t codec;                    // 建议编码格式
@property (nonatomic, assign) uint8_t sr;                       // 建议采样率
@property (nonatomic, assign) uint8_t fps;                      // 建议帧率
@property (nonatomic, assign) uint16_t width;                   // 建议宽度
@property (nonatomic, assign) uint16_t height;                  // 建议高度

@end
```

---

### 6.5 停止传输模型

#### `JLStreamStopTransferModel`
```objc
@interface JLStreamStopTransferModel : NSObject

@property (nonatomic, strong) NSArray<NSNumber *> *indexs;

+ (instancetype)modelWithData:(NSData *)data;

@end
```

---

### 6.6 异常上报模型

#### `JLStreamErrorReportModel`
```objc
@interface JLStreamErrorReportModel : NSObject

@property (nonatomic, assign) uint8_t index;                    // 外设序号
@property (nonatomic, assign) uint16_t seq;                     // 包序号
@property (nonatomic, assign) JLStreamErrorReason reason;       // 错误原因

- (instancetype)initWithIndex:(uint8_t)index 
                          seq:(uint16_t)seq 
                       reason:(JLStreamErrorReason)reason;

- (NSData *)payloadData;
+ (instancetype)modelWithData:(NSData *)data;

@end
```

---

## 7. 注意事项

1. **必须先获取设备信息**：在发起任何传输请求前，必须先调用 `getInfoWithResult:` 获取设备支持的外设列表和参数。

2. **MTU 协商**：实际传输使用的 MTU 可能与请求值不同，应以响应中的 `negotiatedMtu` 为准。

3. **异常处理**：收到异常报告后，必须抛弃当前正在传输的整个流媒体帧，从下一帧全新数据开始继续传输。H264 推流建议同时调用 `discardPendingFramesForIndex:` 清空待发帧，并让编码器下一帧输出 I 帧。

4. **推送数据要求**：
   - 调用 `pushStreamData:error:` 前必须先通过 `startPushStreamWithModel:Result:` 建立推送会话
   - 推送的数据格式应与协商的 codec 一致（如 JPEG、H264）
   - SDK 内部会自动分包，无需上层处理

5. **线程安全**：所有回调都在主线程执行，如需进行耗时操作，请自行切换到后台线程。

6. **内存管理**：确保 `JLStreamTransfer` 实例的生命周期覆盖整个传输过程，避免在传输过程中被释放。

7. **多外设推送**：当同时推送多个外设数据时，使用带 `index` 参数的方法指定目标外设。

8. **发送完成回调**：`streamTransfer:didSendFrameWithSeq:index:` 表示一帧数据的所有分包已发送完毕，不代表设备端已接收成功。

9. **JPEG 分帧发送**：
   - 推荐用 `JLJPEGEncoder separateJPEGData:` 拆分，再按 `dataType 0x01`（头）/ `0x02`（体）分别推送
   - 不要用 `setJPEGHeaderData:forIndex:` + `pushStreamData:index:error:` 实现分帧，否则设备可能只显示第一帧
   - JPEG header 数据格式：从 SOI (0xFFD8) 到 SOS (0xFFDA) 之间的数据，包含 SOS 段
   - header 数据需要上层提供，SDK 不负责从 JPEG 数据中提取
   - 收到异常报告后，SDK 会自动重置 JPEG 状态，下一帧会重新发送 header
   - 停止推送后会自动清理所有 JPEG 状态
