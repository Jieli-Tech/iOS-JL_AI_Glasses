# JLLogManager 开发使用文档

## 概述

JLLogManager 是一个轻量级的日志管理工具，提供了多级别日志记录、日志文件存储、日志回调等功能。默认情况下，日志功能是开启的，日志文件存储在沙盒的 `Documents` 目录下。

每次 App 启动都会生成一个新的日志文件，文件名带时间戳：`JL_LOG-yyyy-MM-dd-HH-mm-ss-SSS.txt`。文件数量超过上限（默认 20，可通过 `setMaxLogFileCount:` 配置为 1 ~ 20）时，自动删除时间最旧的文件。

## 功能特性

1. 多级别日志记录（完整、调试、信息、警告、错误）
2. 支持日志文件存储
3. 每次启动生成独立日志文件，文件名带时间戳
4. 日志文件数量上限可配置（1 ~ 20），超出后最新顶替最旧
5. 可自定义日志存储路径
6. 支持日志内容回调
7. 可控制是否显示时间戳、函数名和行号
8. 支持日志清理（单文件 / 全部文件）
9. 启用日志时自动打印运行环境信息（机型、系统、App 版本、内存与 CPU 等）

## 快速开始

### 基本使用

```objective-c
// 导入头文件
#import "JLLogManager.h"

// 基本日志打印
[JLLogManager logSomething:@"这是一条普通日志"];

// 带级别的日志打印
[JLLogManager logLevel:JLLOG_DEBUG content:@"这是一条调试日志"];

// 使用宏打印（推荐，自动包含函数名和行号）
kJLLog(JLLOG_INFO, @"这是一条信息日志，带函数名和行号");
```

### 运行环境信息

启用日志后，首次输出日志时会自动打印一次环境信息，进程内只打印一次，
不受日志等级过滤（日志总开关关闭时不输出）。也可以手动调用：

```objective-c
// 手动打印一次运行环境信息
[JLLogManager logEnvironment];

// 只取内容不打印，可用于工单附件或上报
NSString *env = [JLLogManager environmentDescription];

// 合规要求不希望在日志中出现设备信息时，可关闭（默认开启）
[JLLogManager setEnvironmentLogEnabled:NO];
```

输出内容示例：

```text
================ Runtime Environment ================
App          : JLSDKTester (com.zh-jieli.SDKTestHelper)
Version      : 1.0.0 (Build 32)
Process      : SDKTestHelper [pid 12345]
Platform     : iOS Version 18.2 (Build 22C152)
Device       : iPhone17,1 (arm64)
CPU          : 6 cores (6 active)
Memory       : total 7.7 GB / available 1.2 GB
Language     : zh-Hans-CN
Simulator    : NO
=====================================================
```

**采集范围与合规说明**

- 仅采集**技术诊断信息**：App 名称/Bundle ID/版本与 Build、系统版本、机型标识（如 `iPhone17,1`）、
  CPU 架构与核数、内存总量与可用量、首选语言、是否模拟器。
- **不采集**：设备唯一标识（IDFA/IDFV/UDID）、序列号、用户账号、位置信息、联系人、存储容量。
  机型标识为型号类别（大量设备共用），不属于 Apple 定义的个人数据或 Device ID。
- **不主动上传**：信息仅写入本地日志文件，SDK 不做任何网络传输。若接入方自行上传日志或提交工单，
  需在 App Store Connect 隐私标签中如实申报 `Diagnostics > Other Diagnostic Data`。
- 该信息用于定位机型/系统相关兼容性问题，属 Apple 允许的「App 自身诊断」用途。


### 初始化配置

```objective-c
// 打印SDK版本（可选）
[JLLogManager sdkVersion];

// 设置日志基本参数（通常在App启动时调用）
[JLLogManager setLog:YES                // 是否开启日志
             IsMore:YES                // 是否显示函数名和行号
              Level:JLLOG_DEBUG];       // 设置日志级别

// 是否显示时间戳（默认不显示）
[JLLogManager logWithTimestamp:YES];

// 是否保存日志到文件（默认保存）
[JLLogManager saveLogAsFile:YES];

// 立即打印一次运行环境信息（可选，启用日志时已自动打印一次）
[JLLogManager logEnvironment];
```

## 高级功能

### 日志文件轮转（每次启动一个新文件）

日志文件按启动次数自动切分，命名规则 `JL_LOG-yyyy-MM-dd-HH-mm-ss-SSS.txt`，存放在沙盒 `Documents` 目录。
文件名内嵌毫秒级时间戳，字典序即时间序，因此轮转按"最新顶替最旧"（FIFO）执行。

```objective-c
// 配置保留数量，取值范围 1 ~ 20（默认 20），超出范围自动收敛
[JLLogManager setMaxLogFileCount:20];

// 当前本次启动正在写入的日志文件路径（首次调用时创建）
NSString *currentPath = [JLLogManager currentLogFilePath];

// 全部已保存的日志文件路径，按时间倒序（最新在前）
NSArray<NSString *> *paths = [JLLogManager logFilePaths];

// 删除指定日志文件（删除当前文件后，下次写日志自动重建）
[JLLogManager removeLogFileAtPath:paths.firstObject];
```

`setMaxLogFileCount:` 在运行中调用会立即按新上限清理已有文件。

### 自定义日志存储路径

