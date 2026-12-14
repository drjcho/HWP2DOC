// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CryptoKit
import Foundation
import XCTest
@testable import HwpxKit

/// The encryption manifest, matched on the namespace URI and not on the
/// prefix.
///
/// Hancom writes the manifest with the prefix `odf`:
/// `<odf:manifest xmlns:odf="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">`.
/// The reader matched the attributes by their qualified name, so it found
/// nothing in a real protected document: the package was read as if it were
/// not protected at all, and the encrypted body part was parsed as if it
/// were plain XML.
///
/// The packages here are synthetic: they are built from the fixture parts,
/// never from a real protected document.
final class ManifestNamespaceTests: XCTestCase {
    /// The URI of the ODF manifest namespace.
    private static let manifestNamespace = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"

    // MARK: - The prefix `odf`

    func testAManifestWithTheOdfPrefixGivesPasswordRequired() throws {
        let package = try odfPackage()

        XCTAssertThrowsError(
            try read(package, password: nil, decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .passwordRequired)
        }
    }

    func testAManifestWithTheOdfPrefixAndTheRightPasswordReads() throws {
        let package = try odfPackage()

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

    func testAManifestWithTheOdfPrefixAndTheWrongPasswordGivesWrongPassword() throws {
        let package = try odfPackage()

        XCTAssertThrowsError(
            try read(package, password: "not the password", decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .wrongPassword)
        }
    }

    /// The prefix of the manifest is not what the reader matches on. The
    /// same document with the prefix `manifest` and with the prefix `odf`
    /// gives the same result.
    func testThePrefixOfTheManifestDoesNotChangeTheResult() throws {
        let odf = try odfPackage()
        let manifest = try manifestPrefixedPackage()

        for package in [odf, manifest] {
            XCTAssertThrowsError(
                try read(package, password: nil, decryptor: CommonCryptoDecryptor())
            ) { error in
                XCTAssertEqual(error as? HwpxError, .passwordRequired)
            }

            var report = ConversionReport()
            let document = try HwpxPackage.read(
                data: package,
                password: ProtectedPackageBuilder.password,
                decryptor: CommonCryptoDecryptor(),
                report: &report
            )
            XCTAssertEqual(report.counts.paragraphs, 4)
            XCTAssertEqual(document.sections.count, 1)
        }
    }

    /// The attributes are matched on the namespace URI, so an attribute in
    /// another namespace is not the attribute the reader looks for. A
    /// manifest whose `full-path` attribute is in another namespace names no
    /// encrypted part, so the package is not protected.
    func testAnAttributeInAnotherNamespaceIsNotTheAttributeTheReaderLooksFor() throws {
        let package = try odfPackage(
            fullPathNamespace: "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0-wrong"
        )

        // The manifest names no encrypted part, so the reader reads the
        // package as if it were not protected. The body part is still
        // encrypted, so the read fails on the damaged part.
        XCTAssertThrowsError(
            try read(package, password: ProtectedPackageBuilder.password, decryptor: CommonCryptoDecryptor())
        ) { error in
            guard case .malformedSection = error as? HwpxError else {
                return XCTFail("the reader did not report the damaged part: \(error)")
            }
        }
    }

    // MARK: - The package

    /// The declarations are read from the manifest with a parser of their
    /// own, so a hostile manifest must not make that parser work. An
    /// external entity is not resolved, and the nesting is capped, so the
    /// manifest names no encrypted part and the read fails on the damaged
    /// body part instead.
    func testAHostileManifestNamesNoEncryptedPart() throws {
        // The entity points at a file that holds a path of a part. If the
        // parser resolved it, the manifest would name that part and the
        // package would look protected.
        let secret = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-manifest-secret.txt")
        try Data("Contents/section0.xml".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }

        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE odf:manifest [<!ENTITY xxe SYSTEM "\(secret.path)">]>
        <odf:manifest xmlns:odf="\(Self.manifestNamespace)">
        <odf:file-entry odf:full-path="&xxe;" odf:media-type="application/xml"/>
        </odf:manifest>
        """
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        // The entity was not resolved, so the manifest names no encrypted
        // part and the package is not protected. The body part reads as the
        // plain fixture.
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: writer.build(),
            decryptor: CommonCryptoDecryptor(),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(document.sections.count, 1)
    }

    /// The attributes are matched on the namespace URI, so an attribute
    /// whose prefix binds to the manifest namespace is the attribute the
    /// reader looks for, whatever the prefix is and whether or not an
    /// element uses it.
    func testAnAttributePrefixBoundToTheManifestNamespaceIsMatched() throws {
        let package = try package(prefix: "odf", fullPathNamespace: nil, attributePrefix: "m")

        XCTAssertThrowsError(
            try read(package, password: nil, decryptor: CommonCryptoDecryptor())
        ) { error in
            XCTAssertEqual(error as? HwpxError, .passwordRequired)
        }
    }

    /// Builds a protected package whose manifest uses the given prefix.
    ///
    /// - Parameters:
    ///   - prefix: the prefix the manifest binds.
    ///   - fullPathNamespace: the namespace of the `full-path` attribute,
    ///     which is the manifest namespace unless a test moves it.
    private func odfPackage(fullPathNamespace: String? = nil) throws -> Data {
        try package(prefix: "odf", fullPathNamespace: fullPathNamespace)
    }

    /// Builds a protected package whose manifest uses the prefix `manifest`.
    private func manifestPrefixedPackage() throws -> Data {
        try package(prefix: "manifest", fullPathNamespace: nil)
    }

    /// Builds a protected package, with the manifest written the way the
    /// writer of the format writes it.
    ///
    /// The body part is encrypted the way the format encrypts it, and the
    /// manifest describes the encryption with the given prefix. The prefix
    /// is bound to the ODF manifest namespace, so the document is the same
    /// whatever the prefix is.
    ///
    /// - Parameters:
    ///   - prefix: the prefix the manifest binds and its elements use.
    ///   - fullPathNamespace: the namespace of the `full-path` attribute,
    ///     which is the manifest namespace unless a test moves it.
    ///   - attributePrefix: the prefix of the attributes of the file entry.
    ///     It is bound to the manifest namespace as well, so it names the
    ///     same attributes under another prefix.
    private func package(
        prefix: String,
        fullPathNamespace: String?,
        attributePrefix: String? = nil
    ) throws -> Data {
        let plain = try FixtureLoader.part("basic.xml")
        let encrypted = try encrypt(plain)

        // The `full-path` attribute carries the path of the part. When the
        // test moves it to another namespace, the attribute is written in
        // that namespace and the prefix the manifest binds stays as it is.
        // The prefix the attributes of the file entry use. It is bound to
        // the manifest namespace as well, so it names the same attributes
        // under another prefix.
        let attributePrefix = attributePrefix ?? prefix
        let attributeBinding = attributePrefix == prefix
            ? ""
            : " xmlns:\(attributePrefix)=\"\(Self.manifestNamespace)\""

        // The `full-path` attribute carries the path of the part. When the
        // test moves it to another namespace, the attribute is written in
        // that namespace and the prefix the manifest binds stays as it is.
        let fullPathAttribute: String
        if let fullPathNamespace {
            fullPathAttribute = #"xmlns:other="\#(fullPathNamespace)" other:full-path="Contents/section0.xml""#
        } else {
            fullPathAttribute = #"\#(attributePrefix):full-path="Contents/section0.xml""#
        }

        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <\(prefix):manifest xmlns:\(prefix)="\(Self.manifestNamespace)"\(attributeBinding) \(prefix):version="1.3">
        <\(prefix):file-entry \(fullPathAttribute) \(attributePrefix):media-type="application/xml" \(attributePrefix):size="\(plain.count)">
          <\(prefix):encryption-data \(attributePrefix):checksum="\(checksum(of: plain).base64EncodedString())" \(attributePrefix):checksum-type="\(Self.manifestNamespace)#sha256-1k">
            <\(prefix):algorithm \(attributePrefix):algorithm-name="http://www.w3.org/2001/04/xmlenc#aes256-cbc" \(attributePrefix):initialisation-vector="\(ProtectedPackageBuilder.initializationVector.base64EncodedString())"/>
            <\(prefix):key-derivation \(attributePrefix):key-derivation-name="PBKDF2" \(attributePrefix):iteration-count="\(ProtectedPackageBuilder.iterationCount)" \(attributePrefix):key-size="32" \(attributePrefix):salt="\(ProtectedPackageBuilder.salt.base64EncodedString())"/>
            <\(prefix):start-key-generation \(attributePrefix):start-key-generation-name="http://www.w3.org/2000/09/xmldsig#sha256" \(attributePrefix):key-size="32"/>
          </\(prefix):encryption-data>
        </\(prefix):file-entry>
        </\(prefix):manifest>
        """

        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/section0.xml", data: encrypted)
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        return writer.build()
    }

    /// Encrypts a part the way the format encrypts it: the plain bytes are
    /// deflated, the deflated bytes are encrypted with the derived key.
    private func encrypt(_ plain: Data) throws -> Data {
        let deflated = try CompressionDeflate().deflate(plain)
        let key = try ProtectedPackageBuilder.deriveKey(
            password: ProtectedPackageBuilder.password,
            salt: ProtectedPackageBuilder.salt,
            iterations: ProtectedPackageBuilder.iterationCount
        )
        return try AesHelper().encrypt(
            deflated,
            key: key,
            initializationVector: [UInt8](ProtectedPackageBuilder.initializationVector)
        )
    }

    /// The checksum of a part: the SHA 256 of the first 1024 bytes of the
    /// deflated bytes.
    private func checksum(of plain: Data) -> Data {
        guard let deflated = try? CompressionDeflate().deflate(plain) else { return Data() }
        return Data(sha256([UInt8](deflated.prefix(1024))))
    }

    /// Reads a package with a throwaway report, for the cases that expect
    /// an error.
    private func read(
        _ data: Data,
        password: String?,
        decryptor: PackageDecryptor?
    ) throws -> Document {
        var report = ConversionReport()
        return try HwpxPackage.read(
            data: data,
            password: password,
            decryptor: decryptor,
            report: &report
        )
    }
}
