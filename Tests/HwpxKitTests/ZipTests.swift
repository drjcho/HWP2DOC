// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

final class ZipTests: XCTestCase {
    // MARK: - Writer and reader round trip

    func testWriterAndReaderRoundTrip() throws {
        let writer = ZipWriter()
        let contents = Data("the quick brown fox".utf8)
        try writer.addEntry(name: "Contents/header.xml", data: contents)
        try writer.addEntry(name: "Contents/section0.xml", data: Data("<hp:sec/>".utf8))
        let archive = writer.build()

        let reader = try ZipReader(data: archive)
        XCTAssertEqual(reader.entryNames, ["Contents/header.xml", "Contents/section0.xml"])
        XCTAssertEqual(try reader.data(forEntry: "Contents/header.xml"), contents)
        XCTAssertEqual(try reader.data(forEntry: "Contents/section0.xml"), Data("<hp:sec/>".utf8))
    }

    func testStoredEntriesRoundTrip() throws {
        let writer = ZipWriter()
        let contents = Data("stored bytes".utf8)
        try writer.addEntry(name: "a.bin", data: contents, compress: false)
        let archive = writer.build()

        let reader = try ZipReader(data: archive)
        XCTAssertEqual(reader.entries.first?.method, ZipMethod.stored)
        XCTAssertEqual(try reader.data(forEntry: "a.bin"), contents)
    }

    func testEmptyArchiveHasNoEntries() throws {
        let archive = ZipWriter().build()
        let reader = try ZipReader(data: archive)
        XCTAssertTrue(reader.entries.isEmpty)
    }

    // MARK: - Reading an archive the system zip tool made

