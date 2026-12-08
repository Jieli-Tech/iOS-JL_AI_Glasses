//
//  FaceToFaceTraBottomView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RxSwift
import RxCocoa
import UIKit
import SnapKit
import RswiftResources
import JLLogHelper

/// 长按说话事件
enum F2FPressEvent {
    /// 开始（按下）
    case begin
    /// 提交（松手）
    case commit
    /// 取消（滑出/系统取消）
    case cancel
}

class FaceToFaceTraBottomView: BaseView {
    let spectogramView = SpectrogramView()
    let controlBtn = UIButton()
    let deviceCtrlBtn = UIButton()
    private let languageBtn = UIButton()
    private let languageIconView = UIImageView()
    private let languageTitleLab = UILabel()
    private let deviceIconView = UIImageView()
    private let deviceGifView = UIImageView()
    private let deviceTitleLab = UILabel()
    private let tipsLab = PaddingLabel()
    private var isRecordingValid = false
    private var lastActionTime: TimeInterval = 0
    private var isControlExpanded = false
    private var isDeviceSpeaking = false

    /// 长按事件输出
    let pressEvent = PublishRelay<F2FPressEvent>()
    /// 设备端说话控制输出
    let deviceTap = PublishRelay<Void>()

    private let normalBgColor = UIColor.eHex("#3D9AFF", alpha: 0.08)
    private let normalTextColor = UIColor.eHex("#3D9AFF")
    private let recordingBgColor = UIColor.eHex("#3D9AFF")
    private let cancelBgColor = UIColor.eHex("#F07373")
    private let deviceTextColor = UIColor.eHex("#000000", alpha: 0.8)
    private let deviceButtonWidth: CGFloat = 92
    private let languageButtonWidth: CGFloat = 60

    private enum State {
        case normal
        case recording
        case cancel
    }

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        clipsToBounds = false

        setupControlButton()
        setupDeviceButton()
        setupLanguageButton()
        setupTipsLabel()

