// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CommonCrypto
import Foundation
import XCTest
@testable import HwpxKit

/// Builds the synthetic protected packages the reader is checked against.
/// Section 6.2, and two edge cases found in review.
///
/// The packages are synthetic: they are built here from the fixture parts,
/// never from a real protected document. Owner decision D9 defers testing
/// with real protected documents.
enum ProtectedPackageBuilder {
    /// The salt the builder uses. It is fixed, so the package is the same
    /// on every run.
    static let salt = Data((0..<16).map { UInt8($0 + 1) })
    /// The initialization vector the builder uses.
    static let initializationVector = Data((0..<16).map { UInt8($0 + 17) })
    /// The iteration count the builder uses.
    static let iterationCount = 1024
    /// The password the builder encrypts with.
    static let password = "correct horse"

    /// The encryption of one part, as the manifest describes it.
    struct Encryption {
        /// The encrypted bytes, as they sit in the archive.
        let encrypted: Data
        /// The manifest element that describes the encryption.
        let manifestEntry: String
        /// The size of the plain part.
        let uncompressedSize: Int
    }

    /// Encrypts a part the way the format does.
    ///
    /// The plain bytes are deflated, the deflated bytes are encrypted, and
    /// the checksum is the SHA 256 of the first 1024 bytes of the deflated
    /// bytes, which is what the specification asks for.
    static func encrypt(
        _ plain: Data,
        path: String,
        password: String,
        algorithm: String = "aes256-cbc"
    ) throws -> Encryption {
        let deflate = CompressionDeflate()
        let deflated = try deflate.deflate(plain)
        let key = try deriveKey(password: password, salt: salt, iterations: iterationCount)
        let encrypted = try AesHelper().encrypt(
            deflated,
            key: key,
            initializationVector: [UInt8](initializationVector)
        )
        let checksum = Data(sha256([UInt8](deflated.prefix(1024))))
        let algorithmName: String
        switch algorithm {
        case "aes256-cbc":
            algorithmName = "http://www.w3.org/2001/04/xmlenc#aes256-cbc"
        default:
            algorithmName = algorithm
        }
        let entry = """
          <manifest:file-entry manifest:full-path="\(path)" manifest:media-type="application/xml" manifest:size="\(plain.count)">
            <manifest:encryption-data manifest:checksum="\(checksum.base64EncodedString())" manifest:checksum-type="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k">
              <manifest:algorithm manifest:algorithm-name="\(algorithmName)" manifest:initialisation-vector="\(initializationVector.base64EncodedString())"/>
              <manifest:key-derivation manifest:key-derivation-name="PBKDF2" manifest:iteration-count="\(iterationCount)" manifest:key-size="32" manifest:salt="\(salt.base64EncodedString())"/>
              <manifest:start-key-generation manifest:start-key-generation-name="http://www.w3.org/2000/09/xmldsig#sha256" manifest:key-size="32"/>
            </manifest:encryption-data>
          </manifest:file-entry>
        """
        return Encryption(encrypted: encrypted, manifestEntry: entry, uncompressedSize: plain.count)
    }

    /// The key the builder encrypts with.
    static func deriveKey(password: String, salt: Data, iterations: Int) throws -> [UInt8] {
        let start = sha256(Array(password.utf8))
        var derived = [UInt8](repeating: 0, count: 32)
        let status = derived.withUnsafeMutableBytes { keyBytes in
            start.withUnsafeBytes { startBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        startBytes.baseAddress,
                        startBytes.count,
                        saltBytes.baseAddress,
                        saltBytes.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                        UInt32(iterations),
                        keyBytes.baseAddress,
                        32
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            throw HwpxError.unsupportedEncryption("the key derivation failed with status \(status)")
        }
        return derived
    }

    /// Builds a protected package.
    ///
    /// - Parameters:
    ///   - parts: the parts to encrypt, by path.
    ///   - mimetype: the mimetype the package carries.
    ///   - distributionDocument: whether the manifest of the package marks it
    ///     as a distribution document.
    static func package(
        parts: [String: Data],
        mimetype: String = "application/hwp+zip",
        distributionDocument: Bool = false
    ) throws -> Data {
        let writer = ZipWriter()
        var entries: [String] = []
        for (path, plain) in parts.sorted(by: { $0.key < $1.key }) {
            let encryption = try encrypt(plain, path: path, password: password)
            try writer.addEntry(name: path, data: encryption.encrypted)
            entries.append(encryption.manifestEntry)
        }
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">
        \(entries.joined(separator: "\n"))
        </manifest:manifest>
        """
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "mimetype", data: Data(mimetype.utf8), compress: false)
        if distributionDocument {
            let content = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <opf:package xmlns:opf="http://www.idpf.org/2007/opf/" version="" unique-identifier="">
              <opf:metadata>
                <opf:title></opf:title>
                <opf:meta name="distribution" content="true"/>
              </opf:metadata>
              <opf:manifest>
                <opf:item id="header" href="header.xml" media-type="application/xml"/>
                <opf:item id="section0" href="section0.xml" media-type="application/xml"/>
              </opf:manifest>
              <opf:spine>
                <opf:itemref idref="header"/>
                <opf:itemref idref="section0"/>
              </opf:spine>
            </opf:package>
            """
            try writer.addEntry(name: "Contents/content.hpf", data: Data(content.utf8))
        }
        return writer.build()
    }
}

