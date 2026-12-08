# 11 音频与视频工具

> 所属层：工具层 ｜ 相关文档：[05 AI 对话与音频链路](05-ai-chat.md)、[06 实时翻译](06-translation.md)、[08 文件浏览与录音同步](08-file-transfer.md)

本文覆盖主工程直接使用的两个独立框架：

| 框架 | 用途 | 主工程使用 |
|------|------|-----------|
| `JLAudioUnitKit` | Opus/Speex 编解码、PCM 播放、格式转换 | AI 对话、翻译、录音文件解码 |
| `JLVideoTool` | 视频信息、缩略图、JPEG/H264 解码与转码 | 相册视频封面/信息 |
| `JLBmpConvertKit` | 图片资源转换（已嵌入未使用） | 保留 |

---

# 一、JLAudioUnitKit

## 11.1 模块结构

| 类 | 用途 |
|----|------|
| `JLOpusFormat` | Opus 解码格式 |
| `JLOpusEncodeConfig` | Opus 编码配置 |
| `JLOpusEncoder` | PCM → Opus |
| `JLOpusDecoder` | Opus → PCM |
| `JLAudioUnitPlayer` | 文件/PCM 播放 |
| `JLPcmToWav` | PCM → WAV |
| `JLPcmToWtg` | PCM → WTG |
| `JLOpusToOgg` / `JLOpusToOggConfig` | Opus → Ogg |
| `JLAudioConverter` | MP3 → UMP3 |
| `JLSpeexDecoder` | Speex → PCM |

---

## 11.2 Opus 格式

### 11.2.1 解码格式 `JLOpusFormat`

```objc
+ (JLOpusFormat *)defaultFormats;
```

默认值：

| 参数 | 值 |
|------|----|
| `sampleRate` | 16000 |
| `channels` | 1 |
| `frameDuration` | 20ms |
| `dataSize` | 40 字节 |
| `frameSize` | 320 字节 |
| `hasDataHeader` | YES |
| `bitRate` | 16000 |
| `usVoipSlik` | NO |

> `hasDataHeader = YES` 时按帧头分包；`NO` 时按固定 `dataSize`。无头数据必须设置正确的 `dataSize`。

### 11.2.2 编码配置 `JLOpusEncodeConfig`

```objc
+ (instancetype)defaultConfig;
+ (instancetype)defaultJL;
```

| 配置 | 用途 |
|------|------|
| `defaultConfig` | 标准配置 |
| `defaultJL` | 杰理无头配置，设备下发 TTS 使用 |

关键字段：

| 字段 | 说明 |
|------|------|
| `sampleRate` / `channels` | 采样率/声道 |
| `frameDuration` | 帧长（默认 20ms） |
| `bitRate` | 码率 |
| `useVBR` / `constrainedVBR` | 可变码率 |
| `complexity` | 复杂度 0~10 |
| `useDTX` | 静音段不发数据 |
| `bandwidth` | 带宽限制 |
| `hasDataHeader` | 是否带数据头 |

---

## 11.3 编码

```objc
- (instancetype)initFormat:(JLOpusEncodeConfig *)format
                  delegate:(id<JLOpusEncoderDelegate>)delegate;

- (void)opusEncodeData:(NSData *)data;

- (void)opusEncodeFile:(NSString *)pcmPath
                output:(NSString *_Nullable)output
                result:(JLOpusEncoderConvertBlock _Nullable)result;

- (void)opusEncodeFileEx:(NSString *)pcmPath
                  output:(NSString *_Nullable)output
              chunkBytes:(NSUInteger)chunkBytes
       aggregateThreshold:(NSUInteger)aggregateThreshold
                  result:(JLOpusEncoderConvertBlock _Nullable)result;

- (void)opusOnRelease;
```

主工程（TTS 下发设备）：

```swift
let encoder = JLOpusEncoder(format: .defaultJL(), delegate: self)
encoder.opusEncodeData(pcm16kMono)
```

代理：

```swift
func opusEncoder(_ encoder: JLOpusEncoder, data: Data?, error: Error?) {
    guard let opus = data else { return }
    // 攒片后 BigData 下发
}
```

大文件编码优先用 `opusEncodeFileEx:...`，内部双缓冲，避免一次性读入内存。

---

## 11.4 解码

