// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The tags of the records of a binary HWP 5.0 file the reader knows.
enum Hwp5Tag {
    static let idMappings = 17
    static let binData = 18
    static let faceName = 19
    static let borderFill = 20
    static let charShape = 21
    static let tabDef = 22
    static let numbering = 23
    static let bullet = 24
    static let paraShape = 25
    static let style = 26

    static let paraHeader = 66
    static let paraText = 67
    static let paraCharShape = 68
    static let paraLineSeg = 69
    static let paraRangeTag = 70
    static let ctrlHeader = 71
    static let listHeader = 72
    static let pageDef = 73
    static let shapeComponent = 76
    static let table = 77
    static let shapePicture = 85
    static let equation = 88
}

/// One record of a stream, with the records that sit below it.
///
/// A stream is a flat run of records. Every record carries a level, and a
/// record of a deeper level belongs to the record of a shallower level
/// before it. The reader turns the flat run into this tree once, and the
/// parsers walk the tree.
final class Hwp5Node {
    let tag: Int
    let level: Int
    let data: Hwp5Bytes
    var children: [Hwp5Node] = []

    init(tag: Int, level: Int, data: Hwp5Bytes) {
        self.tag = tag
        self.level = level
        self.data = data
    }

    /// The first child with a tag.
    func firstChild(tag: Int) -> Hwp5Node? {
        children.first { $0.tag == tag }
    }

    /// Every node below this one, in the order of the stream.
    func descendants() -> [Hwp5Node] {
        var result: [Hwp5Node] = []
        var pending: [Hwp5Node] = children.reversed()
        while let node = pending.popLast() {
            result.append(node)
            pending.append(contentsOf: node.children.reversed())
        }
        return result
    }

    /// The tree of the records of a stream.
    ///
    /// A record starts with four bytes: ten bits of tag, ten bits of level
    /// and twelve bits of size. A size of 4095 means the real size follows
    /// in the next four bytes. A record that runs past the end of the
    /// stream ends the read, so a cut stream gives what it holds.
    static func tree(of bytes: [UInt8]) -> Hwp5Node {
        let root = Hwp5Node(tag: 0, level: -1, data: Hwp5Bytes([]))
        var stack: [Hwp5Node] = [root]
        var position = 0
        while position + 4 <= bytes.count {
            let header = CompoundFile.le32(bytes, position)
            position += 4
            let tag = Int(header & 0x3FF)
            let level = Int((header >> 10) & 0x3FF)
            var size = Int(header >> 20)
            if size == 0xFFF {
                guard position + 4 <= bytes.count else { break }
                size = Int(CompoundFile.le32(bytes, position))
                position += 4
            }
            guard size >= 0, position + size <= bytes.count else { break }
            let node = Hwp5Node(
                tag: tag,
                level: level,
                data: Hwp5Bytes(Array(bytes[position..<(position + size)]))
            )
            position += size
            while stack.count > 1, let last = stack.last, last.level >= level {
                stack.removeLast()
            }
            stack[stack.count - 1].children.append(node)
            stack.append(node)
        }
        return root
    }
}

/// The bytes of one record, read as little endian numbers.
///
/// A read past the end gives zero. A record of an older version of the
/// format is shorter than a record of a newer one, and the fields it lacks
/// read as zero, which is the value the format means by "not set".
struct Hwp5Bytes {
    let bytes: [UInt8]

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    var count: Int { bytes.count }

    func u8(_ offset: Int) -> Int {
        guard offset >= 0, offset < bytes.count else { return 0 }
        return Int(bytes[offset])
    }

    func i8(_ offset: Int) -> Int {
        guard offset >= 0, offset < bytes.count else { return 0 }
        return Int(Int8(bitPattern: bytes[offset]))
    }

    func u16(_ offset: Int) -> Int {
        CompoundFile.le16(bytes, offset)
    }

    func i16(_ offset: Int) -> Int {
        Int(Int16(truncatingIfNeeded: CompoundFile.le16(bytes, offset)))
    }

    func u32(_ offset: Int) -> Int {
        Int(CompoundFile.le32(bytes, offset))
    }

    func i32(_ offset: Int) -> Int {
        Int(Int32(bitPattern: CompoundFile.le32(bytes, offset)))
    }

    /// The UTF 16 code units from an offset, `count` of them.
    func units(_ offset: Int, count: Int) -> [UInt16] {
        guard offset >= 0, count > 0 else { return [] }
        var result: [UInt16] = []
        result.reserveCapacity(count)
        var position = offset
        for _ in 0..<count {
            guard position + 2 <= bytes.count else { break }
            result.append(UInt16(bytes[position]) | UInt16(bytes[position + 1]) << 8)
            position += 2
        }
        return result
    }

    /// Every UTF 16 code unit of the record.
    func allUnits() -> [UInt16] {
        units(0, count: bytes.count / 2)
    }

    /// A string of `count` UTF 16 code units from an offset.
    func string(_ offset: Int, count: Int) -> String {
        String(decoding: units(offset, count: count), as: UTF16.self)
    }

    /// A string that starts with its length in code units. Returns the
    /// string and the offset of the byte after it.
    func lengthString(_ offset: Int) -> (text: String, next: Int) {
        let length = u16(offset)
        let available = max(0, (bytes.count - offset - 2) / 2)
        let taken = min(length, available)
        return (string(offset + 2, count: taken), offset + 2 + taken * 2)
    }
}

/// The colours of the binary format.
enum Hwp5Color {
    /// The value the format writes for "no colour".
    static let none = 0xFFFF_FFFF

    /// A colour of the format as the red, green and blue number the model
    /// holds. The format stores the red byte first, which reads as the low
    /// byte of a little endian number.
    static func rgb(_ value: Int) -> Int {
        let red = value & 0xFF
        let green = (value >> 8) & 0xFF
        let blue = (value >> 16) & 0xFF
        return red << 16 | green << 8 | blue
    }

    /// The colour, or nil when the format says there is none.
    static func optional(_ value: Int) -> Int? {
        value == none ? nil : rgb(value)
    }
}
