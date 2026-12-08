[toc]

## 产品配置拉取与缓存

> 所属层：模块参考层 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[31-JLDeviceConfig](31-JLDeviceConfig.md)、[14-DeviceSettings](14-DeviceSettings.md)

### **概述**

部分产品会按 `VID/PID` 在服务端配置产品差异信息，例如：

- 按键功能文案表（`key_settings`）
- 闪灯场景与效果（`led_settings`）
- 工作模式、麦克风模式
- 是否支持 OTA、是否支持取消配对等产品开关

SDK 通过 `JL_ManagerM` 统一拉取并缓存这些配置，业务层只需调用一次接口，无需自己处理网络、缓存与频率控制。

**核心类型：**

| 类型 | 说明 |
|----|------|
| `JL_ManagerM` | 产品配置/图片拉取入口 |
| `JL_IMAGE_RT` | 拉取结果回调，返回 `scene -> {TYPE, IMG}` 字典 |
| `PRODUCT_MESSAGE` | 产品配置 JSON 所在 scene，`IMG` 为 JSON 数据 |

------

## **快速开始**

### 1. 拉取产品配置

```objc
JL_ManagerM *manager = JL_RunSDK.sharedMe.mBleEntityM.mCmdManager;

// vid 传入设备 UID 的十进制字符串，pid 传入设备 PID 的十进制字符串
[manager cmdRequestDeviceImageVid:@"77"
                              Pid:@"226"
                        ItemArray:@[@"PRODUCT_MESSAGE"]
                           Result:^(NSMutableDictionary * _Nullable dict) {
    NSData *data = dict[@"PRODUCT_MESSAGE"][@"IMG"];
    NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSDictionary *device = json[@"device"];

    NSArray *keyFunctions = device[@"key_settings"][@"key_function"];
    BOOL hasOTA = [device[@"has_ota"] boolValue];
    // 使用配置刷新 UI
}];
```

### 2. 选择需要的 scene

`ItemArray` 传入 scene 名称列表时只返回对应资源；传 `nil` 或不传 `ItemArray` 时返回服务端配置的全部 scene。

```objc
NSArray *scenes = @[@"PRODUCT_MESSAGE", @"PRODUCT_LOGO", @"LEFT_DEVICE_CONNECTED"];
[manager cmdRequestDeviceImageVid:@"77" Pid:@"226" ItemArray:scenes Result:^(NSMutableDictionary * _Nullable dict) {
    // dict[@"PRODUCT_LOGO"][@"IMG"] ...
}];
```

------

## **缓存与频率控制**

SDK 内部已处理以下策略，业务层**不要**自己做定时刷新：

| 策略 | 说明 |
|----|------|
| TTL | 默认 24 小时；可通过 `NSUserDefaults` 的 `JL_PRODUCT_CONFIG_TTL` 覆盖（秒），仅用于调试 |
| 变更检测 | TTL 到期后只请求轻量配置索引，按 scene `hash` 判断资源是否需要重新下载 |
| 失败退避 | 网络失败按 5 分钟 → 30 分钟 → 2 小时 → 6 小时退避，保留上一次成功配置 |
| 串行请求 | 同一设备管理器的请求串行执行，避免页面反复进入时重复请求 |
| 回调线程 | 所有回调统一切回主线程 |
| 兜底 | 网络失败时返回上一次成功缓存；无缓存时返回 `nil`，业务层使用本地内置配置兜底 |

**流程图：**

```mermaid
flowchart TD
    A[业务调用 cmdRequestDeviceImageVid] --> B{本地缓存 + 元数据存在?}
    B -- 是且未过期 --> C[直接使用本地缓存]
    B -- 否或已过期 --> D{是否处于失败退避期?}
    D -- 是 --> C
    D -- 否 --> E[请求配置索引]
    E --> F{请求成功?}
    F -- 否 --> G[记录退避, 使用上一次成功缓存]
    F -- 是 --> H{scene hash 变化?}
    H -- 否 --> I[仅更新检查时间]
    H -- 是 --> J[下载变化资源并原子写入]
    I --> K[返回资源字典]
    J --> K
    C --> K
    G --> K
```

------

## **注意事项**

1. 参数使用十进制：SDK 接口的 `vid` 实际对应设备广播中的 UID，`pid` 对应 PID；业务层需先把十六进制字段转为十进制。
2. 回调中的 `IMG` 可能是 `NSMutableData`（本地/下载资源）或空数据（资源缺失），使用前需判空。
3. 产品配置只描述产品差异，不替代设备能力查询；功能是否可用仍需结合设备能力与当前连接状态判断。
4. 修改配置后建议由服务端更新 scene `hash`，SDK 会在下一次 TTL 到期时自动拉取，无需发版。
