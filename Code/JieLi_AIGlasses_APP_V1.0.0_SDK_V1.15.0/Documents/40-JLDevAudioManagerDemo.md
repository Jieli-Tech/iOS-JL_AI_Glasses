# JLDevAudioManagerDemo

> 所属层：示例与专题 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[33-AudioAndRecord](33-AudioAndRecord.md)

## 设备录音交互

**JLDevAudioManager** 是杰理科技蓝牙开发套件(JL_BLEKit)中用于管理设备录音功能的类，提供了录音控制、状态监听和数据回调等功能。该类为旧版 `JL_SpeexManager` 的替代封装，保持对外接口与行为一致，并建议优先使用新类。

**主要功能**
- 控制设备开始/停止录音
- 监听录音状态变化
- 接收录音数据回调
- 处理设备主动发起的录音请求

### 使用步骤

- 1. 初始化并设置代理

```objective-c
// 在类声明中遵守协议
@interface MyClass () <JLDevAudioManagerDelegate>
@property (nonatomic, strong) JLDevAudioManager *audioManager;
@end

// 初始化
self.audioManager = [JLDevAudioManager shareDevAudioManager:self WithManager:yourJLManagerMInstance];
```

- 2. 实现代理方法

```objective-c
#pragma mark - JLDevAudioManagerDelegate

// 录音数据回调
- (void)devAudioManager:(JLDevAudioManager *)manager Audio:(NSData *)data {
    NSLog(@"收到录音数据: %@", data);
    // 处理录音数据
}

// 设备端开始录音
- (void)devAudioManager:(JLDevAudioManager *)manager StartByDeviceWithParam:(JLRecordParams *)param {
    NSLog(@"设备端开始录音，参数: %@", param);
    // 可以选择允许或拒绝录音
    [manager cmdAllowSpeak]; // 允许录音
    // [manager cmdRejectSpeak]; // 拒绝录音
}

// 设备端结束录音
- (void)devAudioManager:(JLDevAudioManager *)manager StopByDeviceWithParam:(JLSpeechRecognition *)param {
    NSLog(@"设备端结束录音，参数: %@", param);
}

// 录音状态回调
- (void)devAudioManager:(JLDevAudioManager *)manager Status:(JL_SpeakType)status {
    switch (status) {
        case JL_SpeakTypeDo:
            NSLog(@"开始录音");
            break;
        case JL_SpeakTypeDoing:
            NSLog(@"正在录音");
            break;
        case JL_SpeakTypeDone:
            NSLog(@"结束录音");
            break;
        case JL_SpeakTypeDoneFail:
            NSLog(@"录音失败");
            break;
    }
}
```
- 3. 控制录音

```objective-c

// 检查录音状态
JL_SpeakType status = [self.audioManager cmdCheckRecordStatus];
NSLog(@"当前录音状态: %ld", (long)status);

// 开始录音
JLRecordParams *params = [JLRecordParams new];
params.mDataType = JL_SpeakDataTypeSPEEX; // 设置音频类型
params.mVadWay = JLSpeakDownNormal; // 设置VAD方式
params.mSampleRate = JLRecordSampleRate16K; // 设置采样率16K

[self.audioManager cmdStartRecord:yourJLManagerMInstance 
                          Params:params 
                         Result:^(JL_CMD_RESPOND result) {
    if (result == JL_CMD_RESPOND_OK) {
        NSLog(@"开始录音命令发送成功");
    } else {
        NSLog(@"开始录音命令发送失败");
    }
}];

// 停止录音
[self.audioManager cmdStopRecord:yourJLManagerMInstance 
                         Reason:JLSpeakDownNormal 
                        Result:^(JL_CMD_RESPOND result) {
    if (result == JL_CMD_RESPOND_OK) {
        NSLog(@"停止录音命令发送成功");
    } else {
        NSLog(@"停止录音命令发送失败");
    }
}];

```
### 完整示例代码

