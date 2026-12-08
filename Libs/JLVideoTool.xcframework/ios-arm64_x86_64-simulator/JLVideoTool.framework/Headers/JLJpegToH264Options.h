//
//  JLJpegToH264Options.h
//  JLVideoTool
//
//  Created by EzioChan on 2026/06/04.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - 枚举定义

/**
 * 尺寸调整模式
 * 用于指定如何将输入 JPEG 调整为目标输出尺寸
 */
typedef NS_ENUM(NSInteger, JLResizeMode) {
    JLResizeModeScale,          ///< 缩放（可能变形）- 直接拉伸到目标尺寸
    JLResizeModeAspectFit,      ///< 适应（保持比例，可能留黑边）- 完整显示图片
    JLResizeModeAspectFill,     ///< 填充（保持比例，可能裁剪）- 填满目标区域
    JLResizeModeCropCenter,     ///< 中心裁剪 - 从中心裁剪出目标尺寸
};

/**
 * 编码预设
 * 控制编码速度与质量的平衡，仅对软件编码器（OpenH264）有效
 */
typedef NS_ENUM(NSInteger, JLEncodingPreset) {
    JLEncodingPresetUltraFast,  ///< 最快，质量最低
    JLEncodingPresetSuperFast,
    JLEncodingPresetVeryFast,
    JLEncodingPresetFaster,
    JLEncodingPresetFast,
    JLEncodingPresetMedium,     ///< 平衡（默认推荐）
    JLEncodingPresetSlow,
    JLEncodingPresetSlower,
    JLEncodingPresetVerySlow,   ///< 最慢，质量最好
};

/**
 * JPEG 解码目标格式
 * 决定 JPEGTurbo 解码后的像素格式
 */
typedef NS_ENUM(NSInteger, JLJpegDecodeFormat) {
    JLJpegDecodeFormatYUV420P,  ///< YUV 4:2:0 平面格式（推荐，H264 编码器原生支持）
    JLJpegDecodeFormatYUV422,   ///< YUV 4:2:2 格式
    JLJpegDecodeFormatRGB24,    ///< RGB 24位
    JLJpegDecodeFormatBGR24,    ///< BGR 24位
};

/**
 * 帧类型
 * H264 编码中的帧类型
 */
typedef NS_ENUM(NSInteger, JLFrameType) {
    JLFrameTypeI,               ///< I 帧（关键帧）- 完整编码，可独立解码
    JLFrameTypeP,               ///< P 帧（预测帧）- 参考前一帧编码，体积更小
};

/**
 * 转换器状态
 */
typedef NS_ENUM(NSInteger, JLConverterState) {
    JLConverterStateIdle,       ///< 空闲状态，等待输入
    JLConverterStateRunning,    ///< 运行中，正常处理数据
    JLConverterStatePaused,     ///< 暂停状态
    JLConverterStateFlushing,   ///< 刷新中，输出缓冲区剩余数据
    JLConverterStateStopped,    ///< 已停止
    JLConverterStateError,      ///< 发生错误
};

/**
 * 编码器类型
 * 用于指定使用哪种编码器实现
 */
typedef NS_ENUM(NSInteger, JLEncoderType) {
    JLEncoderTypeAuto,          ///< 自动选择（优先硬件编码，失败时回退到软件）
    JLEncoderTypeHardware,      ///< 强制使用 VideoToolbox 硬件编码
    JLEncoderTypeSoftware,      ///< 强制使用 OpenH264 软件编码
};

/**
 * H264 配置文件（硬件编码用）
 * 仅对 VideoToolbox 硬件编码器有效
 */
typedef NS_ENUM(NSInteger, JLH264Profile) {
    JLH264ProfileBaseline,      ///< Baseline Profile - 基础配置，兼容性最好（默认）
    JLH264ProfileMain,          ///< Main Profile - 主流配置
    JLH264ProfileHigh,          ///< High Profile - 高质量配置
};

/**
 * 编码场景调优（仅软件编码器有效）
 *
 * 映射到 FFmpeg `tune` 参数，调整编码器内部优化策略
 */
typedef NS_ENUM(NSInteger, JLEncodingTune) {
    JLEncodingTuneNone,         ///< 不设置 tune（默认，编码器通用策略）
    JLEncodingTuneAnimation,    ///< 动画 — GOP 更大、去块滤波更强，适合逐帧动画/CG
    JLEncodingTuneFilm,         ///< 胶片 — 高质量去块，适合真人视频
    JLEncodingTuneZeroLatency,  ///< 零延迟 — 无前瞻、I 帧更轻，适合实时传输
};

