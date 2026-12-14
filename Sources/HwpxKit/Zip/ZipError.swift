// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Every failure the container layer can raise. Section 6.1.
public enum ZipError: Error, Equatable {
    /// The bytes are not a ZIP archive at all.
    case notAZipArchive(String)
    /// A structural field is damaged or inconsistent.
    case invalidData(String)
    /// The compression method of an entry is not stored or deflated.
    case unsupportedCompressionMethod(UInt16)
    /// The archive uses the ZIP64 extensions, which this reader does not accept.
    case zip64NotSupported
    /// The archive is encrypted with the legacy ZIP encryption.
    case encryptionNotSupported
    /// The entry name escapes the archive root or is absolute.
    case unsafeEntryName(String)
    /// The archive declares more entries than the limit allows.
    case tooManyEntries(Int)
    /// The entry declares more bytes than the per entry limit allows.
    case entryTooLarge(String)
    /// The archive declares more bytes in total than the limit allows.
    case archiveTooLarge
    /// The stored CRC does not match the bytes that were read.
    case checksumMismatch(entry: String, expected: UInt32, actual: UInt32)
}

/// The limits the reader enforces on hostile input. Section 6.1.
public struct ZipLimits: Sendable, Equatable {
    /// The largest uncompressed size one entry may declare.
    public var maximumEntrySize: Int
    /// The largest uncompressed size the whole archive may declare.
    public var maximumTotalSize: Int
    /// The largest number of entries the archive may declare.
    public var maximumEntryCount: Int

    public init(
        maximumEntrySize: Int = 512 * 1024 * 1024,
        maximumTotalSize: Int = 2 * 1024 * 1024 * 1024,
        maximumEntryCount: Int = 10_000
    ) {
        self.maximumEntrySize = maximumEntrySize
        self.maximumTotalSize = maximumTotalSize
        self.maximumEntryCount = maximumEntryCount
    }

    /// The limits of the reader.
    public static let standard = ZipLimits()
}
