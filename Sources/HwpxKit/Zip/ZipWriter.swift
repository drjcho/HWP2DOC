// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The writer for the ZIP container. Section 6.1.
///
/// The writer emits a plain archive with no data descriptors, no ZIP64 and no
/// encryption, so that the reader and the system `zip` tool can both read it.
public final class ZipWriter {
    private struct Record {
        let name: Data
        let method: UInt16
        let crc32: UInt32
        let compressed: Data
        let uncompressedSize: Int
        let dosTime: UInt16
        let dosDate: UInt16
    }

    private var records: [Record] = []
    private let deflate: Deflate

    public init(deflate: Deflate = CompressionDeflate()) {
        self.deflate = deflate
    }

    /// Adds an entry. The name uses forward slashes.
    ///
    /// The entry is deflated, unless the deflated form is not smaller than the
    /// original, in which case the entry is stored. Section 6.1.
    public func addEntry(name: String, data: Data, compress: Bool = true) throws {
        guard let nameData = name.data(using: .utf8) else {
            throw ZipError.invalidData("the entry name is not valid UTF-8")
        }
        var method: UInt16 = ZipMethod.stored
        var payload = data
        if compress {
            let deflated = try deflate.deflate(data)
            if deflated.count < data.count {
                method = ZipMethod.deflated
                payload = deflated
            }
        }
        records.append(
            Record(
                name: nameData,
                method: method,
                crc32: CRC32.checksum(data),
                compressed: payload,
                uncompressedSize: data.count,
                dosTime: 0,
                dosDate: 0x0021
            )
        )
    }

    /// The finished archive.
    public func build() -> Data {
        var output = Data()
        var centralDirectory = Data()
        var offsets: [Int] = []

        for record in records {
            offsets.append(output.count)
            let localHeader = makeLocalHeader(record)
            output.append(localHeader)
            output.append(record.compressed)
        }

        for (index, record) in records.enumerated() {
            centralDirectory.append(makeCentralDirectoryRecord(record, offset: offsets[index]))
        }

        let centralDirectoryOffset = output.count
        output.append(centralDirectory)
        output.append(makeEndOfCentralDirectory(centralDirectorySize: centralDirectory.count, offset: centralDirectoryOffset))
        return output
    }

    private func makeLocalHeader(_ record: Record) -> Data {
        var header = Data()
        header.append(uint32: 0x0403_4B50)
        header.append(uint16: 20)          // version needed
        header.append(uint16: 0x0800)      // flags: a UTF-8 name
        header.append(uint16: record.method)
        header.append(uint16: record.dosTime)
        header.append(uint16: record.dosDate)
        header.append(uint32: record.crc32)
        header.append(uint32: UInt32(record.compressed.count))
        header.append(uint32: UInt32(record.uncompressedSize))
        header.append(uint16: UInt16(record.name.count))
        header.append(uint16: 0)           // extra length
        header.append(record.name)
        return header
    }

    private func makeCentralDirectoryRecord(_ record: Record, offset: Int) -> Data {
        var header = Data()
        header.append(uint32: 0x0201_4B50)
        header.append(uint16: 20)          // version made by
        header.append(uint16: 20)          // version needed
        header.append(uint16: 0x0800)      // flags: a UTF-8 name
        header.append(uint16: record.method)
        header.append(uint16: record.dosTime)
        header.append(uint16: record.dosDate)
        header.append(uint32: record.crc32)
        header.append(uint32: UInt32(record.compressed.count))
        header.append(uint32: UInt32(record.uncompressedSize))
        header.append(uint16: UInt16(record.name.count))
        header.append(uint16: 0)           // extra length
        header.append(uint16: 0)           // comment length
        header.append(uint16: 0)           // disk number
        header.append(uint16: 0)           // internal attributes
        header.append(uint32: 0)           // external attributes
        header.append(uint32: UInt32(offset))
        header.append(record.name)
        return header
    }

    private func makeEndOfCentralDirectory(centralDirectorySize: Int, offset: Int) -> Data {
        var header = Data()
        header.append(uint32: 0x0605_4B50)
        header.append(uint16: 0)           // disk number
        header.append(uint16: 0)           // disk with the central directory
        header.append(uint16: UInt16(records.count))
        header.append(uint16: UInt16(records.count))
        header.append(uint32: UInt32(centralDirectorySize))
        header.append(uint32: UInt32(offset))
        header.append(uint16: 0)           // comment length
        return header
    }
}

private extension Data {
    mutating func append(uint16 value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func append(uint32 value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}
