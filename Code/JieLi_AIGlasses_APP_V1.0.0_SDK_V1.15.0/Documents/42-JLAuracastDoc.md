# JLAuracastDoc — Auracast 接收与发射完整示例

> 所属层：示例与专题 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[37-TwsAndAuracast](37-TwsAndAuracast.md)

**JLAuracastManager 与 JLAuracastLancerManager** 是杰理蓝牙开发套件（JL_BLEKit）中用于管理 Auracast 功能的两个核心管理类，提供了广播扫描、当前音源管理、设备状态获取，以及发射端登录与设置的读取/下发等能力。相关能力适用于所有具备对应能力的杰理设备形态（音箱、Dongle、TWS 耳机、眼镜等），不限于眼镜。接口能力速查见 [37-TwsAndAuracast](37-TwsAndAuracast.md)。

**主要功能**

- 接收端（`JLAuracastManager`）
  - 扫描与维护广播列表
  - 添加/移除/查询当前播放源
  - 获取设备端状态
- 发射端（`JLAuracastLancerManager`）
  - 获取设备端状态
  - 发射端登录验证与修改密码
  - 读取/设置发射端配置（广播名、音频格式、加密信息、功率）
  - 设备控制（关机、重启、恢复出厂设置）

---

## 1. 前置条件（设备能力）

使用 Auracast 相关功能前，需通过 `JLDeviceConfig` 查询设备能力位，三种形态配置模型均提供同名能力位：

| 能力位 | 说明 |
|---|---|
| `isSupportAuracast` | 是否支持 Auracast |
| `isSupportReceiveAuracast` | 是否支持接收端 Auracast |
| `isSupportLancerAuracast` | 是否支持发射端 Auracast |

能力查询与回调（按设备形态选用对应接口）：

```objective-c
#import <JL_BLEKit/JL_BLEKit.h>

@interface MyClass () <JLConfigPtl>
/// 当前已连接设备的命令中心，通过 JL_EntityM.mCmdManager 获得
/// （获取方式见《02-CoreConcepts》会话模型一节）
@property (nonatomic, strong) JL_ManagerM *bleManager;
@end

@implementation MyClass

- (void)queryAuracastAbility {
    // 方式一：按形态主动查询（TWS / Dongle / 音箱 / 智能眼镜）
    [[JLDeviceConfig share] deviceTwsGetConfig:self.bleManager result:^(JL_CMDStatus status, uint8_t sn, JLDeviceConfigTws * _Nullable config) {
        BOOL support = config.isSupportAuracast;
        BOOL recv = config.isSupportReceiveAuracast;
        BOOL lancer = config.isSupportLancerAuracast;
        // 根据能力开关 UI：仅在支持的情况下展示接收端或发射端入口
    }];
}

// 方式二：配置推送回调
- (void)deviceTwsConfigWith:(JLDeviceConfigTws *)configModel {
    BOOL support = configModel.isSupportAuracast;
    BOOL recv = configModel.isSupportReceiveAuracast;
    BOOL lancer = configModel.isSupportLancerAuracast;
    // 根据能力开关 UI
}

- (void)deviceSoundBoxConfigWith:(JLDeviceConfigSoundBox *)configModel {
    // 同上，读取 isSupportAuracast / isSupportReceiveAuracast / isSupportLancerAuracast
}

- (void)deviceAuracastConfigWith:(JLDeviceConfigDongle *)configModel {
    // 同上，读取 isSupportAuracast / isSupportReceiveAuracast / isSupportLancerAuracast
}

// 方式三：多设备管理时，通过 UUID 获取已缓存的配置
- (void)useCachedAuracastConfig:(NSString *)uuidStr {
    JLDeviceConfigTws *tws = [[JLDeviceConfig share] deviceGetTwsConfigWithUUID:uuidStr];
    JLDeviceConfigDongle *dongle = [[JLDeviceConfig share] deviceGetAuracastConfigWithUUID:uuidStr];
    JLDeviceConfigSoundBox *soundBox = [[JLDeviceConfig share] deviceGetSoundBoxConfigWithUUID:uuidStr];
    // 三者按设备形态取其一，读取同名能力位
}

@end
```

---

## 2. 使用步骤

### 2.1 初始化并设置代理

