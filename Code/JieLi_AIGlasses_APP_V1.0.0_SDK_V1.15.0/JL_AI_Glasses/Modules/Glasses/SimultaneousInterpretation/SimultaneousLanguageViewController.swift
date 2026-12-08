//
//  SimultaneousLanguageViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/5.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import JLLogHelper

/// 翻译语言选择页入口场景
enum SimultaneousLanguageScene {
    case faceToFace
    case simultaneous
}

/// 翻译语言选择页（面对面翻译 / 同声传译共用）
final class SimultaneousLanguageViewController: BaseViewController {
    
    // MARK: - 属性
    
    private let viewModel = SimultaneousLanguageViewModel()
    
    /// 确认按钮回调，传递 (源语言code, 目标语言code, 模式)
    var onConfirm: ((_ sourceCode: String, _ targetCode: String, _ mode: SimultaneousLanguageViewModel.TranslationMode) -> Void)?
    /// 是否作为底部弹窗呈现（true: dismiss 自己, false: push 后续页面）
    var isPresentedAsPopup = false
    /// 入口场景：面对面翻译 / 同声传译
    var scene: SimultaneousLanguageScene = .simultaneous
    
    /// 当前选择目标：编辑源语言还是目标语言
    private enum EditTarget {
        case source
        case target
    }
    private var editTarget = EditTarget.source
    
    // MARK: - 模式切换
    
    private let modeContainer: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()
    
    /// 播放模式/眼镜端指示项：固定图标 + 文字，不可点击
    private lazy var playView = ModeItemView(
        image: R.image.translation_icon_glasses(),
        title: scene == .faceToFace ? R.string.localizable.glassesSide() : R.string.localizable.play()
    )
    
    /// 接收模式/手机端指示项：固定图标 + 文字，不可点击
    private lazy var receiveView = ModeItemView(
        image: R.image.translation_icon_phone(),
        title: scene == .faceToFace ? R.string.localizable.mobileSide() : R.string.localizable.receive()
    )
    
    // MARK: - 语言交换行
    
    private let langExchangeContainer: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()
    
    private let sourceLangBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 6
        btn.layer.borderWidth = 1
        btn.layer.borderColor = UIColor.eHex("#3D9AFF").cgColor
        btn.setTitleColor(UIColor.eHex("#3D9AFF"), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        return btn
    }()
    