```objective-c
#import "ViewController.h"
#import <JL_BLEKit/JL_BLEKit.h>

@interface ViewController () <JLDevAudioManagerDelegate>
@property (nonatomic, strong) JLDevAudioManager *audioManager;
@property (nonatomic, strong) JL_ManagerM *bleManager;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    
    // 初始化BLE Manager (假设已实现)
    self.bleManager = [JL_ManagerM sharedInstance];
    
// 初始化录音管理
self.audioManager = [JLDevAudioManager shareDevAudioManager:self WithManager:self.bleManager];
}

#pragma mark - JLDevAudioManagerDelegate

- (void)devAudioManager:(JLDevAudioManager *)manager Audio:(NSData *)data {
    NSLog(@"收到录音数据，长度: %lu", (unsigned long)data.length);
    // 这里可以处理录音数据，如保存或上传
}

- (void)devAudioManager:(JLDevAudioManager *)manager StartByDeviceWithParam:(JLRecordParams *)param {
    NSLog(@"设备请求开始录音");
    // 允许设备录音
    [manager cmdAllowSpeak];
}

- (void)devAudioManager:(JLDevAudioManager *)manager StopByDeviceWithParam:(JLSpeechRecognition *)param {
    NSLog(@"设备结束录音");
}

- (void)devAudioManager:(JLDevAudioManager *)manager Status:(JL_SpeakType)status {
    switch (status) {
        case JL_SpeakTypeDo:
            NSLog(@"状态: 开始录音");
            break;
        case JL_SpeakTypeDoing:
            NSLog(@"状态: 正在录音");
            break;
        case JL_SpeakTypeDone:
            NSLog(@"状态: 结束录音");
            break;
        case JL_SpeakTypeDoneFail:
            NSLog(@"状态: 录音失败");
            break;
    }
}

#pragma mark - UI Actions

- (IBAction)startRecording:(id)sender {
    JLRecordParams *params = [JLRecordParams new];
    params.mDataType = JL_SpeakDataTypeSPEEX;
    params.mVadWay = JLSpeakDownNormal;
    params.mSampleRate = JLRecordSampleRate16K;
    
[self.audioManager cmdStartRecord:self.bleManager 
                             Params:params 
                            Result:^(JL_CMD_RESPOND result) {
    if (result == JL_CMD_RESPOND_OK) {
        NSLog(@"开始录音成功");
    } else {
        NSLog(@"开始录音失败");
    }
}];
}

- (IBAction)stopRecording:(id)sender {
[self.audioManager cmdStopRecord:self.bleManager 
                            Reason:JLSpeakDownNormal 
                           Result:^(JL_CMD_RESPOND result) {
    if (result == JL_CMD_RESPOND_OK) {
        NSLog(@"停止录音成功");
    } else {
        NSLog(@"停止录音失败");
    }
}];
}

- (IBAction)checkStatus:(id)sender {
JL_SpeakType status = [self.audioManager cmdCheckRecordStatus];
NSLog(@"当前录音状态: %ld", (long)status);
}

@end
```

### **注意事项**

- 使用前确保已正确初始化 JL_ManagerM 实例并建立蓝牙连接
- 录音参数 JLRecordParams 需要根据设备支持的格式设置
- 设备主动发起的录音请求需要通过 cmdAllowSpeak 或 cmdRejectSpeak 响应
- 录音数据回调可能频繁触发，注意处理性能问题
- 停止录音时可以根据不同原因(JLSpeakDownReason)选择不同的处理方式

**参数说明**

- 1. 录音状态 (JL_SpeakType)

| 枚举值               | 值   | 说明     |
| :------------------- | :--- | :------- |
| JL_SpeakTypeDo       | 0    | 开始录音 |
| JL_SpeakTypeDoing    | 2    | 正在录音 |
| JL_SpeakTypeDone     | 1    | 结束录音 |
| JL_SpeakTypeDoneFail | 0x0f | 录音失败 |

- 2. 音频数据类型 (JL_SpeakDataType)

| 枚举值                 | 值   | 说明       |
| :--------------------- | :--- | :--------- |
| JL_SpeakDataTypePCM    | 0    | PCM数据    |
| JL_SpeakDataTypeSPEEX  | 1    | SPEEX数据  |
| JL_SpeakDataTypeOPUS   | 2    | OPUS数据   |
| JL_SpeakDataTypeMSBC   | 3    | MSBC数据   |
| JL_SpeakDataTypeJLA_V2 | 4    | JLA_V2数据 |

- 3. 采样率 (JLRecordSampleRate)

| 枚举值                | 值   | 实际采样率 |
| :-------------------- | :--- | :--------- |
| JLRecordSampleRate8K  | 0x08 | 8000 Hz    |
| JLRecordSampleRate16K | 0x10 | 16000 Hz   |

- 4. 录音结束原因 (JLSpeakDownReason)

| 枚举值              | 值   | 说明     |
| :------------------ | :--- | :------- |
| JLSpeakDownNormal   | 0x00 | 正常结束 |
| JLSpeakDownByDevice | 0x01 | 设备取消 |

- 5. JLRecordParams 参数类

| 属性           | 类型                | 说明             |
| :------------- | :------------------ | :--------------- |
| mDataType      | JL_SpeakDataType    | 音频数据类型     |
| mVadWay        | JLSpeakDownReason   | VAD方式          |
| mSampleRate    | JLRecordSampleRate  | 采样率           |
| speechRecognit | JLSpeechRecognition | 语音助手配置参数 |

- 6. JLSpeechRecognition 语音助手配置

| 属性        | 类型 | 说明               |
| :---------- | :--- | :----------------- |
| sendText    | BOOL | 是否下发识别文本   |
| sendAIText  | BOOL | 是否下发AI文本     |
| needPlayTTS | BOOL | 是否播放AI TTS语音 |

- 7. JLCMDOriginator (状态变更发起端)

| 枚举值 | 说明       |
| :----- | :--------- |
| Device | 设备端发起 |
| App    | 应用端发起 |

> 注意：表格中的"值"列对应的是枚举实际定义的数值，在代码中可以直接使用枚举名称。
