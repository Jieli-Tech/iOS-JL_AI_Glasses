//
//  AITranslateHistoryEditBar.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import RxSwift
import RxCocoa

/// AI 翻译历史编辑底部操作栏（红色胶囊删除按钮）
final class AITranslateHistoryEditBar: BaseView {

    let deleteTapped = PublishRelay<Void>()

    private let deleteButton = InsetButton(type: .custom)

    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        deleteButton.backgroundColor = UIColor.eHex("#FC5353")
        deleteButton.layer.cornerRadius = 21
        deleteButton.layer.masksToBounds = true
        deleteButton.setImage(R.image.file_icon_delete_dis(), for: .normal)
        deleteButton.setTitle(R.string.localizable.delete(), for: .normal)
        deleteButton.setTitleColor(UIColor.eHex("#FFFFFF"), for: .normal)
        deleteButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        deleteButton.imageView?.contentMode = .scaleAspectFit
        deleteButton.imageTitleSpacing = 4
        deleteButton.addTarget(self, action: #selector(deleteAction), for: .touchUpInside)

        addSubview(deleteButton)
        deleteButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.equalTo(120)
            make.height.equalTo(40)
        }
    }

    /// 更新删除按钮状态（未选中时为浅红禁用态，不可点击）
    func setEnabled(_ enabled: Bool) {
        deleteButton.isEnabled = enabled
        deleteButton.backgroundColor = enabled ? UIColor.eHex("#FC5353") : UIColor.eHex("#F9BABA")
        let titleColor = enabled ? UIColor.eHex("#FFFFFF") : UIColor.eHex("#FFFFFF", alpha: 0.8)
        deleteButton.setTitleColor(titleColor, for: .normal)
        deleteButton.setTitleColor(titleColor, for: .disabled)
    }

    @objc private func deleteAction() {
        deleteTapped.accept(())
    }
}
