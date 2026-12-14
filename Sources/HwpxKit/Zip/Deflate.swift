// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Compression
import Foundation

/// The deflate seam over the Compression framework. Section 4, platform seams.
///
/// ZIP stores a raw deflate stream, which is what `COMPRESSION_ZLIB` reads and
/// writes without a zlib or gzip wrapper.
public protocol Deflate {
    /// Compresses `data` into a raw deflate stream.
    func deflate(_ data: Data) throws -> Data
    /// Inflates a raw deflate stream.
    func inflate(_ data: Data) throws -> Data
}

/// The Compression framework implementation.
public struct CompressionDeflate: Deflate {
    public init() {}

    public func deflate(_ data: Data) throws -> Data {
        try CompressionBridge.run(data, operation: COMPRESSION_STREAM_ENCODE)
    }

    public func inflate(_ data: Data) throws -> Data {
        try CompressionBridge.run(data, operation: COMPRESSION_STREAM_DECODE)
    }
}

enum CompressionBridge {
    static func run(_ input: Data, operation: compression_stream_operation) throws -> Data {
        if input.isEmpty { return Data() }

        let streamPointer = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPointer.deallocate() }
        var stream = compression_stream(
            dst_ptr: UnsafeMutablePointer<UInt8>(bitPattern: 1)!,
            dst_size: 0,
            src_ptr: UnsafePointer<UInt8>(bitPattern: 1)!,
            src_size: 0,
            state: nil
        )
        var status = compression_stream_init(&stream, operation, COMPRESSION_ZLIB)
        guard status == COMPRESSION_STATUS_OK else {
            throw ZipError.invalidData("the compression stream could not be initialized")
        }
        defer { compression_stream_destroy(&stream) }

        let chunkSize = 64 * 1024
        var output = Data()
        try input.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            stream.src_ptr = base
            stream.src_size = raw.count
            var buffer = [UInt8](repeating: 0, count: chunkSize)
            try buffer.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
                guard let outBase = out.bindMemory(to: UInt8.self).baseAddress else { return }
                while true {
                    stream.dst_ptr = outBase
                    stream.dst_size = chunkSize
                    status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                    let produced = chunkSize - stream.dst_size
                    if produced > 0 {
                        output.append(contentsOf: UnsafeRawBufferPointer(rebasing: out[0..<produced]))
                    }
                    if status == COMPRESSION_STATUS_END { break }
                    if status != COMPRESSION_STATUS_OK {
                        throw ZipError.invalidData("the compressed stream is damaged")
                    }
                }
            }
        }
        return output
    }
}
