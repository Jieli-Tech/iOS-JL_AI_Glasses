//
//  FileResourceManagerProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift

protocol FileResourceManagerProtocol {
    func importFiles(
        from viewController: UIViewController,
        allowsMultipleSelection: Bool
    ) -> Observable<FileCopyProgress>

    func importFromFolder(
        from viewController: UIViewController,
        incremental: Bool
    ) -> Observable<FileCopyProgress>

    func deleteFile(fileId: String) -> Observable<Void>

    func getStorageUsage() -> Observable<(used: Int64, total: Int64)>
}
