//
//  AIAuthScanViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import AVFoundation
import JLLogHelper
@preconcurrency import RxCocoa
import RswiftResources
import RxSwift
import SnapKit
import Toast_Swift
import UIKit

/// AI 认证二维码扫描页
final class AIAuthScanViewController: BaseViewController {

    // MARK: - UI 组件

    /// 扫码框边长
    private let scanFrameSize: CGFloat = 260

    private let previewContainer = UIView()
    private let maskLayer = CALayer()
    private let cornerLayer = CAShapeLayer()
    private let scanLine = UIView()
    private let hintLabel = UILabel()
    private let permissionView = UIView()

    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let captureSession = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.jieli.ai_auth_scan.session")
    private let metadataOutput = AVCaptureMetadataOutput()
    private var isSessionConfigured = false
    private var isCheckingCamera = false

    private var scanLineAnim: CABasicAnimation?

    private let viewModel = AIAuthScanViewModel()
    private let capturedCodeSubject = PublishSubject<String>()
    /// 元数据回调代理（非隔离对象，避免主线程隔离一致性警告）
    private lazy var metadataProxy = MetadataDelegateProxy { [weak self] value in
        self?.capturedCodeSubject.onNext(value)
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .eHex("#111118")
        navigationView.bgView.backgroundColor = .eHex("#111118")
        navigationView.titleLab.textColor = .eHex("#FFFFFF")
        navigationView.title = R.string.localizable.aiAuthScan()
        initUI()
        bindViewModel()
        checkCameraPermission()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startSessionIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.captureSession.isRunning {
                self.captureSession.stopRunning()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutMask()
    }

    override func didBecomeActive(_ notification: Notification) {
        super.didBecomeActive(notification)
        // 从系统设置返回后重新检查，授权成功则自动恢复扫码
        guard isViewLoaded, view.window != nil else { return }
        checkCameraPermission()
    }

    // MARK: - UI

    override func initUI() {
        view.addSubview(previewContainer)
        previewContainer.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        // 扫码框四角
        cornerLayer.strokeColor = UIColor.eHex("#7B70DA").cgColor
        cornerLayer.fillColor = UIColor.clear.cgColor
        cornerLayer.lineWidth = 3
        cornerLayer.lineCap = .round
        previewContainer.layer.addSublayer(cornerLayer)

        // 扫描线
        scanLine.backgroundColor = .eHex("#7B70DA")
        scanLine.layer.cornerRadius = 1.5
        previewContainer.addSubview(scanLine)

        // 底部提示
        hintLabel.text = R.string.localizable.alignTheQRCodeInsideTheFrameToScanAutomatically()
        hintLabel.font = UIFont.systemFont(ofSize: 14)
        hintLabel.textColor = .eHex("#FFFFFF", alpha: 0.7)
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 0
        view.addSubview(hintLabel)
        hintLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().multipliedBy(0.5).offset(scanFrameSize / 2 + 34)
            make.left.right.equalToSuperview().inset(30)
        }

        // 权限被拒引导
        permissionView.isHidden = true
        view.addSubview(permissionView)
        permissionView.snp.makeConstraints { make in
            make.edges.equalTo(previewContainer)
        }

        let permTip = UILabel()
        permTip.text = R.string.localizable.cameraPermissionIsDisabledScanningUnavailable()
        permTip.font = UIFont.systemFont(ofSize: 15)
        permTip.textColor = .eHex("#FFFFFF", alpha: 0.85)
        permTip.textAlignment = .center
        permTip.numberOfLines = 0
        permissionView.addSubview(permTip)
        permTip.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(-28)
            make.left.right.equalToSuperview().inset(40)
        }

