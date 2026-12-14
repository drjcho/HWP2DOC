// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CommonCrypto
import Foundation
@testable import HwpxKit

/// AES 256 CBC encryption, the counterpart of the reader's decryption. Only
/// the tests need it, to build a package to read back.
struct AesHelper {
    init() {}

    func encrypt(_ data: Data, key: [UInt8], initializationVector: [UInt8]) throws -> Data {
        try run(data, key: key, initializationVector: initializationVector, padding: true)
    }

    /// AES CBC without padding, so the NIST SP 800-38A vector applies.
    func encryptRaw(
        _ data: Data,
        key: [UInt8],
        initializationVector: [UInt8],
        padding: Bool
    ) throws -> Data {
        try run(data, key: key, initializationVector: initializationVector, padding: padding)
    }

    private func run(
        _ data: Data,
        key: [UInt8],
        initializationVector: [UInt8],
        padding: Bool
    ) throws -> Data {
        var output = Data()
        var outputLength = data.count + kCCBlockSizeAES128
        var outputBytes = [UInt8](repeating: 0, count: outputLength)

        let options = padding ? CCOptions(kCCOptionPKCS7Padding) : CCOptions(0)
        let status = outputBytes.withUnsafeMutableBytes { outputBytes in
            key.withUnsafeBytes { keyBytes in
                initializationVector.withUnsafeBytes { ivBytes in
                    data.withUnsafeBytes { dataBytes in
                        CCCrypt(
                            CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            options,
                            keyBytes.baseAddress,
                            key.count,
                            ivBytes.baseAddress,
                            dataBytes.baseAddress,
                            data.count,
                            outputBytes.baseAddress,
                            outputBytes.count,
                            &outputLength
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else {
            throw HwpxError.wrongPassword
        }
        output.append(contentsOf: outputBytes[0..<outputLength])
        return output
    }
}
