//
//  SystemFilePickerProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import UniformTypeIdentifiers
import RxSwift
import RswiftResources

// MARK: - Configuration & enums

struct FilePickerConfiguration {
    var allowedContentTypes: [UTType]
    var allowsMultipleSelection: Bool
    var shouldShowFileExtensions: Bool
    var initialDirectory: URL?
    var selectionMode: FilePickerSelectionMode
    var maxSelectionCount: Int?
    var title: String?
    var showsRecents: Bool
    var showsSearch: Bool

    init(
        allowedContentTypes: [UTType] = [.item],
        allowsMultipleSelection: Bool = false,
        shouldShowFileExtensions: Bool = true,
        initialDirectory: URL? = nil,
        selectionMode: FilePickerSelectionMode = .default,
        maxSelectionCount: Int? = nil,
        title: String? = nil,
        showsRecents: Bool = true,
        showsSearch: Bool = true
    ) {
        self.allowedContentTypes = allowedContentTypes
        self.allowsMultipleSelection = allowsMultipleSelection
        self.shouldShowFileExtensions = shouldShowFileExtensions
        self.initialDirectory = initialDirectory
        self.selectionMode = selectionMode
        self.maxSelectionCount = maxSelectionCount
        self.title = title
        self.showsRecents = showsRecents
        self.showsSearch = showsSearch
    }

    static var images: FilePickerConfiguration {
        FilePickerConfiguration(
            allowedContentTypes: [.image],
            allowsMultipleSelection: true,
            maxSelectionCount: 50,
            title: R.string.localizable.selectImage()
        )
    }

    static var videos: FilePickerConfiguration {
        FilePickerConfiguration(
            allowedContentTypes: [.movie],
            allowsMultipleSelection: true,
            maxSelectionCount: 10,
            title: R.string.localizable.selectVideo()
        )
    }

    static var documents: FilePickerConfiguration {
        FilePickerConfiguration(
            allowedContentTypes: [.pdf, .plainText, .rtf],
            allowsMultipleSelection: true,
            title: R.string.localizable.selectDocument()
        )
    }

    static var allFiles: FilePickerConfiguration {
        FilePickerConfiguration(
            allowedContentTypes: [.item],
            allowsMultipleSelection: true,
            title: R.string.localizable.selectFile()
        )
    }

    static func folderConfig() -> FilePickerConfiguration {
        FilePickerConfiguration(
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            title: R.string.localizable.selectFolder()
        )
    }
}

enum FilePickerSelectionMode {
    case `default`
    case open
    case importFile
    case move
    case exportFile
}

enum FilePickerResult {
    case success(files: [SelectedFileInfo])
    case cancelled
    case failed(error: FilePickerError)
}

struct SelectedFileInfo {
    let url: URL
    let name: String
    let size: Int64
    let contentType: String
    let modificationDate: Date?
    let isSecurityScoped: Bool

    var fileExtension: String { (name as NSString).pathExtension }
}

enum FilePickerError: Error {
    case presentationFailed
    case invalidConfiguration
    case accessDenied
    case securityScopeFailed
    case fileNotAccessible
    case maxSelectionExceeded
    case unsupportedFileType
    case systemError(Error)
}

struct FilePickerExtensionConfig {
    var customUTTypes: [String]?
    var maxFileSize: Int64?
    var maxFileSizeMessage: String?
    var allowsHiddenFiles: Bool = false
    var fileFilter: ((URL) -> Bool)?
    var validationHandler: (([URL]) -> FilePickerValidationResult)?
}

enum FilePickerValidationResult {
    case valid
    case invalid(reason: String)
    case partialValid(valid: [URL], invalid: [(url: URL, reason: String)])
}

// MARK: - FilePickerDelegate

protocol FilePickerDelegate: AnyObject {
    func filePickerWillPresent(_ picker: UIDocumentPickerViewController)
    func filePickerDidCancel(_ picker: UIDocumentPickerViewController)
    func filePicker(_ picker: UIDocumentPickerViewController, didSelectFiles urls: [URL])
    func filePicker(_ picker: UIDocumentPickerViewController, didFailWithError error: Error)
    func filePicker(_ picker: UIDocumentPickerViewController, shouldAllowSelectionOf url: URL) -> Bool
}

// MARK: - SystemFilePickerProtocol

protocol SystemFilePickerProtocol {
    func presentFilePicker(
        from viewController: UIViewController,
        configuration: FilePickerConfiguration
    ) -> Observable<FilePickerResult>

    func pickImages(from viewController: UIViewController, maxCount: Int) -> Observable<FilePickerResult>
    func pickVideos(from viewController: UIViewController, maxCount: Int) -> Observable<FilePickerResult>
    func pickDocuments(from viewController: UIViewController, maxCount: Int) -> Observable<FilePickerResult>
    func pickDirectory(from viewController: UIViewController, initialDirectory: URL?) -> Observable<Result<URL, FilePickerError>>
    func presentSavePanel(from viewController: UIViewController, sourceURL: URL, suggestedName: String?) -> Observable<Result<URL, FilePickerError>>
    func exportFiles(from viewController: UIViewController, fileURLs: [URL]) -> Observable<FilePickerResult>

    func startAccessingSecurityScopedResource(_ url: URL) -> Bool
    func stopAccessingSecurityScopedResource(_ url: URL)

    func withSecurityScope<T>(url: URL, action: () throws -> T) rethrows -> T
}
