// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The container of a binary HWP 5.0 file.
///
/// A binary HWP file is a compound file: a small file system inside one
/// file, with storages for folders and streams for files. This type reads
/// the streams by their path, such as `DocInfo` or `BodyText/Section0`.
///
/// The reader trusts nothing it reads. Every sector number is checked
/// against the file, and every chain is cut at the number of sectors the
/// file can hold, so a damaged or hostile file ends in an error and not in
/// an endless loop.
struct CompoundFile {
    /// The eight bytes every compound file starts with.
    static let signature: [UInt8] = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]

    /// The largest stream the reader hands out, in bytes.
    static let maximumStreamSize = 1 << 30

    /// Whether the data starts with the signature of a compound file.
    static func isCompoundFile(_ data: Data) -> Bool {
        guard data.count >= signature.count else { return false }
        return Array(data.prefix(signature.count)) == signature
    }

    /// One stream of the file.
    struct Entry {
        let start: UInt32
        let size: Int
    }

    private let bytes: [UInt8]
    private let sectorShift: Int
    private let miniSectorShift: Int
    private let miniCutoff: Int
    private var fat: [UInt32] = []
    private var miniFat: [UInt32] = []
    private var miniStream: [UInt8] = []
    private(set) var entries: [String: Entry] = [:]

    private static let endOfChain: UInt32 = 0xFFFF_FFFA

    init(data: Data) throws {
        bytes = [UInt8](data)
        guard bytes.count >= 512, Array(bytes[0..<8]) == Self.signature else {
            throw HwpxError.malformedHeader("the file is not a compound file")
        }
        let shift = Self.le16(bytes, 30)
        let miniShift = Self.le16(bytes, 32)
        guard shift == 9 || shift == 12, miniShift >= 4, miniShift <= shift else {
            throw HwpxError.malformedHeader("the compound file has a sector size the reader does not know")
        }
        sectorShift = shift
        miniSectorShift = miniShift
        miniCutoff = Int(Self.le32(bytes, 56))

        let firstDirectory = Self.le32(bytes, 48)
        let firstMiniFat = Self.le32(bytes, 60)
        let miniFatCount = Int(Self.le32(bytes, 64))
        var nextDifat = Self.le32(bytes, 68)

        // The table of the sectors that hold the allocation table. The
        // first 109 entries sit in the header, the rest in a chain.
        var difat: [UInt32] = []
        for index in 0..<109 {
            difat.append(Self.le32(bytes, 76 + index * 4))
        }
        let sectorSize = 1 << shift
        let sectorLimit = bytes.count >> shift
        var guardCount = 0
        while nextDifat < Self.endOfChain {
            guardCount += 1
            guard guardCount <= sectorLimit, let offset = offset(ofSector: nextDifat) else {
                throw HwpxError.malformedHeader("the compound file has a damaged sector table")
            }
            let perSector = sectorSize / 4 - 1
            for index in 0..<perSector {
                difat.append(Self.le32(bytes, offset + index * 4))
            }
            nextDifat = Self.le32(bytes, offset + perSector * 4)
        }

        // The allocation table: for every sector, the sector that follows.
        var table: [UInt32] = []
        for sector in difat where sector < Self.endOfChain {
            guard let offset = offset(ofSector: sector) else {
                throw HwpxError.malformedHeader("the compound file has a damaged allocation table")
            }
            for index in 0..<(sectorSize / 4) {
                table.append(Self.le32(bytes, offset + index * 4))
            }
        }
        fat = table

        // The directory: one entry of 128 bytes per storage or stream.
        let directory = try chainBytes(start: firstDirectory, size: nil)
        guard directory.count >= 128 else {
            throw HwpxError.malformedHeader("the compound file has no directory")
        }
        let entryCount = directory.count / 128

        // The root entry holds the stream of the small streams.
        let rootStart = Self.le32(directory, 116)
        let rootSize = Int(Self.le32(directory, 120))
        if rootStart < Self.endOfChain, rootSize > 0 {
            miniStream = try chainBytes(start: rootStart, size: rootSize)
        }
        if miniFatCount > 0, firstMiniFat < Self.endOfChain {
            let raw = try chainBytes(start: firstMiniFat, size: nil)
            var mini: [UInt32] = []
            mini.reserveCapacity(raw.count / 4)
            var position = 0
            while position + 4 <= raw.count {
                mini.append(Self.le32(raw, position))
                position += 4
            }
            miniFat = mini
        }

        // The tree of the directory. Every storage names one child, and the
        // children of one storage hang together as a binary tree of
        // siblings. The walk keeps a list of what it has seen, so a loop in
        // a damaged tree ends the walk.
        var found: [String: Entry] = [:]
        var visited = Set<Int>()
        var pending: [(index: Int, prefix: String)] = []
        let rootChild = Int(Self.le32(directory, 76))
        if rootChild < entryCount { pending.append((rootChild, "")) }
        while let item = pending.popLast() {
            guard item.index < entryCount, visited.insert(item.index).inserted else { continue }
            let base = item.index * 128
            let nameLength = Self.le16(directory, base + 64)
            let unitCount = max(0, min(31, nameLength / 2 - 1))
            var units: [UInt16] = []
            for unit in 0..<unitCount {
                units.append(UInt16(Self.le16(directory, base + unit * 2)))
            }
            let name = String(decoding: units, as: UTF16.self)
            let kind = directory[base + 66]
            let left = Int(Self.le32(directory, base + 68))
            let right = Int(Self.le32(directory, base + 72))
            let child = Int(Self.le32(directory, base + 76))
            let path = item.prefix + name
            if left < entryCount { pending.append((left, item.prefix)) }
            if right < entryCount { pending.append((right, item.prefix)) }
            if kind == 1 {
                if child < entryCount { pending.append((child, path + "/")) }
            } else if kind == 2 {
                found[path] = Entry(
                    start: Self.le32(directory, base + 116),
                    size: Int(Self.le32(directory, base + 120))
                )
            }
        }
        entries = found
    }

    /// The names of the streams, sorted.
    var streamNames: [String] {
        entries.keys.sorted()
    }

    /// The bytes of a stream, or nil when the file has no stream of that
    /// path.
    func stream(_ path: String) throws -> [UInt8]? {
        guard let entry = entries[path] else { return nil }
        guard entry.size <= Self.maximumStreamSize else {
            throw HwpxError.malformedHeader("the stream \(path) is larger than the reader accepts")
        }
        if entry.size == 0 { return [] }
        if entry.size < miniCutoff {
            return try miniChainBytes(start: entry.start, size: entry.size)
        }
        return try chainBytes(start: entry.start, size: entry.size)
    }

    // MARK: - Chains

    private func offset(ofSector sector: UInt32) -> Int? {
        let offset = (Int(sector) + 1) << sectorShift
        guard offset >= 0, offset < bytes.count else { return nil }
        return offset
    }

    /// The bytes of a chain of sectors, cut to `size` when it is given.
    private func chainBytes(start: UInt32, size: Int?) throws -> [UInt8] {
        let sectorSize = 1 << sectorShift
        var result: [UInt8] = []
        if let size { result.reserveCapacity(size) }
        var sector = start
        var steps = 0
        let limit = fat.count + 1
        while sector < Self.endOfChain {
            steps += 1
            guard steps <= limit, let offset = offset(ofSector: sector) else {
                throw HwpxError.malformedHeader("the compound file has a damaged chain of sectors")
            }
            let end = min(offset + sectorSize, bytes.count)
            result.append(contentsOf: bytes[offset..<end])
            if let size, result.count >= size { break }
            guard Int(sector) < fat.count else { break }
            sector = fat[Int(sector)]
        }
        if let size, result.count > size {
            result.removeSubrange(size..<result.count)
        }
        return result
    }

    /// The bytes of a chain of small sectors inside the stream of the root.
    private func miniChainBytes(start: UInt32, size: Int) throws -> [UInt8] {
        let sectorSize = 1 << miniSectorShift
        var result: [UInt8] = []
        result.reserveCapacity(size)
        var sector = start
        var steps = 0
        let limit = miniFat.count + 1
        while sector < Self.endOfChain {
            steps += 1
            let offset = Int(sector) << miniSectorShift
            guard steps <= limit, offset < miniStream.count else {
                throw HwpxError.malformedHeader("the compound file has a damaged chain of small sectors")
            }
            let end = min(offset + sectorSize, miniStream.count)
            result.append(contentsOf: miniStream[offset..<end])
            if result.count >= size { break }
            guard Int(sector) < miniFat.count else { break }
            sector = miniFat[Int(sector)]
        }
        if result.count > size {
            result.removeSubrange(size..<result.count)
        }
        return result
    }

    // MARK: - Numbers

    static func le16(_ bytes: [UInt8], _ offset: Int) -> Int {
        guard offset >= 0, offset + 2 <= bytes.count else { return 0 }
        return Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
    }

    static func le32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= bytes.count else { return 0 }
        return UInt32(bytes[offset])
            | UInt32(bytes[offset + 1]) << 8
            | UInt32(bytes[offset + 2]) << 16
            | UInt32(bytes[offset + 3]) << 24
    }
}
