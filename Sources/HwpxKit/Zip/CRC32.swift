// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// CRC32 checksum, table driven, polynomial 0xEDB88320. Section 6.1.
public enum CRC32 {
    private static let table: [UInt32] = {
        (0...255).map { index -> UInt32 in
            var value = UInt32(index)
            for _ in 0..<8 {
                value = (value & 1) == 1 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1)
            }
            return value
        }
    }()

    /// The checksum of `data`.
    public static func checksum(_ data: Data) -> UInt32 {
        var running = Streaming()
        running.update(data)
        return running.finalize()
    }

    /// A running CRC32 over bytes that arrive in pieces.
    public struct Streaming {
        private var crc: UInt32 = 0xFFFF_FFFF

        public init() {}

        /// Folds `bytes` into the running checksum.
        public mutating func update<C: Collection>(_ bytes: C) where C.Element == UInt8 {
            for byte in bytes {
                crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
            }
        }

        /// The checksum of everything fed so far.
        public func finalize() -> UInt32 {
            crc ^ 0xFFFF_FFFF
        }
    }
}
