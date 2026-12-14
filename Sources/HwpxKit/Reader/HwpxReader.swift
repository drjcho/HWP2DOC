// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads an HWPX package into the neutral model. Section 6.2.
///
/// The reader opens the ZIP container, reads the header part for the settings
/// and the styles, then reads every body part. It never writes to disk.
public struct HwpxReader {
    private let zip: ZipReader
    private let xml: XMLParsing
    private let decryptor: PackageDecryptor?
    private let password: String?
    private let limits: ZipLimits

    public init(
        zip: ZipReader,
        xml: XMLParsing = FoundationXMLParser(),
        decryptor: PackageDecryptor? = nil,
        password: String? = nil,
        limits: ZipLimits = .standard
    ) {
        self.zip = zip
        self.xml = xml
        self.decryptor = decryptor
        self.password = password
        self.limits = limits
    }

    /// The document and the report the read produced.
    public func read() throws -> (document: Document, report: ConversionReport) {
        var report = ConversionReport()
        var unknown = UnknownElementRecorder()

        // Step 1 of section 6.2: check the mimetype. A different value is a
        // warning, not a failure, so the read continues.
        checkMimetype(report: &report)

        // Step 2 of section 6.2: read the encryption manifest before any
        // other part, so a protected package is detected before a part is
        // parsed.
        let encryption = try readEncryptionManifest(report: &report)

        // A distribution document is protected with a key the user does not
        // hold. The reader stops before it reads a part of the document.
        let manifest = try readManifest(report: &report, encryption: encryption)

        guard zip.entryNames.contains("Contents/header.xml") else {
            throw HwpxError.missingHeader
        }

        let headerData = try partData(named: "Contents/header.xml", report: &report, encryption: encryption)
        let headerParser = HeaderParser(part: "Contents/header.xml")
        var document = try headerParser.parse(data: headerData, xml: xml, unknown: unknown)

        // The manifest says which parts the package holds and in which order
        // the body reads them. The reader never assumes a part is named
        // `section0.xml`. Section 5, rule 5.
        let bodyParts = try sectionParts(manifest: manifest, report: &report)

        var sections: [Section] = []
        for bodyPart in bodyParts {
            let data = try partData(named: bodyPart, report: &report, encryption: encryption)
            let parser = SectionParser(part: bodyPart)
            let parsed = try parser.parseWithHeaders(data: data, xml: xml, document: document, unknown: unknown)
            let properties = SectionPropertiesParser(part: bodyPart)
            let page = try properties.parse(data: data, xml: xml)
            var section = Section(page: page, blocks: parsed.blocks)
            section.headers = parsed.headers.filter { !$0.paragraphs.isEmpty }
            section.footers = parsed.footers.filter { !$0.paragraphs.isEmpty }

            // The header and the footer of a section live in their own parts,
            // which the section properties name.
            for reference in try properties.references(data: data, xml: xml) {
                guard zip.entryNames.contains(reference.partName) else {
                    report.add(
                        severity: .warning,
                        code: "header.part.missing",
                        message: "the package has no part named \(reference.partName)",
                        part: bodyPart
                    )
                    continue
                }
                let partData = try self.partData(named: reference.partName, report: &report, encryption: encryption)
                let partParser = SectionParser(part: reference.partName)
                let paragraphs = try partParser.parse(
                    data: partData,
                    xml: xml,
                    document: document,
                    unknown: unknown
                )
                let headerFooter = HeaderFooter(
                    paragraphs: paragraphs.compactMap { block in
                        if case .paragraph(let paragraph) = block { return paragraph }
                        return nil
                    }
                )
                switch reference.kind {
                case .header:
                    section.headers.append(headerFooter)
                case .footer:
                    section.footers.append(headerFooter)
                }
            }
            sections.append(section)
        }

        document.sections = sections
        document.binaries = try readBinaries(manifest: manifest, report: &report, encryption: encryption)
        reportMissingImages(in: sections, binaries: document.binaries, report: &report)

        unknown.addEntries(to: &report)
        report.counts = document.counts
        return (document, report)
    }

    // MARK: - The mimetype

    /// The mimetype the format requires.
    static let expectedMimetype = "application/hwp+zip"

    /// Checks the mimetype of the package. Section 6.2, step 1.
    ///
    /// A package whose mimetype is not `application/hwp+zip` still reads:
    /// the value is a warning, so the reader records it and continues. A
    /// package with no mimetype part at all is not warned about, because it
    /// holds no value that is wrong.
    private func checkMimetype(report: inout ConversionReport) {
        guard let entry = zip.entries.first(where: { $0.name == "mimetype" }) else { return }
        guard let data = try? zip.data(for: entry) else { return }
        let value = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard value != Self.expectedMimetype else { return }
        report.add(
            severity: .warning,
            code: "mimetype.unexpected",
            message: "the mimetype is \(value.isEmpty ? "empty" : value), not \(Self.expectedMimetype)",
            part: "mimetype"
        )
    }

    // MARK: - Parts

