//
//  WebPolicyViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/9.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import SnapKit
import SVProgressHUD
import Toast_Swift
import UIKit
import WebKit
import RswiftResources

/// 协议类文档类型
enum PolicyType: Int {
    case userAgreement
    case privacyPolicy

    var title: String {
        switch self {
        case .userAgreement: return R.string.localizable.userServiceAgreement()
        case .privacyPolicy: return R.string.localizable.privacyPolicy()
        }
    }

    /// 文档地址
    ///
    /// 隐私政策由服务端独立托管，统一取 `APIConfiguration.privacyPolicyURL`，勿在别处硬编码。
    var urlString: String {
        switch self {
        case .userAgreement:
            return APIConfiguration.baseURL + "/agreement/user.html"
        case .privacyPolicy:
            return APIConfiguration.privacyPolicyURL
        }
    }
}

/// 协议类文档展示页（WebView）
///
/// 站内地址在当前 WebView 内跳转，站外地址交给系统浏览器打开，
/// 避免用户在协议页里迷路。
final class WebPolicyViewController: BaseViewController {

    private let policyType: PolicyType
    private let webView = WKWebView()

    /// 允许在 WebView 内跳转的域名（取文档自身域名）
    private var allowedHost: String? {
        URL(string: policyType.urlString)?.host
    }

    init(policyType: PolicyType) {
        self.policyType = policyType
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func initUI() {
        super.initUI()
        navigationView.title = policyType.title
        navigationView.bgColor = .eHex("#FFFFFF")
        view.backgroundColor = .eHex("#FFFFFF")

        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.backgroundColor = .eHex("#FFFFFF")
        webView.scrollView.backgroundColor = .eHex("#FFFFFF")

        view.addSubview(webView)
        webView.snp.makeConstraints {
            $0.top.equalTo(navigationView.snp.bottom)
            $0.left.right.bottom.equalToSuperview()
        }

        loadPolicy()
    }

    // MARK: - 加载

    private func loadPolicy() {
        guard let url = URL(string: policyType.urlString) else {
            JLLogManager.logLevel(.ERROR, content: "[WebPolicy] 地址无效: \(policyType.urlString)")
            showLoadFailure(R.string.localizable.failedToLoadThePagePleaseTryAgainLater())
            return
        }
        JLLogManager.logLevel(.DEBUG, content: "[WebPolicy] load: \(policyType.title) url=\(url.absoluteString)")
        webView.load(URLRequest(url: url))
    }

    private func showLoadFailure(_ message: String) {
        SVProgressHUD.dismiss()
        view.makeToast(message, position: .center)
    }
}

// MARK: - WKNavigationDelegate

extension WebPolicyViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        SVProgressHUD.show()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        SVProgressHUD.dismiss()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        JLLogManager.logLevel(.ERROR, content: "[WebPolicy] 加载失败: \(error.localizedDescription)")
        showLoadFailure(R.string.localizable.failedToLoadThePagePleaseTryAgainLater())
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        JLLogManager.logLevel(.ERROR, content: "[WebPolicy] 加载失败(provisional): \(error.localizedDescription)")
        showLoadFailure(R.string.localizable.failedToLoadThePagePleaseTryAgainLater())
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https" {
            // 站内跳转留在 WebView，站外链接交给系统浏览器
            if let host = url.host, host == allowedHost {
                decisionHandler(.allow)
            } else {
                JLLogManager.logLevel(.DEBUG, content: "[WebPolicy] 站外链接交由系统打开: \(url.absoluteString)")
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
            }
            return
        }
        // 非 http(s)（如 tel: / mailto:）一律交给系统处理
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        decisionHandler(.cancel)
    }
}
