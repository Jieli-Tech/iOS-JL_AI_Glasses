# JL_AdvParse.framework 开发说明文档

> 所属层：示例与专题 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[30-ConnectionReference](30-ConnectionReference.md)

## 概述

JL_AdvParse.framework 是杰理科技开发的蓝牙广播包解析框架，专门用于解析和处理杰理设备的蓝牙广播数据。该框架支持多种设备类型的广播包解析，包括音箱、TWS耳机、充电仓、声卡、手表、AI眼镜等设备，并提供丰富的设备信息提取功能。

## 版本信息
- 当前版本：v1.2.0
- 开发语言：Objective-C（Swift 可直接调用）
- 最低支持：iOS 系统
- 依赖框架：JLLogHelper.framework（日志功能）

## 核心功能特性

### 1. 设备类型枚举

框架内有两个设备类型枚举，注意区分使用场景：

**`JL_AdvType`（UInt8，芯片/广播包类型，用于解析内部分流）：**

| 设备类型 | 枚举值 | 说明 |
|---------|--------|------|
| 音箱类型 | `JL_AdvTypeSoundBox` (0) | AI音箱设备 |
| 充电仓类型 | `JL_AdvTypeChargingBin` (1) | 充电仓设备 |
| TWS耳机类型 | `JL_AdvTypeTWS` (2) | TWS真无线耳机 |
| 普通耳机类型 | `JL_AdvTypeHeadset` (3) | 传统耳机设备 |
| 声卡类型 | `JL_AdvTypeSoundCard` (4) | 声卡设备 |
| 手表类型 | `JL_AdvTypeWatch` (5) | 智能手表设备 |
| 传统设备类型 | `JL_AdvTypeTradition` (6) | 传统蓝牙设备 |
| AI眼镜类型 | `JL_AdvTypeAIGlasses` (7) | AI眼镜设备（复用手表广播格式） |

**`JL_DeviceType`（NSInteger，解析结果 `TYPE` 字段的取值）：**

| 设备类型 | 枚举值 | 说明 |
|---------|--------|------|
| AI音箱类型 | `JL_DeviceTypeSoundBox` (0) | AI音箱设备 |
| 充电仓类型 | `JL_DeviceTypeChargingBin` (1) | 充电仓设备 |
| TWS耳机类型 | `JL_DeviceTypeTWS` (2) | TWS真无线耳机 |
| 普通耳机类型 | `JL_DeviceTypeHeadset` (3) | 传统耳机设备 |
| 声卡类型 | `JL_DeviceTypeSoundCard` (4) | 声卡设备 |
| 手表类型 | `JL_DeviceTypeWatch` (5) | 智能手表设备 |
| Dongle | `JL_DeviceTypeDongle` (6) | Dongle 设备 |
| AI眼镜 | `JL_DeviceTypeAIGlasses` (7) | AI眼镜设备 |
| 传统设备类型 | `JL_DeviceTypeTradition` (-1) | 传统蓝牙设备（非杰理标准广播） |

> **注意**：`JL_AdvType` 的 6 是传统设备，而 `JL_DeviceType` 的 6 是 Dongle、传统设备为 -1。判断解析结果 `TYPE` 字段时必须使用 `JL_DeviceType`。

### 2. 核心功能
- **蓝牙广播数据解析**：支持多种设备类型的广播包解析
- **设备识别和分类**：自动识别设备类型并分类处理
- **设备状态信息提取**：提取电量、连接状态、充电状态、场景等信息
- **LeAudio 支持识别**：解析 V4/V6 协议中的 LeAudio 能力与连接状态
- **OTA升级支持**：提供OTA设备的识别和MAC地址提取功能
- **设备过滤和验证**：支持传统设备过滤码验证
- **数据格式转换**：提供丰富的数据格式转换工具

## 核心类说明

### JLAdvParse 类

主解析类，提供静态方法进行广播包解析。

