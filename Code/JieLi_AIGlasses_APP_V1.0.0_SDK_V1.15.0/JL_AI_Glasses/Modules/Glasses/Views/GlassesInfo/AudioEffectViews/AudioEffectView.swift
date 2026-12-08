//
//  AudioEffectView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit

/// 音效模式视图
/// 背景透明，提供多种音效模式选择
class AudioEffectView: BaseView {

    // MARK: - 回调
    var onEffectModeChanged: ((AudioEffectMode) -> Void)?
    var onNextButtonTapped: (() -> Void)?

    // MARK: - 子视图
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = R.string.localizable.soundEffectMode()
        label.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.7)
        return label
    }()

    /// EQ 模式 CollectionView - 使用复用组件
    private lazy var modeCollectionView: EQModeCollectionView = {
        let cv = EQModeCollectionView(
            scrollDirection: .horizontal,
            itemSize: CGSize(width: 72, height: 72),
            isScrollEnabled: true
        )
        cv.delegate = self
        return cv
    }()

    private let gotoNextBtn: UIButton = {
        let btn = UIButton()
        btn.setImage(R.image.icon_next(), for: .normal)
        btn.accessibilityIdentifier = "audioEffectDetailButton"
        return btn
    }()

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
    }

    private func setupUI() {
        backgroundColor = .white
        layer.cornerRadius = 8
        layer.masksToBounds = true

        addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(13)
            make.left.equalToSuperview().inset(16)
        }

        addSubview(modeCollectionView)
        modeCollectionView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(12)
            make.left.right.equalToSuperview()
            make.height.equalTo(72)
            make.bottom.equalToSuperview()
        }

        addSubview(gotoNextBtn)
        gotoNextBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.top.equalToSuperview().inset(8)
            make.width.height.equalTo(28)
        }
        gotoNextBtn.addTarget(self, action: #selector(gotoNextBtnTapped), for: .touchUpInside)
    }

    // MARK: - 公共方法

    /// 设置当前音效模式
    func setEffectMode(_ mode: AudioEffectMode) {
        modeCollectionView.setSelectedMode(mode, animated: true)
    }

    /// 获取当前音效模式
    func getCurrentMode() -> AudioEffectMode {
        return modeCollectionView.getSelectedMode()
    }

    /// 设置连接状态
    func setConnectState(isConnected: Bool) {
        titleLabel.alpha = isConnected ? 1 : 0.5
        modeCollectionView.setInteractionEnabled(isConnected)
        // 未连接时禁用下一步按钮
        gotoNextBtn.isEnabled = isConnected
        gotoNextBtn.alpha = isConnected ? 1.0 : 0.5
    }

    @objc private func gotoNextBtnTapped() {
        onNextButtonTapped?()
    }
}

// MARK: - EQModeCollectionViewDelegate
extension AudioEffectView: EQModeCollectionViewDelegate {
    func eqModeCollectionView(_ collectionView: EQModeCollectionView, didSelectMode mode: AudioEffectMode) {
        onEffectModeChanged?(mode)
    }
}