```objective-c
#import <JL_BLEKit/JL_BLEKit.h>
#import <JL_BLEKit/JLAuracastManager.h>
#import <JL_BLEKit/JLAuracastLancerManager.h>

@interface MyClass () <JLAuracastManagerDelegate, JLAuracastLancerManagerDelegate>
/// 当前已连接设备的命令中心（JL_EntityM.mCmdManager）
@property (nonatomic, strong) JL_ManagerM *bleManager;
@property (nonatomic, strong) JLAuracastManager *recvMgr;
@property (nonatomic, strong) JLAuracastLancerManager *sendMgr;
@end

- (void)setup {
    self.recvMgr = [[JLAuracastManager alloc] initWithManager:self.bleManager];
    self.recvMgr.delegate = self;

    self.sendMgr = [[JLAuracastLancerManager alloc] initWithManager:self.bleManager];
    self.sendMgr.delegate = self;
}
```

### 2.2 接收端：浏览广播与选择音源

回调时序：

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `auracastScanBroadcast:`（`JLAuracastScanTypeStart`） | 开始扫描 |
| 2 | 设备 → App | `auracastManager:didUpdateSearchState:Error:` | 搜索状态变化；出错时结合 `JLAuracastScanState`（成功 / 正在搜索 / 禁止扫描 / 设备繁忙）提示 |
| 3 | 设备 → App（循环） | `auracastManager:didUpdateBroadcastList:` | 广播列表持续更新 |
| 4 | App → 设备 | `auracastScanBroadcast:`（`JLAuracastScanTypeStop`） | 选中广播后停止扫描 |
| 5 | App → 设备 | `addSourceToDev:result:` | 添加播放源；Block 回执仅代表命令交互成功，不代表设备已开始收听 |
| 6 | 设备 → App | `auracastManager:didUpdateCurrentSource:` | **判断是否成功收听的重要指标** |
| 7 | App | `getCurrentOperationSource:` / `removeDevCurrentSource:` | 查询 / 移除当前播放源（Block 同为命令回执） |

```objective-c
// 开始扫描广播（使用枚举类型）
[self.recvMgr auracastScanBroadcast:JLAuracastScanTypeStart];

// 扫描状态回调
- (void)auracastManager:(JLAuracastManager *)mgr didUpdateSearchState:(BOOL)state Error:(NSError * _Nullable)error {
    if (error) {
        // 根据错误信息提示或重试（设备繁忙、收听过程中禁止扫描等）
        return;
    }
    if (state) {
        // 正在扫描
    } else {
        // 已停止扫描
    }
}

// 广播列表回调
- (void)auracastManager:(JLAuracastManager *)mgr didUpdateBroadcastList:(NSArray<JLBroadcastDataModel *> *)list {
    // 列表持续更新，注意 UI 刷新性能与去重
    self.recvMgr.broadcastDataModels = [list mutableCopy];
}

// 用户选择一个广播后：停止扫描并添加音源
- (void)listen:(JLBroadcastDataModel *)chosen {
    [self.recvMgr auracastScanBroadcast:JLAuracastScanTypeStop];
    // 添加当前播放源（命令收发回执，不代表添加成功）
    [self.recvMgr addSourceToDev:chosen result:^(JL_CMDStatus status, NSError * _Nullable error) {
        // 仅表示命令交互成功与否，成功并不代表设备已开始收听
        // 请结合 didUpdateCurrentSource 回调判断真正的播放源状态
    }];
}

// 当前播放源更新（收听成功判断依据）
- (void)auracastManager:(JLAuracastManager *)mgr didUpdateCurrentSource:(JLBroadcastDataModel * _Nullable)source {
    // 更新 UI 展示当前播放源
}

// 主动查询当前播放源
[self.recvMgr getCurrentOperationSource:^(JLBroadcastDataModel *model) {
    // 使用 model 同步 UI
}];

// 移除当前播放源（命令收发回执）
[self.recvMgr removeDevCurrentSource:^(JL_CMDStatus status, NSError * _Nullable error) {
    // 仅表示命令交互成功与否
}];
```

> 需要时也可使用 `JLAuracastScanTypeQuery` 查询设备当前的扫描状态，并通过 `mgr.isScanning` 同步判断。

### 2.3 获取设备状态（接收端/发射端）

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `auracastGetDevState` | 拉取设备常用状态 |
| 2 | 设备 → App | `auracastManager:didUpdateDeviceState:` / `lancerManager:didUpdateDeviceState:` | 状态更新，读取 `state.loginState` 刷新 UI |