```objective-c
// 打印SDK版本信息
+ (void)sdkVersion;

// 解析蓝牙广播包（基础方法）
// key: 过滤码（只针对传统设备生效，默认填 nil 即可）
// advertData: 蓝牙广播字典（CoreBluetooth 的 advertisementData）
+ (NSDictionary *)bluetoothAdvParse:(NSData *_Nullable)key AdvData:(NSDictionary *_Nonnull)advertData;

// 解析蓝牙广播包（包含RSSI信息）
// 返回值包装为 @{@"RSSI": rssi, @"INFO": 基础解析结果}
+ (NSDictionary *)bluetoothAdvData:(NSDictionary *)advertData RSSI:(NSNumber *)rssi;

// OTA回连广播：获取 'JLOTA' 标识广播包里面的蓝牙地址
+ (NSString *_Nullable)otaBleMacAddressFromCBAdvDataManufacturerData:(NSData *)kCBAdvDataManufacturerData;

// OTA回连广播：判断当前蓝牙地址是否等于广播包里面的蓝牙地址
+ (Boolean)otaBleMacAddress:(NSString *)otaBleMacAddress
    isEqualToCBAdvDataManufacturerData:(NSData *)kCBAdvDataManufacturerData;
```

### NSData+JLAdvDtPlus 分类

提供数据处理的扩展方法（`NSMutableData` / `NSString` / `NSObject` 分类同在 `NSData+JLAdvDtPlus.h` 中声明）。

```objective-c
// NSData (JLAdvDtPlus) 数据转换
- (BOOL)beBool;                    // 转换为BOOL值
- (uint8_t)beUint8;                // 转换为uint8_t
- (UInt16)beLittleUint16;          // 小端序UInt16
- (UInt16)beBigendUint16;          // 大端序UInt16
- (UInt32)beLittleUint32;          // 小端序UInt32
- (UInt32)beBigendUint32;          // 大端序UInt32
- (UInt64)beLittleUint64;          // 小端序UInt64
- (UInt64)beBigendUint64;          // 大端序UInt64
- (NSString *)beHexStr;            // 转换为16进制字符串
- (NSDate *)toDate;                // 转换为日期对象
- (NSString *)dataToAltitude;      // 转换为海拔高度字符串
- (NSData *)subf:(NSInteger)from t:(NSInteger)to;  // 数据切片（from 开始，长度 to）

// NSMutableData (JLAdvMdtPlus) 数据追加
- (void)appendUint8:(uint8_t)k;
- (void)appendUint16:(uint16_t)k;
- (void)appendUint32:(uint32_t)k;

// NSString (JLAdvStringPlus)
- (NSData *)hexToData;             // 16进制字符串转Data

// NSObject (JLAdvObjcPlus)
- (NSString *)logProperties;       // 打印对象属性信息
```

## 设备模型类

模型类通过 `JLDevicesAdv` 的工厂方法从原始广播数据构造，属性为强类型数值。

### JLDevicesAdv（设备基类）

| 属性 | 类型 | 说明 |
|------|------|------|
| `uid` | `uint16_t` | 客户唯一标识 |
| `pid` | `uint16_t` | 产品唯一标识 |
| `type` | `JL_DeviceType` | 设备类型 |
| `version` | `uint8_t` | 协议版本 |
| `variableData` | `NSData *` | 可变数据段 |

| 方法 | 说明 |
|------|------|
| `- initWithData:` | 用去掉 VID 的广播数据初始化 |
| `+ advertDataToModel:` | 工厂方法：完整广播数据（含 `D605` 前缀）→ 对应设备模型 |
| `+ advertDataHexStrToModel:` | 工厂方法：16进制字符串 → 对应设备模型 |

`advertDataToModel:` 的类型映射规则：

| 广播类型 | 返回模型 |
|---------|---------|
| OTA 回连广播（含 `JLOTA` 标识） | `JLOtaAdv` |
| 音箱 | `JLSoundBoxAdv` |
| 充电仓 | `JLChargingBoxAdv` |
| TWS耳机 | `JLTwsAdv` |
| 普通耳机 | `JLEarphoneAdv` |
| 声卡 | `JLSoundCardAdv` |
| 手表 | `JLWatchAdv` |
| Dongle | `JLTwsAdv` |
| AI眼镜 | `JLWatchAdv`（复用手表广播格式） |
| 传统设备 / 未知类型 | `nil`（传统设备不支持模型化） |

### JLTwsAdv（TWS耳机设备，继承 JLDevicesAdv）

