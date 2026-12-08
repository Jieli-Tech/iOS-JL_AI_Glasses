# 14 状态码与错误处理

> 所属层：附录 ｜ 相关文档：[02 扫描、连接与认证](02-connection.md)、[05 AI 对话与音频链路](05-ai-chat.md)、[07 拍照、录像、录音与大文件回读](07-av-control.md)、[08 文件浏览与录音同步](08-file-transfer.md)

本文汇总主工程用到的状态/错误枚举与统一处理策略。

---

## 14.1 通用命令状态 `JL_CMDStatus`

大多数 `JL_CMD_RESPOND` 回调的第一个参数：

```objc
typedef NS_ENUM(UInt8, JL_CMDStatus) {
    JL_CMDStatusSuccess = 0x00,
    JL_CMDStatusFail = 0x01,
    JL_CMDStatusUnknownCmd = 0x02,
    JL_CMDStatusBusy = 0x03,
    JL_CMDStatusNoResponse = 0x04,
    JL_CMDStatusCrcErr = 0x05,
    JL_CMDStatusDataCrcErr = 0x06,
    JL_CMDStatusParamErr = 0x07,
    JL_CMDStatusOverLimit = 0x08,
    JL_CMDStatusLrcError = 0x09,
    JL_CMDStatusUnknown,
};
```

| 状态 | 含义 | 常见处理 |
|------|------|----------|
| `Success` | 成功 | 继续业务 |
| `Fail` | 失败 | 提示重试 |
| `UnknownCmd` | 未定义命令 | 检查固件/协议版本 |
| `Busy` | 设备忙 | 延迟重试，避免并发命令 |
| `NoResponse` | 无回复/超时 | 重试一次，仍失败则提示 |
| `CrcErr` / `DataCrcErr` | 校验失败 | 重发 |
| `ParamErr` | 参数错误 | 修正参数 |
| `OverLimit` | 数据溢出 | 分包 |
| `LrcError` | LRC 获取失败 | 忽略或重试 |

### 14.1.1 回调签名

```objc
typedef void (^JL_CMD_RESPOND)(JL_CMDStatus status, uint8_t sn, NSData *__nullable data);
```

- `sn`：命令序号，用于匹配请求；
- `data`：部分命令带结果码/数据，需按业务解析。

> 不要只看 `status == .success` 就认定成功。例如拍照命令成功仅表示“已送达”，结果要看资源信息；录像开始还可能带结果码。

---

## 14.2 连接状态 `JL_EntityM_Status`

| 状态 | 含义 | 处理 |
|------|------|------|
| `BleOFF` | 蓝牙关闭/未授权 | 清理节点，提示用户 |
| `ConnectFail` | 连接失败 | 移除节点，按退避重连 |
| `Connecting` | 连接中 | UI 显示连接中 |
| `ConnectRepeat` | 重复连接 | 忽略 |
| `ConnectTimeout` | 连接超时 | 移除节点，重试 |
| `ConnectRefuse` | 被拒绝 | 停止本轮重试 |
| `PairFail` | 认证失败 | 断开，禁止自动重连 |
| `PairTimeout` | 认证超时 | 断开，下一轮重试 |
| `Paired` | 已认证 | 进入初始化 |
| `MasterChanging` | 主从切换 | 等待 |
| `DisconnectOk` | 已断开 | 清理并决定回连 |
| `Null` | 实体为空 | 丢弃请求 |

详见 [02 扫描、连接与认证](02-connection.md)。

---

## 14.3 翻译模式状态 `JLTranslateSetResultType`

| 状态 | 含义 | 处理 |
|------|------|------|
| `Success` | 成功 | 继续 |
| `SameMode` | 已是该模式 | 视为成功 |
| `ParamErr` | 参数错误 | 检查模式/声道/采样率 |
| `Call` | 通话中 | 先结束通话 |
| `AudioPlaying` | 音频播放中 | 停止播放后重试 |
| `Busy` | 系统繁忙 | 延迟重试 |
| `Fail` | 失败 | 提示 |

---

## 14.4 大数据 `JL_BigDataStatus`

| 状态 | 处理 |
|------|------|
| `SendSuccess` | 继续下一条 |
| `SendFailCRC` / `SendFailSEQ` | 重发整包 |
| `SendFailFormat` / `SendFailWay` | 修正类型/方式 |
| `SendFailOutOfRange` | 分包 |
| `SendFailWrite` | 稍后重试 |
| `SendFailMissingParameter` | 补参数 |
| `SendFailCmd` | 检查命令/固件 |
| `SendFailTimeout` | 重试 |
| `Get` | 收到设备数据 |
| `CancelByUser` / `CancelByDevice` | 清理队列 |

详见 [09 大数据通道](09-bigdata.md)。

---

## 14.5 文件读取 `JL_FileContentResult`

