//
//  VerifyCodeInputView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class VerifyCodeInputView: BaseView {
    private let stackView = UIStackView()
    let hiddenTF = UITextField()
    private let codeRelay = BehaviorRelay<String>(value: "")
    private let completeRelay = BehaviorRelay<Bool>(value: false)

    var code: Observable<String> { codeRelay.asObservable() }
    var isComplete: Observable<Bool> { completeRelay.asObservable() }
    var codeValue: String { codeRelay.value }

    override func initUI() {
        hiddenTF.keyboardType = .numberPad
        hiddenTF.delegate = self
        hiddenTF.isHidden = true
        hiddenTF.addTarget(self, action: #selector(textChanged), for: .editingChanged)
        addSubview(hiddenTF)

        stackView.axis = .horizontal; stackView.distribution = .equalSpacing; stackView.spacing = 8
        addSubview(stackView)
        for i in 0..<6 {
            let box = DigitBox(); box.tag = i
            stackView.addArrangedSubview(box)
            box.snp.makeConstraints { $0.width.equalTo(50); $0.height.equalTo(46) }
        }
        stackView.snp.makeConstraints { $0.centerX.equalToSuperview(); $0.top.bottom.equalToSuperview() }

        let tap = UITapGestureRecognizer(target: self, action: #selector(focus))
        addGestureRecognizer(tap)
    }

    func beginInput() { hiddenTF.becomeFirstResponder() }

    func clearAll() {
        hiddenTF.text = ""
        codeRelay.accept("")
        completeRelay.accept(false)
        for box in stackView.arrangedSubviews as? [DigitBox] ?? [] { box.clear() }
    }

    func showErrorState() { clearAll() }

    @objc private func textChanged() {
        let text = String((hiddenTF.text ?? "").prefix(6))
        if text != hiddenTF.text { hiddenTF.text = text }
        codeRelay.accept(text); completeRelay.accept(text.count == 6)
        updateBoxes()
    }

    @objc private func focus() { hiddenTF.becomeFirstResponder() }

    private func updateBoxes() {
        let code = codeRelay.value; let count = code.count
        let boxes = stackView.arrangedSubviews.compactMap { $0 as? DigitBox }
        for (i, box) in boxes.enumerated() {
            if i < count {
                let idx = code.index(code.startIndex, offsetBy: i)
                box.setDigit(String(code[idx]))
            } else { box.setDigit(nil) }
            box.setFocus(i == count && hiddenTF.isFirstResponder)
        }
    }
}

extension VerifyCodeInputView: UITextFieldDelegate {
    func textField(_ tf: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        let allowed = CharacterSet.decimalDigits
        guard string.isEmpty || allowed.isSuperset(of: CharacterSet(charactersIn: string)) else { return false }
        let new = ((tf.text ?? "") as NSString).replacingCharacters(in: range, with: string)
        return new.count <= 6
    }
}

private final class DigitBox: UIView {
    private let label = UILabel()
    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func setup() {
        backgroundColor = .white; layer.cornerRadius = 6; layer.borderColor = UIColor.eHex("#3D9AFF").cgColor
        label.font = .systemFont(ofSize: 20, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9); label.textAlignment = .center
        addSubview(label); label.snp.makeConstraints { $0.center.equalToSuperview() }
    }
    func setDigit(_ d: String?) { label.text = d }
    func setFocus(_ f: Bool) { layer.borderWidth = f ? 1 : 0 }
    func clear() { label.text = ""; layer.borderWidth = 0 }
}
