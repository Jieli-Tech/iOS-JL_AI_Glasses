# JL_CustomManager

> 所属层：示例与专题 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[02-CoreConcepts](02-CoreConcepts.md)

## 概述

`JL_CustomManager` 是杰理BLEKit框架中的自定义数据管理类，用于处理设备与APP之间的自定义数据通信。该类继承自 `JL_FunctionBaseManager`，提供了发送自定义数据、接收设备回复和设备主动请求的功能。

## 导入头文件

```objective-c
#import <JL_BLEKit/JL_CustomManager.h>
```

## 常量定义

### 通知常量

- `kJL_MANAGER_CUSTOM_DATA`: 设备返回的自定义数据通知
- `kJL_MANAGER_CUSTOM_DATA_RSP`: 设备返回的自定义数据回复包通知

## 协议方法

### JLCustomCmdPtl 协议

该协议定义了设备自定义数据通信的回调方法。

#### 方法说明

##### customCmdResponse:Status:WithData:

设备回复自定义数据内容的回调方法。

```objective-c
- (void)customCmdResponse:(JL_ManagerM *)manager 
                  Status:(uint8_t)status 
               WithData:(NSData *)data;
```

**参数说明：**
- `manager`: 设备管理器实例
- `status`: 状态码
- `data`: 回复的数据内容

##### customCmdRequire:WithData:isNeedResponse:SN:

设备主动请求数据的回调方法。

```objective-c
- (void)customCmdRequire:(JL_ManagerM *)manager 
               WithData:(NSData *)data 
        isNeedResponse:(BOOL)isNeedResponse 
                   SN:(uint8_t)sn;
```

**参数说明：**
- `manager`: 设备管理器实例
- `data`: 请求的数据内容
- `isNeedResponse`: 是否需要APP回复
- `sn`: 请求序号

## 类方法

### JL_CustomManager

#### 属性

##### delegate

数据回调委托，遵循 `JLCustomCmdPtl` 协议。

```objective-c
@property(nonatomic, weak) id<JLCustomCmdPtl> delegate;
```

##### maxTime

超时时间，默认3秒。

```objective-c
@property(nonatomic, assign) NSInteger maxTime;
```

#### 实例方法

##### cmdCustomData:Result:

发送用户自定义数据（已弃用）。

```objective-c
- (void)cmdCustomData:(NSData *__nullable)data
              Result:(JL_CMD_RESPOND __nullable)result 
    __attribute__((deprecated("use cmdCustomData:isNeedResponse:Result:")));
```

**参数说明：**
- `data`: 要发送的数据内容
- `result`: 命令执行结果回调

##### cmdCustomData:isNeedResponse:Result:

发送用户自定义数据。

```objective-c
- (void)cmdCustomData:(NSData *)data 
     isNeedResponse:(BOOL)isNeedResponse 
            Result:(JL_CMD_RESPOND __nullable)result;
```

**参数说明：**
- `data`: 要发送的数据内容
- `isNeedResponse`: 是否需要设备回复
- `result`: 命令执行结果回调

##### cmdCustomResponse:Data:

回复设备发来的自定义数据请求。

```objective-c
- (void)cmdCustomResponse:(uint8_t)sn
                    Data:(NSData *__nullable)data;
```

**参数说明：**
- `sn`: 设备发来的请求序号
- `data`: 回复的数据内容

## 使用示例

### 1. 设置代理

```objective-c

//不可使用以下方法自行创建对象⚠️
//JL_CustomManager *customManager = [JL_CustomManager new];
//参考 JLBLEKitDoc 中的初始化方法获取到的 manager
JL_CustomManager *customManager = BleManager.shared.currentCmdMgr.customManager;
customManager.delegate = self;
```

### 2. 发送自定义数据

```objective-c
NSData *customData = [@"Hello Device" dataUsingEncoding:NSUTF8StringEncoding];
[customManager cmdCustomData:customData 
            isNeedResponse:YES 
                   Result:^(JL_CMD_STATUS status, uint8_t sn, NSData * _Nullable data) {
    if (status == JL_CMD_STATUS_OK) {
        NSLog(@"自定义数据发送成功");
    } else {
        NSLog(@"自定义数据发送失败");
    }
}];
```

### 3. 实现协议方法

```objective-c
#pragma mark - JLCustomCmdPtl

- (void)customCmdResponse:(JL_ManagerM *)manager 
                  Status:(uint8_t)status 
               WithData:(NSData *)data {
    // 处理设备回复
    NSString *response = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSLog(@"设备回复: %@", response);
}

- (void)customCmdRequire:(JL_ManagerM *)manager 
               WithData:(NSData *)data 
        isNeedResponse:(BOOL)isNeedResponse 
                   SN:(uint8_t)sn {
    // 处理设备主动请求
    if (isNeedResponse) {
        // 需要回复设备
      	// 这里回复的内容是自定义的，如果不需要回复具体有效数据，可以填 nil
        NSData *responseData = [@"ACK" dataUsingEncoding:NSUTF8StringEncoding];
        [manager.customManager cmdCustomResponse:sn Data:responseData];
    }
    
    NSString *request = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSLog(@"设备请求: %@", request);
}
```

## 注意事项

1. 数据格式：发送和接收的数据都是 `NSData` 类型，具体的数据格式需要与设备端约定一致
2. 超时处理：可以通过设置 `maxTime` 属性调整超时时间
3. 线程安全：所有回调方法都在主线程执行
4. 内存管理：注意避免循环引用，delegate 使用 weak 引用


## 版权信息

Copyright © 2021 www.zh-jieli.com. All rights reserved.
