//
//  CaptchaVerifyView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import ImageIO
import SnapKit
import UIKit
import RswiftResources

// MARK: - GIF 扩展

extension UIImage {
    /// 从 GIF Data 创建带动画的 UIImage
    static func animatedGIF(from data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else {
            return UIImage(data: data)
        }

        var images: [UIImage] = []
        var duration: TimeInterval = 0

        for i in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            images.append(UIImage(cgImage: cgImage))

            let frameDuration = Self.frameDuration(at: i, source: source)
            duration += max(frameDuration, 0.02)
        }

        guard !images.isEmpty else { return nil }
        return UIImage.animatedImage(with: images, duration: duration)
    }

    private static func frameDuration(at index: Int, source: CGImageSource) -> TimeInterval {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return 0.1
        }
        let delay = (gif[kCGImagePropertyGIFDelayTime] as? TimeInterval)
            ?? (gif[kCGImagePropertyGIFUnclampedDelayTime] as? TimeInterval)
            ?? 0.1
        return delay
    }
}

// MARK: - 图形验证码弹窗

final class CaptchaVerifyView: BaseView {

    // MARK: 回调

    var onConfirm: ((String) -> Void)?
    var onCancel: (() -> Void)?
    var onRefreshCaptcha: (() -> Void)?

    // MARK: UI

    private let overlay = UIView()
    private let panel = UIView()
    private let titleLabel = UILabel()
    private let inputContainer = UIView()
    private let inputField = UITextField()
    private let captchaImg = UIImageView()
    private let refreshBtn = UIButton(type: .custom)
    private let separator = UIView()
    private let separator_1 = UIView()
    private let buttonRow = UIView()
    private let cancelBtn = UIButton(type: .custom)
    private let confirmBtn = UIButton(type: .custom)

    // MARK: 初始化

    override func initUI() {
        // 遮罩
        overlay.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        let tap = UITapGestureRecognizer(target: self, action: #selector(cancelTapped))
        overlay.addGestureRecognizer(tap)
        addSubview(overlay)
        overlay.snp.makeConstraints { $0.edges.equalToSuperview() }

        // 面板
        panel.backgroundColor = UIColor.eHex("#FFFFFF")
        panel.layer.cornerRadius = 16
        panel.clipsToBounds = true
        addSubview(panel)
        panel.snp.makeConstraints {
            $0.centerY.equalToSuperview()
            $0.left.right.equalToSuperview().inset(16)
        }

        // 标题: "图形验证码"
        titleLabel.font = UIFont(name: "PingFangSC-Medium", size: 18) ?? .systemFont(ofSize: 18, weight: .medium)
        titleLabel.textColor = UIColor.eHex("#242424")
        titleLabel.textAlignment = .center
        panel.addSubview(titleLabel)
        titleLabel.snp.makeConstraints {
            $0.top.equalToSuperview().offset(28)
            $0.centerX.equalToSuperview()
        }

        // 输入行容器（带边框，内含输入框 + 验证码图片）
        inputContainer.layer.borderWidth = 1
        inputContainer.layer.borderColor = UIColor.eHex("#CECECE").cgColor
        inputContainer.layer.cornerRadius = 4
        inputContainer.clipsToBounds = true
        panel.addSubview(inputContainer)
        inputContainer.snp.makeConstraints {
            $0.top.equalTo(titleLabel.snp.bottom).offset(15)
            $0.left.right.equalToSuperview().inset(30)
            $0.height.equalTo(46)
        }

        // 验证码图片（容器右侧）
        captchaImg.contentMode = .scaleAspectFit
        inputContainer.addSubview(captchaImg)
        captchaImg.snp.makeConstraints {
            $0.right.equalToSuperview()
            $0.centerY.equalToSuperview()
            $0.width.equalTo(93)
            $0.height.equalTo(46)
        }

        // 输入框（容器左侧）
        inputField.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        inputField.textColor = UIColor.eHex("#242424")
        inputField.borderStyle = .none
        inputField.keyboardType = .asciiCapable
        inputField.autocorrectionType = .no
        inputField.attributedPlaceholder = NSAttributedString(
            string: "",
            attributes: [.foregroundColor: UIColor.eHex("#000000", alpha: 0.4)]
        )
        inputContainer.addSubview(inputField)
        inputField.snp.makeConstraints {
            $0.left.equalToSuperview().offset(11)
            $0.right.equalTo(captchaImg.snp.left)
            $0.centerY.equalToSuperview()
        }

        // 刷新按钮: "看不清？换一张"
        refreshBtn.titleLabel?.font = UIFont(name: "PingFangSC-Regular", size: 13) ?? .systemFont(ofSize: 13)
        refreshBtn.setTitleColor(UIColor.eHex("#4B4B4B"), for: .normal)
        refreshBtn.addTarget(self, action: #selector(refreshTapped), for: .touchUpInside)
        panel.addSubview(refreshBtn)
        refreshBtn.snp.makeConstraints {
            $0.top.equalTo(inputContainer.snp.bottom).offset(11)
            $0.right.equalTo(inputContainer.snp.right)
        }

        // 分隔线
        separator.backgroundColor = UIColor.eHex("#F7F7F7")
        panel.addSubview(separator)
        separator.snp.makeConstraints {
            $0.top.equalTo(refreshBtn.snp.bottom).offset(20)
            $0.left.right.equalToSuperview()
            $0.height.equalTo(1)
        }

        // 按钮行容器
        buttonRow.addSubview(cancelBtn)
        buttonRow.addSubview(confirmBtn)
        buttonRow.addSubview(separator_1)
        separator_1.backgroundColor = UIColor.eHex("#F7F7F7")

        // 取消按钮 — 占左半（宽度显式指定为 buttonRow 一半）
        cancelBtn.snp.makeConstraints {
            $0.left.top.bottom.equalToSuperview()
            $0.width.equalTo(buttonRow.snp.width).multipliedBy(0.5)
        }

        // 确定按钮 — 占右半（宽度显式指定为 buttonRow 一半）
        confirmBtn.snp.makeConstraints {
            $0.right.top.bottom.equalToSuperview()
            $0.width.equalTo(buttonRow.snp.width).multipliedBy(0.5)
        }

        panel.addSubview(buttonRow)
        buttonRow.snp.makeConstraints {
            $0.top.equalTo(separator.snp.bottom)
            $0.left.right.equalToSuperview()
            $0.bottom.equalToSuperview()
            $0.height.equalTo(60)
        }

        separator_1.snp.makeConstraints {
            $0.centerX.equalToSuperview()
            $0.top.bottom.equalToSuperview()
            $0.width.equalTo(1)
        }

        // 取消按钮
        cancelBtn.titleLabel?.font = UIFont(name: "PingFangSC-Regular", size: 18) ?? .systemFont(ofSize: 18)
        cancelBtn.setTitleColor(UIColor.eHex("#4B4B4B"), for: .normal)
        cancelBtn.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

        // 确定按钮
        confirmBtn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 18) ?? .systemFont(ofSize: 18, weight: .medium)
        confirmBtn.setTitleColor(UIColor.eHex("#558CFF"), for: .normal)
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)

        // 绑定国际化文案
        bindLocalizedText()
    }