/// The mimetype warning and the password path. Section 6.2.
final class PasswordPathTests: XCTestCase {
    // MARK: - Finding 8: the mimetype

    func testAMimetypeThatIsNotTheExpectedOneReadsWithAWarning() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        // The package reads.
        XCTAssertEqual(report.counts.paragraphs, 4)
        // The wrong mimetype is a warning that names the value.
        let entry = report.entries.first { $0.code == "mimetype.unexpected" }
        XCTAssertNotNil(entry)
        XCTAssertEqual(entry?.severity, .warning)
        XCTAssertEqual(entry?.part, "mimetype")
        XCTAssertTrue(entry?.message.contains("application/zip") == true)
    }

    func testTheExpectedMimetypeGivesNoWarning() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        XCTAssertTrue(report.entries.allSatisfy { $0.code != "mimetype.unexpected" })
    }

    func testAPartNamedManifestThatIsNotTheEncryptionFormStillReads() throws {
        // A package may hold a `META-INF/manifest.xml` that is not the
        // encryption form. It names no encrypted part, so the package is not
        // protected and the read continues.
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))
        try writer.addEntry(
            name: "META-INF/manifest.xml",
            data: Data("<?xml version=\"1.0\"?><manifest:manifest xmlns:manifest=\"urn:oasis:names:tc:opendocument:xmlns:manifest:1.0\"/>".utf8)
        )

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(document.sections.count, 1)
    }

    func testAManifestThatIsNotReadableXMLStillReads() throws {
        // A part named `META-INF/manifest.xml` that is not XML cannot name
        // an encrypted part. The package is not protected, so the read
        // continues.
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data("not xml at all".utf8))

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(document.sections.count, 1)
    }

    // MARK: - Finding 5: the password path

    func testAnEncryptedPackageWithNoPasswordGivesPasswordRequired() throws {
        let package = try ProtectedPackageBuilder.package(
            parts: [
                "Contents/header.xml": try FixtureLoader.part("header.xml"),
                "Contents/section0.xml": try FixtureLoader.part("basic.xml"),
            ]
        )
        XCTAssertThrowsError(try read(package)) { error in
            XCTAssertEqual(error as? HwpxError, .passwordRequired)
        }
    }

    func testAnEncryptedPackageWithNoPasswordAndNoDecryptorGivesPasswordRequired() throws {
        let package = try ProtectedPackageBuilder.package(
            parts: [
                "Contents/header.xml": try FixtureLoader.part("header.xml"),
                "Contents/section0.xml": try FixtureLoader.part("basic.xml"),
            ]
        )
        XCTAssertThrowsError(
            try read(package, password: ProtectedPackageBuilder.password)
        ) { error in
            XCTAssertEqual(error as? HwpxError, .passwordRequired)
        }
    }

    func testAnEncryptedPackageWithTheRightPasswordReads() throws {
        let package = try ProtectedPackageBuilder.package(
            parts: [
                "Contents/header.xml": try FixtureLoader.part("header.xml"),
                "Contents/section0.xml": try FixtureLoader.part("basic.xml"),
            ]
        )
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: package,
            password: ProtectedPackageBuilder.password,
            decryptor: CommonCryptoDecryptor(),
            report: &report
        )
        // The document reads the same as the plain package.
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(report.counts.runs, 6)
        XCTAssertEqual(document.sections.count, 1)
    }

    func testAnEncryptedPackageWithTheWrongPasswordGivesWrongPassword() throws {
        let package = try ProtectedPackageBuilder.package(
            parts: [
                "Contents/header.xml": try FixtureLoader.part("header.xml"),
                "Contents/section0.xml": try FixtureLoader.part("basic.xml"),
            ]
        )
        XCTAssertThrowsError(
            try read(package, password: "not the password", decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .wrongPassword)
        }
    }

    func testAnUnsupportedAlgorithmGivesUnsupportedEncryptionAndNamesIt() throws {
        let plain = try FixtureLoader.part("basic.xml")
        let encryption = try ProtectedPackageBuilder.encrypt(
            plain,
            path: "Contents/section0.xml",
            password: ProtectedPackageBuilder.password,
            algorithm: "http://www.w3.org/2001/04/xmlenc#tripledes-cbc"
        )
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/section0.xml", data: encryption.encrypted)
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">
        \(encryption.manifestEntry)
        </manifest:manifest>
        """
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))

        XCTAssertThrowsError(
            try read(writer.build(), password: ProtectedPackageBuilder.password, decryptor: CommonCryptoDecryptor())
        ) { error in
            guard case .unsupportedEncryption(let detail)? = error as? HwpxError else {
                XCTFail("expected unsupportedEncryption, got \(error)")
                return
            }
            // The error names the algorithm it found.
            XCTAssertTrue(detail.contains("tripledes-cbc"), "the detail names the algorithm: \(detail)")
        }
    }

    func testADistributionDocumentGivesDistributionLocked() throws {
        let package = try ProtectedPackageBuilder.package(
            parts: [
                "Contents/header.xml": try FixtureLoader.part("header.xml"),
                "Contents/section0.xml": try FixtureLoader.part("basic.xml"),
            ],
            distributionDocument: true
        )
        XCTAssertThrowsError(
            try read(package, password: ProtectedPackageBuilder.password, decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .distributionLocked)
        }
    }

    func testADistributionDocumentStopsBeforeAnyPartIsRead() throws {
        // The reader stops before it reads a part of the document: the
        // header of this package is not XML at all, and the error is still
        // distributionLocked, not a damaged-XML error.
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: Data("this is not xml".utf8))
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))
        let content = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <opf:package xmlns:opf="http://www.idpf.org/2007/opf/" version="" unique-identifier="">
          <opf:metadata>
            <opf:title></opf:title>
            <opf:meta name="distribution" content="true"/>
          </opf:metadata>
          <opf:manifest>
            <opf:item id="header" href="header.xml" media-type="application/xml"/>
          </opf:manifest>
          <opf:spine>
            <opf:itemref idref="header"/>
          </opf:spine>
        </opf:package>
        """
        try writer.addEntry(name: "Contents/content.hpf", data: Data(content.utf8))

        XCTAssertThrowsError(try read(writer.build())) { error in
            XCTAssertEqual(error as? HwpxError, .distributionLocked)
        }
    }

    func testTheLegacyZipEncryptionHasItsOwnError() throws {
        // The legacy ZIP encryption sits in the archive structure. The reader
        // cannot open it with a password, so it has its own typed error,
        // separate from passwordRequired.
        //
        // A real `zip -P` archive sets the encryption bit in the general
        // purpose flags of both the local file header and the central
        // directory record. The container reads the central directory
        // first, so the bit in the central directory record is the one that
        // rejects the archive, and it does so before the reader sees a
        // part.
        let archive = try legacyEncryptionArchive()

        let marked = markLegacyEncryptionInCentralDirectory(archive)

        XCTAssertThrowsError(
            try read(marked, password: "anything", decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .legacyZipEncryption)
        }
    }

    func testTheLegacyZipEncryptionInALocalHeaderHasItsOwnError() throws {
        // The same encryption, seen the other way: the bit sits in the local
        // file header only, so the container accepts the archive and the
        // reader meets the flag while it reads a part. The user gets the
        // same typed error either way.
        let archive = try legacyEncryptionArchive()

        let marked = markLegacyEncryptionInLocalHeaders(archive)

        XCTAssertThrowsError(
            try read(marked, password: "anything", decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .legacyZipEncryption)
        }
    }

    /// A package that looks like a document, with the parts the reader wants.
    private func legacyEncryptionArchive() throws -> Data {
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))
        return writer.build()
    }

    func testAnIterationCountAboveTheCapIsRejected() throws {
        // The manifest is hostile input: an iteration count above the cap
        // must not make the reader spin. The cap is 1,000,000.
        let plain = try FixtureLoader.part("basic.xml")
        let encryption = try ProtectedPackageBuilder.encrypt(
            plain,
            path: "Contents/section0.xml",
            password: ProtectedPackageBuilder.password
        )
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/section0.xml", data: encryption.encrypted)
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">
        <manifest:file-entry manifest:full-path="Contents/section0.xml" manifest:media-type="application/xml">
          <manifest:encryption-data manifest:checksum="AAAA" manifest:checksum-type="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k">
            <manifest:algorithm manifest:algorithm-name="http://www.w3.org/2001/04/xmlenc#aes256-cbc" manifest:initialisation-vector="\(ProtectedPackageBuilder.initializationVector.base64EncodedString())"/>
            <manifest:key-derivation manifest:key-derivation-name="PBKDF2" manifest:iteration-count="99999999" manifest:key-size="32" manifest:salt="\(ProtectedPackageBuilder.salt.base64EncodedString())"/>
            <manifest:start-key-generation manifest:start-key-generation-name="http://www.w3.org/2000/09/xmldsig#sha256" manifest:key-size="32"/>
          </manifest:encryption-data>
        </manifest:file-entry>
        </manifest:manifest>
        """
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))

        XCTAssertThrowsError(
            try read(writer.build(), password: ProtectedPackageBuilder.password, decryptor: CommonCryptoDecryptor())
        ) { error in
            guard case .unsupportedEncryption(let detail)? = error as? HwpxError else {
                XCTFail("expected unsupportedEncryption, got \(error)")
                return
            }
            XCTAssertTrue(detail.contains("99999999"), "the detail names the count: \(detail)")
        }
    }

    func testTheManifestIsReadBeforeAnyOtherPart() throws {
        // A protected package with no password gives passwordRequired, not a
        // damaged-XML error from the header part. That shows the manifest is
        // read before any other part: the header of this package is not XML
        // at all.
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: Data("this is not xml".utf8))
        let plain = try FixtureLoader.part("basic.xml")
        let encryption = try ProtectedPackageBuilder.encrypt(
            plain,
            path: "Contents/section0.xml",
            password: ProtectedPackageBuilder.password
        )
        try writer.addEntry(name: "Contents/section0.xml", data: encryption.encrypted)
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">
        \(encryption.manifestEntry)
        </manifest:manifest>
        """
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))

        XCTAssertThrowsError(try read(writer.build())) { error in
            XCTAssertEqual(error as? HwpxError, .passwordRequired)
        }
    }


    /// Reads a package with a throwaway report, for the cases that expect
    /// an error.
    private func read(
        _ data: Data,
        password: String? = nil,
        decryptor: PackageDecryptor? = nil
    ) throws -> Document {
        var report = ConversionReport()
        return try HwpxPackage.read(
            data: data,
            password: password,
            decryptor: decryptor,
            report: &report
        )
    }

    /// Sets the encryption bit in the general purpose flags of every local
    /// file header.
    ///
    /// The local file header holds its general purpose flags at offset 6.
    /// Setting a different offset writes into "version needed", and the
    /// flag is never seen, so the archive stays readable and the encryption
    /// goes unnoticed.
    private func markLegacyEncryptionInLocalHeaders(_ archive: Data) -> Data {
        var bytes = [UInt8](archive)
        let encryptionFlag: UInt8 = 0x01

        // The local file headers, in the order they sit in the archive.
        var localOffset = 0
        while localOffset + 30 <= bytes.count, signature(bytes, at: localOffset) == 0x0403_4b50 {
            bytes[localOffset + 6] |= encryptionFlag
            let nameLength = Int(u16(bytes, at: localOffset + 26))
            let extraLength = Int(u16(bytes, at: localOffset + 28))
            let compressedSize = Int(u32(bytes, at: localOffset + 18))
            localOffset += 30 + nameLength + extraLength + compressedSize
        }
        return Data(bytes)
    }

    /// Sets the encryption bit in the general purpose flags of every central
    /// directory record.
    ///
    /// The central directory record holds its general purpose flags at
    /// offset 8, not at offset 6 as the local file header does: the record
    /// carries "version made by" and "version needed" first. A real
    /// `zip -P` archive sets the bit in both structures, and the container
    /// rejects the archive on the central directory record before it reads
    /// a part.
    private func markLegacyEncryptionInCentralDirectory(_ archive: Data) -> Data {
        var bytes = [UInt8](archive)
        let encryptionFlag: UInt8 = 0x01

        // The central directory records, starting where the end of central
        // directory record says they start.
        guard bytes.count >= 22 else { return Data(bytes) }
        let endOffset = bytes.count - 22
        guard signature(bytes, at: endOffset) == 0x0605_4b50 else { return Data(bytes) }
        var centralOffset = Int(u32(bytes, at: endOffset + 16))
        let entryCount = Int(u16(bytes, at: endOffset + 10))
        for _ in 0..<entryCount {
            guard centralOffset + 46 <= bytes.count,
                  signature(bytes, at: centralOffset) == 0x0201_4b50 else { break }
            bytes[centralOffset + 8] |= encryptionFlag
            let nameLength = Int(u16(bytes, at: centralOffset + 28))
            let extraLength = Int(u16(bytes, at: centralOffset + 30))
            let commentLength = Int(u16(bytes, at: centralOffset + 32))
            centralOffset += 46 + nameLength + extraLength + commentLength
        }
        return Data(bytes)
    }

    private func signature(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        guard offset + 4 <= bytes.count else { return 0 }
        return UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private func u16(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        guard offset + 2 <= bytes.count else { return 0 }
        return UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private func u32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        guard offset + 4 <= bytes.count else { return 0 }
        return UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }
}