        addSubview(controlBtn)
        addSubview(deviceCtrlBtn)
        addSubview(languageBtn)
        addSubview(tipsLab)
        controlBtn.addSubview(spectogramView)
        deviceCtrlBtn.addSubview(deviceIconView)
        deviceCtrlBtn.addSubview(deviceGifView)
        deviceCtrlBtn.addSubview(deviceTitleLab)
        languageBtn.addSubview(languageIconView)
        languageBtn.addSubview(languageTitleLab)
        setupConstraints()
    }

    private func setupControlButton() {
        controlBtn.backgroundColor = normalBgColor
        controlBtn.setTitle(R.string.localizable.holdToSpeak(), for: .normal)
        controlBtn.setTitleColor(normalTextColor, for: .normal)
        controlBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        controlBtn.layer.cornerRadius = 8
        controlBtn.layer.masksToBounds = true

        spectogramView.currentBgColor = .clear
        spectogramView.barColor = .white
        spectogramView.maxVisibleSamples = 50
        spectogramView.isHidden = true
    }

    private func setupDeviceButton() {
        deviceCtrlBtn.backgroundColor = .clear

        deviceIconView.image = R.image.icon_headphone()
        deviceIconView.contentMode = .scaleAspectFit
        deviceIconView.isUserInteractionEnabled = false

        deviceGifView.contentMode = .scaleAspectFit
        deviceGifView.isHidden = true
        deviceGifView.isUserInteractionEnabled = false

        deviceTitleLab.text = R.string.localizable.controlGlasses()
        deviceTitleLab.textColor = deviceTextColor
        deviceTitleLab.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        deviceTitleLab.textAlignment = .center
        deviceTitleLab.adjustsFontSizeToFitWidth = true
        deviceTitleLab.minimumScaleFactor = 0.8
        deviceTitleLab.isUserInteractionEnabled = false
    }

    /// 语言切换入口保留展示，置灰不可点击
    private func setupLanguageButton() {
        languageBtn.backgroundColor = .clear
        languageBtn.isEnabled = false
        languageBtn.alpha = 0.35

        languageIconView.image = R.image.icon_language()
        languageIconView.contentMode = .scaleAspectFit
        languageIconView.isUserInteractionEnabled = false

        languageTitleLab.text = R.string.localizable.language()
        languageTitleLab.textColor = deviceTextColor
        languageTitleLab.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        languageTitleLab.textAlignment = .center
        languageTitleLab.adjustsFontSizeToFitWidth = true
        languageTitleLab.minimumScaleFactor = 0.8
        languageTitleLab.isUserInteractionEnabled = false
    }

    private func setupTipsLabel() {
        tipsLab.topInset = 4
        tipsLab.bottomInset = 4
        tipsLab.leftInset = 8
        tipsLab.rightInset = 8
        tipsLab.text = R.string.localizable.releaseToSendSwipeUpToCancel()
        tipsLab.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        tipsLab.textColor = .eHex("#FFFFFF")
        tipsLab.backgroundColor = .eHex("#7E7D85")
        tipsLab.layer.cornerRadius = 4
        tipsLab.layer.masksToBounds = true
        tipsLab.isHidden = true
    }

    private func setupConstraints() {
        controlBtn.snp.makeConstraints { make in
            make.left.equalTo(languageBtn.snp.right).offset(6)
            make.right.equalTo(deviceCtrlBtn.snp.left).offset(-6)
            make.top.bottom.equalToSuperview()
        }

        deviceCtrlBtn.snp.makeConstraints { make in
            make.right.top.bottom.equalToSuperview()
            make.width.equalTo(deviceButtonWidth)
        }

        languageBtn.snp.makeConstraints { make in
            make.left.top.bottom.equalToSuperview()
            make.width.equalTo(languageButtonWidth)
        }

        languageIconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().inset(1)
            make.width.height.equalTo(24)
        }

        languageTitleLab.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(languageIconView.snp.bottom).offset(4)
            make.left.greaterThanOrEqualToSuperview()
            make.right.lessThanOrEqualToSuperview()
        }

        deviceIconView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().inset(1)
            make.width.height.equalTo(24)
        }

        deviceGifView.snp.makeConstraints { make in
            make.edges.equalTo(deviceIconView)
        }

        deviceTitleLab.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(deviceIconView.snp.bottom).offset(4)
            make.left.greaterThanOrEqualToSuperview()
            make.right.lessThanOrEqualToSuperview()
        }

        spectogramView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.bottom.equalToSuperview().inset(6)
            make.width.equalToSuperview().multipliedBy(0.6)
        }

        tipsLab.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(controlBtn.snp.top).offset(-8)
        }
    }

    override func initData() {
        super.initData()

        controlBtn.rx.controlEvent(.touchDown)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                guard !self.isDeviceSpeaking else { return }

                let now = Date().timeIntervalSince1970
                if now - self.lastActionTime < 0.5 {
                    return
                }
                self.lastActionTime = now
                self.isRecordingValid = true
                self.updateState(.recording)
                JLLogManager.logLevel(.DEBUG, content: "[F2FUI] 长按开始")
                self.pressEvent.accept(.begin)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchUpInside)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                guard self.isRecordingValid else { return }
                self.isRecordingValid = false
                self.updateState(.normal)
                JLLogManager.logLevel(.DEBUG, content: "[F2FUI] 长按提交")
                self.pressEvent.accept(.commit)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchUpOutside)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                guard self.isRecordingValid else { return }
                self.isRecordingValid = false
                self.updateState(.normal)
                JLLogManager.logLevel(.DEBUG, content: "[F2FUI] 长按滑出取消")
                self.pressEvent.accept(.cancel)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchDragOutside)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                self.updateState(.cancel)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchDragExit)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                self.updateState(.cancel)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchDragInside)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                self.updateState(.recording)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchDragEnter)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                self.updateState(.recording)
            })
            .disposed(by: disposeBag)

        controlBtn.rx.controlEvent(.touchCancel)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                guard self.isRecordingValid else { return }
                self.isRecordingValid = false
                self.updateState(.normal)
                JLLogManager.logLevel(.DEBUG, content: "[F2FUI] 长按系统取消")
                self.pressEvent.accept(.cancel)
            })
            .disposed(by: disposeBag)

        deviceCtrlBtn.rx.tap
            .throttle(.seconds(1), latest: false, scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                JLLogManager.logLevel(.DEBUG, content: "[F2FUI] 设备说话按钮点击 speaking=\(self.isDeviceSpeaking)")
                self.deviceTap.accept(())
            })
            .disposed(by: disposeBag)

        loadSpeakingGif()
    }

    /// 同步设备端说话状态
    func setDeviceSpeaking(_ speaking: Bool) {
        guard isDeviceSpeaking != speaking else { return }
        isDeviceSpeaking = speaking
        controlBtn.isUserInteractionEnabled = !speaking
        controlBtn.alpha = speaking ? 0.5 : 1

        if speaking {
            if isRecordingValid {
                isRecordingValid = false
                updateState(.normal)
            }
            deviceIconView.isHidden = true
            deviceGifView.isHidden = false
            deviceTitleLab.text = R.string.localizable.stopRecording()
        } else {
            deviceIconView.isHidden = false
            deviceGifView.isHidden = true
            deviceTitleLab.text = R.string.localizable.controlGlasses()
        }
    }

    // MARK: - 布局

    private func updateState(_ state: State) {
        switch state {
        case .normal:
            controlBtn.backgroundColor = normalBgColor
            controlBtn.setTitle(R.string.localizable.holdToSpeak(), for: .normal)
            controlBtn.setTitleColor(normalTextColor, for: .normal)
            spectogramView.isHidden = true
            tipsLab.isHidden = true
            deviceCtrlBtn.isHidden = false
            languageBtn.isHidden = false
            setControlExpanded(false)
        case .recording:
            controlBtn.backgroundColor = recordingBgColor
            controlBtn.setTitle("", for: .normal)
            spectogramView.isHidden = false
            tipsLab.isHidden = false
            deviceCtrlBtn.isHidden = true
            languageBtn.isHidden = true
            setControlExpanded(true)
        case .cancel:
            controlBtn.backgroundColor = cancelBgColor
            controlBtn.setTitle(R.string.localizable.releaseToCancel(), for: .normal)
            controlBtn.setTitleColor(.white, for: .normal)
            spectogramView.isHidden = true
            tipsLab.isHidden = true
            deviceCtrlBtn.isHidden = true
            languageBtn.isHidden = true
            setControlExpanded(true)
        }
    }

    private func setControlExpanded(_ expanded: Bool) {
        guard isControlExpanded != expanded else { return }
        isControlExpanded = expanded
        controlBtn.snp.remakeConstraints { make in
            if expanded {
                make.edges.equalToSuperview()
            } else {
                make.left.equalTo(languageBtn.snp.right).offset(6)
                make.right.equalTo(deviceCtrlBtn.snp.left).offset(-6)
                make.top.bottom.equalToSuperview()
            }
        }
        UIView.animate(withDuration: 0.3) {
            self.layoutIfNeeded()
        }
    }

    private func loadSpeakingGif() {
        guard let gifPath = Bundle.main.path(forResource: "devSpeaking", ofType: "gif"),
              let gifData = try? Data(contentsOf: URL(fileURLWithPath: gifPath)) else {
            JLLogManager.logLevel(.WARN, content: "[F2FUI] devSpeaking.gif 加载失败")
            return
        }
        guard let source = CGImageSourceCreateWithData(gifData as CFData, nil) else {
            return
        }
        let count = CGImageSourceGetCount(source)
        var images: [UIImage] = []
        var duration: TimeInterval = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            images.append(UIImage(cgImage: cgImage))
            if let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any],
               let gifProperties = properties[kCGImagePropertyGIFDictionary as String] as? [String: Any],
               let delayTime = gifProperties[kCGImagePropertyGIFDelayTime as String] as? TimeInterval {
                duration += delayTime
            } else {
                duration += 0.1
            }
        }
        guard !images.isEmpty else { return }
        deviceGifView.image = UIImage.animatedImage(with: images, duration: duration)
        deviceGifView.startAnimating()
    }
}

class PaddingLabel: UILabel {
    var topInset: CGFloat = 0.0
    var bottomInset: CGFloat = 0.0
    var leftInset: CGFloat = 0.0
    var rightInset: CGFloat = 0.0

    override func drawText(in rect: CGRect) {
        let insets = UIEdgeInsets(top: topInset, left: leftInset, bottom: bottomInset, right: rightInset)
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + leftInset + rightInset,
                      height: size.height + topInset + bottomInset)
    }

    override var bounds: CGRect {
        didSet {
            preferredMaxLayoutWidth = bounds.width - (leftInset + rightInset)
        }
    }
}
