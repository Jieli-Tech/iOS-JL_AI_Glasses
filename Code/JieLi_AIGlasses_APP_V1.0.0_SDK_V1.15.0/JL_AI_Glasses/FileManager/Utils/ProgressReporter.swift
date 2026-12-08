//
//  ProgressReporter.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

final class ProgressReporter {

    func reportCopyProgress(
        files: [URL],
        copyHandler: @escaping (URL) -> Observable<FileResourceModel>
    ) -> Observable<FileCopyProgress> {
        Observable.create { observer in
            let totalFiles = files.count
            guard totalFiles > 0 else {
                observer.onNext(.completed(successCount: 0, failedCount: 0))
                observer.onCompleted()
                return Disposables.create()
            }

            observer.onNext(.started(totalFiles: totalFiles))

            var successCount = 0
            var failedCount = 0
            let queue = DispatchQueue(label: "com.jieli.progressreporter")
            var completedCount = 0
            var totalDisposeBag = DisposeBag()

            for (index, fileURL) in files.enumerated() {
                let fileName = fileURL.lastPathComponent
                let percentage = Double(index) / Double(totalFiles) * 100.0
                observer.onNext(.progress(
                    currentFile: index + 1,
                    totalFiles: totalFiles,
                    fileName: fileName,
                    percentage: percentage
                ))

                copyHandler(fileURL)
                    .subscribe(onNext: { _ in
                        queue.sync { successCount += 1; completedCount += 1 }
                    }, onError: { _ in
                        queue.sync { failedCount += 1; completedCount += 1 }
                    }, onCompleted: {
                        queue.sync {
                            if completedCount >= totalFiles {
                                observer.onNext(.completed(successCount: successCount, failedCount: failedCount))
                                observer.onCompleted()
                            }
                        }
                    })
                    .disposed(by: totalDisposeBag)
            }

            return Disposables.create { totalDisposeBag = DisposeBag() }
        }
    }
}