按协议版本（V0~V6）解析，各版本字段可用性见注释：

| 属性 | 类型 | 说明 |
|------|------|------|
| `edrAddr` | `NSString *` | 经典蓝牙地址 |
| `status` | `uint8_t` | 耳机状态：0x00 不显示弹窗 / 0x01 经典蓝牙未连接 / 0x02 经典蓝牙已连接 / 0x03 设备正在回连 / 0x04 设备不可连接（需手动进入配对模式） |
| `batteryLeft` / `batteryRight` / `batteryBox` | `uint8_t` | 左/右耳/充电仓电量（0-127，最高位为充电标志） |
| `isChargingLeft` / `isChargingRight` / `isChargingBox` | `BOOL` | 左/右耳/充电仓是否充电中 |
| `seq` | `uint8_t` | 序列号，用于区分是否同一次开机（每次开机或断开连接后 +1） |
| `hashData` | `NSData *` | 加密 Hash 校验值（需鉴权设备携带，8 字节） |
| `protocolVersion` | `uint8_t` | 协议版本号（V0~V6） |
| `bleEnable` | `BOOL` | BLE 连接属性 enableConnect（仅 V1 有效） |
| `connectWay` | `uint8_t` | 连接方式：0x00 BLE 通讯 / 0x01 SPP 通讯 / 0x02 GATT Over BR/EDR（V5/V6） |
| `isSupportChargBox` | `BOOL` | 是否支持智能充电仓（V2/V4 有效） |
| `supportLeAudio` | `BOOL` | 是否支持 LeAudio（V4/V6） |
| `leAudioConnectedStatus` | `BOOL` | LeAudio 是否已连接（V4/V6） |
| `leAudioStatus` | `uint8_t` | LeAudio 连接状态值（V4） |
| `rcspUseLeAudioAddress` | `BOOL` | RCSP 是否使用 LeAudio 地址（V6） |
| `needAuth` | `BOOL` | 是否需要认证（V6） |
| `deviceQuantity` | `uint8_t` | 设备数量（V6，决定电量字段个数） |

> V3 协议中左耳电量为挂脖耳机电量。

### JLSoundBoxAdv（音箱设备，继承 JLTwsAdv）

在 `JLTwsAdv` 基础上增加：

| 属性 | 类型 | 说明 |
|------|------|------|
| `battery` | `uint8_t` | 整机电量 |

### JLSoundCardAdv（声卡设备，继承 JLTwsAdv）

在 `JLTwsAdv` 基础上增加：

| 属性 | 类型 | 说明 |
|------|------|------|
| `battery` | `uint8_t` | 整机电量 |

### JLChargingBoxAdv（充电仓设备，继承 JLDevicesAdv）

| 属性 | 类型 | 说明 |
|------|------|------|
| `edrAddr` | `NSString *` | 经典蓝牙地址 |
| `isParied` | `BOOL` | 是否已配对 |
| `isOpen` | `BOOL` | 是否开盖 |
| `status` | `uint8_t` | 耳机状态（同 JLTwsAdv.status 定义） |
| `batteryLeft` / `batteryRight` / `batteryBox` | `uint8_t` | 左/右耳/充电仓电量 |
| `isChargingLeft` / `isChargingRight` / `isChargingBox` | `BOOL` | 充电状态 |
| `seq` | `uint8_t` | 序列号 |
| `mode` | `uint8_t` | 模式：0x00 充电模式 / 0x01 发射模式 |
| `hashData` | `NSData *` | 加密 Hash 校验值 |

### JLEarphoneAdv（普通耳机设备，继承 JLDevicesAdv）

| 属性 | 类型 | 说明 |
|------|------|------|
| `batteryLeft` / `batteryRight` | `uint8_t` | 左/右耳电量 |
| `isChargingLeft` / `isChargingRight` | `BOOL` | 充电状态 |
| `isParied` | `BOOL` | 是否已配对 |
| `isMaster` | `BOOL` | 是否主机 |
| `enableConnect` | `BOOL` | 是否允许连接 |
| `status` | `uint8_t` | 耳机状态（同 JLTwsAdv.status 定义） |

### JLWatchAdv（手表/AI眼镜设备，继承 JLDevicesAdv）

