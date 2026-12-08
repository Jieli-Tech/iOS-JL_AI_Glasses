# JL_HashPair.framework 开发说明文档

> 所属层：示例与专题 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[30-ConnectionReference](30-ConnectionReference.md)

## 框架概述

`JL_HashPair.framework` 是杰理科技开发的蓝牙设备安全认证框架，为蓝牙设备提供安全可靠的配对认证解决方案。该框架采用业界标准的安全机制，确保只有经过授权的设备能够建立安全连接。

## 设计理念

框架采用模块化架构设计，各功能模块协同工作，提供完整的设备认证生命周期管理：
- **认证处理模块**: 管理认证流程和状态
- **安全计算模块**: 处理安全相关的计算任务
- **校验模块**: 确保数据完整性和正确性

## 核心功能

### 1. 安全认证机制
- 双向身份验证（设备 ↔ 应用）
- 基于随机数挑战的安全协议
- 可配置的安全参数
- 完善的超时和错误处理

### 2. 通信协议
- 自定义优化的通信格式
- 支持多种数据包类型
- 完整的数据校验机制
- 可靠的传输保障

### 3. 性能特性
- 硬件加速支持
- 低内存占用设计
- 高效的算法实现
- 稳定的运行表现

## 核心组件

### JLHashHandler - 认证管理类

#### 主要职责
- 管理认证流程状态
- 处理设备间数据交换
- 监控超时和异常情况
- 提供认证结果回调

#### 回调接口 (JLHashHandlerDelegate)
在认证过程中，SDK 会生成需要发送给设备的数据，通过实现该代理方法，应用可以将验证数据发往设备。
```objective-c
@protocol JLHashHandlerDelegate <NSObject>
/// 需要发送到设备校验认证的数据
/// @param data 生成的校验数据，需通过蓝牙特征值等方式发给设备
- (void)hashOnPairOutputData:(NSData *)data;
@end
```

#### 关键接口详细说明

```objective-c
/// APP端发起设备认证
/// @param pKey 加密Key（默认为空，可传 nil）
/// @param bk 配对认证回调结果，ret 为 YES 表示认证成功，NO 表示失败或超时
- (void)bluetoothPairingKey:(NSData *__nullable)pKey Result:(JLHashBlock)bk;

/// 填入设备回复数据
/// 当通过蓝牙收到设备返回的认证数据时，调用此接口将数据喂给认证器
/// @param rData 设备返回的原始数据
- (void)inputPairData:(NSData *)rData;

/// 重置设备认证过程
/// 在需要重新发起认证或状态异常时调用，清空当前上下文
- (void)hashResetPair;

/// 停止设备认证过程
/// 主动取消认证流程
- (void)stopAuthPair;

/// 打印当前SDK的版本
+ (void)sdkVersion;
```

#### 认证流程
1. **初始化认证**: 实例化 `JLHashHandler` 并设置 `delegate`。调用 `bluetoothPairingKey:Result:` 发起认证。
2. **数据交换**: 
   - 内部生成验证数据后，触发代理方法 `hashOnPairOutputData:`。
   - 应用在代理方法中将收到的 `NSData` 通过蓝牙发送给外设。
   - 设备响应后，应用通过蓝牙特征值接收到数据，并调用 `inputPairData:` 将其回传给 SDK。
3. **验证计算**: SDK 内部根据设备返回的数据和当前状态，继续生成下一步需要发送的数据（再次触发代理），或完成验证。
4. **结果确认**: 完成所有交互后，SDK 触发 `JLHashBlock`，返回最终认证结果（`YES` 或 `NO`）。
5. **状态清理**: 认证结束后自动释放资源；中途如需终止可调用 `stopAuthPair`。

## 使用示例

### Objective-C 示例