```objective-c
// 拉取设备常用状态（接收端/发射端）
[self.recvMgr auracastGetDevState];
[self.sendMgr auracastGetDevState];

// 状态更新回调(接收端)
- (void)auracastManager:(JLAuracastManager *)mgr didUpdateDeviceState:(JLAuracastDevStateModel *)state {
    // 使用 state.loginState 刷新 UI
}

/// 设备状态更新(发射端)
- (void)lancerManager:(JLAuracastLancerManager *)mgr didUpdateDeviceState:(JLAuracastDevStateModel *)state {
    // 使用 state.loginState 刷新 UI
}
```

### 2.4 发射端：登录与设置

回调时序：

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `loginVerify:Result:` | 登录验证；结果枚举 `JLAuracastLancerLoginVerifyType`（成功 / 失败 / 已登录） |
| 2 | App → 设备 | `changePassword:newPassword:Result:` | 修改密码（可选）；结果枚举 `JLAuracastLancerChangePwdResult` |
| 3 | App → 设备 | `getBroadcastLancerSetting` | 读取全部发射设置；应答走 `lancerManager:didUpdateSetting:` |
| 4 | App | 修改 `settingMode` 或单独调用 `setBroadcastName:` / `setAudioFormatIndex:` / `setEncryptEnabled:code:` / `setPowerLevel:` | 逐项设置 |
| 5 | App → 设备 | `setBroadcastLancerSetting:` | 一次性下发全部设置 |
| 6 | App → 设备 | `shoudown` / `restart` / `reset` | 关机 / 重启 / 恢复出厂设置（按需） |

```objective-c
// 登录验证
[self.sendMgr loginVerify:@"123456" Result:^(JLAuracastLancerLoginVerifyType status) {
    // 根据 status 展示结果
}];

// 修改密码
[self.sendMgr changePassword:@"old" newPassword:@"newpwd" Result:^(JLAuracastLancerChangePwdResult status) {
    // 展示修改结果
}];

// 读取全部设置；如只需单项，可调用 getBroadcastLancerSetting: 并按设置项类别传参（类别取值见头文件注释）
[self.sendMgr getBroadcastLancerSetting];

// 设置项读取应答回调
- (void)lancerManager:(JLAuracastLancerManager *)mgr didUpdateSetting:(JLAuracastLancerSettingMode *)mode {
    // 使用 mode.broadcastName、mode.audioFormatIndex、mode.encryptEnabled、mode.powerLevel
}

// 单独下发设置
[self.sendMgr setBroadcastName:@"DemoBroadcast"];
[self.sendMgr setAudioFormatIndex:JLBroadcastSetAudioFormat48_1];
NSData *code = ...; // 16 字节密钥
[self.sendMgr setEncryptEnabled:YES code:code];
[self.sendMgr setPowerLevel:5];

// 一次性下发全部设置：基于管理器维护的 settingMode
JLAuracastLancerSettingMode *mode = [JLAuracastLancerSettingMode new];
mode.broadcastName = @"DemoBroadcast";
mode.audioFormatIndex = JLBroadcastSetAudioFormat48_1;
mode.encryptEnabled = YES;
mode.broadcastCode = code; // 16 字节
mode.powerLevel = 5;
[self.sendMgr setBroadcastLancerSetting:mode];
// 或直接下发管理器内部维护的设置模型
// [self.sendMgr setBroadcastLancerSetting:self.sendMgr.settingMode];
```

### 2.5 设备控制（发射端）

```objective-c
// 根据场景进行设备控制
[self.sendMgr shoudown];
[self.sendMgr restart];
[self.sendMgr reset];
```

---

## 3. 完整示例代码