| 属性 | 类型 | 说明 |
|------|------|------|
| `edrAddr` | `NSString *` | 经典蓝牙地址 |
| `connectWay` | `int8_t` | 连接方式：0x00 BLE / 0x01 SPP |
| `connectState` | `int8_t` | 手表状态：0x00 经典蓝牙未连接 / 0x01 经典蓝牙已连接 / 0x02 设备正在回连 / 0x03 设备不可连接（需手动进入配对模式） |
| `priorityConnection` | `BOOL` | 是否需要先连上 BLE |

### JLOtaAdv（OTA回连设备，继承 JLDevicesAdv）

| 属性 | 类型 | 说明 |
|------|------|------|
| `BleAddrBefore` | `NSString *` | OTA 前的 BLE 地址 |
| `battery` | `uint8_t` | 电量（V1 有效） |
| `type` / `version` | 继承基类 | V1 广播包中解析出的原设备类型与协议版本 |

## 使用示例

### 1. 基本使用（字典解析）

```objective-c
#import <JL_AdvParse/JL_AdvParse.h>

// 打印SDK版本
[JLAdvParse sdkVersion];

// advertData 为 CoreBluetooth didDiscoverPeripheral 回调中的广播字典
NSDictionary *result = [JLAdvParse bluetoothAdvParse:nil AdvData:advertData];

if (result) {
    NSInteger deviceType = [result[@"TYPE"] integerValue];
    NSString *deviceUID = result[@"UID"];
    NSString *devicePID = result[@"PID"];
    BOOL isBound = [result[@"ISBOUND"] boolValue];

    // 根据设备类型进行特定处理（注意用 JL_DeviceType 判断）
    if (deviceType == JL_DeviceTypeTWS) {
        NSNumber *leftBattery = result[@"POWER_L"];
        NSNumber *rightBattery = result[@"POWER_R"];
        BOOL isCharging = [result[@"ISCHARGING_L"] boolValue];
        BOOL supportLeAudio = [result[@"LEAUDIO_SUPPORT"] boolValue];
        // ... 其他TWS特定信息
    }
}
```

### 2. 包含RSSI信息的解析

```objective-c
NSDictionary *advertData = {/* 广播字典 */};
NSNumber *rssi = @(-55);

NSDictionary *result = [JLAdvParse bluetoothAdvData:advertData RSSI:rssi];

if (result) {
    NSNumber *rssiValue = result[@"RSSI"];
    NSDictionary *deviceInfo = result[@"INFO"];  // 内容同基础解析结果
    // ... 处理设备信息
}
```

### 3. OTA回连功能使用

```objective-c
NSData *manufacturerData = advertData[@"kCBAdvDataManufacturerData"];

// 提取OTA广播包中的MAC地址
NSString *macAddress = [JLAdvParse otaBleMacAddressFromCBAdvDataManufacturerData:manufacturerData];

// 验证MAC地址是否为OTA设备地址
BOOL isValid = [JLAdvParse otaBleMacAddress:@"AA:BB:CC:DD:EE:FF"
        isEqualToCBAdvDataManufacturerData:manufacturerData];
```

### 4. 使用设备模型类

```objective-c
// 将完整广播数据（含 D605 前缀）转换为设备模型
NSData *advData = advertData[@"kCBAdvDataManufacturerData"];
JLDevicesAdv *device = [JLDevicesAdv advertDataToModel:advData];

if ([device isKindOfClass:[JLTwsAdv class]]) {
    JLTwsAdv *tws = (JLTwsAdv *)device;
    NSLog(@"TWS设备 协议V%hhu 电量: 左耳%hhu%%, 右耳%hhu%%, 支持LeAudio:%d",
          tws.protocolVersion, tws.batteryLeft, tws.batteryRight, tws.supportLeAudio);
}

// 也支持16进制字符串直接转模型
JLDevicesAdv *dev2 = [JLDevicesAdv advertDataHexStrToModel:@"D60508004A4C414953444B0403D605010904BE8197007C030050"];
```

### 5. Swift 调用示例

