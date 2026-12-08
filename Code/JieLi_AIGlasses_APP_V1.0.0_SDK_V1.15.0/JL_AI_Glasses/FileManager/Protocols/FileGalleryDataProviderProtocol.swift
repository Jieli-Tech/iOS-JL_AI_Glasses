//
//  FileGalleryDataProviderProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

protocol FileGalleryDataProviderProtocol {
    var currentCategory: FileCategory { get }
    var categoryChanged: Observable<FileCategory> { get }
    var fileGroups: Observable<[FileGroup]> { get }

    func setCategory(_ category: FileCategory)
    func filterFilesByCategory(_ files: [FileResourceModel], category: FileCategory) -> [FileResourceModel]
    func groupFilesByDate(_ files: [FileResourceModel]) -> [FileGroup]
    func getFileCategory(_ file: FileResourceModel) -> FileCategory
    func isImageFile(_ file: FileResourceModel) -> Bool
    func isVideoFile(_ file: FileResourceModel) -> Bool
    func isDocumentFile(_ file: FileResourceModel) -> Bool
    func isAudioFile(_ file: FileResourceModel) -> Bool
    func getVideoDuration(_ file: FileResourceModel) -> String?
    func generateThumbnail(for file: FileResourceModel) -> Observable<Data?>
}