    /// The reader must read an archive the system `zip` tool wrote.
    func testReadsArchiveMadeByTheSystemZipTool() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwpxkit-zip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let payload = Data("<hp:head><hp:beginNum>0</hp:beginNum></hp:head>".utf8)
        let file = directory.appendingPathComponent("header.xml")
        try payload.write(to: file)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = directory
        process.arguments = ["-q", "archive.zip", "header.xml"]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)

        let archive = try Data(contentsOf: directory.appendingPathComponent("archive.zip"))
        let reader = try ZipReader(data: archive)
        XCTAssertEqual(reader.entryNames, ["header.xml"])
        XCTAssertEqual(try reader.data(forEntry: "header.xml"), payload)
    }

    /// The writer's archive must be readable by the system `unzip` tool.
    func testSystemUnzipReadsTheWriterArchive() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwpxkit-unzip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: Data("<hp:head/>".utf8))
        let archive = writer.build()
        try archive.write(to: directory.appendingPathComponent("archive.zip"))

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.currentDirectoryURL = directory
        process.arguments = ["-q", "archive.zip", "-d", "out"]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "the system unzip tool rejected the archive")

        let extracted = try Data(contentsOf: directory.appendingPathComponent("out/Contents/header.xml"))
        XCTAssertEqual(extracted, Data("<hp:head/>".utf8))
    }

    // MARK: - Damaged archives

    func testNotAZipArchive() {
        XCTAssertThrowsError(try ZipReader(data: Data("this is not a zip file at all".utf8))) { error in
            guard case ZipError.notAZipArchive = error else {
                return XCTFail("expected notAZipArchive, got \(error)")
            }
        }
    }

    func testTruncatedArchiveFails() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "a.xml", data: Data(String(repeating: "x", count: 500).utf8))
        let archive = writer.build()
        let truncated = archive.prefix(archive.count / 2)
        XCTAssertThrowsError(try ZipReader(data: truncated))
    }

    func testWrongCRCIsReported() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "a.xml", data: Data("hello".utf8))
        var archive = writer.build()
        // Corrupt the CRC in the local header, which sits at offset 14.
        let crcOffset = 14
        archive[crcOffset] = archive[crcOffset] ^ 0xFF
        let reader = try ZipReader(data: archive)
        XCTAssertThrowsError(try reader.data(forEntry: "a.xml")) { error in
            guard case ZipError.checksumMismatch = error else {
                return XCTFail("expected checksumMismatch, got \(error)")
            }
        }
    }

    func testPathTraversalNameIsRejected() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "../escape.xml", data: Data("x".utf8))
        let archive = writer.build()
        XCTAssertThrowsError(try ZipReader(data: archive)) { error in
            guard case ZipError.unsafeEntryName = error else {
                return XCTFail("expected unsafeEntryName, got \(error)")
            }
        }
    }

    func testAbsoluteNameIsRejected() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "/etc/passwd", data: Data("x".utf8))
        let archive = writer.build()
        XCTAssertThrowsError(try ZipReader(data: archive)) { error in
            guard case ZipError.unsafeEntryName = error else {
                return XCTFail("expected unsafeEntryName, got \(error)")
            }
        }
    }

    func testUnsupportedCompressionMethodIsTyped() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "a.xml", data: Data("x".utf8))
        var archive = writer.build()
        // Method 12 is bzip2, which the reader does not accept. The method
        // sits at offset 8 in the local header and at offset 10 in the central
        // record; both must name the same method.
        archive[8] = 12
        let endOffset = archive.count - 22
        let centralStart = Int(archive[endOffset + 16]) | (Int(archive[endOffset + 17]) << 8)
            | (Int(archive[endOffset + 18]) << 16) | (Int(archive[endOffset + 19]) << 24)
        archive[centralStart + 10] = 12
        let reader = try ZipReader(data: archive)
        XCTAssertThrowsError(try reader.data(forEntry: "a.xml")) { error in
            guard case ZipError.unsupportedCompressionMethod(let method) = error else {
                return XCTFail("expected unsupportedCompressionMethod, got \(error)")
            }
            XCTAssertEqual(method, 12)
        }
    }

    func testZIP64IsDetected() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "a.xml", data: Data("x".utf8))
        var archive = writer.build()
        // A ZIP64 archive carries a locator record with signature 0x07064B50
        // just before the end of central directory record.
        let endOffset = archive.count - 22
        var locator = Data()
        locator.append(uint32: 0x0706_4B50)
        locator.append(uint32: 0)          // disk with the ZIP64 end record
        locator.append(uint64: 0)          // offset of the ZIP64 end record
        locator.append(uint32: 1)          // number of disks
        archive.insert(contentsOf: locator, at: endOffset)
        XCTAssertThrowsError(try ZipReader(data: archive)) { error in
            guard case ZipError.zip64NotSupported = error else {
                return XCTFail("expected zip64NotSupported, got \(error)")
            }
        }
    }

    /// The system `zip` tool with `-fz` writes a ZIP64 archive whose 32 bit end
    /// of central directory record holds 0xFFFFFFFF in the directory offset.
    /// The reader must report the typed ZIP64 error, not a damaged archive.
    func testZIP64ArchiveFromTheSystemZipToolIsDetected() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwpxkit-zip64-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("a.txt")
        try Data("x".utf8).write(to: file)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.currentDirectoryURL = directory
        process.arguments = ["-fz", "sysz64.zip", "a.txt"]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "the system zip tool refused to write the archive")

        let archive = try Data(contentsOf: directory.appendingPathComponent("sysz64.zip"))
        XCTAssertThrowsError(try ZipReader(data: archive)) { error in
            guard case ZipError.zip64NotSupported = error else {
                return XCTFail("expected zip64NotSupported, got \(error)")
            }
        }
    }

    func testEncryptedArchiveIsDetected() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "a.xml", data: Data("x".utf8))
        var archive = writer.build()
        // Set the encryption bit in both the local header and the central record.
        archive[6] |= 0x01
        let endOffset = archive.count - 22
        let centralStart = Int(archive[endOffset + 16]) | (Int(archive[endOffset + 17]) << 8)
            | (Int(archive[endOffset + 18]) << 16) | (Int(archive[endOffset + 19]) << 24)
        archive[centralStart + 8] |= 0x01
        XCTAssertThrowsError(try ZipReader(data: archive)) { error in
            guard case ZipError.encryptionNotSupported = error else {
                return XCTFail("expected encryptionNotSupported, got \(error)")
            }
        }
    }

    // MARK: - Limits

    func testDeclaredOversizeEntryIsRejected() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "big.bin", data: Data("x".utf8))
        var archive = writer.build()
        // The uncompressed size sits at offset 24 in the central directory
        // record, which is what the reader checks the limits against.
        let endOffset = archive.count - 22
        let centralStart = Int(archive[endOffset + 16]) | (Int(archive[endOffset + 17]) << 8)
            | (Int(archive[endOffset + 18]) << 16) | (Int(archive[endOffset + 19]) << 24)
        archive[centralStart + 24] = 0xFF
        archive[centralStart + 25] = 0xFF
        archive[centralStart + 26] = 0xFF
        archive[centralStart + 27] = 0x7F
        XCTAssertThrowsError(
            try ZipReader(
                data: archive,
                limits: ZipLimits(maximumEntrySize: 1024, maximumTotalSize: 1024, maximumEntryCount: 10)
            )
        ) { error in
            guard case ZipError.entryTooLarge = error else {
                return XCTFail("expected entryTooLarge, got \(error)")
            }
        }
    }

    func testTooManyEntriesIsRejected() throws {
        let writer = ZipWriter()
        for index in 0..<5 {
            try writer.addEntry(name: "file\(index).xml", data: Data("x".utf8))
        }
        let archive = writer.build()
        XCTAssertThrowsError(
            try ZipReader(
                data: archive,
                limits: ZipLimits(maximumEntrySize: 1024, maximumTotalSize: 1024, maximumEntryCount: 2)
            )
        ) { error in
            guard case ZipError.tooManyEntries = error else {
                return XCTFail("expected tooManyEntries, got \(error)")
            }
        }
    }
}

private extension Data {
    mutating func append(uint32 value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }

    mutating func append(uint64 value: UInt64) {
        append(uint32: UInt32(value & 0xFFFF_FFFF))
        append(uint32: UInt32(value >> 32))
    }
}