#pragma mark - 配置类

/**
 * JPEG 转 H264 编码器配置选项
 * 
 * 使用示例：
 * @code
 * JLJpegToH264Options *options = [JLJpegToH264Options defaultOptions];
 * options.outputWidth = 1920;
 * options.outputHeight = 1080;
 * options.bitrate = 4000000;  // 4Mbps
 * options.encoderType = JLEncoderTypeAuto;  // 自动选择编码器
 * @endcode
 */
@interface JLJpegToH264Options : NSObject <NSCopying>

#pragma mark - 输出视频尺寸

/** 目标输出宽度（像素），默认 1920 */
@property (nonatomic, assign) NSInteger outputWidth;

/** 目标输出高度（像素），默认 1080 */
@property (nonatomic, assign) NSInteger outputHeight;

/** 尺寸调整模式，默认 JLResizeModeAspectFit */
@property (nonatomic, assign) JLResizeMode resizeMode;

#pragma mark - 编码器选择

/** 
 * 编码器类型，默认 JLEncoderTypeAuto
 * Auto 模式下会优先尝试硬件编码，失败时自动回退到软件编码
 */
@property (nonatomic, assign) JLEncoderType encoderType;

#pragma mark - 编码参数

/** 目标码率（bps），默认 4000000 (4Mbps) */
@property (nonatomic, assign) NSInteger bitrate;

/** 目标帧率（fps），默认 30 */
@property (nonatomic, assign) NSInteger frameRate;

/** I 帧间隔（帧数），默认 30，即每秒一个关键帧 */
@property (nonatomic, assign) NSInteger keyFrameInterval;

/**
 * SPS 中 num_ref_frames 字段的值，控制解码器 DPB 中最大参考帧数，默认 1
 * - VideoToolbox 硬件编码：映射到 kVTCompressionPropertyKey_MaxFrameDelayCount
 * - OpenH264 软件编码：映射到 AVCodecContext.refs
 * - 设为 0 时不显式设置，使用编码器默认值（通常 3-4）
 * - 设为 1 时每个 P 帧最多参考 1 个前序帧，可减少解码延迟和解码器内存占用
 */
@property (nonatomic, assign) NSInteger numRefFrames;

/**
 * H264 配置文件，默认 JLH264ProfileBaseline
 * - VideoToolbox 硬件编码：映射到 kVTProfileLevel_H264_*_AutoLevel
 * - OpenH264 软件编码：映射到 AVCodecContext.profile (FF_PROFILE_H264_*)
 */
@property (nonatomic, assign) JLH264Profile h264Profile;

/**
 * 编码预设，默认 JLEncodingPresetMedium
 * 仅对软件编码器（OpenH264）有效
 */
@property (nonatomic, assign) JLEncodingPreset preset;

/**
 * 编码场景调优，默认 JLEncodingTuneNone
 * 仅对软件编码器（OpenH264）有效。映射到 FFmpeg `-tune`。
 * - JLEncodingTuneAnimation：GOP 更大 + 强去块滤波，适合 CG/动画（额外节省 5-10%）
 * - JLEncodingTuneZeroLatency：无前瞻、轻 I 帧，适合实时传输
 * - JLEncodingTuneFilm：高质量去块，适合真人视频
 */
@property (nonatomic, assign) JLEncodingTune tune;

/** 
 * 是否启用 CABAC 熵编码，默认 YES
 * 仅对软件编码器有效，可提高压缩效率
 */
@property (nonatomic, assign) BOOL enableCABAC;

#pragma mark - 量化与码率控制（软件编码器为主，部分硬件也生效）

/**
 * I 帧 QP 偏移量（仅软件编码器有效）
 *
 * 正值 → I 帧 QP 更高 → I 帧体积更小。
 * 负值 → I 帧 QP 更低 → 质量更高、体积更大。
 * 映射到 FFmpeg AVCodecContext.i_quant_offset。
 * 设为 0（默认）时使用编码器内置默认值。推荐范围 -12 ~ 12。
 */
@property (nonatomic, assign) NSInteger iFrameQPOffset;