```objective-c
#import <JL_BLEKit/JL_BLEKit.h>
#import <JL_BLEKit/JLAuracastManager.h>
#import <JL_BLEKit/JLAuracastLancerManager.h>

@interface ViewController () <JLAuracastManagerDelegate, JLAuracastLancerManagerDelegate>
/// 当前已连接设备的命令中心（JL_EntityM.mCmdManager），由连接流程获取
@property (nonatomic, strong) JL_ManagerM *bleManager;
@property (nonatomic, strong) JLAuracastManager *recvMgr;
@property (nonatomic, strong) JLAuracastLancerManager *sendMgr;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.recvMgr = [[JLAuracastManager alloc] initWithManager:self.bleManager];
    self.recvMgr.delegate = self;
    self.sendMgr = [[JLAuracastLancerManager alloc] initWithManager:self.bleManager];
    self.sendMgr.delegate = self;
    [self.recvMgr auracastScanBroadcast:JLAuracastScanTypeStart];
}

- (void)dealloc {
    // 页面销毁时释放内部监听
    [self.recvMgr onDestory];
    [self.sendMgr onDestory];
}

#pragma mark - JLAuracastManagerDelegate

- (void)auracastManager:(JLAuracastManager *)mgr didUpdateSearchState:(BOOL)state Error:(NSError * _Nullable)error {
    if (error) {
        // 设备繁忙 / 收听中禁止扫描等，提示或重试
        return;
    }
    // state：YES 正在扫描 / NO 已停止
}

- (void)auracastManager:(JLAuracastManager *)mgr didUpdateBroadcastList:(NSArray<JLBroadcastDataModel *> *)list {
    // 列表更新（示例：自动选择第一个）
    JLBroadcastDataModel *chosen = list.firstObject;
    if (!chosen) { return; }
    [self.recvMgr auracastScanBroadcast:JLAuracastScanTypeStop];
    // 添加当前播放源（命令收发回执，不代表添加成功）
    [self.recvMgr addSourceToDev:chosen result:^(JL_CMDStatus status, NSError * _Nullable error) {
        // 仅表示命令交互成功与否，成功并不代表设备已开始收听
        // 请结合 didUpdateCurrentSource 回调判断真正的播放源状态
    }];
}

- (void)auracastManager:(JLAuracastManager *)mgr didUpdateDeviceState:(JLAuracastDevStateModel *)state {
    // 使用 state.loginState 更新 UI
}

- (void)auracastManager:(JLAuracastManager *)mgr didUpdateCurrentSource:(JLBroadcastDataModel * _Nullable)source {
    // 收听成功的判断依据，展示当前播放源
}

#pragma mark - JLAuracastLancerManagerDelegate

- (void)lancerManager:(JLAuracastLancerManager *)mgr didUpdateSetting:(JLAuracastLancerSettingMode *)mode {
    // 更新设置界面：broadcastName / audioFormatIndex / encryptEnabled / powerLevel
}

- (void)lancerManager:(JLAuracastLancerManager *)mgr didUpdateDeviceState:(JLAuracastDevStateModel *)state {
    // 使用 state.loginState 更新 UI
}

@end
```

---

## 4. 注意事项

- 使用前确保已正确初始化 `JL_ManagerM` 并建立蓝牙连接；先查询 `JLDeviceConfig` 能力位再展示功能入口。
- 加密广播添加音源需提供正确的密钥（长度 16 字节）。
- `addSourceToDev:result:` 与 `removeDevCurrentSource:` 的回调仅表示命令交互是否成功，设备是否真正开始收听以 `didUpdateCurrentSource` 回调为准。
- 使用枚举 `JLAuracastScanTypeStart` / `JLAuracastScanTypeStop` / `JLAuracastScanTypeQuery` 控制扫描流程；结合 `didUpdateSearchState:Error:` 处理设备忙与禁止扫描等场景。
- 某些设置项可能需要设备重启后生效，可在设置成功后提示是否重启（`restart`）。
- 广播列表可能频繁更新，注意 UI 刷新性能与去重策略。
- 建议在主线程派发 UI 更新回调。
- 在页面销毁或不再使用管理器时调用 `onDestory` 以释放资源并移除内部监听。

---

## 5. 参数说明

### 5.1 广播数据模型（JLBroadcastDataModel）

| 属性 | 类型 | 说明 |
|---|---|---|
| `broadcastName` | `NSString` | 广播名称 |
| `broadcastID` | `NSData` | 广播 ID |
| `features` | `uint8_t` | 广播特性位 |
| `encrypted` | `BOOL` | 是否加密 |
| `advertiserAddress` | `NSData` | 广播地址原始数据 |
| `advertiserAddressString` | `NSString` | 广播地址字符串 |
| `broadcastKey` | `NSData` | 广播密钥（16 字节） |
| `syncState` | `JLBroadcastSyncState` | 同步状态（`Idle` / `Syncing` / `Success`） |
| `errorCode` | `JLBroadcastErrorCode` | 错误码（名称 / 地址 / ID / 密钥 / 同步失败 / 超时 / 丢失等） |
| `ltvData` | `NSData` | LTV 编码数据（`toLTVData` 可将模型按 LTV 规则编码） |

