# JLTwsHealthManager 集成与开发指南

> 所属层：示例与专题 ｜ 前置阅读：[02-CoreConcepts](02-CoreConcepts.md) ｜ 相关文档：[37-TwsAndAuracast](37-TwsAndAuracast.md)

本文面向 TWS 耳机健康数据能力（心率、血氧、步数、全天心率同步）的完整接入示例与回调时序说明。接口能力速查见 [37-TwsAndAuracast](37-TwsAndAuracast.md)，接口与类型严格以头文件为准：

- `JLTwsHealthManager.h`
- `JLTwsHealthConfig.h`
- `JLTwsHealthHeartRateModel.h`

---

## 目录

1. SDK 接入流程
2. 初始化流程
3. 具体业务流程与回调时序
4. 注意事项与错误处理

---

## 1. SDK 接入流程

- 集成方式：
  - 将 `JL_BLEKit.xcframework` 加入到 Xcode 工程（模块或依赖工程），公共头示例：`#import <JL_BLEKit/JLTwsHealthManager.h>`。
  - 新增并接入 `JLLogHelper.xcframework`。
- Build Settings：
  - 在 `Other Linker Flags` 添加：`-ObjC`。
- Build Phases → Frameworks：
  - 将 `JL_BLEKit.xcframework` 与 `JLLogHelper.xcframework` 设为 `Embed & Sign`。
- 依赖项：
  - 链接 `CoreBluetooth.framework`。
- Info.plist：
  - 添加 `NSBluetoothPeripheralUsageDescription`。
  - 如需前后台维持连接：启用 `UIBackgroundModes` → `bluetooth-central`。

---

## 2. 初始化流程

### 步骤说明

- 创建并持有 `JL_ManagerM`（蓝牙主管理器），此部分内容参考连接设备并初始化的相关文档，这里不做赘述。
- 使用 `JLTwsHealthManager` 初始化，并设置代理（无参 `init` 不可用）：
  - `-(instancetype) init:(JL_ManagerM *)manager delegate:(id<JLTwsHealthManagerDelegate>)delegate;`
- 读取设备健康能力：
  - `-(void)cmdGetHealthConfigWithResult:(JLTwsHealthModeBlock)block;`
- 查询传感器状态：
  - `-(void)cmdCheckSensorStatus:(JLTwsHealthSensorStatusBlock __nullable)block;`
- 代理协议中 `twsHealthConfigModel:` 与 `twsHealthSensorStatus:bloodOxygenStatus:stepStatus:inEarSensorStatus:` 为必需方法，实现类必须提供。

### Objective-C 示例

