//
//  AIRecordDocxExporter.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/26.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources
import ZIPFoundation

/// 将录音转写会话生成真实 docx 文件。
enum AIRecordDocxExporter {

    static func makeDocxData(session: RecognitionSession, item: AITranslateRecordItem) throws -> Data {
        let documentXML = makeDocumentXML(session: session, item: item)
        let files: [(String, String)] = [
            ("[Content_Types].xml", contentTypesXML),
            ("_rels/.rels", rootRelsXML),
            ("word/_rels/document.xml.rels", documentRelsXML),
            ("word/document.xml", documentXML),
            ("word/settings.xml", settingsXML),
            ("docProps/app.xml", appXML),
            ("docProps/core.xml", coreXML)
        ]

        let archive = try Archive(data: Data(), accessMode: .create)
        for (path, xml) in files {
            let data = Data(xml.utf8)
            try archive.addEntry(
                with: path,
                type: .file,
                uncompressedSize: Int64(data.count),
                compressionMethod: .deflate,
                provider: { position, size in
                    let start = Int(position)
                    let end = min(start + size, data.count)
                    guard start < data.count else { return Data() }
                    return data.subdata(in: start..<end)
                }
            )
        }
        return archive.data ?? Data()
    }

    // MARK: - document.xml

    private static func makeDocumentXML(session: RecognitionSession, item: AITranslateRecordItem) -> String {
        var body = ""
        body += paragraph(text: timeLine(session: session, item: item), size: 28)
        body += paragraph(text: item.title, size: 48)

        var speakerOrder: [String] = []
        var speakerTitles: [String: String] = [:]

        func speakerKey(_ segment: RecognitionSegment) -> String {
            let raw = segment.speaker.trimmingCharacters(in: .whitespacesAndNewlines)
            return raw.isEmpty ? "__empty_speaker__" : raw
        }

        for segment in session.segments {
            let key = speakerKey(segment)
            if !speakerOrder.contains(key) {
                speakerOrder.append(key)
                speakerTitles[key] = R.string.localizable.speakerD(speakerOrder.count)
            }
        }

        var lastSpeakerKey: String?
        for segment in session.segments {
            let key = speakerKey(segment)
            if key != lastSpeakerKey {
                body += paragraph(text: speakerTitles[key] ?? "", size: 28, color: "31A645")
                lastSpeakerKey = key
            }
            body += paragraph(text: segment.sourceText, size: 32)
            if !segment.targetText.isEmpty {
                body += paragraph(text: segment.targetText, size: 32)
            }
        }

        return documentXMLPrefix + body + documentXMLSuffix
    }

    private static func timeLine(session: RecognitionSession, item: AITranslateRecordItem) -> String {
        let duration = formatDuration(Double(session.durationMs) / 1000.0)
        return "\(duration)    \(item.date) \(item.time) · \(item.type.title)"
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    private static func paragraph(text: String, size: Int, color: String = "000000", italic: Bool = false) -> String {
        let style: String
        if italic {
            style = "<w:color w:val=\"\(color)\"/><w:sz w:val=\"\(size)\"/><w:i/>"
        } else {
            style = "<w:color w:val=\"\(color)\"/><w:sz w:val=\"\(size)\"/>"
        }
        let escaped = escapeXML(text)
        return """
        <w:p><w:pPr><w:jc w:val="left"/></w:pPr><w:r><w:rPr>\(style)</w:rPr><w:t>\(escaped)</w:t></w:r></w:p>
        """
    }

    private static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    // MARK: - Fixed XML

    private static let documentXMLPrefix = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>
    """

    private static let documentXMLSuffix = """
    </w:body></w:document>
    """

    private static let contentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/><Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/></Types>
    """

    private static let rootRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/></Relationships>
    """

    private static let documentRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/></Relationships>
    """

    private static let settingsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"></w:settings>
    """

    private static let appXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes"><Application>Microsoft Office Word</Application></Properties>
    """

    private static let coreXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:title></dc:title></cp:coreProperties>
    """
}