/**
 * 最小量化参数 QP（仅软件编码器有效）
 *
 * QP 越低质量越好、体积越大。提高 qpMin 可防止简单场景过度分配码率。
 * 设为 0（默认）时使用编码器内置默认值。范围 0-51，推荐值 15-20。
 */
@property (nonatomic, assign) NSInteger qpMin;

/**
 * 最大量化参数 QP（仅软件编码器有效）
 *
 * QP 越高压缩越狠。降低 qpMax 可防止质量过度劣化。
 * 设为 0（默认）时使用编码器内置默认值。范围 0-51，推荐值 35-40。
 */
@property (nonatomic, assign) NSInteger qpMax;

/**
 * 最大码率限制 bps（软件 + 硬件编码器均有效）
 *
 * 软件编码器：映射到 FFmpeg rc_max_rate + rc_buffer_size（VBV 峰值控制）。
 * 硬件编码器：映射到 VideoToolbox DataRateLimits，替代 bitrate 作为峰值限制。
 *
 * 设为 0（默认）时不做额外限制。
 * 建议设置为 bitrate 的 1.2-1.5 倍。
 */
@property (nonatomic, assign) NSInteger rcMaxRate;

/**
 * VBV 缓冲区大小 bits（软件 + 硬件编码器均有效）
 *
 * 软件编码器：FFmpeg rc_buffer_size。设为 0 时自动 = rcMaxRate × 2。
 * 硬件编码器：计算 DataRateLimits 滑动窗口。设为 0 时默认 1 秒窗口。
 */
@property (nonatomic, assign) NSInteger rcBufferSize;

#pragma mark - 硬件编码参数（VideoToolbox）

/** 
 * 是否启用实时编码模式，默认 YES
 * 实时模式可降低编码延迟，适合流媒体场景
 */
@property (nonatomic, assign) BOOL hardwareRealtimeEncoding;

/**
 * 是否启用硬件码率控制，默认 YES
 * 启用后使用平均码率（ABR），禁用后使用质量模式
 */
@property (nonatomic, assign) BOOL hardwareRateControlEnabled;

/** 
 * 硬件编码质量级别，范围 0.0-1.0，默认 0.75
 * 仅在 hardwareRateControlEnabled = NO 时有效
 */
@property (nonatomic, assign) CGFloat hardwareQualityLevel;

#pragma mark - 预处理参数

/** 
 * JPEG 解码目标格式，默认 JLJpegDecodeFormatYUV420P
 * 建议选择 YUV420P，与 H264 编码器原生格式一致，避免额外转换
 */
@property (nonatomic, assign) JLJpegDecodeFormat decodeFormat;

/** 
 * 是否保持原始宽高比，默认 YES
 * 启用后根据 resizeMode 自动计算实际输出尺寸
 */
@property (nonatomic, assign) BOOL keepAspectRatio;

/** 
 * 填充颜色（当 resizeMode 为 AspectFit 且需要填充时）
 * 默认 nil（使用黑色填充）
 */
@property (nonatomic, strong, nullable) UIColor *fillColor;

#pragma mark - 性能参数

/** 
 * 输入队列最大长度，默认 60
 * 超过此长度后新数据将被丢弃，防止内存无限增长
 */
@property (nonatomic, assign) NSInteger maxInputQueueSize;

/** 
 * 是否允许使用硬件加速，默认 YES
 * 仅在 encoderType = Auto 时有效
 */
@property (nonatomic, assign) BOOL enableHardwareAcceleration;

/** 
 * 工作线程数，默认 2
 * 仅对软件编码器有效，建议设置为 CPU 核心数
 */
@property (nonatomic, assign) NSInteger workerThreadCount;

#pragma mark - 工厂方法

/**
 * 默认配置
 * 1920x1080, 4Mbps, 30fps, 自动编码器选择
 */
+ (instancetype)defaultOptions;

/**
 * 高清配置 (1080p)
 * 1920x1080, 8Mbps, 30fps
 */
+ (instancetype)hdOptions;

/**
 * 标清配置 (720p)
 * 1280x720, 3Mbps, 30fps
 */
+ (instancetype)sdOptions;

/**
 * 自定义分辨率配置
 * @param width 输出宽度
 * @param height 输出高度
 * @return 配置实例
 */
+ (instancetype)optionsWithWidth:(NSInteger)width height:(NSInteger)height;

@end

NS_ASSUME_NONNULL_END