```objc
/// 健康业务模块入口，负责初始化与能力探测
@interface MyHealthFeature : NSObject <JLTwsHealthManagerDelegate>
/// 蓝牙主管理器, 实际开发中，这里需要开发者自行实现设备连接后获取到
@property (nonatomic, strong) JL_ManagerM *manager;
@property (nonatomic, strong) JLTwsHealthManager *healthMgr;// 健康业务模块
@end

@implementation MyHealthFeature

- (void)setup {
    // 使用 JLTaskChain 进行链式初始化与能力探测
    JLTaskChain *chain = [JLTaskChain new];
    __weak typeof(self) weakSelf = self;

    // 任务1：创建管理器与健康模块
    [chain addTask:^(id input, void (^completion)(id output, NSError *error)) {
        __strong typeof(weakSelf) self = weakSelf;
        self.manager = [JL_ManagerM new];// 实际开发中，这里需要开发者自行实现设备连接后获取到
        self.healthMgr = [[JLTwsHealthManager alloc] init:self.manager delegate:self];
        completion(nil, nil);
    }];

    // 任务2：读取设备健康能力
    [chain addTask:^(id input, void (^completion)(id output, NSError *error)) {
        __strong typeof(weakSelf) self = weakSelf;
        [self.healthMgr cmdGetHealthConfigWithResult:^(JLTwsHealthConfig * _Nullable mode, NSError * _Nullable error) {
            if (error) { completion(nil, error); return; }
            NSLog(@"健康能力：%@", mode);
            completion(mode, nil);
        }];
    }];

    // 任务3：依据能力检查传感器状态并更新 UI
    [chain addTask:^(id input, void (^completion)(id output, NSError *error)) {
        __strong typeof(weakSelf) self = weakSelf;
        JLTwsHealthConfig *mode = (JLTwsHealthConfig *)input;
        if (mode && mode.isSupportAllDayHeartRate) {
            // 支持全天心率同步
        }
        [self.healthMgr cmdCheckSensorStatus:^(BOOL heart, BOOL oxygen, BOOL step, BOOL inEar, NSError * _Nullable error) {
            if (error) { completion(nil, error); return; }
            // 根据状态更新 UI
            completion(@{ @"heart": @(heart), @"oxygen": @(oxygen), @"step": @(step), @"inEar": @(inEar) }, nil);
        }];
    }];

    // 启动任务链
    [chain runWithInitialInput:nil completion:^(id result, NSError *error) {
        if (error) {
            /* 错误提示 */
            return;
        }
        // 链式初始化完成
        NSLog(@"健康业务模块初始化完成");
        NSDictionary *sensorStatus = (NSDictionary *)result;
        NSLog(@"传感器状态：%@", sensorStatus);
    }];
}

#pragma mark - Delegate 示例

// 必需方法：能力配置上报
- (void)twsHealthConfigModel:(JLTwsHealthConfig *)model {
    // 依据 model.isSupportOnceHeartRate / isSupportAllDayHeartRate /
    // isSupportOnceBloodOxygen / isSupportAllDayStep 开关功能入口
}

// 必需方法：传感器状态上报（含入耳）
- (void)twsHealthSensorStatus:(BOOL)heartRateStatus bloodOxygenStatus:(BOOL)bloodOxygenStatus stepStatus:(BOOL)stepStatus inEarSensorStatus:(BOOL)inEarSensorStatus {
    NSLog(@"传感器状态 心率=%d 血氧=%d 步数=%d 入耳=%d", heartRateStatus, bloodOxygenStatus, stepStatus, inEarSensorStatus);
}

// 可选方法：全天心率分片
- (void)twsHealthDailyHeartRate:(JLTwsHealthHeartRateModel *)dailyHeartRate {
    // 处理全天心率分片 dailyHeartRate.heartRateList（NSData 列表）
}
- (void)twsHealthStartDailyHeartSync { /* 开始同步 */ }
- (void)twsHealthEndDailyHeartSync { /* 结束同步 */ }
@end
```

### Swift 示例