```swift
import JL_AdvParse

// 字典解析（ObjC 的 AdvData: 参数在 Swift 中导入为 advData:）
if let result = JLAdvParse.bluetoothAdvParse(nil, advData: advertisementData) as? [String: Any] {
    let type = result["TYPE"] as? Int ?? -1
    if type == JL_DeviceTypeTWS.rawValue {
        print("TWS 左耳电量: \(result["POWER_L"] ?? 0)%")
    }
}

// 带 RSSI 的解析（返回 ["RSSI": ..., "INFO": ...]）
if let result = JLAdvParse.bluetoothAdvData(advertisementData, rssi: rssi) as? [String: Any] {
    print("RSSI: \(result["RSSI"] ?? "")")
}

// 模型解析
if let device = JLDevicesAdv.advertDataToModel(advData) as? JLTwsAdv {
    print("edrAddr=\(device.edrAddr) seq=\(device.seq) connectWay=\(device.connectWay)")
}
```

## 解析结果数据结构

### 通用字段

所有设备类型都包含以下字段：

| 字段名 | 类型 | 说明 |
|--------|------|------|
| TYPE | NSNumber | 设备类型枚举值（`JL_DeviceType`） |
| UID | NSString | 设备唯一标识（16进制字符串） |
| PID | NSString | 产品标识（16进制字符串） |
| ISOK | NSNumber(BOOL) | 数据是否有效 |
| ISBOUND | NSNumber(BOOL) | 是否已绑定（scene==0x00 时为 NO） |
| BLE_NAME | NSString | 蓝牙名称 |
| ADVDATA | NSString | 原始广播数据（16进制） |

### 设备特定字段

#### TWS耳机/音箱/声卡设备
- `EDR`: NSString - EDR地址
- `ISLINKED`: NSNumber(BOOL) - 是否已连接（scene==0x02 时为 YES）
- `SCENE`: NSNumber - 场景信息（0x00 不显示弹窗 / 0x01 未连接 / 0x02 已连接 / 0x03 回连中 / 0x04 不可连接）
- `POWER_L`: NSNumber - 左耳电量(0-127)
- `POWER_R`: NSNumber - 右耳电量(0-127)
- `POWER_C`: NSNumber - 充电仓电量(0-127)
- `ISCHARGING_L`: NSNumber(BOOL) - 左耳是否充电中
- `ISCHARGING_R`: NSNumber(BOOL) - 右耳是否充电中
- `ISCHARGING_C`: NSNumber(BOOL) - 充电仓是否充电中
- `CHIP_TYPE`: NSNumber - 芯片类型（`JL_AdvType`）
- `PROTOCOL_TYPE`: NSNumber - 协议类型（TWS 为 V0~V6）
- `SEQ`: NSNumber - 序列号
- `WATCH_WAY`: NSNumber - 连接方式（0x00 BLE / 0x01 SPP / 0x02 GATT Over BR/EDR）
- `LEAUDIO_SUPPORT`: NSNumber(BOOL) - 是否支持 LeAudio（V4/V6）
- `LEAUDIO_STATUS`: NSNumber(BOOL) - LeAudio 是否已连接（V4/V6）
- `CHARGINGBIN_SUPPORT`: NSNumber(BOOL) - 是否支持智能充电仓（V2/V4）
- `RCSP_USE_LEAUDIO_ADDRESS`: NSNumber(BOOL) - RCSP 是否使用 LeAudio 地址（V6）
- `IS_NEED_AUTH`: NSNumber(BOOL) - 是否需要认证（V6）

#### 充电仓设备
- `EDR` / `ISLINKED` / `SCENE` / `POWER_L` / `POWER_R` / `POWER_C` / `ISCHARGING_L` / `ISCHARGING_R` / `ISCHARGING_C` / `CHIP_TYPE` / `PROTOCOL_TYPE` / `SEQ`：同上
- `TWS_PAIRED`: NSNumber(BOOL) - TWS配对状态
- `TWS_CAP`: NSNumber(BOOL) - 充电盒盖子状态
- `TWS_MODE`: NSNumber - 模式（0:充电模式, 1:发射模式）

