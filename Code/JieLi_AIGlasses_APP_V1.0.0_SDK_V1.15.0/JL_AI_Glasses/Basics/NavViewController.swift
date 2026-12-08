//
//  NavViewController.swift
//
//
//  Created by EzioChan on 2022/10/17.
//  Copyright © 2022 Zhuhai Jieli Technology Co.,Ltd. All rights reserved.
//

import JLLogHelper
import UIKit

class NavViewController: UINavigationController, UIGestureRecognizerDelegate, UINavigationControllerDelegate {

    override func viewDidLoad() {
        super.viewDidLoad()

        interactivePopGestureRecognizer?.delegate = self
        delegate = self

        // 隐藏原生导航栏，使用自定义导航栏
        setNavigationBarHidden(true, animated: false)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        let mask = effectiveTopViewController.supportedInterfaceOrientations
        return mask
    }

    override var shouldAutorotate: Bool {
        let result = effectiveTopViewController.shouldAutorotate
        return result
    }

    /// 获取当前有效的最顶层视图控制器（穿透导航栈和模态呈现）
    private var effectiveTopViewController: UIViewController {
        var top = topViewController ?? self
        while let presented = top.presentedViewController {
            top = presented
        }
        
        if let nav = top as? UINavigationController, let navTop = nav.topViewController {
            top = navTop
        }
        
        return top
    }

    override func popViewController(animated: Bool) -> UIViewController? {
        return super.popViewController(animated: animated)
    }

    func gestureRecognizerShouldBegin(_: UIGestureRecognizer) -> Bool {
        if children.count == 1 {
            return false
        }
        return true
    }

    func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool {
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy _: UIGestureRecognizer) -> Bool {
        return gestureRecognizer.isKind(of: UIScreenEdgePanGestureRecognizer.self)
    }
}

extension UINavigationController {
    func popViewController(count: Int, animated: Bool) {
        let index: Int = children.count - count - 1
        if index >= 0 {
            let vc = children[index]
            popToViewController(vc, animated: animated)
        } else {
            popViewController(animated: animated)
        }
    }
}
