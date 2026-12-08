//
//  FileManagerModule.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift

final class FileManagerModule: FileManagerModuleProtocol {

    static let shared: FileManagerModuleProtocol = FileManagerModule()

    let filePicker: SystemFilePickerProtocol
    let resourceManager: FileResourceManagerProtocol
    let dataInterface: FileDataInterfaceProtocol
    let sortDisplay: FileSortDisplayProtocol
    let galleryDataProvider: FileGalleryDataProviderProtocol
    let gallerySelection: FileGallerySelectionProtocol
    let filePreview: FilePreviewProtocol
    let diffComparator: FileDiffComparatorProtocol
    let repository: FileRepositoryProtocol
    let usbSync: USBFileSyncProtocol

    private init() {
        let repo = FileRepository()
        let copier = FileCopyHelper(sandboxDirectory: repo.sandboxDirectory)
        let picker = SystemFilePicker()
        let data = FileDataInterface(repository: repo)
        let sort = FileSortDisplay()
        let diff = FileDiffComparator(repository: repo)
        let gallery = FileGalleryDataProvider()
        let selection = FileGallerySelection()
        let preview = FilePreviewManager()

        repository = repo
        filePicker = picker
        resourceManager = FileResourceManager(filePicker: picker, fileCopier: copier, dataInterface: data)
        dataInterface = data
        sortDisplay = sort
        galleryDataProvider = gallery
        gallerySelection = selection
        filePreview = preview
        diffComparator = diff
        usbSync = USBFileSyncManager(dataInterface: data, repository: repo)

        selection.dataInterface = data
    }

    // MARK: - Convenience: one-stop import

    func importFilesWithPicker(
        from viewController: UIViewController,
        configuration: FilePickerConfiguration
    ) -> Observable<FileImportResult> {
        filePicker.presentFilePicker(from: viewController, configuration: configuration)
            .flatMap { [weak self] result -> Observable<FileImportResult> in
                guard let self = self else { return Observable.empty() }

                switch result {
                case .success(let files):
                    let urls = files.map { $0.url }
                    return self.importFiles(urls: urls)
                case .cancelled:
                    return Observable.just(.cancelled)
                case .failed(let error):
                    return Observable.just(.failed(error: .pickerError(error)))
                }
            }
    }

    private func importFiles(urls: [URL]) -> Observable<FileImportResult> {
        Observable.create { observer in
            let copier = FileCopyHelper(sandboxDirectory: (self.repository as! FileRepository).sandboxDirectory)
            var success: [FileResourceModel] = []
            var failed: [(url: URL, error: FileImportError)] = []
            let disposeBag = DisposeBag()

            for url in urls {
                copier.copyFile(from: url)
                    .subscribe(onNext: { model in
                        success.append(model)
                    }, onError: { error in
                        failed.append((url: url, error: .copyFailed(error)))
                    })
                    .disposed(by: disposeBag)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if failed.isEmpty {
                    observer.onNext(.success(files: success))
                } else if success.isEmpty {
                    observer.onNext(.failed(error: .copyFailed(NSError(domain: "", code: -1))))
                } else {
                    observer.onNext(.partial(success: success, failed: failed))
                }
                observer.onCompleted()
            }

            return Disposables.create { disposeBag }
        }
    }
}