#### 普通耳机设备
- `UID` / `PID` / `ISOK` / `ISBOUND` / `EDR` / `ISLINKED` / `SCENE` / `POWER_L` / `POWER_R` / `ISCHARGING_L` / `ISCHARGING_R` / `CHIP_TYPE` / `PROTOCOL_TYPE` / `ADVDATA` / `BLE_NAME`
- `TWS_PAIRED`: NSNumber(BOOL) - 配对状态
- `LINK_MASTER`: NSNumber(BOOL) - 是否主机
- `LINK_ENABLE`: NSNumber(BOOL) - 是否允许连接

#### 手表/AI眼镜设备
- `EDR`: NSString - EDR地址
- `ISLINKED`: NSNumber(BOOL) - 是否已连接
- `CHIP_TYPE` / `PROTOCOL_TYPE` / `ADVDATA` / `BLE_NAME`
- `WATCH_SCENE`: NSNumber - 手表状态
- `WATCH_WAY`: NSNumber - 连接方式（0x00 BLE / 0x01 SPP）
- AI眼镜的 `TYPE` 为 `JL_DeviceTypeAIGlasses` (7)，其余字段与手表一致

#### 传统设备
- `EDR`: NSString - EDR地址
- `ISLINKED`: NSNumber(BOOL) - 是否已连接
- `POWER`: NSNumber - 电量百分比
- `ISCHARGING`: NSNumber(BOOL) - 是否充电中

#### OTA回连设备
- `BLE_ADDR`: NSString - 蓝牙地址
- `WAY_VERSION`: NSNumber - OTA回连广播版本（0/1）
- `ISOTA`: NSNumber(BOOL) - 是否为OTA设备（固定 YES）
- `POWER`: NSNumber - 电量百分比（V1 有效）
- `TYPE` / `UID` / `PID`：V1 广播包中携带的原设备信息（V0 时 TYPE 为传统设备）

## 广播数据格式说明

### 杰理设备广播包结构
所有杰理标准设备的广播包都以 `D605` 开头（VID标识），后面跟着设备特定数据：

1. **前2字节**: VID (D605)
2. **接下来2字节**: UID (设备唯一标识)
3. **接下来2字节**: PID (产品标识)
4. **接下来1字节**: 高4位 = 设备类型（`JL_AdvType`），低4位 = 协议版本
5. **剩余字节**: 设备特定数据

### TWS耳机协议版本（V0~V6）

| 版本 | 特性 |
|------|------|
| V0 | 基础格式：MAC + 状态 + 三路电量 + Seq + Hash |
| V1 | 增加 BLE 连接属性（enableConnect） |
| V2 | 增加连接方式、智能充电仓支持标志 |
| V3 | 挂脖耳机（左耳电量为挂脖电量），增加连接方式 |
| V4 | 增加 LeAudio 支持/连接状态、智能充电仓标志 |
| V5 | 连接方式扩展为 iOS/Android 双端推荐（GATT Over BR/EDR） |
| V6 | 状态字节携带设备数量（电量字段按数量变长）、双配置字节（Cfg1/Cfg2）、认证标志、LeAudio 地址选择 |

### OTA广播包格式
OTA回连专供广播包在 VID 后携带 `JLOTA` 标识（小端序字节 `41544F4C4A`）：
- 标识符后 6 字节为设备 BLE MAC 地址
- V1 格式额外携带原设备 UID / PID / 类型 / 电量

## 集成说明

### 1. 添加依赖
确保项目中包含以下依赖：
- JLLogHelper.framework（日志功能）
- JL_AdvParse.framework

### 2. 导入头文件
```objective-c
// 导入主头文件（推荐，已包含全部公开头文件）
#import <JL_AdvParse/JL_AdvParse.h>

// 或导入具体头文件
#import <JL_AdvParse/JLAdvParse.h>
#import <JL_AdvParse/JLDevicesAdv.h>
#import <JL_AdvParse/JLTwsAdv.h>
#import <JL_AdvParse/JLChargingBoxAdv.h>
// ... 其他设备头文件
```

```swift
// Swift
import JL_AdvParse
```

### 3. 初始化验证
在适当的位置调用版本打印以验证集成：
```objective-c
[JLAdvParse sdkVersion];
// 输出: ---> The version of ble adv parse SDK is v1.2.0
```

## 错误处理

框架通过返回nil来表示解析失败，建议在使用解析结果前进行非空判断：