```swift
/// 健康业务模块入口（Swift），采用 JLTaskChain 链式初始化与能力探测
final class MyHealthFeatureSwift: NSObject, JLTwsHealthManagerDelegate {
    /// 蓝牙主管理器, 实际开发中，这里需要开发者自行实现设备连接后获取到
    private var manager: JL_ManagerM!
    private var healthMgr: JLTwsHealthManager!

    /// 使用 JLTaskChain 进行链式初始化与能力探测
    func setup() {
        let chain = JLTaskChain()

        // 任务1：创建管理器与健康模块
        chain.addTask { [weak self] _, completion in
            guard let self = self else { completion(nil, nil); return }
            self.manager = JL_ManagerM() // 实际开发中，这里需要开发者自行实现设备连接后获取到
            self.healthMgr = JLTwsHealthManager(self.manager, delegate: self)
            completion(nil, nil)
        }

        // 任务2：读取设备健康能力
        chain.addTask { [weak self] _, completion in
            guard let self = self else { completion(nil, nil); return }
            self.healthMgr.cmdGetHealthConfig { mode, error in
                if let error = error { completion(nil, error); return }
                if let mode = mode {
                    NSLog("健康能力：%@", mode.description)
                }
                completion(mode, nil)
            }
        }

        // 任务3：依据能力检查传感器状态并更新 UI
        chain.addTask { [weak self] input, completion in
            guard let self = self else { completion(nil, nil); return }
            let mode = input as? JLTwsHealthConfig
            if mode?.isSupportAllDayHeartRate == true {
                // 支持全天心率同步
            }
            self.healthMgr.cmdCheckSensorStatus { heart, oxygen, step, inEar, error in
                if let error = error { completion(nil, error); return }
                let status: [String: Bool] = [
                    "heart": heart,
                    "oxygen": oxygen,
                    "step": step,
                    "inEar": inEar
                ]
                completion(status, nil)
            }
        }

        // 启动任务链
        chain.runWithInitialInput(nil) { result, error in
            if let error = error {
                // 错误提示
                NSLog("健康业务模块初始化失败：%@", error.localizedDescription)
                return
            }
            NSLog("健康业务模块初始化完成")
            if let sensorStatus = result as? [String: Bool] {
                NSLog("传感器状态：%@", sensorStatus)
            }
        }
    }

    // MARK: - JLTwsHealthManagerDelegate

    // 必需方法：能力配置上报
    func twsHealthConfigModel(_ model: JLTwsHealthConfig) {
        // 依据 model.isSupportOnceHeartRate / isSupportAllDayHeartRate /
        // isSupportOnceBloodOxygen / isSupportAllDayStep 开关功能入口
    }

    // 必需方法：传感器状态上报（含入耳）
    func twsHealthSensorStatus(_ heartRateStatus: Bool, bloodOxygenStatus: Bool, stepStatus: Bool, inEarSensorStatus: Bool) {
        NSLog("传感器状态 心率=%d 血氧=%d 步数=%d 入耳=%d", heartRateStatus, bloodOxygenStatus, stepStatus, inEarSensorStatus)
    }

    // 可选方法：全天心率分片
    func twsHealthDailyHeartRate(_ dailyHeartRate: JLTwsHealthHeartRateModel) { /* 分片处理 */ }
    func twsHealthStartDailyHeartSync() { /* 开始同步 */ }
    func twsHealthEndDailyHeartSync() { /* 结束同步 */ }
}
```

---

## 3. 业务流程与回调时序

时序均以「步骤表」描述：Block 回执仅代表指令受理结果，业务状态以设备主动推送的代理回调为准。

### 3.1 实时心率检测

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeStartHeartRate`） | Block 回执表示开启指令受理结果 |
| 2 | 设备 → App | `twsHealthStartHeartRate` | 设备通知监测开始 |
| 3 | 设备 → App（循环） | `twsHealthHeartRate:` | 主动推送实时心率数据 |
| 4 | 设备 → App（状态变化时） | `twsHealthSensorStatus:bloodOxygenStatus:stepStatus:inEarSensorStatus:` | 传感器状态（含入耳）变化 |
| 5 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeCancelHeartRate`） | Block 回执表示停止指令受理结果；设备侧对应 `twsHealthCancelHeartRate` |

#### Objective-C 实现示例

```objc
/// 实时心率业务流程示例（OC）：开启→接收→停止
@interface HeartRateFlowExample : NSObject <JLTwsHealthManagerDelegate>
@property (nonatomic, strong) JLTwsHealthManager *healthMgr;
@end

@implementation HeartRateFlowExample

- (void)startHeartRate {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeStartHeartRate result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"开启心率监测失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"心率监测已开启（应答成功）");
    }];
}

- (void)stopHeartRate {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeCancelHeartRate result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"取消心率监测失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"心率监测已取消（应答成功）");
    }];
}

// 设备主动事件：开始/取消心率监测
- (void)twsHealthStartHeartRate { NSLog(@"设备通知：心率监测开始"); }
- (void)twsHealthCancelHeartRate { NSLog(@"设备通知：心率监测取消"); }

// 实时心率数据推送
- (void)twsHealthHeartRate:(JLTwsHeartRateModel *)heartRate {
    NSLog(@"实时心率：avg=%ld rest=%ld max=%ld", (long)heartRate.avgHeartRate, (long)heartRate.restHeartRate, (long)heartRate.maxHeartRate);
}

@end
```

#### Swift 实现示例

