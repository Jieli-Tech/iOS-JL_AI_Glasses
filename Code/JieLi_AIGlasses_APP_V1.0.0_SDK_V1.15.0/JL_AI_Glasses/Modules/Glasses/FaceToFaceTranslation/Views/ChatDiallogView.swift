//
//  ChatDiallogView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RxSwift
import RxCocoa
import RswiftResources

class ChatMessageInfo {
    var title: String
    var titleColor: UIColor
    var original: String
    var originalColor: UIColor = .eHex("#000000", alpha: 0.9)
    var translate: String
    var translateColor: UIColor
    var startTime: Double
    let uid: UUID
    let speaker: FaceToFaceSpeaker

    /// 手机端圆点（绿）
    static let phoneDotColor = UIColor.eHex("#47E45F")
    /// 眼镜端圆点（红）
    static let glassesDotColor = UIColor.eHex("#DB5252")

    init(startTime: Double,
         title: String,
         titleColor: UIColor,
         original: String,
         translate: String,
         translateColor: UIColor,
         uid: UUID = UUID(),
         speaker: FaceToFaceSpeaker = .phone) {
        self.startTime = startTime
        self.title = title
        self.titleColor = titleColor
        self.original = original
        self.translate = translate
        self.translateColor = translateColor
        self.uid = uid
        self.speaker = speaker
    }

    /// 由 FaceToFaceMessage 生成 Cell 模型（说话方决定标题与圆点颜色）
    static func make(from message: FaceToFaceMessage) -> ChatMessageInfo {
        let isPhone = message.speaker == .phone
        let title = isPhone ? R.string.localizable.mobileSide() : R.string.localizable.glassesSide()
        let dotColor = isPhone ? phoneDotColor : glassesDotColor
        let uuid = UUID(uuidString: message.id) ?? UUID()
        return ChatMessageInfo(
            startTime: message.timestamp.timeIntervalSince1970,
            title: title,
            titleColor: dotColor,
            original: message.sourceText,
            translate: message.targetText,
            translateColor: UIColor.eHex("#000000", alpha: 0.5),
            uid: uuid,
            speaker: message.speaker
        )
    }
}

class ChatDialogView: BaseView {
    private let tableView: UITableView = {
        let tv = UITableView()
        tv.register(TranslateSpeakView.self, forCellReuseIdentifier: "TranslateSpeakView")
        tv.separatorStyle = .none
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 60
        tv.keyboardDismissMode = .interactive
        tv.backgroundColor = .clear
        return tv
    }()

    
    let messages = BehaviorRelay<[ChatMessageInfo]>(value: [])
    var tableBag: Disposable?
    var didSelect: ((ChatMessageInfo) -> Void)?
    private var messageList: [ChatMessageInfo] = []

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    override func initData() {
        super.initData()
        messages.bind(to: tableView.rx.items(cellIdentifier: "TranslateSpeakView", cellType: TranslateSpeakView.self)) { _, model, cell in
            cell.selectionStyle = .none // 取消点击高亮效果，但仍保留点击事件
            cell.configTitle(title: model.title, color: model.titleColor)
            cell.configContent(original: model.original, originalColor: model.originalColor, translate: model.translate, translateColor: model.translateColor)
        }.disposed(by: disposeBag)
        
        tableView.rx.modelSelected(ChatMessageInfo.self).subscribe(onNext: { [weak self] model in
            guard let self = self else { return }
            self.didSelect?(model)
            tableView.reloadData()
        }).disposed(by: disposeBag)
        
        // 新消息插入后自动滚到底部
        tableBag = messages
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                guard let tv = self?.tableView else { return }
                let count = tv.numberOfRows(inSection: 0)
                if count > 0 {
                    let index = IndexPath(row: count - 1, section: 0)
                    tv.scrollToRow(at: index, at: .bottom, animated: true)
                }
            })
    }

    // MARK: - 单个 Cell 刷新

    /// 更新指定索引的消息并刷新对应 cell
    func updateMessage(at index: Int, with newInfo: ChatMessageInfo, animation: UITableView.RowAnimation = .none) {
        guard index >= 0, index < messageList.count else { return }
        // 更新本地数组并发射新值
        messageList[index] = newInfo
        messages.accept(messageList)
        // 刷新对应的 cell
        let indexPath = IndexPath(row: index, section: 0)
        tableView.reloadRows(at: [indexPath], with: animation)
    }

    func scrollToIndex(_ index: Int) {
        guard index >= 0, index < messages.value.count else { return }
        let indexPath = IndexPath(row: index, section: 0)
        if let visibleRows = tableView.indexPathsForVisibleRows, let lastVisible = visibleRows.last, indexPath.row > lastVisible.row {
            return
        }
        tableView.scrollToRow(at: indexPath, at: .top, animated: true)
    }

    @MainActor deinit {
        tableBag?.dispose()
    }
}