```objective-c
#import "JLHashHandler.h"
#import <CoreBluetooth/CoreBluetooth.h>

@interface MyDeviceManager () <JLHashHandlerDelegate>
@property (nonatomic, strong) JLHashHandler *hashHandler;
@property (nonatomic, strong) CBPeripheral *connectedPeripheral;
@property (nonatomic, strong) CBCharacteristic *authCharacteristic;
@end

@implementation MyDeviceManager

- (void)startDeviceAuthentication {
    // 1. 初始化 Handler 并设置代理
    self.hashHandler = [[JLHashHandler alloc] init];
    self.hashHandler.delegate = self;
    
    // 2. 发起认证流程
    [self.hashHandler bluetoothPairingKey:nil Result:^(BOOL ret) {
        if (ret) {
            NSLog(@"设备认证成功！可以开始后续的业务通信。");
        } else {
            NSLog(@"设备认证失败或超时。");
        }
    }];
}

// 3. 实现代理方法：SDK 内部生成数据后，要求 APP 将其发给设备
- (void)hashOnPairOutputData:(NSData *)data {
    if (self.connectedPeripheral && self.authCharacteristic) {
        // 假设 authCharacteristic 支持 WriteWithoutResponse
        [self.connectedPeripheral writeValue:data 
                           forCharacteristic:self.authCharacteristic 
                                        type:CBCharacteristicWriteWithoutResponse];
    }
}

// 4. 接收设备回复：在 CoreBluetooth 的代理中捕获到设备的回复数据
- (void)peripheral:(CBPeripheral *)peripheral didUpdateValueForCharacteristic:(CBCharacteristic *)characteristic error:(NSError *)error {
    if ([characteristic.UUID isEqual:self.authCharacteristic.UUID]) {
        if (characteristic.value) {
            // 将设备回复的数据喂给 SDK
            [self.hashHandler inputPairData:characteristic.value];
        }
    }
}

- (void)cancelAuthentication {
    [self.hashHandler stopAuthPair];
}

@end
```

### Swift 示例

```swift
import Foundation
import CoreBluetooth
import JL_BLEKit

class MyDeviceManager: NSObject, JLHashHandlerDelegate, CBPeripheralDelegate {
    
    var hashHandler: JLHashHandler?
    var connectedPeripheral: CBPeripheral?
    var authCharacteristic: CBCharacteristic?
    
    func startDeviceAuthentication() {
        // 1. 初始化 Handler 并设置代理
        hashHandler = JLHashHandler()
        hashHandler?.delegate = self
        
        // 2. 发起认证流程
        hashHandler?.bluetoothPairingKey(nil, result: { (isSuccess: Bool) in
            if isSuccess {
                print("设备认证成功！可以开始后续的业务通信。")
            } else {
                print("设备认证失败或超时。")
            }
        })
    }
    
    // 3. 实现代理方法：SDK 内部生成数据后，要求 APP 将其发给设备
    func hashOnPairOutputData(_ data: Data) {
        guard let peripheral = connectedPeripheral, let characteristic = authCharacteristic else {
            return
        }
        peripheral.writeValue(data, for: characteristic, type: .withoutResponse)
    }
    
    // 4. 接收设备回复：在 CoreBluetooth 的代理中捕获到设备的回复数据
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.uuid == authCharacteristic?.uuid {
            if let value = characteristic.value {
                // 将设备回复的数据喂给 SDK
                hashHandler?.inputPairData(value)
            }
        }
    }
    
    func cancelAuthentication() {
        hashHandler?.stopAuthPair()
    }
}
```

## 错误处理机制

### 超时控制
- 默认10秒操作超时
- 自动终止长时间未完成的操作
- 提供清晰的超时错误信息

### 错误分类
1. **通信错误**: 数据传输异常或中断
2. **验证错误**: 安全验证失败
3. **协议错误**: 数据格式或协议解析问题
4. **系统错误**: 内存或资源分配问题

## 集成指南

### 环境要求
- iOS 9.0+ 或 macOS 10.12+
- Foundation 框架
- CoreBluetooth 框架（蓝牙功能）

### 编译配置
```
HARDWARE_METHOD      # 硬件加速选项
__cplusplus          # C++ 语言支持
```

### 内存管理
- 自动化的资源生命周期管理
- 错误情况下的资源清理
- 优化的内存使用策略

## 版本信息

### 当前版本
- **框架版本**: v1.0.3
- **API 稳定性**: 稳定
- **兼容性**: 向后兼容

### 版本历史
- **v1.0.3**: 流程优化和错误处理增强
- **v1.0.2**: 硬件加速功能引入
- **v1.0.1**: 初始功能版本发布

## 常见问题解答

### Q: 认证失败的可能原因？
A: 常见原因包括连接不稳定、数据格式异常、配置不匹配或操作超时。

### Q: 如何配置安全参数？
A: 通过相应的方法参数进行配置，具体参考接口文档。

### Q: 是否支持并发操作？
A: 需要为每个认证会话创建独立实例。

### Q: 性能表现如何？
A: 经过优化设计，在主流设备上表现良好。

## 技术支持

如需技术协助，请联系：
- 官方网站: www.zh-jieli.com

---
*文档版本: 1.0 | 框架版本: v1.0.3 | 更新日期: 2026-04-03*