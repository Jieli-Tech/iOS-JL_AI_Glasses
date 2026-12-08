//
//  SystemFilePicker.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import UniformTypeIdentifiers
import RxSwift

final class SystemFilePicker: NSObject, SystemFilePickerProtocol {

    private var pendingDelegate: PickerDelegate?

    // MARK: - Present file picker

    func presentFilePicker(
        from viewController: UIViewController,
        configuration: FilePickerConfiguration
    ) -> Observable<FilePickerResult> {
        Observable.create { observer in
            let picker = UIDocumentPickerViewController(
                forOpeningContentTypes: configuration.allowedContentTypes
            )
            picker.allowsMultipleSelection = configuration.allowsMultipleSelection
            picker.modalPresentationStyle = .fullScreen
            picker.shouldShowFileExtensions = configuration.shouldShowFileExtensions
            // 目录提示仅作定位提示；无权限/已失效的 URL 由系统回退到默认位置
            picker.directoryURL = configuration.initialDirectory

            let delegate = PickerDelegate()
            delegate.onResult = { result in observer.onNext(result); observer.onCompleted() }
            picker.delegate = delegate

            self.pendingDelegate = delegate
            viewController.present(picker, animated: true)

            return Disposables.create {
                self.pendingDelegate = nil
            }
        }
    }

    func pickImages(from viewController: UIViewController, maxCount: Int) -> Observable<FilePickerResult> {
        var config = FilePickerConfiguration.images
        config.maxSelectionCount = maxCount
        return presentFilePicker(from: viewController, configuration: config)
    }

    func pickVideos(from viewController: UIViewController, maxCount: Int) -> Observable<FilePickerResult> {
        var config = FilePickerConfiguration.videos
        config.maxSelectionCount = maxCount
        return presentFilePicker(from: viewController, configuration: config)
    }

    func pickDocuments(from viewController: UIViewController, maxCount: Int) -> Observable<FilePickerResult> {
        var config = FilePickerConfiguration.documents
        config.maxSelectionCount = maxCount
        return presentFilePicker(from: viewController, configuration: config)
    }

    func pickDirectory(from viewController: UIViewController, initialDirectory: URL?) -> Observable<Result<URL, FilePickerError>> {
        Observable.create { observer in
            let picker = UIDocumentPickerViewController(
                forOpeningContentTypes: [UTType.folder]
            )
            picker.allowsMultipleSelection = false
            picker.modalPresentationStyle = .fullScreen
            picker.directoryURL = initialDirectory

            let delegate = PickerDelegate()
            delegate.onResult = { result in
                switch result {
                case .success(let files):
                    if let url = files.first?.url {
                        observer.onNext(.success(url))
                    } else {
                        observer.onNext(.failure(.accessDenied))
                    }
                case .cancelled:
                    observer.onNext(.failure(.accessDenied))
                case .failed(let error):
                    observer.onNext(.failure(error))
                }
                observer.onCompleted()
            }
            picker.delegate = delegate
            self.pendingDelegate = delegate
            viewController.present(picker, animated: true)
            return Disposables.create { self.pendingDelegate = nil }
        }
    }

    func presentSavePanel(from viewController: UIViewController, sourceURL: URL, suggestedName: String?) -> Observable<Result<URL, FilePickerError>> {
        Observable.create { observer in
            let picker = UIDocumentPickerViewController(forExporting: [sourceURL], asCopy: true)
            let delegate = PickerDelegate()
            delegate.onResult = { result in
                switch result {
                case .success(let files):
                    if let url = files.first?.url {
                        observer.onNext(.success(url))
                    } else {
                        observer.onNext(.failure(.accessDenied))
                    }
                case .cancelled:
                    observer.onNext(.failure(.accessDenied))
                case .failed(let error):
                    observer.onNext(.failure(error))
                }
                observer.onCompleted()
            }
            picker.delegate = delegate
            self.pendingDelegate = delegate
            viewController.present(picker, animated: true)
            return Disposables.create { self.pendingDelegate = nil }
        }
    }

    func exportFiles(from viewController: UIViewController, fileURLs: [URL]) -> Observable<FilePickerResult> {
        Observable.create { observer in
            let picker = UIDocumentPickerViewController(forExporting: fileURLs, asCopy: true)
            let delegate = PickerDelegate()
            delegate.onResult = { result in observer.onNext(result); observer.onCompleted() }
            picker.delegate = delegate
            self.pendingDelegate = delegate
            viewController.present(picker, animated: true)
            return Disposables.create { self.pendingDelegate = nil }
        }
    }

    // MARK: - Security scope

    func startAccessingSecurityScopedResource(_ url: URL) -> Bool {
        url.startAccessingSecurityScopedResource()
    }

    func stopAccessingSecurityScopedResource(_ url: URL) {
        url.stopAccessingSecurityScopedResource()
    }

    func withSecurityScope<T>(url: URL, action: () throws -> T) rethrows -> T {
        let granted = url.startAccessingSecurityScopedResource()
        defer {
            if granted { url.stopAccessingSecurityScopedResource() }
        }
        return try action()
    }
}

// MARK: - UIDocumentPickerDelegate

private final class PickerDelegate: NSObject, UIDocumentPickerDelegate {
    var onResult: ((FilePickerResult) -> Void)?

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        // 立即消失文件选择器
        // 不在此处做任何文件 I/O 操作（如读取属性），这些交给后台服务处理
        controller.dismiss(animated: false)

        let files = urls.map { url -> SelectedFileInfo in
            SelectedFileInfo(
                url: url,
                name: url.lastPathComponent,
                size: 0,
                contentType: "",
                modificationDate: nil,
                isSecurityScoped: true
            )
        }
        onResult?(.success(files: files))
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        controller.dismiss(animated: false)
        onResult?(.cancelled)
    }
}