### 5.2 设备状态模型（JLAuracastDevStateModel）

| 属性 | 类型 | 说明 |
|---|---|---|
| `loginState` | `JLAuracastLoginState` | 登录状态（`JLAuracastLoginStateLogin` 已登录 / `JLAuracastLoginStateLogout` 已登出） |

说明：当前设备状态模型仅包含登录状态；其他状态字段请以设备端实际支持的模型为准。

### 5.3 发射端设置模型（JLAuracastLancerSettingMode）

| 属性 | 类型 | 说明 |
|---|---|---|
| `broadcastName` | `NSString` | 广播名称 |
| `audioFormatIndex` | `JLBroadcastSetAudioFormat` | 音频格式 |
| `encryptEnabled` | `BOOL` | 是否开启加密 |
| `broadcastCode` | `NSData`（可空） | 广播密钥（16 字节） |
| `powerLevel` | `uint8_t` | 发射功率（1~10 档） |

### 5.4 接收端管理器方法（JLAuracastManager）

| 方法 | 说明 |
|---|---|
| `auracastScanBroadcast:` | 扫描控制（`JLAuracastScanTypeStart` 开始 / `JLAuracastScanTypeStop` 停止 / `JLAuracastScanTypeQuery` 查询） |
| `auracastGetDevState` | 拉取常用设备状态 |
| `addSourceToDev:result:` | 添加当前播放源（回调为命令收发回执，成功不代表添加成功；以 `didUpdateCurrentSource` 为准） |
| `removeDevCurrentSource:` | 移除当前播放源（回调为命令收发回执） |
| `getCurrentOperationSource:` | 查询当前播放源 |
| `onDestory` | 销毁并释放内部监听 |

### 5.5 发射端管理器方法（JLAuracastLancerManager）

| 方法 | 说明 |
|---|---|
| `auracastGetDevState` | 拉取常用设备状态（发射端） |
| `loginVerify:Result:` | 登录验证 |
| `changePassword:newPassword:Result:` | 修改密码 |
| `getBroadcastLancerSetting` | 读取全部发射设置 |
| `getBroadcastLancerSetting:` | 按设置项类别读取单项设置 |
| `setBroadcastName:` | 单独下发广播名称 |
| `setAudioFormatIndex:` | 单独下发音频格式序号 |
| `setEncryptEnabled:code:` | 单独下发加密设置与密钥 |
| `setPowerLevel:` | 单独下发发射功率 |
| `setBroadcastLancerSetting:` | 一次性下发全部设置 |
| `shoudown` / `restart` / `reset` | 关机 / 重启 / 恢复出厂设置 |
| `onDestory` | 销毁并释放内部监听 |

### 5.6 设备能力配置（JLDeviceConfig 及各形态配置模型）

| 接口/属性 | 说明 |
|---|---|
| `JLDeviceConfigTws.isSupportAuracast` | 是否支持 Auracast |
| `isSupportReceiveAuracast` | 是否支持接收端 Auracast |
| `isSupportLancerAuracast` | 是否支持发射端 Auracast |
| `JLDeviceConfigTws` / `JLDeviceConfigDongle` / `JLDeviceConfigSoundBox` | 同名能力位按设备形态各自提供 |
| `deviceTwsGetConfig:result:` / `deviceDongleGetConfig:result:` / `deviceSoundBoxGetConfig:result:` / `deviceAIGlassesGetConfig:result:` | 按形态主动查询配置 |
| `deviceAuracastConfigWith:` / `deviceTwsConfigWith:` / `deviceSoundBoxConfigWith:` | 配置推送回调（`JLConfigPtl`） |
| `deviceGetAuracastConfigWithUUID:` / `deviceGetTwsConfigWithUUID:` / `deviceGetSoundBoxConfigWithUUID:` | 通过 UUID 获取缓存配置 |

> 以上接口和字段均来自公开的头文件，示例代码仅用于展示调用流程，实际项目需根据设备能力与业务逻辑进行适配。
