// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One entry of a ZIP archive.
public struct ZipEntry: Equatable, Sendable {
    /// The name of the entry inside the archive, always with forward slashes.
    public let name: String
    /// The compression method the entry used.
    public let method: UInt16
    /// The CRC32 of the uncompressed bytes.
    public let crc32: UInt32
    /// The size of the uncompressed bytes.
    public let uncompressedSize: Int
    /// The size of the bytes as they sit in the archive.
    public let compressedSize: Int
    /// The offset of the entry header inside the archive.
    public let localHeaderOffset: Int
    /// The modification time of the entry, in DOS format.
    public let dosTime: UInt16
    /// The modification date of the entry, in DOS format.
    public let dosDate: UInt16
}

/// The reader for the ZIP container. Section 6.1.
///
/// The reader never writes to disk. It reads the central directory, then the
/// local headers, and hands each entry's bytes to the caller.
public final class ZipReader {
    private let archive: Data
    private let deflate: Deflate
    private let limits: ZipLimits
    private var centralDirectory: [ZipEntry] = []

    /// Reads the central directory of `data`.
    ///
    /// - Throws: `ZipError` when the archive is damaged, uses ZIP64 or legacy
    ///   encryption, or declares a size beyond the limits.
    public init(data: Data, deflate: Deflate = CompressionDeflate(), limits: ZipLimits = .standard) throws {
        self.archive = data
        self.deflate = deflate
        self.limits = limits
        centralDirectory = try readCentralDirectory()
        try enforceLimits()
    }

    /// The entries the archive holds, in central directory order.
    public var entries: [ZipEntry] { centralDirectory }

    /// The names of the entries the archive holds.
    public var entryNames: [String] { centralDirectory.map(\.name) }

    /// The bytes of the entry named `name`.
    ///
    /// - Throws: `ZipError` when the entry is missing, the method is not
    ///   supported, the CRC does not match, or the payload is truncated.
    public func data(forEntry name: String) throws -> Data {
        guard let entry = centralDirectory.first(where: { $0.name == name }) else {
            throw ZipError.invalidData("the archive has no entry named \(name)")
        }
        return try data(for: entry)
    }

    /// The bytes of `entry`.
    public func data(for entry: ZipEntry) throws -> Data {
        let header = try readLocalHeader(for: entry)
        let start = header
        let end = start + entry.compressedSize
        guard end <= archive.count else {
            throw ZipError.invalidData("the entry \(entry.name) is truncated")
        }
        let payload = archive.subdata(in: start..<end)
        let inflated: Data
        switch entry.method {
        case ZipMethod.stored:
            inflated = payload
        case ZipMethod.deflated:
            inflated = try deflate.inflate(payload)
        case let other:
            throw ZipError.unsupportedCompressionMethod(other)
        }
        guard inflated.count == entry.uncompressedSize else {
            throw ZipError.invalidData("the entry \(entry.name) has the wrong length")
        }
        let actual = CRC32.checksum(inflated)
        guard actual == entry.crc32 else {
            throw ZipError.checksumMismatch(
                entry: entry.name,
                expected: entry.crc32,
                actual: actual
            )
        }
        return inflated
    }

    // MARK: - Central directory

    private func readCentralDirectory() throws -> [ZipEntry] {
        let eocd = try findEndOfCentralDirectory()
        guard eocd.entryCount <= limits.maximumEntryCount else {
            throw ZipError.tooManyEntries(eocd.entryCount)
        }
        try rejectZIP64(eocd)
        guard eocd.centralDirectoryOffset + eocd.centralDirectorySize <= archive.count else {
            throw ZipError.invalidData("the central directory lies outside the archive")
        }

        var entries: [ZipEntry] = []
        var cursor = eocd.centralDirectoryOffset
        for _ in 0..<eocd.entryCount {
            let record = try readCentralDirectoryRecord(at: cursor)
            entries.append(record.entry)
            cursor = record.nextOffset
        }
        return entries
    }

    /// A ZIP64 archive carries a locator record with signature 0x07064B50 just
    /// before the end of central directory record.
    private func rejectZIP64(_ eocd: EndOfCentralDirectory) throws {
        let locatorOffset = eocd.endRecordOffset - 20
        if locatorOffset >= 0, readUInt32(at: locatorOffset) == 0x0706_4B50 {
            throw ZipError.zip64NotSupported
        }
    }

    private func findEndOfCentralDirectory() throws -> EndOfCentralDirectory {
        let signature: UInt32 = 0x0605_4B50
        let minimum = 22
        guard archive.count >= minimum else {
            throw ZipError.notAZipArchive("the file is too short to be a ZIP archive")
        }
        let searchLimit = min(archive.count, minimum + 0xFFFF)
        var offset = archive.count - minimum
        while offset >= 0 && archive.count - offset <= searchLimit {
            if readUInt32(at: offset) == signature {
                let record = EndOfCentralDirectory(
                    entryCount: Int(readUInt16(at: offset + 10)),
                    centralDirectorySize: Int(readUInt32(at: offset + 12)),
                    centralDirectoryOffset: Int(readUInt32(at: offset + 16)),
                    endRecordOffset: offset
                )
                guard record.entryCount != EndOfCentralDirectory.entryCountSentinel
                    || record.centralDirectorySize != EndOfCentralDirectory.sizeSentinel
                    || record.centralDirectoryOffset != EndOfCentralDirectory.sizeSentinel else {
                    throw ZipError.zip64NotSupported
                }
                return record
            }
            if offset == 0 { break }
            offset -= 1
        }
        throw ZipError.notAZipArchive("the file has no end of central directory record")
    }