```objective-c
NSDictionary *result = [JLAdvParse bluetoothAdvParse:nil AdvData:advertData];
if (!result) {
    // 解析失败处理
    NSLog(@"广播包解析失败，可能数据格式错误");
    return;
}
// 正常处理解析结果
```

模型工厂方法对传统设备类型返回 `nil`（传统设备不支持模型化），并输出错误日志。

## 性能建议

1. **主线程避免**：解析操作建议在后台线程执行，避免阻塞UI（扫描回调频率高时尤其重要）
2. **数据缓存**：对频繁解析的相同数据可考虑缓存结果
3. **错误重试**：对于解析失败的数据可尝试重新解析
4. **选择性解析**：如果只需要特定信息，可以只解析相关字段

## 常见问题

### Q: 解析返回nil怎么办？
A: 检查广播数据格式是否正确，确保包含必要的字段：
- kCBAdvDataLocalName
- kCBAdvDataManufacturerData
- 确认设备是杰理设备（广播包以D605开头）；非杰理广播会走传统设备解析

### Q: 如何判断设备类型？
A: 通过解析结果的TYPE字段判断（取值见 `JL_DeviceType`）：
```objective-c
NSInteger type = [result[@"TYPE"] integerValue];
if (type == JL_DeviceTypeTWS) {
    // TWS设备处理
} else if (type == JL_DeviceTypeChargingBin) {
    // 充电仓设备处理
} else if (type == JL_DeviceTypeAIGlasses) {
    // AI眼镜设备处理（广播格式同手表）
}
```

### Q: 如何识别支持 LeAudio 的设备？
A: 解析结果中读取 `LEAUDIO_SUPPORT`（是否支持）与 `LEAUDIO_STATUS`（是否已连接），仅 TWS 协议 V4/V6 设备携带该信息。

### Q: OTA功能如何使用？
A: 使用otaBleMacAddressFromCBAdvDataManufacturerData方法从制造商数据中提取MAC地址：
```objective-c
NSString *mac = [JLAdvParse otaBleMacAddressFromCBAdvDataManufacturerData:manufacturerData];
```

### Q: 如何获取详细的设备信息？
A: 使用设备模型类进行详细解析：
```objective-c
JLDevicesAdv *device = [JLDevicesAdv advertDataToModel:advData];
if ([device isKindOfClass:[JLTwsAdv class]]) {
    // 获取TWS设备的详细信息
}
```

## 调试和日志

框架使用 JLLogHelper 进行日志输出，可以通过以下方式查看调试信息：
```objective-c
// 在解析时会自动输出设备信息日志
// 例如："TWS耳机类型 ----> BLE:DeviceName vid:1234 pid:5678 ISBOUND:1 Scene:2 SEQ:1"
// 例如："OTA Type(2) ----> BLE:DeviceName addr:xxx uid:xxx pid:xxx"
```

## 更新日志

### v1.2.0
- 新增 AI眼镜类型支持（`JL_AdvTypeAIGlasses` / `JL_DeviceTypeAIGlasses`，复用手表广播格式）
- 新增 Dongle 类型映射（`JL_DeviceTypeDongle`，模型复用 `JLTwsAdv`）
- TWS 协议扩展至 V6：设备数量、变长电量字段、Cfg1/Cfg2 双配置字节、认证标志（`IS_NEED_AUTH`）、LeAudio 地址选择（`RCSP_USE_LEAUDIO_ADDRESS`）
- 解析结果新增 LeAudio 系列字段（`LEAUDIO_SUPPORT` / `LEAUDIO_STATUS`）、`CHARGINGBIN_SUPPORT`、`WATCH_WAY`
- 模型类新增 `advertDataHexStrToModel:` 16进制字符串直接转模型
- 模型类补充协议版本、连接方式、Hash 校验值等属性

### v1.1.1
- 基础版本发布
- 支持多种设备类型解析（TWS、充电仓、音箱、声卡、耳机、手表）
- 提供完整的OTA功能支持
- 增强的数据处理工具类
- 设备模型类支持
- 详细的日志输出

## 技术支持

如有技术问题，请联系杰理科技技术支持团队。

---
*文档最后更新日期：2026年*
*JL_AdvParse.framework © 2023 杰理科技*