```objective-c
// 方式一：自定义目录（推荐）—— 目录内仍按时间戳命名并参与数量轮转
NSString *dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject];
[JLLogManager redirectLogDirectory:[dir stringByAppendingPathComponent:@"CustomLogs"]];

// 方式二：固定文件路径 —— 不再做时间戳命名与数量轮转
NSString *customPath = [dir stringByAppendingPathComponent:@"CustomLogs/MyApp.log"];
[JLLogManager redirectLogPath:customPath];
```

> 两个重定向接口互斥，后调用者生效。

### 日志收集回调

```objective-c
// 设置日志收集回调
[JLLogManager collectLog:^(NSString *log) {
    NSLog(@"收集到日志: %@", log);
    // 可以在这里将日志上传到服务器或其他处理
}];
```

### 日志管理

```objective-c
// 清空当前日志文件内容（保留文件本身）
[JLLogManager clearLog];

// 删除全部日志文件（含当前文件，之后写日志会自动重建）
[JLLogManager clearAllLogFiles];

// 删除指定日志文件
[JLLogManager removeLogFileAtPath:path];

// 临时关闭日志功能
[JLLogManager setLog:NO IsMore:YES Level:JLLOG_DEBUG];

// 重新打开日志功能
[JLLogManager setLog:YES IsMore:YES Level:JLLOG_DEBUG];

// 打开日志文本文件（将 stdout/stderr 重定向到当前日志文件）
[JLLogManager openLogTextFile];
```

## 日志级别说明

| 级别 | 值 | 说明 |
|------|----|------|
| JLLOG_COMPLETE | 0 | 完整日志，记录所有级别 |
| JLLOG_DEBUG | 1 | 调试信息，用于开发调试 |
| JLLOG_INFO | 2 | 普通信息，记录程序运行状态 |
| JLLOG_WARN | 3 | 警告信息，需要注意但不影响运行 |
| JLLOG_ERROR | 4 | 错误信息，需要立即处理的问题 |

## 最佳实践

1. **开发阶段**：建议设置日志级别为 `JLLOG_DEBUG`，并开启函数名和行号显示
   ```objective-c
   [JLLogManager setLog:YES IsMore:YES Level:JLLOG_DEBUG];
   ```

2. **生产环境**：建议设置日志级别为 `JLLOG_WARN` 或更高，减少日志量
   ```objective-c
   [JLLogManager setLog:YES IsMore:NO Level:JLLOG_WARN];
   ```

3. **日志轮转**：无需手动清理，每次启动自动新建文件，数量超过上限自动顶替最旧的
   ```objective-c
   // 按调试需要调整保留份数
   [JLLogManager setMaxLogFileCount:20];
   ```

4. **重要日志**：对于关键操作，使用 `JLLOG_ERROR` 级别记录
   ```objective-c
   kJLLog(JLLOG_ERROR, @"用户支付失败，订单ID: %@", orderId);
   ```

## 注意事项

1. 日志默认存放在沙盒 `Documents` 目录，每次启动生成 `JL_LOG-yyyy-MM-dd-HH-mm-ss-SSS.txt`，日志功能默认开启
2. 保留文件数量默认 20，可通过 `setMaxLogFileCount:` 配置为 1 ~ 20；`setMaxLogFileCount:` 与 `redirectLogPath:` 同时使用时，以 `redirectLogPath:` 为准（固定文件不做轮转），`redirectLogDirectory:` 则仍参与轮转
3. 在不需要日志时（如生产环境），建议关闭日志或提高日志级别以减少性能影响
4. 长时间运行的 App 建议保留轮转机制，避免占用过多存储空间
5. 敏感信息不应记录在日志中，以防日志泄露造成安全问题

## 示例代码

```objective-c
// 在AppDelegate中配置
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    
#ifdef DEBUG
    // 开发环境 - 详细日志
    [JLLogManager setLog:YES IsMore:YES Level:JLLOG_DEBUG];
    [JLLogManager logWithTimestamp:YES];
#else
    // 生产环境 - 仅错误和警告
    [JLLogManager setLog:YES IsMore:NO Level:JLLOG_WARN];
    [JLLogManager logWithTimestamp:NO];
#endif
    
    // 保存到文件，并配置保留份数（每次启动自动新建文件）
    [JLLogManager saveLogAsFile:YES];
    [JLLogManager setMaxLogFileCount:20];
    
    return YES;
}

// 需要展示 / 分享日志时，取当前启动的日志文件
- (void)shareCurrentLog {
    NSString *path = [JLLogManager currentLogFilePath];
    NSURL *url = [NSURL fileURLWithPath:path];
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    [self presentViewController:vc animated:YES completion:nil];
}

// 在ViewController中使用
- (void)viewDidLoad {
    [super viewDidLoad];
    
    kJLLog(JLLOG_DEBUG, @"视图加载完成");
    
    // 模拟一些日志
    [self simulateNetworkRequest];
}

- (void)simulateNetworkRequest {
    kJLLog(JLLOG_INFO, @"开始网络请求");
    
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        kJLLog(JLLOG_INFO, @"网络请求完成，获取到数据");
        
        // 模拟错误
        NSError *error = [NSError errorWithDomain:@"com.example.app" code:404 userInfo:nil];
        kJLLog(JLLOG_ERROR, @"请求出错: %@", error);
    });
}
```

通过合理使用 JLLogManager，您可以有效地记录和管理应用程序的运行日志，便于开发和维护。