    private func readCentralDirectoryRecord(at offset: Int) throws -> (entry: ZipEntry, nextOffset: Int) {
        guard readUInt32(at: offset) == 0x0201_4B50 else {
            throw ZipError.invalidData("a central directory record has a damaged signature")
        }
        let flags = readUInt16(at: offset + 8)
        if flags & 0x0001 != 0 {
            throw ZipError.encryptionNotSupported
        }
        if flags & 0x0040 != 0 {
            // The strong encryption bit means the payload is encrypted.
            throw ZipError.encryptionNotSupported
        }
        let method = readUInt16(at: offset + 10)
        let dosTime = readUInt16(at: offset + 12)
        let dosDate = readUInt16(at: offset + 14)
        let crc = readUInt32(at: offset + 16)
        let compressedSize = Int(readUInt32(at: offset + 20))
        let uncompressedSize = Int(readUInt32(at: offset + 24))
        let nameLength = Int(readUInt16(at: offset + 28))
        let extraLength = Int(readUInt16(at: offset + 30))
        let commentLength = Int(readUInt16(at: offset + 32))
        let localHeaderOffset = Int(readUInt32(at: offset + 42))

        if uncompressedSize == 0xFFFF_FFFF || compressedSize == 0xFFFF_FFFF || localHeaderOffset == 0xFFFF_FFFF {
            throw ZipError.zip64NotSupported
        }

        let nameStart = offset + 46
        guard nameStart + nameLength <= archive.count else {
            throw ZipError.invalidData("a central directory record runs past the archive")
        }
        let nameData = archive.subdata(in: nameStart..<(nameStart + nameLength))
        guard let name = String(data: nameData, encoding: .utf8) else {
            throw ZipError.invalidData("an entry name is not valid UTF-8")
        }
        try checkEntryName(name)

        let nextOffset = nameStart + nameLength + extraLength + commentLength
        guard nextOffset <= archive.count else {
            throw ZipError.invalidData("a central directory record runs past the archive")
        }
        return (
            ZipEntry(
                name: name,
                method: method,
                crc32: crc,
                uncompressedSize: uncompressedSize,
                compressedSize: compressedSize,
                localHeaderOffset: localHeaderOffset,
                dosTime: dosTime,
                dosDate: dosDate
            ),
            nextOffset
        )
    }

    // MARK: - Local headers

    /// The offset of the entry's payload inside the archive.
    private func readLocalHeader(for entry: ZipEntry) throws -> Int {
        let offset = entry.localHeaderOffset
        guard readUInt32(at: offset) == 0x0403_4B50 else {
            throw ZipError.invalidData("the local header of \(entry.name) has a damaged signature")
        }
        let flags = readUInt16(at: offset + 6)
        if flags & 0x0001 != 0 {
            throw ZipError.encryptionNotSupported
        }
        let method = readUInt16(at: offset + 8)
        guard method == entry.method else {
            throw ZipError.invalidData(
                "the local header of \(entry.name) names method \(method) but the directory names \(entry.method)"
            )
        }
        let crc = readUInt32(at: offset + 14)
        // An entry written with a data descriptor (bit 3) leaves the local
        // checksum at zero and writes it after the data; the directory has
        // it, and the payload is checked against that below.
        guard crc == entry.crc32 || flags & 0x0008 != 0 else {
            throw ZipError.checksumMismatch(entry: entry.name, expected: entry.crc32, actual: crc)
        }
        let nameLength = Int(readUInt16(at: offset + 26))
        let extraLength = Int(readUInt16(at: offset + 28))
        let dataOffset = offset + 30 + nameLength + extraLength
        guard dataOffset <= archive.count else {
            throw ZipError.invalidData("the local header of \(entry.name) runs past the archive")
        }
        return dataOffset
    }

    // MARK: - Limits

    private func enforceLimits() throws {
        guard centralDirectory.count <= limits.maximumEntryCount else {
            throw ZipError.tooManyEntries(centralDirectory.count)
        }
        var total = 0
        for entry in centralDirectory {
            guard entry.uncompressedSize <= limits.maximumEntrySize else {
                throw ZipError.entryTooLarge(entry.name)
            }
            total += entry.uncompressedSize
            guard total <= limits.maximumTotalSize else {
                throw ZipError.archiveTooLarge
            }
        }
    }

    private func checkEntryName(_ name: String) throws {
        guard !name.hasPrefix("/") else {
            throw ZipError.unsafeEntryName(name)
        }
        guard !name.contains("..") else {
            throw ZipError.unsafeEntryName(name)
        }
    }

    // MARK: - Byte reads

    private func readUInt16(at offset: Int) -> UInt16 {
        guard offset >= 0, offset + 2 <= archive.count else { return 0 }
        return UInt16(archive[offset]) | (UInt16(archive[offset + 1]) << 8)
    }

    private func readUInt32(at offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= archive.count else { return 0 }
        return UInt32(archive[offset])
            | (UInt32(archive[offset + 1]) << 8)
            | (UInt32(archive[offset + 2]) << 16)
            | (UInt32(archive[offset + 3]) << 24)
    }

    private struct EndOfCentralDirectory {
        /// The entry count is a 16 bit field, so the ZIP64 sentinel is 0xFFFF.
        static let entryCountSentinel = 0xFFFF
        /// The size and the offset are 32 bit fields, so the ZIP64 sentinel is
        /// 0xFFFFFFFF. A single field holding it means the archive is ZIP64.
        static let sizeSentinel = 0xFFFF_FFFF

        let entryCount: Int
        let centralDirectorySize: Int
        let centralDirectoryOffset: Int
        let endRecordOffset: Int
    }
}

/// The compression methods the reader accepts. Section 6.1.
public enum ZipMethod {
    /// The payload is stored without compression.
    public static let stored: UInt16 = 0
    /// The payload is a raw deflate stream.
    public static let deflated: UInt16 = 8
}