    /// The bytes of one part, decrypted when the package needs it.
    ///
    /// A part the encryption manifest names is decrypted through the
    /// decryption seam before it is parsed. A part the manifest does not
    /// name is read as it sits in the archive.
    private func partData(
        named name: String,
        report: inout ConversionReport,
        encryption: PackageEncryptionManifest
    ) throws -> Data {
        let encrypted = try zip.data(forEntry: name)

        guard let entry = encryption.entry(for: name) else {
            return encrypted
        }
        guard let decryptor else {
            // The package is protected and the caller gave no way to open
            // it.
            throw HwpxError.passwordRequired
        }
        guard let password else {
            throw HwpxError.passwordRequired
        }
        // The descriptor names the algorithm, the key derivation and the
        // checksum. The seam checks them before it calls a primitive, and
        // rejects what the reader does not implement with an error that
        // names what it found.
        return try decryptor.decrypt(
            part: name,
            encrypted: encrypted,
            password: password,
            descriptor: entry.descriptor
        )
    }

    /// The encryption manifest of the package. Section 6.2, step 2.
    ///
    /// The manifest is `META-INF/manifest.xml`, which is never encrypted
    /// itself. It is read before any other part, so a protected package is
    /// detected before a part is parsed and fails with a typed error
    /// instead of a damaged-XML error.
    ///
    /// A package may hold a `META-INF/manifest.xml` that is not the
    /// encryption form. Such a manifest names no encrypted part, so the
    /// package is not protected and the read continues.
    ///
    /// - Throws: `HwpxError.passwordRequired` when the package is protected
    ///   and the caller gave no password, `HwpxError.unsupportedEncryption`
    ///   naming what the manifest names that the reader does not implement.
    private func readEncryptionManifest(report: inout ConversionReport) throws -> PackageEncryptionManifest {
        guard zip.entryNames.contains(PackageEncryptionManifest.partPath) else {
            return PackageEncryptionManifest()
        }
        let data = try partData(named: PackageEncryptionManifest.partPath, report: &report, encryption: PackageEncryptionManifest())
        let manifest: PackageEncryptionManifest
        do {
            manifest = try PackageEncryptionManifestParser().parse(data: data, xml: xml)
        } catch {
            // A part named `META-INF/manifest.xml` that is not readable XML
            // cannot name an encrypted part, so the package is not
            // protected. The read continues; the damaged part is the
            // package's own business.
            return PackageEncryptionManifest()
        }

        guard manifest.hasEncryptedParts else {
            return manifest
        }
        guard password != nil else {
            throw HwpxError.passwordRequired
        }
        guard decryptor != nil else {
            throw HwpxError.passwordRequired
        }
        // The descriptor of every encrypted part is checked now, so an
        // unsupported algorithm is named before any part is decrypted.
        for entry in manifest.entries.values {
            try entry.descriptor.validate()
        }
        return manifest
    }

    /// The manifest of the package.
    ///
    /// A package without a manifest has no declared order and no declared
    /// image paths. The reader falls back to the parts it holds.
    private func readManifest(report: inout ConversionReport, encryption: PackageEncryptionManifest) throws -> PackageManifest {
        guard zip.entryNames.contains(PackageManifest.partPath) else {
            return PackageManifest()
        }
        let data = try partData(named: PackageManifest.partPath, report: &report, encryption: encryption)
        let manifest = try PackageManifestParser().parse(data: data, xml: xml)
        // A distribution document is protected with a key the user does not
        // hold. The reader stops with the typed error, before any part of
        // the document is read.
        if manifest.isDistributionDocument {
            throw HwpxError.distributionLocked
        }
        return manifest
    }

    /// The body parts of the package, in the order the document reads them.
    ///
    /// The spine of the manifest gives the order. A package without a
    /// manifest has no declared order, so the parts that look like body
    /// parts are read in the order the archive lists them.
    ///
    /// - Throws: `HwpxError.missingSection` when the package holds no body
    ///   part at all.
    private func sectionParts(manifest: PackageManifest, report: inout ConversionReport) throws -> [String] {
        let parts: [String]
        if manifest.spine.isEmpty {
            parts = zip.entryNames
                .filter { $0.hasPrefix("Contents/section") && $0.hasSuffix(".xml") }
                .sorted()
        } else {
            parts = manifest.bodyIDs.compactMap { id -> String? in
                guard let href = manifest.path(id) else { return nil }
                return resolve(path: href)
            }
        }
        guard !parts.isEmpty else {
            throw HwpxError.missingSection
        }
        return parts
    }

    /// The path of a part the manifest names.
    ///
    /// The manifest gives the path of a part relative to the folder the
    /// manifest sits in, which is `Contents/`. A package that gives the path
    /// relative to the root of the package is read the same way.
    private func resolve(path href: String) -> String {
        if zip.entryNames.contains(href) { return href }
        let relative = "Contents/\(href)"
        if zip.entryNames.contains(relative) { return relative }
        return href
    }