        let settingBtn = UIButton(type: .system)
        settingBtn.setTitle(R.string.localizable.goToSettings(), for: .normal)
        settingBtn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        settingBtn.setTitleColor(.eHex("#FFFFFF"), for: .normal)
        settingBtn.backgroundColor = .eHex("#7B70DA")
        settingBtn.layer.cornerRadius = 20
        permissionView.addSubview(settingBtn)
        settingBtn.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(permTip.snp.bottom).offset(28)
            make.size.equalTo(CGSize(width: 160, height: 40))
        }
        settingBtn.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.openSystemSettings()
            })
            .disposed(by: disposeBag)
    }

    /// 布局遮罩与扫码框（含扫描线动画路径）
    private func layoutMask() {
        let frame = scanFrameRect()
        // 四角路径
        let len: CGFloat = 26
        let path = UIBezierPath()
        // 左上
        path.move(to: CGPoint(x: frame.minX, y: frame.minY + len))
        path.addLine(to: CGPoint(x: frame.minX, y: frame.minY))
        path.addLine(to: CGPoint(x: frame.minX + len, y: frame.minY))
        // 右上
        path.move(to: CGPoint(x: frame.maxX - len, y: frame.minY))
        path.addLine(to: CGPoint(x: frame.maxX, y: frame.minY))
        path.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + len))
        // 右下
        path.move(to: CGPoint(x: frame.maxX, y: frame.maxY - len))
        path.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY))
        path.addLine(to: CGPoint(x: frame.maxX - len, y: frame.maxY))
        // 左下
        path.move(to: CGPoint(x: frame.minX + len, y: frame.maxY))
        path.addLine(to: CGPoint(x: frame.minX, y: frame.maxY))
        path.addLine(to: CGPoint(x: frame.minX, y: frame.maxY - len))
        cornerLayer.path = path.cgPath

        // 扫描线
        scanLine.frame = CGRect(x: frame.minX + 12, y: frame.minY, width: frame.width - 24, height: 3)
        if scanLineAnim == nil {
            let anim = CABasicAnimation(keyPath: "position.y")
            anim.fromValue = frame.minY
            anim.toValue = frame.maxY
            anim.duration = 1.8
            anim.autoreverses = true
            anim.repeatCount = .infinity
            scanLine.layer.add(anim, forKey: "scanLineAnim")
            scanLineAnim = anim
        }

        // 外围遮罩
        maskLayer.frame = previewContainer.bounds
        let maskPath = UIBezierPath(rect: previewContainer.bounds)
        maskPath.append(UIBezierPath(roundedRect: frame, cornerRadius: 8).reversing())
        let shape = CAShapeLayer()
        shape.path = maskPath.cgPath
        shape.fillRule = .evenOdd
        shape.fillColor = UIColor.eHex("#000000", alpha: 0.55).cgColor
        maskLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        maskLayer.addSublayer(shape)
        if maskLayer.superlayer == nil {
            previewContainer.layer.insertSublayer(maskLayer, at: 0)
        }
    }

    private func scanFrameRect() -> CGRect {
        let x = (previewContainer.bounds.width - scanFrameSize) / 2
        let y = (previewContainer.bounds.height - scanFrameSize) / 2
        return CGRect(x: x, y: y, width: scanFrameSize, height: scanFrameSize)
    }

    // MARK: - ViewModel

    private func bindViewModel() {
        let input = AIAuthScanViewModel.Input(
            capturedCode: capturedCodeSubject.asObservable()
        )
        let output = viewModel.transform(input: input)
        output.toast
            .drive(onNext: { [weak self] text in
                guard let self = self else { return }
                view.makeToast(text, duration: 1.6, position: .center)
            })
            .disposed(by: disposeBag)
        output.alert
            .drive(onNext: { [weak self] alert in
                self?.presentScanErrorAlert(alert)
            })
            .disposed(by: disposeBag)
        output.finish
            .drive(onNext: { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            })
            .disposed(by: disposeBag)
    }

    /// 扫码失败弹窗：确认后恢复扫码，允许用户重试
    private func presentScanErrorAlert(_ alert: AIAuthScanAlert) {
        guard presentedViewController == nil else { return }
        let controller = UIAlertController(
            title: alert.title,
            message: alert.message,
            preferredStyle: .alert
        )
        controller.addAction(UIAlertAction(title: R.string.localizable.oK(), style: .default) { [weak self] _ in
            guard let self = self else { return }
            // 留出短暂冷却，避免同一无效二维码连续触发弹窗
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.metadataProxy.reset()
                self.startSessionIfNeeded()
            }
        })
        present(controller, animated: true)
    }

    // MARK: - 相机与权限

    private func checkCameraPermission() {
        guard !isCheckingCamera else { return }
        switch PermissionManager.shared.status(for: .camera) {
        case .authorized, .limited:
            showPermissionView(false)
            setupSession()
        case .notDetermined:
            isCheckingCamera = true
            PermissionManager.shared.request(.camera) { [weak self] status in
                guard let self = self else { return }
                self.isCheckingCamera = false
                if status.isUsable {
                    self.showPermissionView(false)
                    self.setupSession()
                } else {
                    self.showPermissionView(true)
                }
            }
        case .denied, .restricted:
            showPermissionView(true)
        }
    }

    private func setupSession() {
        guard !isSessionConfigured else {
            startSessionIfNeeded()
            return
        }
        isSessionConfigured = true
        // 在主线程先取出代理，避免在会话队列闭包中访问主隔离属性
        let proxy = metadataProxy
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                DispatchQueue.main.async {
                    self.isSessionConfigured = false
                }
                JLLogManager.logLevel(.ERROR, content: "[AIAuthScan] 相机初始化失败")
                return
            }
            self.captureSession.beginConfiguration()
            guard self.captureSession.canAddInput(input) else {
                self.captureSession.commitConfiguration()
                DispatchQueue.main.async {
                    self.isSessionConfigured = false
                }
                JLLogManager.logLevel(.ERROR, content: "[AIAuthScan] 无法添加相机输入")
                return
            }
            self.captureSession.addInput(input)
            guard self.captureSession.canAddOutput(self.metadataOutput) else {
                self.captureSession.commitConfiguration()
                DispatchQueue.main.async {
                    self.isSessionConfigured = false
                }
                JLLogManager.logLevel(.ERROR, content: "[AIAuthScan] 无法添加扫码输出")
                return
            }
            self.captureSession.addOutput(self.metadataOutput)
            self.metadataOutput.setMetadataObjectsDelegate(proxy, queue: .main)
            self.metadataOutput.metadataObjectTypes = [.qr]
            self.captureSession.commitConfiguration()

            DispatchQueue.main.async {
                let layer = AVCaptureVideoPreviewLayer(session: self.captureSession)
                layer.videoGravity = .resizeAspectFill
                layer.frame = self.previewContainer.bounds
                self.previewContainer.layer.insertSublayer(layer, at: 0)
                self.previewLayer = layer
            }
            self.startSessionIfNeeded()
        }
    }

    private func startSessionIfNeeded() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.captureSession.inputs.isEmpty == false, self.captureSession.isRunning == false {
                self.captureSession.startRunning()
            }
        }
    }

    private func showPermissionView(_ show: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.permissionView.isHidden = !show
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}

// MARK: - 扫码元数据代理

/// 非隔离的代理适配对象：只负责把首个识别到的二维码字符串转发出去
private nonisolated final class MetadataDelegateProxy: NSObject, AVCaptureMetadataOutputObjectsDelegate {

    private let onCode: (String) -> Void
    private var isHandlingCode = false

    init(onCode: @escaping (String) -> Void) {
        self.onCode = onCode
    }

    /// 解除一次性锁定，允许继续识别下一次扫码
    func reset() {
        isHandlingCode = false
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard isHandlingCode == false else { return }
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              obj.type == .qr,
              let value = obj.stringValue else { return }
        isHandlingCode = true
        onCode(value)
    }
}
