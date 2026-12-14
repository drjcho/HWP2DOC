// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads a binary HWP 5.0 file into the document model.
///
/// A binary HWP file and an HWPX package hold the same document in two
/// ways. This reader and `HwpxReader` fill the same model, so the writers
/// and the self check of the report work the same for both.
///
/// The file is a compound file with these streams:
///
/// - `FileHeader`: the signature, the version and the flags.
/// - `DocInfo`: the fonts, the styles and the shared properties.
/// - `BodyText/Section0` and so on: the text, one stream per section.
/// - `BinData/BIN0001.png` and so on: the pictures.
///
/// The streams of a compressed file are raw deflate streams.
public struct Hwp5Reader {
    private let data: Data
    private let deflate: Deflate

    /// The text every `FileHeader` stream starts with.
    static let signature = "HWP Document File"

    /// The largest stream the reader accepts after it is unpacked.
    static let maximumUnpackedSize = 1 << 30

    public init(data: Data, deflate: Deflate = CompressionDeflate()) {
        self.data = data
        self.deflate = deflate
    }

    /// Whether the data is a compound file, the container of a binary HWP
    /// file.
    public static func canRead(_ data: Data) -> Bool {
        CompoundFile.isCompoundFile(data)
    }

    public func read() throws -> (document: Document, report: ConversionReport) {
        var report = ConversionReport()
        let file = try CompoundFile(data: data)

        guard let header = try file.stream("FileHeader"), header.count >= 40 else {
            throw HwpxError.missingHeader
        }
        let signature = String(decoding: header.prefix(Self.signature.utf8.count), as: UTF8.self)
        guard signature == Self.signature else {
            throw HwpxError.malformedHeader("the file is a compound file but not an HWP document")
        }
        let majorVersion = Int(header[35])
        guard majorVersion == 5 else {
            throw HwpxError.malformedHeader("the HWP file has version \(majorVersion), the reader knows version 5")
        }
        let flags = CompoundFile.le32(header, 36)
        let isCompressed = flags & 0x1 != 0
        if flags & 0x2 != 0 {
            throw HwpxError.unsupportedEncryption("a binary HWP file with a password")
        }
        if flags & 0x4 != 0 {
            throw HwpxError.distributionLocked
        }

        guard let rawDocInfo = try file.stream("DocInfo") else {
            throw HwpxError.missingHeader
        }
        let docInfo = try unpack(rawDocInfo, isCompressed: isCompressed, part: "DocInfo")
        var document = Document()
        let references = Hwp5DocInfoParser.parse(Hwp5Node.tree(of: docInfo), into: &document)

        // The sections, in order, until the file has no stream of the
        // next number.
        var sections: [Section] = []
        var notes: [(part: String, message: String, count: Int)] = []
        var number = 0
        while true {
            let part = "BodyText/Section\(number)"
            guard let raw = try file.stream(part) else { break }
            let bytes = try unpack(raw, isCompressed: isCompressed, part: part)
            var parser = Hwp5BodyParser(
                document: document,
                binaryKeys: references.map(\.key),
                part: part
            )
            let blocks = parser.blocks(of: Hwp5Node.tree(of: bytes))
            var section = Section(page: parser.page, columns: parser.columns, blocks: blocks)
            section.headers = parser.headers
            section.footers = parser.footers
            sections.append(section)
            for (message, count) in parser.notes.sorted(by: { $0.key < $1.key }) {
                notes.append((part, message, count))
            }
            number += 1
        }
        guard !sections.isEmpty else {
            throw HwpxError.missingSection
        }
        document.sections = sections

        // The pictures.
        for reference in references where !reference.key.isEmpty {
            guard let raw = try file.stream(reference.streamPath) else {
                report.add(
                    severity: .loss,
                    code: "image.part.missing",
                    message: "the file has no stream named \(reference.streamPath)",
                    part: reference.streamPath
                )
                continue
            }
            let bytes: [UInt8]
            do {
                bytes = try unpack(
                    raw,
                    isCompressed: reference.isCompressed ?? isCompressed,
                    part: reference.streamPath
                )
            } catch {
                report.add(
                    severity: .loss,
                    code: "image.damaged",
                    message: "the image \(reference.streamPath) could not be unpacked",
                    part: reference.streamPath
                )
                continue
            }
            let imageData = Data(bytes)
            _ = try ImageDimensionLimit.check(imageData)
            document.binaries[reference.key] = BinaryItem(
                id: reference.key,
                path: reference.streamPath,
                mediaType: Self.mediaType(forExtension: reference.fileExtension),
                data: imageData
            )
        }

        for note in notes {
            report.add(
                severity: .warning,
                code: "hwp5.not.carried",
                message: note.message,
                part: note.part,
                count: note.count
            )
        }
        report.counts = document.counts
        return (document, report)
    }

    /// The bytes of a stream, unpacked when the stream is compressed.
    private func unpack(_ bytes: [UInt8], isCompressed: Bool, part: String) throws -> [UInt8] {
        guard isCompressed else { return bytes }
        let unpacked: Data
        do {
            unpacked = try deflate.inflate(Data(bytes))
        } catch {
            throw HwpxError.malformedSection("the stream \(part) could not be unpacked")
        }
        guard unpacked.count <= Self.maximumUnpackedSize else {
            throw HwpxError.malformedSection("the stream \(part) is larger than the reader accepts")
        }
        return [UInt8](unpacked)
    }

    static func mediaType(forExtension value: String) -> String {
        switch value {
        case "bmp": return "image/bmp"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "tif", "tiff": return "image/tiff"
        case "wmf": return "image/x-wmf"
        case "emf": return "image/x-emf"
        default: return "application/octet-stream"
        }
    }
}