    private let swapBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_both_sides(), for: .normal)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 6
        return btn
    }()
    
    private let targetLangBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 6
        btn.layer.borderWidth = 0
        btn.setTitleColor(UIColor.eHex("#000000", alpha: 0.9), for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        return btn
    }()
    
    // MARK: - 语言列表
    
    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = false
        sv.backgroundColor = .clear
        return sv
    }()
    
    private let contentView: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()
    
    /// "常用语种" 标题
    private let commonTitleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.commonLanguages()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 10) ?? .systemFont(ofSize: 10, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        return lab
    }()
    
    /// 常用语种容器
    private let commonLangContainer: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 6
        v.layer.masksToBounds = true
        return v
    }()
    
    /// "全部" 标题
    private let allTitleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.all()
        lab.font = UIFont(name: "PingFangSC-Medium", size: 10) ?? .systemFont(ofSize: 10, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        return lab
    }()
    
    /// 全部语种容器
    private let allLangContainer: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 6
        v.layer.masksToBounds = true
        return v
    }()

    // MARK: - 右侧字母索引

    /// 分区字母 → 分区首行内的字母视图
    private var sectionLabels: [String: UIView] = [:]
    
    // MARK: - 确认按钮
    
    private let confirmBtn: UIButton = {
        let btn = UIButton(type: .system)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.setTitle(R.string.localizable.confirm(), for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        btn.layer.cornerRadius = 24
        btn.layer.masksToBounds = true
        return btn
    }()
    
    // MARK: - 外部设置初始值

    /// 设置初始语言状态（用于弹窗回填当前选择的语言）
    func setInitialLanguages(
        sourceLanguage: TranslationLanguage?,
        targetLanguage: TranslationLanguage?,
        mode: SimultaneousLanguageViewModel.TranslationMode
    ) {
        if let src = sourceLanguage { viewModel.selectSourceLanguage(src) }
        if let tgt = targetLanguage { viewModel.selectTargetLanguage(tgt) }
        viewModel.switchMode(mode)
        updateAllRowSelections()
        updateLanguageButtonStyles()
    }

    // MARK: - 生命周期
    
    override func initData() {
        super.initData()
        if scene == .faceToFace {
            navigationView.title = R.string.localizable.faceToFaceTranslation()
        } else {
            navigationView.title = R.string.localizable.simultaneousInterpretation()
        }
    }
    
    override func initUI() {
        super.initUI()
        if isPresentedAsPopup {
            navigationView.removeFromSuperview()
        }
        view.backgroundColor = UIColor.eHex("#F8FAFE")
        setupViews()
        setupConstraints()
        setupBindings()
    }
    
    // MARK: - UI 布局
    
    private func setupViews() {
        // 模式切换
        view.addSubview(modeContainer)
        modeContainer.addSubview(playView)
        modeContainer.addSubview(receiveView)
        
        // 语言交换
        view.addSubview(langExchangeContainer)
        langExchangeContainer.addSubview(sourceLangBtn)
        langExchangeContainer.addSubview(swapBtn)
        langExchangeContainer.addSubview(targetLangBtn)
        
        // 语言列表
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(commonTitleLab)
        contentView.addSubview(commonLangContainer)
        contentView.addSubview(allTitleLab)
        contentView.addSubview(allLangContainer)

        buildCommonLanguageRows()
        buildAllLanguageRows()
        
        // 确认按钮
        view.addSubview(confirmBtn)
    }
    
    private func setupConstraints() {
        modeContainer.snp.makeConstraints { make in
            make.top.equalTo(isPresentedAsPopup ? view.snp.top : navigationView.snp.bottom).offset(isPresentedAsPopup ? 20 : 12)
            make.left.right.equalToSuperview()
            make.height.equalTo(20)
        }
        playView.snp.makeConstraints { make in
            make.left.equalTo(sourceLangBtn.snp.left)
            make.centerY.equalToSuperview()
        }
        receiveView.snp.makeConstraints { make in
            make.left.equalTo(targetLangBtn.snp.left)
            make.centerY.equalToSuperview()
        }
        
        langExchangeContainer.snp.makeConstraints { make in
            make.top.equalTo(modeContainer.snp.bottom)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
            make.height.equalTo(52)
        }
        sourceLangBtn.snp.makeConstraints { make in
            make.left.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.equalTo(130)
            make.height.equalTo(40)
        }
        swapBtn.snp.makeConstraints { make in
            make.centerX.centerY.equalToSuperview()
            make.width.height.equalTo(40)
        }
        targetLangBtn.snp.makeConstraints { make in
            make.right.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.equalTo(130)
            make.height.equalTo(40)
        }
        
        confirmBtn.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(24)
            make.right.equalToSuperview().offset(-24)
            make.height.equalTo(48)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-9)
        }
        
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(langExchangeContainer.snp.bottom).offset(10)
            make.left.right.equalToSuperview()
            make.bottom.equalTo(confirmBtn.snp.top).offset(-16)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalToSuperview()
        }
    }

    // MARK: - 绑定
    
    private func setupBindings() {
        sourceLangBtn.addTarget(self, action: #selector(sourceLangTapped), for: .touchUpInside)
        targetLangBtn.addTarget(self, action: #selector(targetLangTapped), for: .touchUpInside)
        swapBtn.addTarget(self, action: #selector(swapTapped), for: .touchUpInside)
        confirmBtn.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        
        if scene == .faceToFace {
            viewModel.sourceLanguage
                .compactMap { $0?.name }
                .bind(to: sourceLangBtn.rx.title(for: .normal))
                .disposed(by: disposeBag)
            viewModel.targetLanguage
                .compactMap { $0?.name }
                .bind(to: targetLangBtn.rx.title(for: .normal))
                .disposed(by: disposeBag)
        } else {
            viewModel.targetLanguage
                .compactMap { $0?.name }
                .bind(to: sourceLangBtn.rx.title(for: .normal))
                .disposed(by: disposeBag)
            viewModel.sourceLanguage
                .compactMap { $0?.name }
                .bind(to: targetLangBtn.rx.title(for: .normal))
                .disposed(by: disposeBag)
        }
        
        viewModel.isReady
            .subscribe(onNext: { [weak self] ready in
                self?.confirmBtn.isEnabled = ready
                self?.confirmBtn.alpha = ready ? 1.0 : 0.4
            })
            .disposed(by: disposeBag)
    }
    
    
    // MARK: - 语言行构建
    
    private func buildCommonLanguageRows() {
        let langs = TranslationLanguage.commonLanguages
        var prevView: UIView = commonLangContainer
        for (i, lang) in langs.enumerated() {
            let row = makeLanguageRow(lang)
            commonLangContainer.addSubview(row)
            let topAnchor = (i == 0) ? commonLangContainer.snp.top : prevView.snp.bottom
            row.snp.makeConstraints { make in
                make.left.equalToSuperview().offset(8)
                make.right.equalToSuperview().offset(-16)
                make.height.equalTo(40)
                make.top.equalTo(topAnchor).offset(i == 0 ? 8 : 0)
            }
            prevView = row
        }
        
        commonTitleLab.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(6)
            make.left.equalToSuperview().offset(21)
        }
        commonLangContainer.snp.makeConstraints { make in
            make.top.equalTo(commonTitleLab.snp.bottom).offset(4)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
            make.bottom.equalTo(prevView.snp.bottom).offset(8)
        }
    }
    
    private func buildAllLanguageRows() {
        let groups = TranslationLanguage.groupedLanguages
        var prevBottom = allLangContainer.snp.top
        var lastRow: UIView?
        
        for (sectionIndex, group) in groups.enumerated() {
            let sectionTopOffset = (sectionIndex == 0) ? 8 : 16
            
            var firstRow: UIView?
            for (langIndex, lang) in group.languages.enumerated() {
                // 分区字母仅显示在该分区第一行内，与行持平
                let letter = (langIndex == 0) ? group.letter : nil
                let row = makeLanguageRow(lang, sectionLetter: letter)
                allLangContainer.addSubview(row)
                row.snp.makeConstraints { make in
                    make.left.equalToSuperview().offset(16)
                    make.right.equalToSuperview().offset(-16)
                    make.height.equalTo(40)
                    make.top.equalTo(prevBottom).offset(langIndex == 0 ? sectionTopOffset : 0)
                }
                if langIndex == 0 {
                    firstRow = row
                }
                prevBottom = row.snp.bottom
                lastRow = row
            }
            
            // 右侧快捷索引字母与该分区首行持平
            if let row = firstRow {
                let indexBtn = UIButton(type: .custom)
                indexBtn.setTitle(group.letter, for: .normal)
                indexBtn.setTitleColor(UIColor.eHex("#000000", alpha: 0.8), for: .normal)
                indexBtn.titleLabel?.font = UIFont(name: "PingFangSC-Medium", size: 10) ?? .systemFont(ofSize: 10, weight: .medium)
                indexBtn.addTarget(self, action: #selector(indexLetterTapped(_:)), for: .touchUpInside)
                contentView.addSubview(indexBtn)
                indexBtn.snp.makeConstraints { make in
                    make.right.equalTo(contentView.snp.right).offset(-2)
                    make.centerY.equalTo(row.snp.centerY)
                    make.width.equalTo(20)
                    make.height.equalTo(18)
                }
            }
        }
        
        allTitleLab.snp.makeConstraints { make in
            make.top.equalTo(commonLangContainer.snp.bottom).offset(10)
            make.left.equalToSuperview().offset(21)
        }
        allLangContainer.snp.makeConstraints { make in
            make.top.equalTo(allTitleLab.snp.bottom).offset(4)
            make.left.equalToSuperview().offset(16)
            make.right.equalToSuperview().offset(-16)
        }
        // 最后一行锚定容器底部，使容器高度由内容行驱动
        if let lastRow = lastRow {
            lastRow.snp.makeConstraints { make in
                make.bottom.equalTo(allLangContainer.snp.bottom).offset(-8)
            }
        }
        // 容器底部锚定 contentView，保证 scrollView 内容高度随列表内容增长，可完整滑动
        allLangContainer.snp.makeConstraints { make in
            make.bottom.equalTo(contentView.snp.bottom).offset(-20)
        }
    }
    
    private func makeLanguageRow(_ lang: TranslationLanguage, sectionLetter: String? = nil) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        
        let label = UILabel()
        label.text = lang.name
        label.tag = 1001
        label.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        container.addSubview(label)
        label.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
        }
        
        if let letter = sectionLetter {
            let letterLabel = UILabel()
            letterLabel.text = letter
            letterLabel.font = UIFont(name: "PingFangSC-Medium", size: 10) ?? .systemFont(ofSize: 10, weight: .medium)
            letterLabel.textColor = UIColor.eHex("#000000", alpha: 0.4)
            container.addSubview(letterLabel)
            letterLabel.snp.makeConstraints { make in
                make.left.equalToSuperview().offset(4)
                make.centerY.equalToSuperview()
            }
            sectionLabels[letter] = letterLabel
        }
        
        let tap = UITapGestureRecognizer(target: self, action: #selector(languageRowTapped(_:)))
        container.addGestureRecognizer(tap)
        container.isUserInteractionEnabled = true
        container.accessibilityValue = lang.code
        
        // 初始选中态
        updateRowSelection(container, lang: lang)
        
        return container
    }
    
    private func updateRowSelection(_ container: UIView, lang: TranslationLanguage) {
        let activeLang: TranslationLanguage?
        if scene == .faceToFace {
            activeLang = (editTarget == .source)
            ? viewModel.sourceLanguage.value
            : viewModel.targetLanguage.value
        } else {
            activeLang = (editTarget == .source)
            ? viewModel.targetLanguage.value
            : viewModel.sourceLanguage.value
        }
        if let label = container.viewWithTag(1001) as? UILabel {
            label.textColor = (activeLang?.code == lang.code)
            ? UIColor.eHex("#3D9AFF")
            : UIColor.eHex("#000000", alpha: 0.9)
        }
    }
    
    // MARK: - 事件
    
    @objc private func sourceLangTapped() {
        editTarget = (scene == .faceToFace) ? .source : .target
        updateAllRowSelections()
        updateLanguageButtonStyles()
    }
    
    @objc private func targetLangTapped() {
        editTarget = (scene == .faceToFace) ? .target : .source
        updateAllRowSelections()
        updateLanguageButtonStyles()
    }
    
    @objc private func swapTapped() {
        viewModel.swapLanguages()
        updateAllRowSelections()
    }

    @objc private func indexLetterTapped(_ sender: UIButton) {
        guard let letter = sender.title(for: .normal),
              let label = sectionLabels[letter] else { return }
        // 字母位于分区首行内，跳转到该行顶部
        let anchor = label.superview ?? label
        let frameInContent = allLangContainer.convert(anchor.frame, to: contentView)
        let maxOffset = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let targetY = min(max(0, frameInContent.minY - 10), maxOffset)
        scrollView.setContentOffset(CGPoint(x: 0, y: targetY), animated: true)
    }
    
    @objc private func languageRowTapped(_ gesture: UITapGestureRecognizer) {
        guard let container = gesture.view,
              let code = container.accessibilityValue,
              let lang = TranslationLanguage.availableLanguages.first(where: { $0.code == code }) else { return }
        
        if editTarget == .source {
            viewModel.selectSourceLanguage(lang)
        } else {
            viewModel.selectTargetLanguage(lang)
        }
        updateAllRowSelections()
    }
    
    @objc private func confirmTapped() {
        guard let src = viewModel.sourceLanguage.value,
              let tgt = viewModel.targetLanguage.value else { return }
        viewModel.confirm()
        onConfirm?(src.code, tgt.code, viewModel.translationMode.value)
        if isPresentedAsPopup {
            dismiss(animated: true)
        } else {
            if scene == .faceToFace {
                let actionVC = FaceToFaceTranslateVC()
                actionVC.languageViewModel = viewModel
                actionVC.hidesBottomBarWhenPushed = true
                self.navigationController?.pushViewController(actionVC, animated: true)
            } else {
                let actionVC = SimultaneousViewController()
                actionVC.languageViewModel = viewModel
                self.navigationController?.pushViewController(actionVC, animated: true)
            }
        }
    }
    
    // MARK: - 刷新 UI
    
    private func updateAllRowSelections() {
        for sub in commonLangContainer.subviews {
            if sub.accessibilityValue != nil {
                let code = sub.accessibilityValue!
                if let lang = TranslationLanguage.availableLanguages.first(where: { $0.code == code }) {
                    updateRowSelection(sub, lang: lang)
                }
            }
        }
        for sub in allLangContainer.subviews {
            if sub.accessibilityValue != nil {
                let code = sub.accessibilityValue!
                if let lang = TranslationLanguage.availableLanguages.first(where: { $0.code == code }) {
                    updateRowSelection(sub, lang: lang)
                }
            }
        }
    }
    
    private func updateLanguageButtonStyles() {
        let isSourceSideHighlighted: Bool
        switch scene {
        case .faceToFace:
            isSourceSideHighlighted = editTarget == .source
        case .simultaneous:
            isSourceSideHighlighted = editTarget == .target
        }
        let highlightColor = UIColor.eHex("#3D9AFF")
        let normalColor = UIColor.eHex("#000000", alpha: 0.9)
        sourceLangBtn.layer.borderColor = isSourceSideHighlighted ? highlightColor.cgColor : UIColor.clear.cgColor
        sourceLangBtn.setTitleColor(isSourceSideHighlighted ? highlightColor : normalColor, for: .normal)
        targetLangBtn.layer.borderColor = !isSourceSideHighlighted ? highlightColor.cgColor : UIColor.clear.cgColor
        targetLangBtn.setTitleColor(!isSourceSideHighlighted ? highlightColor : normalColor, for: .normal)
    }
}

// MARK: - 模式指示项

/// 模式指示项：固定图标 + 文字，不可点击
private final class ModeItemView: UIView {
    
    private let imageView = UIImageView()
    private let label = UILabel()
    
    init(image: UIImage?, title: String) {
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        
        imageView.image = image?.withRenderingMode(.alwaysTemplate)
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = UIColor.eHex("#000000", alpha: 0.6)
        addSubview(imageView)
        
        label.text = title
        label.font = UIFont(name: "PingFangSC-Medium", size: 11) ?? .systemFont(ofSize: 11, weight: .medium)
        label.textColor = UIColor.eHex("#000000", alpha: 0.6)
        addSubview(label)
        
        imageView.snp.makeConstraints { make in
            make.left.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }
        label.snp.makeConstraints { make in
            make.left.equalTo(imageView.snp.right).offset(3)
            make.centerY.equalToSuperview()
        }
    }
    
    func setSelected(_ selected: Bool) {
        let color = selected
        ? UIColor.eHex("#3D9AFF")
        : UIColor.eHex("#000000", alpha: 0.6)
        imageView.tintColor = color
        label.textColor = color
    }
    
    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