    /// The images and other binary items the package holds.
    ///
    /// The manifest names the binary items and the path of each one. A
    /// package without a manifest falls back to the parts under `BinData/`.
    private func readBinaries(
        manifest: PackageManifest,
        report: inout ConversionReport,
        encryption: PackageEncryptionManifest
    ) throws -> [String: BinaryItem] {
        var binaries: [String: BinaryItem] = [:]
        let declared = manifest.binaryItems()
        let entries: [(id: String, path: String)]
        if declared.isEmpty {
            // A package without a manifest names no binary items. The
            // format keeps its images under `BinData/`, so the parts there
            // are the binary items.
            entries = zip.entries
                .filter { $0.name.hasPrefix("BinData/") && $0.name.hasSuffix(".bin") }
                .map { (String($0.name.dropFirst("BinData/".count).dropLast(".bin".count)), $0.name) }
        } else {
            entries = declared.values
                .map { ($0.id, resolve(path: $0.path)) }
                .sorted { $0.path < $1.path }
        }
        for entry in entries {
            let id = entry.id
            let path = entry.path
            guard zip.entries.contains(where: { $0.name == path }) else {
                report.add(
                    severity: .loss,
                    code: "image.part.missing",
                    message: "the package has no part named \(path)",
                    part: path
                )
                continue
            }
            do {
                let data = try partData(named: path, report: &report, encryption: encryption)
                // The size of an image is read from its header, before
                // anything decodes it. An image over the limit is a
                // document that asks for too much, so the document is
                // refused with a typed error instead of carrying an
                // image that would cost more memory than it may have.
                try ImageDimensionLimit.check(data)
                binaries[id] = BinaryItem(
                    id: id,
                    path: path,
                    mediaType: declared[id]?.mediaType.isEmpty == false
                        ? declared[id]!.mediaType
                        : Self.mediaType(for: id),
                    data: data
                )
            } catch ZipError.checksumMismatch {
                // A damaged image is a loss, not a fatal error: the picture
                // becomes a placeholder.
                report.add(
                    severity: .loss,
                    code: "image.checksum",
                    message: "the image failed its checksum and was replaced by a placeholder",
                    part: path
                )
                binaries[id] = BinaryItem(
                    id: id,
                    path: path,
                    mediaType: Self.mediaType(for: id),
                    data: Data()
                )
            }
        }
        return binaries
    }

    /// Reports the pictures whose image the package does not hold.
    ///
    /// A picture names its image by the identifier of a binary item. When
    /// the package holds no such item, the picture is a loss the reader
    /// names in the report. Section 6.2, step 5.
    private func reportMissingImages(
        in sections: [Section],
        binaries: [String: BinaryItem],
        report: inout ConversionReport
    ) {
        var reported: Set<String> = []
        for section in sections {
            for binaryID in pictureBinaryIDs(in: section.blocks) where !binaries.keys.contains(binaryID) {
                guard reported.insert(binaryID).inserted else { continue }
                report.add(
                    severity: .loss,
                    code: "image.missing",
                    message: "the picture names the image \(binaryID), which the package does not hold",
                    part: binaryID
                )
            }
        }
    }

    /// The identifiers of the images the pictures of the blocks name.
    private func pictureBinaryIDs(in blocks: [Block]) -> [String] {
        var result: [String] = []
        for block in blocks {
            switch block {
            case .picture(let picture):
                if !picture.binaryID.isEmpty { result.append(picture.binaryID) }
            case .paragraph(let paragraph):
                result.append(contentsOf: pictureBinaryIDs(in: paragraph.inlines))
            case .table(let table):
                for cell in table.cells {
                    for paragraph in cell.paragraphs {
                        result.append(contentsOf: pictureBinaryIDs(in: paragraph.inlines))
                    }
                }
                for paragraphs in table.captions.values {
                    for paragraph in paragraphs {
                        result.append(contentsOf: pictureBinaryIDs(in: paragraph.inlines))
                    }
                }
            case .separator:
                break
            }
        }
        return result
    }

    /// The identifiers of the images the pictures of the inlines name.
    private func pictureBinaryIDs(in inlines: [Inline]) -> [String] {
        var result: [String] = []
        for inline in inlines {
            switch inline {
            case .picture(let picture):
                if !picture.binaryID.isEmpty { result.append(picture.binaryID) }
            case .group(let items):
                result.append(contentsOf: pictureBinaryIDs(in: items))
            case .table(let table):
                for cell in table.cells {
                    for paragraph in cell.paragraphs {
                        result.append(contentsOf: pictureBinaryIDs(in: paragraph.inlines))
                    }
                }
            default:
                break
            }
        }
        return result
    }

    /// The media type of a binary item, from the extension of its identifier.
    ///
    /// A binary id looks like "image1.png" or "bin1.bmp". When the id carries
    /// no extension the item is an unknown blob.
    static func mediaType(for id: String) -> String {
        let ext = (id as NSString).pathExtension.lowercased()
        switch ext {
        case "bmp": return "image/bmp"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "emf": return "image/x-emf"
        case "wmf": return "image/x-wmf"
        default: return "application/octet-stream"
        }
    }
}