```swift
/// 实时心率业务流程示例（Swift）：开启→接收→停止
final class HeartRateFlowExampleSwift: NSObject, JLTwsHealthManagerDelegate {
    private var healthMgr: JLTwsHealthManager!

    func startHeartRate() {
        healthMgr.twsHealthOpAction(with: .startHeartRate) { error in
            if let error = error {
                NSLog("开启心率监测失败：%@", error.localizedDescription)
                return
            }
            NSLog("心率监测已开启（应答成功）")
        }
    }

    func stopHeartRate() {
        healthMgr.twsHealthOpAction(with: .cancelHeartRate) { error in
            if let error = error {
                NSLog("取消心率监测失败：%@", error.localizedDescription)
                return
            }
            NSLog("心率监测已取消（应答成功）")
        }
    }

    // 设备主动事件：开始/取消心率监测
    func twsHealthStartHeartRate() { NSLog("设备通知：心率监测开始") }
    func twsHealthCancelHeartRate() { NSLog("设备通知：心率监测取消") }

    // 实时心率数据推送
    func twsHealthHeartRate(_ heartRate: JLTwsHeartRateModel) {
        NSLog("实时心率：avg=%ld rest=%ld max=%ld", heartRate.avgHeartRate, heartRate.restHeartRate, heartRate.maxHeartRate)
    }

    // 传感器状态（含入耳）变化推送
    func twsHealthSensorStatus(_ heartRateStatus: Bool, bloodOxygenStatus: Bool, stepStatus: Bool, inEarSensorStatus: Bool) {
        NSLog("传感器状态 心率=%d 血氧=%d 步数=%d 入耳=%d", heartRateStatus, bloodOxygenStatus, stepStatus, inEarSensorStatus)
    }

    // 必需方法：能力配置上报（见初始化示例）
    func twsHealthConfigModel(_ model: JLTwsHealthConfig) { }
}
```

### 3.2 实时血氧检测

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeStartBloodOxygen`） | Block 回执表示开启指令受理结果 |
| 2 | 设备 → App | `twsHealthStartBloodOxygen` | 设备通知监测开始 |
| 3 | 设备 → App（循环） | `twsHealthBloodOxygen:` | 主动推送实时血氧数据 |
| 4 | 设备 → App（状态变化时） | `twsHealthSensorStatus:bloodOxygenStatus:stepStatus:inEarSensorStatus:` | 传感器状态（含入耳）变化 |
| 5 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeCancelBloodOxygen`） | Block 回执表示停止指令受理结果；设备侧对应 `twsHealthCancelBloodOxygen` |

#### Objective-C 实现示例

```objc
/// 实时血氧业务流程示例（OC）：开启→接收→停止
@interface SpO2FlowExample : NSObject <JLTwsHealthManagerDelegate>
@property (nonatomic, strong) JLTwsHealthManager *healthMgr;
@end

@implementation SpO2FlowExample

- (void)startSpO2 {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeStartBloodOxygen result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"开启血氧监测失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"血氧监测已开启（应答成功）");
    }];
}

- (void)stopSpO2 {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeCancelBloodOxygen result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"取消血氧监测失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"血氧监测已取消（应答成功）");
    }];
}

// 设备主动事件：开始/取消血氧监测
- (void)twsHealthStartBloodOxygen { NSLog(@"设备通知：血氧监测开始"); }
- (void)twsHealthCancelBloodOxygen { NSLog(@"设备通知：血氧监测取消"); }

// 实时血氧数据推送
- (void)twsHealthBloodOxygen:(JLTwsSpO2Model *)spO2 {
    NSLog(@"实时血氧：avg=%ld max=%ld min=%ld", (long)spO2.avgSpO2, (long)spO2.maxSpO2, (long)spO2.minSpO2);
}

@end
```

#### Swift 实现示例

