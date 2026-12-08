//
//  AgreementView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RxCocoa
import RxSwift
import SnapKit
import UIKit
import RswiftResources

final class AgreementView: BaseView {
    var onUserAgreementTap: (() -> Void)?
    var onPrivacyPolicyTap: (() -> Void)?
    private let checkBtn = UIButton(type: .custom)
    private let checkedRelay = BehaviorRelay<Bool>(value: false)

    var isChecked: Observable<Bool> { checkedRelay.asObservable() }
    var isAgreed: Bool { checkedRelay.value }
    func setChecked(_ v: Bool) { checkedRelay.accept(v); updateIcon() }

    override func initUI() {
        checkBtn.setImage(R.image.login_choose_nor(), for: .normal)
        checkBtn.addTarget(self, action: #selector(toggle), for: .touchUpInside)
        addSubview(checkBtn)
        checkBtn.snp.makeConstraints { $0.left.equalToSuperview(); $0.centerY.equalToSuperview(); $0.width.height.equalTo(20) }

        let stack = UIStackView(); stack.axis = .horizontal; stack.spacing = 0; stack.alignment = .center
        addSubview(stack)
        stack.snp.makeConstraints { $0.left.equalTo(checkBtn.snp.right).offset(3); $0.centerY.equalToSuperview(); $0.right.lessThanOrEqualToSuperview() }

        let prefix = UILabel(); prefix.text = R.string.localizable.iHaveReadAndAgreeTo()
        prefix.font = .systemFont(ofSize: 12); prefix.textColor = UIColor.eHex("#000000", alpha: 0.3)
        stack.addArrangedSubview(prefix)

        let uaBtn = makeLink(R.string.localizable.userServiceAgreement()); uaBtn.addTarget(self, action: #selector(uaTap), for: .touchUpInside)
        stack.addArrangedSubview(uaBtn)

        let and = UILabel(); and.text = R.string.localizable.and()
        and.font = .systemFont(ofSize: 12); and.textColor = UIColor.eHex("#000000", alpha: 0.3)
        stack.addArrangedSubview(and)

        let ppBtn = makeLink(R.string.localizable.privacyPolicy()); ppBtn.addTarget(self, action: #selector(ppTap), for: .touchUpInside)
        stack.addArrangedSubview(ppBtn)
    }

    private func makeLink(_ title: String) -> UIButton {
        let b = UIButton(type: .custom); b.setTitle(title, for: .normal); b.setTitleColor(UIColor.eHex("#204DFD"), for: .normal); b.titleLabel?.font = .systemFont(ofSize: 12)
        let attr = NSMutableAttributedString(string: title); attr.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: title.count))
        b.setAttributedTitle(attr, for: .normal); return b
    }

    @objc private func toggle() { checkedRelay.accept(!checkedRelay.value); updateIcon() }
    private func updateIcon() { checkBtn.setImage(checkedRelay.value ? R.image.login_icon_choose_sel() : R.image.login_choose_nor(), for: .normal) }
    @objc private func uaTap() { onUserAgreementTap?() }
    @objc private func ppTap() { onPrivacyPolicyTap?() }
}
