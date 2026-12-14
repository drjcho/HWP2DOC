// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The entry point for reading an HWPX package. Section 6.2.
///
/// The package holds the ZIP container. This type opens it, runs the reader
/// over it and hands back the document and the report.
public enum HwpxPackage {
    /// Reads the package in `data`.
    ///
    /// - Parameters:
    ///   - data: the bytes of the package.
    ///   - password: the password, when the package is protected. The
    ///     password is never logged, stored or written to the report.
    /// - limits: the hostile input limits the container layer enforces.
    /// - xml: the XML parsing seam.
    /// - decryptor: the decryption seam, when the package may be protected.
    /// - deflate: the deflate seam.
    /// - report: filled with what the read found, when the caller wants it.
    /// - Throws: `HwpxError` or `ZipError`.
    ///
    /// The legacy ZIP encryption is the one container failure the reader
    /// gives its own error. It sits in the archive structure itself, so a
    /// password does not open it, and the container rejects it before the
    /// reader sees a part. The boundary maps it, so the caller holds one
    /// typed error for it.
    public static func read(
        data: Data,
        password: String? = nil,
        limits: ZipLimits = .standard,
        xml: XMLParsing = FoundationXMLParser(),
        decryptor: PackageDecryptor? = nil,
        deflate: Deflate = CompressionDeflate(),
        report: inout ConversionReport
    ) throws -> Document {
        // A binary HWP 5.0 file is a compound file and not a ZIP archive.
        // It holds the same document, so it is read into the same model
        // and everything after the read is shared.
        if Hwp5Reader.canRead(data) {
            let result = try Hwp5Reader(data: data, deflate: deflate).read()
            report = result.report
            return result.document
        }
        do {
            let zip = try ZipReader(data: data, deflate: deflate, limits: limits)
            let reader = HwpxReader(
                zip: zip,
                xml: xml,
                decryptor: decryptor,
                password: password
            )
            let result = try reader.read()
            report = result.report
            return result.document
        } catch let error as ZipError {
            if case .encryptionNotSupported = error {
                throw HwpxError.legacyZipEncryption
            }
            throw error
        }
    }

    /// Reads the package in `data` and returns the document only.
    public static func read(data: Data) throws -> Document {
        var report = ConversionReport()
        return try read(data: data, report: &report)
    }
}
