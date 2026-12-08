//
//  FileRepository.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

final class FileRepository: FileRepositoryProtocol {

    private let recordsKey = "com.jieli.filemanager.records"
    private let snapshotKey = "com.jieli.filemanager.snapshot"
    private let importDirectoryName = "Imported"

    var sandboxDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documents.appendingPathComponent(importDirectoryName)
    }

    init() {
        try? FileManager.default.createDirectory(at: sandboxDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Records

    func saveFileRecord(_ model: FileResourceModel) -> Observable<Void> {
        saveFileRecords([model])
    }

    func saveFileRecords(_ models: [FileResourceModel]) -> Observable<Void> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                var allRecords = self.loadAllRecordsFromDisk()
                for model in models {
                    allRecords.removeAll { $0.id == model.id }
                    allRecords.append(model)
                }
                self.saveRecordsToDisk(allRecords)
                DispatchQueue.main.async { observer.onNext(()); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    func fetchFileRecord(fileId: String) -> Observable<FileResourceModel?> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                let records = self.loadAllRecordsFromDisk()
                let record = records.first { $0.id == fileId }
                DispatchQueue.main.async { observer.onNext(record); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    func fetchAllFileRecords() -> Observable<[FileResourceModel]> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                let records = self.loadAllRecordsFromDisk()
                DispatchQueue.main.async { observer.onNext(records); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    func removeFileRecord(fileId: String) -> Observable<Void> {
        Observable.create { observer in
            DispatchQueue.global(qos: .background).async {
                var records = self.loadAllRecordsFromDisk()
                records.removeAll { $0.id == fileId }
                self.saveRecordsToDisk(records)
                DispatchQueue.main.async { observer.onNext(()); observer.onCompleted() }
            }
            return Disposables.create()
        }
    }

    // MARK: - Snapshot

    func saveSnapshot(_ files: [FileResourceModel]) {
        let snapshot = FileSnapshot(
            snapshotDate: Date(),
            files: files,
            sourceIdentifier: "main"
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            let url = snapshotDirectory().appendingPathComponent("latest.json")
            try? data.write(to: url)
            UserDefaults.standard.set(data, forKey: snapshotKey)
        }
    }

    func loadSnapshot() -> [FileResourceModel]? {
        if let data = UserDefaults.standard.data(forKey: snapshotKey),
           let snapshot = try? JSONDecoder().decode(FileSnapshot.self, from: data) {
            return snapshot.files
        }
        return nil
    }

    // MARK: - File system helpers

    func getSandboxFilePath(fileName: String) -> URL {
        sandboxDirectory.appendingPathComponent(fileName)
    }

    func sandboxFileExists(fileName: String) -> Bool {
        let url = getSandboxFilePath(fileName: fileName)
        return FileManager.default.fileExists(atPath: url.path)
    }

    func getSandboxFileSize(fileName: String) -> Int64? {
        let url = getSandboxFilePath(fileName: fileName)
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.size] as? Int64
    }

    // MARK: - Private

    private func loadAllRecordsFromDisk() -> [FileResourceModel] {
        guard let data = UserDefaults.standard.data(forKey: recordsKey),
              let records = try? JSONDecoder().decode([FileResourceModel].self, from: data) else {
            return []
        }
        return records
    }

    private func saveRecordsToDisk(_ records: [FileResourceModel]) {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: recordsKey)
        }
    }

    private func snapshotDirectory() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = documents.appendingPathComponent("snapshots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