```swift
/// 实时血氧业务流程示例（Swift）：开启→接收→停止
final class SpO2FlowExampleSwift: NSObject, JLTwsHealthManagerDelegate {
    private var healthMgr: JLTwsHealthManager!

    func startSpO2() {
        healthMgr.twsHealthOpAction(with: .startBloodOxygen) { error in
            if let error = error {
                NSLog("开启血氧监测失败：%@", error.localizedDescription)
                return
            }
            NSLog("血氧监测已开启（应答成功）")
        }
    }

    func stopSpO2() {
        healthMgr.twsHealthOpAction(with: .cancelBloodOxygen) { error in
            if let error = error {
                NSLog("取消血氧监测失败：%@", error.localizedDescription)
                return
            }
            NSLog("血氧监测已取消（应答成功）")
        }
    }

    // 设备主动事件：开始/取消血氧监测
    func twsHealthStartBloodOxygen() { NSLog("设备通知：血氧监测开始") }
    func twsHealthCancelBloodOxygen() { NSLog("设备通知：血氧监测取消") }

    // 实时血氧数据推送
    func twsHealthBloodOxygen(_ spO2: JLTwsSpO2Model) {
        NSLog("实时血氧：avg=%ld max=%ld min=%ld", spO2.avgSpO2, spO2.maxSpO2, spO2.minSpO2)
    }

    // 传感器状态（含入耳）变化推送
    func twsHealthSensorStatus(_ heartRateStatus: Bool, bloodOxygenStatus: Bool, stepStatus: Bool, inEarSensorStatus: Bool) {
        NSLog("传感器状态 心率=%d 血氧=%d 步数=%d 入耳=%d", heartRateStatus, bloodOxygenStatus, stepStatus, inEarSensorStatus)
    }

    // 必需方法：能力配置上报（见初始化示例）
    func twsHealthConfigModel(_ model: JLTwsHealthConfig) { }
}
```

### 3.3 步数监测

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeStartStep`） | Block 回执表示开启指令受理结果 |
| 2 | 设备 → App | `twsHealthStartStep` | 设备通知监测开始 |
| 3 | App | `loopQueryRealStep:` 启动轮询（间隔不超过 5 分钟），可先用 `queryRealStep` 立即查询一次 | 定时获取实时步数 |
| 4 | 设备 → App（每次查询） | `twsHealthStep:` | 返回计步数据 |
| 5 | 设备 → App（状态变化时） | `twsHealthSensorStatus:bloodOxygenStatus:stepStatus:inEarSensorStatus:` | 传感器状态（含入耳）变化 |
| 6 | App | `cancelLoopQueryRealStep` 先停止轮询 | 避免重复查询 |
| 7 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeCancelStep`） | Block 回执表示取消指令受理结果；设备侧对应 `twsHealthCancelStep` |

#### Objective-C 实现示例

```objc
/// 步数监测业务流程示例（OC）：开启→轮询→接收→取消
@interface StepFlowExample : NSObject <JLTwsHealthManagerDelegate>
@property (nonatomic, strong) JLTwsHealthManager *healthMgr;
@end

@implementation StepFlowExample

- (void)startStep {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeStartStep result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"开启步数监测失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"步数监测已开启（应答成功）");
        // 启动轮询（≤5min 内），示例：每 4 分钟查询一次
        [self.healthMgr loopQueryRealStep:4 * 60];
        // 立即查询一次，获取当前步数
        [self.healthMgr queryRealStep];
    }];
}

- (void)stopStep {
    // 先停止轮询，再取消步数监测
    [self.healthMgr cancelLoopQueryRealStep];
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeCancelStep result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"取消步数监测失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"步数监测已取消（应答成功）");
    }];
}

// 设备主动事件：开始/取消步数监测
- (void)twsHealthStartStep { NSLog(@"设备通知：步数监测开始"); }
- (void)twsHealthCancelStep { NSLog(@"设备通知：步数监测取消"); }

// 实时步数数据推送（queryRealStep 的应答）
- (void)twsHealthStep:(JLTwsStepModel *)step {
    NSLog(@"实时步数：step=%ld 距离=%.2fkm 热量=%ldkcal",
          (long)step.realTimeStep, step.distance / 100.0, (long)step.calorie);
}

@end
```

#### Swift 实现示例

