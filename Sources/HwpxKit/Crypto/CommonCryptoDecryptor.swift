// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CommonCrypto
import Foundation

/// The CommonCrypto implementation of the package decryption. Section 6.2.
///
/// No cryptographic primitive is written by hand: SHA 256, PBKDF2 and AES all
/// come from CommonCrypto.
public struct CommonCryptoDecryptor: PackageDecryptor {
    private let deflate: Deflate

    public init(deflate: Deflate = CompressionDeflate()) {
        self.deflate = deflate
    }

    public func decrypt(
        part: String,
        encrypted: Data,
        password: String,
        descriptor: EncryptionDescriptor
    ) throws -> Data {
        try descriptor.validate()

        let key = try deriveKey(password: password, descriptor: descriptor)
        let decrypted = try aesDecrypt(
            encrypted,
            key: key,
            initializationVector: [UInt8](descriptor.initializationVector)
        )

        if !descriptor.checksumValue.isEmpty {
            let expected = [UInt8](descriptor.checksumValue)
            let actual = sha256([UInt8](decrypted.prefix(1024)))
            guard actual == expected else {
                throw HwpxError.wrongPassword
            }
        }

        let inflated: Data
        do {
            inflated = try deflate.inflate(decrypted)
        } catch {
            throw HwpxError.wrongPassword
        }
        if descriptor.uncompressedSize > 0, inflated.count != descriptor.uncompressedSize {
            throw HwpxError.wrongPassword
        }
        return inflated
    }

    /// The start key is the SHA 256 of the password bytes in UTF 8.
    func startKey(password: String) -> [UInt8] {
        sha256(Array(password.utf8))
    }

    /// The key is PBKDF2 with HMAC SHA1 over the start key, the salt from the
    /// manifest and the iteration count from the manifest.
    func deriveKey(password: String, descriptor: EncryptionDescriptor) throws -> [UInt8] {
        var derived = [UInt8](repeating: 0, count: descriptor.keyLength)
        let start = startKey(password: password)
        let salt = [UInt8](descriptor.salt)
        let status = derived.withUnsafeMutableBytes { keyBytes in
            start.withUnsafeBytes { startBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        startBytes.baseAddress,
                        startBytes.count,
                        saltBytes.baseAddress,
                        saltBytes.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                        UInt32(descriptor.iterationCount),
                        keyBytes.baseAddress,
                        descriptor.keyLength
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            throw HwpxError.unsupportedEncryption("the key derivation failed with status \(status)")
        }
        return derived
    }

    /// AES 256 in CBC mode with the initialization vector from the manifest.
    func aesDecrypt(_ data: Data, key: [UInt8], initializationVector: [UInt8]) throws -> Data {
        try aesDecryptRaw(data, key: key, initializationVector: initializationVector, padding: true)
    }

    /// AES 256 CBC without padding, so the NIST SP 800-38A vector applies.
    func aesDecryptRaw(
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
                            CCOperation(kCCDecrypt),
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

/// The SHA 256 of the bytes, from CommonCrypto.
func sha256(_ bytes: [UInt8]) -> [UInt8] {
    var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
    bytes.withUnsafeBytes { buffer in
        _ = CC_SHA256(buffer.baseAddress, CC_LONG(buffer.count), &digest)
    }
    return digest
}
