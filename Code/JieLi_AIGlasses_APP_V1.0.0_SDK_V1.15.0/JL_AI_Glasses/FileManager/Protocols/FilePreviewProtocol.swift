//
//  FilePreviewProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift

protocol FilePreviewProtocol {
    func getPreviewType(for file: FileResourceModel) -> FilePreviewType
    func previewFile(_ file: FileResourceModel, from viewController: UIViewController)
    func previewFiles(_ files: [FileResourceModel], initialIndex: Int, from viewController: UIViewController)
    func getImagePreviewData(for file: FileResourceModel) -> Observable<Data?>
    func getVideoPreviewInfo(for file: FileResourceModel) -> Observable<VideoPreviewInfo>
}