```objc
- (instancetype)initDecoder:(JLOpusFormat *)format
                   delegate:(id<JLOpusDecoderDelegate>)delegate;

- (void)opusDecoderInputData:(NSData *)data;

- (void)opusDecodeFile:(NSString *)input
                outPut:(NSString *_Nullable)outPut
               Resoult:(JLOpusDecoderConvertBlock _Nullable)result;

- (void)opusDecodeLargeFileEx:(NSString *)input
                       output:(NSString *_Nullable)output
                   chunkBytes:(NSUInteger)chunkBytes
           aggregateThreshold:(NSUInteger)aggregateThreshold
                       result:(JLOpusDecoderConvertBlock _Nullable)result;

- (void)resetOpusFramet:(JLOpusFormat *)format;
- (void)opusOnRelease;
```

主工程（设备实时音频）：

```swift
let decoder = JLOpusDecoder(decoder: .defaultFormats(), delegate: self)
decoder.opusDecoderInputData(opusChunk)
```

代理：

```swift
func opusDecoder(_ decoder: JLOpusDecoder, data: Data?, error: Error?) {
    guard let pcm = data else { return }
    // 送 ASR / 播放
}
```

立体声：

```swift
func opusDecoderStereo(_ decoder: JLOpusDecoder, left: Data?, right: Data?, error: Error?)
```

> 只有通话翻译立体声等场景需要；普通 AI 对话用单声道回调。

---

## 11.5 PCM 播放

```objc
- (instancetype)initWithAudioFile:(NSString *)filePath;                 // MP3/WAV/AAC
- (instancetype)initWithPCMFormat:(AudioStreamBasicDescription)format;  // PCM 流

- (void)play;
- (void)pause;
- (void)stop;
- (void)seekToTime:(NSTimeInterval)time;  // 文件模式
- (void)appendPCMData:(NSData *)pcmData;  // PCM 模式
- (void)endPCMStream;
```

主工程：

```swift
var fmt = AudioStreamBasicDescription()
fmt.mSampleRate = 16000
fmt.mFormatID = kAudioFormatLinearPCM
fmt.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
fmt.mBitsPerChannel = 16
fmt.mChannelsPerFrame = 1
fmt.mBytesPerFrame = 2
fmt.mBytesPerPacket = 2
fmt.mFramesPerPacket = 1

let player = JLAudioUnitPlayer(pcmFormat: fmt)
player.play()
player.appendPCMData(pcm)
player.endPCMStream()
```

代理 `JLAudioPlayerDelegate`：

- `audioPlayer:didUpdateProgress:duration:`
- `audioPlayerDidFinishPlaying:`
- `audioPlayer:didFailWithError:`

---

## 11.6 格式转换

| 类 | 接口 | 用途 |
|----|------|------|
| `JLPcmToWav` | `initWithOutputPath:sampleRate:channels:bitsPerSample:`、`appendPCMData:error:`、`finishWithError:` | PCM 流写 WAV |
| `JLPcmToWtg` | `initWithDelegate:` → `convertPcmToWtgDone:` | PCM 转 WTG |
| `JLOpusToOgg` | `initWithConfiguration:`、`appendOpusData:`、`closeStream` | Opus 转 Ogg |
| `JLAudioConverter` | `convertMP3ToUmp3:ump3Path:Result:` | MP3 转 UMP3 |
| `JLSpeexDecoder` | `speexDecoder:Data:error:` | Speex 解码 |

主工程录音同步用 `JLPcmToWav` 把解码后的 PCM 封装为可播放文件。

---

## 11.7 线程与内存

| 场景 | 建议 |
|------|------|
| 实时编解码 | 保持默认回调队列，避免阻塞主线程 |
| 大文件编解码 | 使用 `...Ex` 接口并指定自定义串行队列 |
| 低内存设备 | `chunkBytes = 0` 让库按物理内存自适应 |
| 对象释放 | 必须调用 `opusOnRelease` |
| 长时间运行 | 定期检查解码器错误，必要时 `resetOpusFramet:` |

---

# 二、JLVideoTool

## 11.8 视频信息与缩略图

```objc
+ (void)getVideoInfo:(NSString *)videoPath
          completion:(void(^)(JLVideoInfo *_Nullable info, NSError *_Nullable error))completion;

+ (void)generateThumbnailFromVideo:(NSString *)videoPath
                        completion:(void(^)(UIImage *_Nullable image, NSError *_Nullable error))completion;

+ (void)getVideoInfoAndThumbnail:(NSString *)videoPath
                      completion:(void(^)(JLVideoInfo *_Nullable info,
                                          UIImage *_Nullable image,
                                          NSError *_Nullable error))completion;

+ (void)getVideoInfoWithThumbnail:(NSString *)videoPath
                       completion:(void(^)(JLVideoInfo *_Nullable info,
                                           NSError *_Nullable error))completion;
```

`JLVideoInfo`：

