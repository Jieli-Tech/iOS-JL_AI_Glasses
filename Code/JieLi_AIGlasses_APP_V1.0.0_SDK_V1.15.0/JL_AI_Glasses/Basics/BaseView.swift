//
//  BaseView.swift
//  IPCLink
//
//  Created by EzioChan on 2023/4/4.
//  Copyright © 2023 Zhuhai Jieli Technology Co.,Ltd. All rights reserved.
//

import RxSwift
import SnapKit
import UIKit
import RswiftResources

protocol BasicViewLiveAble {
    func viewWillLoad()
    func viewWillClose()
}

class BaseView: UIView {
    public let disposeBag = DisposeBag()

    open weak var contextView: UIViewController?

    override public init(frame: CGRect) {
        super.init(frame: frame)
        initData()
        initUI()
    }

    public init() {
        super.init(frame: CGRectZero)
        initData()
        initUI()
    }

    open func initUI() {}

    open func initData() {}

    @available(*, unavailable)
    public required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

class NaviView: BaseView {
    public let bgView = UIView()
    public let leftBtn = UIButton()
    public let rightBtn = UIButton()
    public let titleLab = UILabel()
    open var bgColor = UIColor.eHex("#000000", alpha: 0)

    /// 右侧按钮基础内边距（页面可覆盖，垂直条避让会在此基础上叠加）
    var rightInsetBase: CGFloat = 10 {
        didSet { setNeedsLayout() }
    }
    /// 左侧按钮基础内边距
    var leftInsetBase: CGFloat = 6 {
        didSet { setNeedsLayout() }
    }

    /// 右侧按钮约束（垂直条避让时动态更新）
    private var rightBtnInset: Constraint?
    /// 左侧按钮约束（垂直条位于左侧时动态更新）
    private var leftBtnInset: Constraint?
    /// 最近一次应用的右侧避让宽度，避免重复刷新约束
    private var appliedRightAvoidance: CGFloat = 0
    /// 最近一次应用的左侧避让宽度
    private var appliedLeftAvoidance: CGFloat = 0

    var title: String {
        get {
            titleLab.text ?? ""
        }
        set {
            titleLab.text = newValue
        }
    }

    override func initUI() {
        addSubview(bgView)
        addSubview(leftBtn)
        addSubview(titleLab)
        addSubview(rightBtn)
        bgView.backgroundColor = .white

        rightBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15)
        rightBtn.setTitleColor(.white, for: .normal)
        rightBtn.titleLabel?.adjustsFontSizeToFitWidth = true
        rightBtn.isHidden = true

        leftBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15)
        leftBtn.setTitleColor(.white, for: .normal)
        leftBtn.titleLabel?.adjustsFontSizeToFitWidth = true

        titleLab.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        titleLab.textColor = UIColor.eHex("#242424")
        titleLab.textAlignment = .center
        titleLab.adjustsFontSizeToFitWidth = true

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        leftBtn.snp.makeConstraints { make in
            leftBtnInset = make.left.equalToSuperview().inset(leftInsetBase).constraint
            make.height.equalTo(35)
            make.centerY.equalTo(titleLab.snp.centerY)
        }
        titleLab.snp.makeConstraints { make in
            make.bottom.equalTo(self).inset(6)
            make.height.equalTo(35)
            make.centerX.equalToSuperview()
        }

        rightBtn.snp.makeConstraints { make in
            rightBtnInset = make.right.equalToSuperview().inset(rightInsetBase).constraint
            make.height.equalTo(35)
            make.centerY.equalTo(titleLab.snp.centerY)
        }

        registerVerticalBarTraitChange()
    }

    // MARK: - 垂直条避让

    /// 注册垂直条变化监听（iPhone Duo / iOS 27.1+）
    ///
    /// 自绘导航栏不会被系统纳入垂直条排列，只能在布局阶段
    /// 主动避让系统保留区域，避免按钮与状态栏 / 摄像头区域重合。
    private func registerVerticalBarTraitChange() {
        guard #available(iOS 27.1, *) else { return }
        registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (self: Self, _) in
            self.setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard #available(iOS 27.1, *) else { return }

        // 系统保留区域使用本视图坐标空间，直接作为按钮避让宽度
        let regions = reservedRegions(kind: .occlusion).filter { $0.isActive && !$0.frame.isEmpty }
        var rightAvoidance: CGFloat = 0
        var leftAvoidance: CGFloat = 0
        for region in regions {
            // 只处理窄条状垂直区域，避免把整行状态栏误判为避让目标
            guard region.frame.width < bounds.width * 0.5 else { continue }
            if region.frame.midX > bounds.midX {
                rightAvoidance = max(rightAvoidance, bounds.maxX - region.frame.minX)
            } else {
                leftAvoidance = max(leftAvoidance, region.frame.maxX)
            }
        }

        let rightInset = max(rightInsetBase, rightAvoidance + rightInsetBase)
        let leftInset = max(leftInsetBase, leftAvoidance + leftInsetBase)
        if abs(rightInset - appliedRightAvoidance) > 0.5 {
            appliedRightAvoidance = rightInset
            rightBtnInset?.update(inset: rightInset)
        }
        if abs(leftInset - appliedLeftAvoidance) > 0.5 {
            appliedLeftAvoidance = leftInset
            leftBtnInset?.update(inset: leftInset)
        }
    }
}