```swift
/// 步数监测业务流程示例（Swift）：开启→轮询→接收→取消
final class StepFlowExampleSwift: NSObject, JLTwsHealthManagerDelegate {
    private var healthMgr: JLTwsHealthManager!

    func startStep() {
        healthMgr.twsHealthOpAction(with: .startStep) { error in
            if let error = error {
                NSLog("开启步数监测失败：%@", error.localizedDescription)
                return
            }
            NSLog("步数监测已开启（应答成功）")
            // 启动轮询（≤5min 内），示例：每 4 分钟查询一次
            self.healthMgr.loopQueryRealStep(4 * 60)
            // 立即查询一次，获取当前步数
            self.healthMgr.queryRealStep()
        }
    }

    func stopStep() {
        // 先停止轮询，再取消步数监测
        healthMgr.cancelLoopQueryRealStep()
        healthMgr.twsHealthOpAction(with: .cancelStep) { error in
            if let error = error {
                NSLog("取消步数监测失败：%@", error.localizedDescription)
                return
            }
            NSLog("步数监测已取消（应答成功）")
        }
    }

    // 设备主动事件：开始/取消步数监测
    func twsHealthStartStep() { NSLog("设备通知：步数监测开始") }
    func twsHealthCancelStep() { NSLog("设备通知：步数监测取消") }

    // 实时步数数据推送（queryRealStep 的应答）
    func twsHealthStep(_ step: JLTwsStepModel) {
        let km = Double(step.distance) / 100.0
        NSLog("实时步数：step=%ld 距离=%.2fkm 热量=%ldkcal", step.realTimeStep, km, step.calorie)
    }

    // 传感器状态（含入耳）变化推送
    func twsHealthSensorStatus(_ heartRateStatus: Bool, bloodOxygenStatus: Bool, stepStatus: Bool, inEarSensorStatus: Bool) {
        NSLog("传感器状态 心率=%d 血氧=%d 步数=%d 入耳=%d", heartRateStatus, bloodOxygenStatus, stepStatus, inEarSensorStatus)
    }

    // 必需方法：能力配置上报（见初始化示例）
    func twsHealthConfigModel(_ model: JLTwsHealthConfig) { }
}
```

### 3.4 全天心率同步

| 顺序 | 发起方 | 动作 | 说明 |
|---|---|---|---|
| 1 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeStartDailyHeartSync`） | Block 回执表示开启同步指令受理结果 |
| 2 | 设备 → App | `twsHealthStartDailyHeartSync` | 设备通知开始同步 |
| 3 | 设备 → App（循环分片） | `twsHealthDailyHeartRate:` | 推送全天心率小文件分片（`heartRateList`） |
| 4 | App 本地 | 解析分片并持久化 | 分片需按小文件格式解析（见下方说明） |
| 5 | App → 设备 | `twsHealthOpActionWithType:result:`（`JLTwsHealthOpTypeEndDailyHeartSync`） | Block 回执表示结束同步指令受理结果，设备侧结束并清理数据 |
| 6 | 设备 → App | `twsHealthEndDailyHeartSync` | 设备通知结束同步 |

#### 分片数据说明

- `twsHealthDailyHeartRate:` 回调携带 `JLTwsHealthHeartRateModel`，其 `heartRateList` 为全天心率的小文件分片数组（`NSArray<NSData *>`）。
- 每个分片为一段完整的小文件数据，业务侧需按小文件格式解析后再展示或持久化。小文件格式细节与解析工具不在本篇展开，请参考库内小文件管理能力（`JL_SmallFileManager`）与配套协议文档。
- 建议在接收回调中仅做接收与转发，将解析放入后台队列，解析完成后回到主线程更新 UI。

#### Objective-C 实现示例

```objc
/// 全天心率同步业务流程示例（OC）：开始同步→接收分片→结束同步
@interface DailyHeartFlowExample : NSObject <JLTwsHealthManagerDelegate>
@property (nonatomic, strong) JLTwsHealthManager *healthMgr;
@end

@implementation DailyHeartFlowExample

- (void)startDailyHeartSync {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeStartDailyHeartSync result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"开启全天心率同步失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"全天心率同步已开启（应答成功）");
    }];
}

- (void)endDailyHeartSync {
    [self.healthMgr twsHealthOpActionWithType:JLTwsHealthOpTypeEndDailyHeartSync result:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"结束全天心率同步失败：%@", error.localizedDescription);
            return;
        }
        NSLog(@"全天心率同步已结束（应答成功）");
    }];
}

