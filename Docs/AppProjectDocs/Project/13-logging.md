# 13 日志与调试

> 所属层：基础设施 ｜ 相关文档：[02 扫描、连接与认证](02-connection.md)、[14 状态码与错误处理](14-status-errors.md)

`JLLogHelper` 是所有杰理模块的基础依赖，负责控制台输出、日志文件轮转、运行环境信息。

---

## 13.1 引入

```swift
import JLLogHelper
```

```objc
#import <JLLogHelper/JLLogHelper.h>
```

---

## 13.2 日志级别

```objc
typedef NS_ENUM(NSInteger, JLLOG_LEVEL) {
    JLLOG_COMPLETE = 0,
    JLLOG_DEBUG    = 1,
    JLLOG_INFO     = 2,
    JLLOG_WARN     = 3,
    JLLOG_ERROR    = 4,
};
```

输出：

```swift
JLLogManager.logLevel(.DEBUG, content: "连接成功 uuid=\(uuid)")
JLLogManager.logLevel(.INFO, content: "设备已就绪")
JLLogManager.logLevel(.WARN, content: "缓存目录不可用")
JLLogManager.logLevel(.ERROR, content: "认证失败")
```

```objc
JLLogManager.logLevel(JLLOG_DEBUG, content: @"连接成功");
```

> 工程规范：禁止 `print()`，统一使用 `JLLogManager`。

---

## 13.3 全局配置

```objc
/// 开关、是否打印函数名/行号、等级
+ (void)setLog:(BOOL)enable IsMore:(BOOL)isMore Level:(JLLOG_LEVEL)level;

/// 是否打印时间戳，默认 NO
+ (void)logWithTimestamp:(BOOL)isTimeStamp;

/// 是否保存为文件，默认 YES
+ (void)saveLogAsFile:(BOOL)isSave;

/// 打印 SDK 版本
+ (void)sdkVersion;
```

建议：

| 环境 | 配置 |
|------|------|
| Debug | `setLog:YES IsMore:YES Level:JLLOG_DEBUG` |
| Release | `setLog:YES IsMore:NO Level:JLLOG_INFO` |
| 线上问题排查 | 临时 `Level:JLLOG_DEBUG`，收集后恢复 |

---

## 13.4 日志文件

### 13.4.1 轮转

- 每次 App 启动创建新文件：`JL_LOG-yyyy-MM-dd-HH-mm-ss-SSS.txt`；
- 存放目录默认沙盒 `Documents`；
- 默认保留 20 份，可配置 1~20；
- 超出数量自动删除最旧文件。

```objc
+ (void)setMaxLogFileCount:(NSInteger)count;
+ (NSString *)currentLogFilePath;
+ (NSArray<NSString *> *)logFilePaths;
+ (BOOL)removeLogFileAtPath:(NSString *)path;
+ (void)clearAllLogFiles;
+ (void)clearLog;
```

主工程启动配置（[AppDelegate.swift](../../../../JL_AI_Glasses/AppDelegate.swift)）：

```swift
JLLogManager.setMaxLogFileCount(20)
JLLogManager.logLevel(.INFO,
    content: "[Logger] 多日志轮转已启用，当前日志文件: \(JLLogManager.currentLogFilePath())")
```

### 13.4.2 重定向

```objc
/// 固定文件（不轮转）
+ (void)redirectLogPath:(NSString *)path;

/// 指定目录（仍按时间戳命名并轮转）
+ (void)redirectLogDirectory:(NSString *)directory;
```

两者互斥，后调用者生效。适合把日志写入可分享目录或调试工具目录。

### 13.4.3 收集

```objc
+ (void)collectLog:(void(^)(NSString *log))block;
```

用于反馈页/工单附件：把当前日志内容一次性交给回调。

---

## 13.5 运行环境信息

```objc
+ (void)logEnvironment;
+ (NSString *)environmentDescription;
+ (void)setEnvironmentLogEnabled:(BOOL)enabled;
```

内容：

- App 名称、Bundle ID、版本号/Build；
- 系统版本、机型标识；
- CPU 架构与核数；
- 内存总量/可用量；
- 语言、是否模拟器。

首次写日志时自动打印一次；合规要求可关闭。

---

## 13.6 裸数据日志

`JL_Assist`：

```objc
assist.mLogData = YES; // 打印 RCSP 裸数据
```

`JL_OTAManager`：

```objc
[ota logSendData:YES];
```

`JLBmpConvertKit` / 转换类通常自带 `debug` 开关，按需开启。

> 裸数据日志量大，只用于短时间定位，勿在 Release 常开。

---

## 13.7 主工程日志约定

| 模块 | 前缀 |
|------|------|
| 连接 | `[BleManager]` |
| 设备节点 | `[BleDeviceNode]` |
| AI 对话 | `[AIChatBridge]`、`[AIChatCoordinator]` |
| 录音 | `[AudioRecord]` |
| 录像 | `[VideoRecord]` |
| 设备文件 | `[DeviceFileBrowse]`、`[DeviceFileDownload]` |
| 翻译 | `[F2FEngine]`、`[SimulVM]` |
| 设备初始化 | `[DeviceInitVM]` |

格式建议：

```text
[模块] 动作 key=value key=value
```

例：

```text
[BleManager] 开始连接: name=JL Glasses, uuid=..., rssi=-52
[AudioRecord] 请求开始录音 sessionId=7
```

---

## 13.8 排障入口

| 问题 | 先看日志 |
|------|----------|
| 扫描不到设备 | `[BleManager] 发现设备`、`isAIGlassesDevice` |
| 连接失败 | `centralManager didFailToConnect` 的 error code/domain |
| 认证失败 | `assistUpdate` 的 `isAuth=false` |
| 设备信息失败 | `cmdTargetFeatureResult` / `cmdGetSystemInfo` 的 status |
| AI 对话无响应 | `[AIChatBridge]` 的 enter/state/record 日志 |
| TTS 无声 | `[AIChatCoordinator] TTS 输出方式` |
| 文件下载不完整 | `[DeviceFileDownload]` 的 deviceSize/received |
| 翻译卡顿 | `[F2FEngine]` / `[SimulVM]` 的音频包长度与队列 |

---

## 13.9 隐私与安全

- 日志中不要记录用户 token、手机号、二维码密文；
- `JLLogManager.environmentDescription` 含设备信息，合规场景可关闭；
- 分享日志前先过滤本地路径与用户标识；
- 裸数据日志不上传公网。

---

## 13.10 相关文档

- 连接排障：[02 扫描、连接与认证](02-connection.md)
- 错误码：[14 状态码与错误处理](14-status-errors.md)
