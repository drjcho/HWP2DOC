// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

final class CRC32Tests: XCTestCase {
    /// The published CRC32 check value for the ASCII string "123456789".
    func testKnownVector() {
        XCTAssertEqual(CRC32.checksum(Data("123456789".utf8)), 0xCBF4_3926)
    }

    func testEmptyInput() {
        XCTAssertEqual(CRC32.checksum(Data()), 0x0000_0000)
    }

    /// The checksum of a whole input must equal the checksum computed by
    /// feeding the same bytes through the streaming update one chunk at a time.
    func testStreamingMatchesWholeInput() {
        let input = Data((0..<1000).map { UInt8($0 % 251) })
        let whole = CRC32.checksum(input)
        for chunkSize in [1, 7, 64, 999] {
            var running = CRC32.Streaming()
            var index = 0
            while index < input.count {
                let end = min(index + chunkSize, input.count)
                running.update(input[index..<end])
                index = end
            }
            XCTAssertEqual(running.finalize(), whole, "chunk size \(chunkSize)")
        }
    }
}