    /// 绑定国际化文案（R.swift 不支持直接 titleLabel → ref 绑定，故在此赋值）
    private func bindLocalizedText() {
        titleLabel.text = R.string.localizable.graphicCaptcha()
        inputField.attributedPlaceholder = NSAttributedString(
            string: R.string.localizable.pleaseEnterVerificationCode(),
            attributes: [.foregroundColor: UIColor.eHex("#000000", alpha: 0.4)]
        )
        refreshBtn.setTitle(R.string.localizable.cannotReadTryAnother(), for: .normal)
        cancelBtn.setTitle(R.string.localizable.cancel(), for: .normal)
        confirmBtn.setTitle(R.string.localizable.oK(), for: .normal)
    }

    // MARK: 公开方法

    /// 设置验证码图片（base64），支持 GIF / PNG 等格式，
    /// 自动剥离 "data:image/xxx;base64," 前缀
    func setImage(base64: String) {
        guard let d = decodeBase64Image(base64) else {
            captchaImg.image = nil
            return
        }
        if let gif = UIImage.animatedGIF(from: d) {
            captchaImg.image = gif
        } else {
            captchaImg.image = UIImage(data: d)
        }
    }

    /// 原地刷新图片（不重建弹窗，无闪烁）
    func refreshImage(base64: String) {
        setImage(base64: base64)
        inputField.text = ""
    }

    // MARK: 私有

    private func decodeBase64Image(_ raw: String) -> Data? {
        var base64 = raw
        if let range = base64.range(of: "base64,") {
            base64 = String(base64[range.upperBound...])
        }
        return Data(base64Encoded: base64)
    }

    /// 显示弹窗
    func show(in parent: UIView) {
        frame = parent.bounds
        parent.addSubview(self)
        transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        alpha = 0
        UIView.animate(withDuration: 0.25) { self.transform = .identity; self.alpha = 1 }
        inputField.becomeFirstResponder()
    }

    /// 关闭弹窗
    func dismiss() {
        UIView.animate(withDuration: 0.2, animations: {
            self.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            self.alpha = 0
        }) { _ in self.removeFromSuperview() }
    }

    // MARK: 事件

    @objc private func confirmTapped() {
        guard let text = inputField.text, !text.isEmpty else { return }
        dismiss()
        onConfirm?(text)
    }

    @objc private func cancelTapped() { onCancel?(); dismiss() }

    @objc private func refreshTapped() { onRefreshCaptcha?() }
}