| 状态 | 含义 | 处理 |
|------|------|------|
| `Start` | 开始 | 记录设备声明大小 |
| `Reading` | 分块数据 | 写文件/累积 |
| `End` | 完成 | 校验实际大小 |
| `Cancel` | 取消 | 删除半成品 |
| `Fail` | 失败 | 重试 |
| `Null` | 文件不存在 | 刷新目录 |
| `DataError` | 数据错误 | 重试 |
| `CrcFail` | CRC 失败 | 删除并重试 |

---

## 14.6 文件上传 `JL_BigFileResult`

| 状态 | 含义 | 处理 |
|------|------|------|
| `TransferStart` | 开始 | 展示进度 |
| `TransferDownload` | 传输中 | 更新进度 |
| `TransferEnd` | 完成 | 收尾 |
| `OutOfRange` | 超范围 | 检查偏移/分包 |
| `Fail` | 失败 | 重试 |
| `CrcError` | 校验失败 | 重传 |
| `OutOfMemory` | 空间不足 | 提示清理 |
| `TransferCancel` | 取消 | 清理 |
| `NoResponse` | 无响应 | 超时处理 |

---

## 14.7 目录浏览 `JL_BrowseReason`

| 状态 | 含义 | 处理 |
|------|------|------|
| `CommandEnd` | 当前命令读取完 | 继续下一页 |
| `FolderEnd` | 当前目录读完 | 结束 |
| `PlaySuccess` | 点播成功 | 更新播放状态 |
| `Busy` | 设备忙 | 延迟重试 |
| `DataFail` | 目录数据失败 | 清缓存重试 |
| `Reading` | 正在读取 | 等待 |
| `Unknown` | 未知 | 超时处理 |

---

## 14.8 录制停止原因 `JLAVRecordStopReason`

| 原因 | 含义 | UI |
|------|------|----|
| `Manual` | 主动停止 | 正常结束 |
| `Timeout` | 达到时长上限 | 提示“已自动停止” |
| `StorageOff` | 存储器下线 | 提示存储不可用 |
| `IOError` | IO 异常 | 提示写入失败 |

录制状态 `JLAVRecordStatusState`：

| 状态 | 含义 |
|------|------|
| `Stopped` | 已停止 |
| `Recording` | 录制中 |
| `Paused` | 已暂停（仅录像） |

---

## 14.9 录音状态 `JL_SpeakType`

| 状态 | 含义 |
|------|------|
| `Do` | 开始录音 |
| `Done` | 结束录音 |
| `Doing` | 正在录音 |
| `DoneFail` | 结束失败 |

---

## 14.10 AI 退出原因 `JLAIChatExitReason`

| 原因 | 含义 | 处理 |
|------|------|------|
| `Manual` | 主动退出 | 正常收尾 |
| `Timeout` | 超时 | 提示 |
| `RecordFail` | 录音失败 | 重试 |
| `NoResource` | 资源缺失 | 清理 |
| `Network` | 网络异常 | 重试 |
| `Auth` | 鉴权失败 | 重新认证 |
| `Cloud` | 云服务错误 | 稍后重试 |
| `SessionMismatch` | 会话不匹配 | 丢弃旧会话 |

---

## 14.11 OTA 结果

见 [12 OTA 升级](12-ota.md) 的完整结果表。

---

## 14.12 统一处理策略

```mermaid
flowchart TD
    A[命令回调] --> B{status}
    B -- Success --> C[业务成功]
    B -- NoResponse/Timeout --> D{已重试?}
    D -- 否 --> E[重试一次]
    D -- 是 --> F[提示网络/设备无响应]
    B -- Busy --> G[延迟 500ms~1s 重试]
    B -- PairFail/Auth --> H[断开并引导重新配对]
    B -- ParamErr/Format --> I[记录并修正参数]
    B -- 其他 --> J[提示失败 + 日志]
```

原则：

1. **只对幂等命令自动重试**（查询、读取、播放控制）；写操作（删除/格式化/恢复出厂）失败不要自动重试。
2. **命令超时统一 3~10s**，按业务调整；OTA/文件传输单独配置。
3. **所有失败必须落日志**，包含模块、命令名、status、sn、关键参数。
4. **UI 提示与日志分离**：日志给开发，Toast 给用户，不要直接把 status 数字抛给用户。
5. **多设备回调带 UUID**：`JL_ManagerM` 的通知字典包含 `kJL_MANAGER_KEY_UUID`，按设备分流。

---

## 14.13 相关文档

- 连接状态：[02 扫描、连接与认证](02-connection.md)
- AI 退出：[05 AI 对话与音频链路](05-ai-chat.md)
- 录制状态：[07 拍照、录像、录音与大文件回读](07-av-control.md)
- 文件状态：[08 文件浏览与录音同步](08-file-transfer.md)
- 大数据状态：[09 大数据通道](09-bigdata.md)
