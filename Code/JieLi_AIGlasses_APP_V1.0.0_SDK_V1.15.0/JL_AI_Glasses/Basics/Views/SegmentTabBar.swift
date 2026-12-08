//
//  SegmentTabBar.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RxSwift
import RxCocoa

/// 通用分段 Tab 控件（内容自适应宽度，按钮间距 16）
final class SegmentTabBar: BaseView {

    let selectedIndex = BehaviorRelay<Int>(value: 0)

    private let stackView = UIStackView()
    private var buttons: [UIButton] = []

    private let selectedBgColor = UIColor.eHex("#3D9AFF")
    private let normalBgColor = UIColor.eHex("#000000", alpha: 0.05)
    private let selectedTextColor = UIColor.white
    private let normalTextColor = UIColor.eHex("#000000", alpha: 0.8)

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        stackView.axis = .horizontal
        stackView.distribution = .fill
        stackView.alignment = .center
        stackView.spacing = 16
        addSubview(stackView)
        stackView.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.top.bottom.equalToSuperview()
        }
    }

    override func initData() {
        super.initData()
        selectedIndex
            .subscribe(onNext: { [weak self] _ in
                self?.updateSelection()
            })
            .disposed(by: disposeBag)
    }

    override var intrinsicContentSize: CGSize {
        let buttonWidth = buttons.reduce(CGFloat(0)) { $0 + $1.intrinsicContentSize.width }
        let spacing = CGFloat(max(0, buttons.count - 1)) * stackView.spacing
        return CGSize(width: buttonWidth + spacing, height: 32)
    }

    func setTitles(_ titles: [String]) {
        buttons.forEach { $0.removeFromSuperview() }
        buttons.removeAll()

        for (index, title) in titles.enumerated() {
            let button = InsetButton(type: .custom)
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
            button.contentInset = UIEdgeInsets(top: 6, left: 16, bottom: 5, right: 16)
            button.layer.cornerRadius = 16
            button.layer.masksToBounds = true
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.tag = index
            button.addTarget(self, action: #selector(buttonTapped(_:)), for: .touchUpInside)
            buttons.append(button)
            stackView.addArrangedSubview(button)
        }
        updateSelection()
        invalidateIntrinsicContentSize()
    }

    @objc private func buttonTapped(_ sender: UIButton) {
        selectedIndex.accept(sender.tag)
    }

    private func updateSelection() {
        let selected = selectedIndex.value
        for button in buttons {
            let isSelected = button.tag == selected
            button.backgroundColor = isSelected ? selectedBgColor : normalBgColor
            button.setTitleColor(isSelected ? selectedTextColor : normalTextColor, for: .normal)
        }
    }
}