| 字段 | 说明 |
|------|------|
| `duration` | 时长（秒） |
| `containerFormat` | 封装格式 |
| `videoCodec` / `audioCodec` | 编码格式 |
| `fps` | 帧率 |
| `width` / `height` | 分辨率 |
| `bitrate` | 码率 |
| `audioSampleRate` / `audioChannels` | 音频参数 |
| `fileSize` | 文件大小 |
| `thumbnail` | 缩略图（可选） |
| `resolutionString` | 清晰度描述 |
| `formattedDuration` | 格式化时长 |

主工程 [AlbumMediaCache.swift](../../../../JL_AI_Glasses/Modules/Album/Models/AlbumMediaCache.swift)：

```swift
JLVideoThumbnailGenerator.getVideoInfo(withThumbnail: path) { info, error in
    guard let info else { return }
    // 缓存时长、分辨率、封面
}
```

> 缩略图接口在内部队列回调，更新 UI 前切主线程。

---

## 11.9 解码

### 11.9.1 `JLDecoderOptions`

| 字段 | 说明 |
|------|------|
| `decoderType` | JPEG / H264 等 |
| `hwAccelType` | 硬解/软解 |
| `width` / `height` / `frameRate` / `bitRate` | 目标参数 |
| `pixelFormat` | 像素格式 |
| `threadCount` | 线程数 |
| `lowLatencyMode` | 低延迟 |
| `maxBufferFrames` | 最大缓存帧 |

### 11.9.2 `JLJPEGDecoder`

```objc
JLDecoderOptions *opts = [JLDecoderOptions optionsWithType:JLDecoderTypeJPEG];
JLJPEGDecoder *decoder = [[JLJPEGDecoder alloc] initWithOptions:opts];
JLVideoFrame *frame = [decoder decodeJPEGData:jpegData];
```

- `fastDecodeMode`：牺牲画质换低延迟；
- 输出 NV12，可直接给 `AVSampleBufferDisplayLayer`；
- 适合设备推送的单帧 JPEG。

### 11.9.3 `JLH264Decoder`

```objc
- (void)setSPS:(NSData *)spsData PPS:(NSData *)ppsData;
- (BOOL)decodeAnnexBData:(NSData *)data presentationTimeStamp:(int64_t)pts;
- (BOOL)decodeAVCCData:(NSData *)data presentationTimeStamp:(int64_t)pts;
```

主工程 `VideoPreviewView` 用于本地视频播放；设备流媒体链路由 `JLVideoTool` + 流媒体传输配合。

---

## 11.10 JPEG → H264

`JLJpegToH264Converter`：

- 输入设备 JPEG 帧，输出 H264 NALU；
- 支持硬件/软件编码；
- 自动 I/P 帧管理；
- 流式输入，适合设备推流。

典型流程：

```mermaid
flowchart LR
    JPEG[设备 JPEG 帧] --> Sep[JLJPEGDataSeparator]
    Sep --> Conv[JLJpegToH264Converter]
    Conv --> H264[H264 NALU]
    H264 --> Stream[流媒体传输]
```

`JLJPEGDataSeparator` 负责从连续字节流中切出完整 JPEG 帧。

---

## 11.11 JLBmpConvertKit

已嵌入主工程，但当前业务未使用。能力：

| 类 | 用途 |
|----|------|
| `JLBmpConvert` | PNG/BMP 转设备显示格式 |
| `JLBmpConvertOption` | 转换参数（像素格式、压缩、调色板） |
| `JLJPEGConvert` | JPEG 编解码、BGRA 转换 |
| `JLGifBin` | GIF 转设备资源 bin |

接入要求：

- 同时嵌入 `IMGKit.xcframework`、`libpng.xcframework`；
- 链接 `libz.tbd`；
- 转换前用 `validateParameters` 校验选项。

适用场景：向带屏设备下发图片/表盘/开机动画。

---

## 11.12 常见问题

| 现象 | 原因 | 处理 |
|------|------|------|
| 解码无声/杂音 | 格式配置与数据不匹配 | 检查采样率、声道、是否带头部 |
| TTS 设备播放失败 | 用了带头部的编码 | 改用 `defaultJL()` |
| 大文件解码 OOM | 一次性读入 | 用 `...Ex` 流式接口 |
| 播放卡顿 | 主线程编解码 | 移到串行队列 |
| 缩略图为空 | 视频编码不支持 | 检查 `videoCodec`，必要时用首帧解码 |
| 视频信息读取失败 | 路径不可访问 | 确认文件已下载到沙盒 |

---

## 11.13 相关文档

- AI 对话音频链路：[05 AI 对话与音频链路](05-ai-chat.md)
- 翻译编解码：[06 实时翻译](06-translation.md)
- 录音文件解码：[08 文件浏览与录音同步](08-file-transfer.md)