// 设备主动事件：开始/结束同步
- (void)twsHealthStartDailyHeartSync { NSLog(@"设备通知：开始全天心率同步"); }
- (void)twsHealthEndDailyHeartSync { NSLog(@"设备通知：结束全天心率同步"); }

// 分片推送：全天心率小文件
- (void)twsHealthDailyHeartRate:(JLTwsHealthHeartRateModel *)dailyHeartRate {
    NSArray<NSData *> *pieces = dailyHeartRate.heartRateList;
    if (pieces.count == 0) { return; }
    // 接收后转发到解析队列（小文件格式解析，参见库内小文件管理能力与配套协议文档）
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        for (NSData *piece in pieces) {
            // 将 piece 交给小文件解析器解析出各时间片心率序列，随后持久化
            NSLog(@"接收到全天心率分片：%lu Bytes", (unsigned long)piece.length);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            // 解析完成，回到主线程更新 UI
        });
    });
}

@end
```

#### Swift 实现示例

```swift
/// 全天心率同步业务流程示例（Swift）：开始同步→接收分片→结束同步
final class DailyHeartFlowExampleSwift: NSObject, JLTwsHealthManagerDelegate {
    private var healthMgr: JLTwsHealthManager!

    func startDailyHeartSync() {
        healthMgr.twsHealthOpAction(with: .startDailyHeartSync) { error in
            if let error = error {
                NSLog("开启全天心率同步失败：%@", error.localizedDescription)
                return
            }
            NSLog("全天心率同步已开启（应答成功）")
        }
    }

    func endDailyHeartSync() {
        healthMgr.twsHealthOpAction(with: .endDailyHeartSync) { error in
            if let error = error {
                NSLog("结束全天心率同步失败：%@", error.localizedDescription)
                return
            }
            NSLog("全天心率同步已结束（应答成功）")
        }
    }

    func twsHealthStartDailyHeartSync() { NSLog("设备通知：开始全天心率同步") }
    func twsHealthEndDailyHeartSync() { NSLog("设备通知：结束全天心率同步") }

    func twsHealthDailyHeartRate(_ dailyHeartRate: JLTwsHealthHeartRateModel) {
        let pieces = dailyHeartRate.heartRateList
        guard !pieces.isEmpty else { return }
        // 接收后转发到解析队列（小文件格式解析，参见库内小文件管理能力与配套协议文档）
        DispatchQueue.global(qos: .utility).async {
            for piece in pieces {
                // 将 piece 交给小文件解析器解析出各时间片心率序列，随后持久化
                NSLog("接收到全天心率分片：%lu Bytes", piece.count)
            }
            DispatchQueue.main.async {
                // 解析完成，回到主线程更新 UI
            }
        }
    }
}
```

---

## 4. 注意事项与错误处理

- **线程安全**：主线程发起操作；delegate 回调转换到主线程更新 UI；解析使用后台队列。
- **常见错误场景**：佩戴异常、检测超时、能力不支持；统一使用 `NSError` 反馈与重试策略。
- **必需代理方法**：`twsHealthConfigModel:` 与 `twsHealthSensorStatus:bloodOxygenStatus:stepStatus:inEarSensorStatus:` 为协议必需方法，务必实现，否则无法获得能力配置与传感器状态分发。
- **回执语义**：`twsHealthOpActionWithType:result:` 的 Block 回执仅代表指令受理结果，监测是否真正开始/停止以 `twsHealthStartXxx` / `twsHealthCancelXxx` 设备事件回调为准。
- **轮询约束**：实时步数轮询间隔不超过 5 分钟（固件要求）；停止监测前先调用 `cancelLoopQueryRealStep`。
- **能力前置**：调用各监测入口前，先通过 `cmdGetHealthConfigWithResult:` 确认对应采集项能力位（见 [37-TwsAndAuracast](37-TwsAndAuracast.md) 能力配置表）。
- **生命周期**：页面销毁或设备切换时释放 `JLTwsHealthManager` 并移除代理；多设备会话按 UUID 各自实例化。
