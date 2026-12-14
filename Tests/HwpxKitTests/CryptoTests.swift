// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CommonCrypto
import Foundation
import XCTest
@testable import HwpxKit

/// The cryptographic calls are checked against published test vectors. Section
/// 6.2, owner decision D9 defers testing with protected documents, so the
/// vectors stand in for that.
final class CryptoTests: XCTestCase {
    private let decryptor = CommonCryptoDecryptor()

    // MARK: - SHA 256

    /// The SHA 256 vectors from FIPS 180-4.
    func testSHA256MatchesThePublishedVectors() {
        XCTAssertEqual(
            [UInt8](decryptor.startKey(password: "")),
            [
                0xE3, 0xB0, 0xC4, 0x42, 0x98, 0xFC, 0x1C, 0x14,
                0x9A, 0xFB, 0xF4, 0xC8, 0x99, 0x6F, 0xB9, 0x24,
                0x27, 0xAE, 0x41, 0xE4, 0x64, 0x9B, 0x93, 0x4C,
                0xA4, 0x95, 0x99, 0x1B, 0x78, 0x52, 0xB8, 0x55,
            ],
            "the SHA 256 of the empty string"
        )
        XCTAssertEqual(
            [UInt8](decryptor.startKey(password: "abc")),
            [
                0xBA, 0x78, 0x16, 0xBF, 0x8F, 0x01, 0xCF, 0xEA,
                0x41, 0x41, 0x40, 0xDE, 0x5D, 0xAE, 0x22, 0x23,
                0xB0, 0x03, 0x61, 0xA3, 0x96, 0x17, 0x7A, 0x9C,
                0xB4, 0x10, 0xFF, 0x61, 0xF2, 0x00, 0x15, 0xAD,
            ],
            "the SHA 256 of abc"
        )
    }

    // MARK: - PBKDF2

    /// The PBKDF2 HMAC SHA1 vectors from RFC 6070, checked against the same
    /// primitive CommonCrypto provides.
    func testPBKDF2MatchesTheRFC6070Vectors() throws {
        XCTAssertEqual(
            try pbkdf2(password: "password", salt: "salt", iterations: 1, length: 20).map { String(format: "%02x", $0) }.joined(),
            "0c60c80f961f0e71f3a9b524af6012062fe037a6"
        )
        XCTAssertEqual(
            try pbkdf2(password: "password", salt: "salt", iterations: 2, length: 20).map { String(format: "%02x", $0) }.joined(),
            "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957"
        )
        XCTAssertEqual(
            try pbkdf2(password: "password", salt: "salt", iterations: 4096, length: 20).map { String(format: "%02x", $0) }.joined(),
            "4b007901b765489abead49d926f721d065a429c1"
        )
    }

    /// The scheme derives the key from the start key, not from the password
    /// itself. The derived key must differ from the plain PBKDF2 of the
    /// password and must be stable.
    func testSchemeDerivesFromTheStartKey() throws {
        var descriptor = EncryptionDescriptor()
        descriptor.salt = Data("salt".utf8)
        descriptor.iterationCount = 1024
        descriptor.keyLength = 32
        descriptor.initializationVector = Data(repeating: 0, count: 16)

        let schemeKey = try decryptor.deriveKey(password: "password", descriptor: descriptor)
        let plainKey = try pbkdf2(password: "password", salt: "salt", iterations: 1024, length: 32)

        XCTAssertNotEqual(schemeKey, plainKey, "the start key must be part of the derivation")
        XCTAssertEqual(
            schemeKey,
            try decryptor.deriveKey(password: "password", descriptor: descriptor),
            "the derivation must be stable"
        )
        XCTAssertNotEqual(
            schemeKey,
            try decryptor.deriveKey(password: "other", descriptor: descriptor)
        )
    }

    // MARK: - AES

    /// The AES CBC vectors from NIST SP 800-38A, F.2.1 and F.2.2.
    ///
    /// The scheme uses AES 256. The vector below is the AES 128 case of the
    /// same CBC primitive: it checks the CCCrypt call path, which is the same
    /// for both key sizes. A separate test shows that the key length changes
    /// the result.
    func testAESCBCMatchesTheNISTVectors() throws {
        let key: [UInt8] = [
            0x2B, 0x7E, 0x15, 0x16, 0x28, 0xAE, 0xD2, 0xA6,
            0xAB, 0xF7, 0x15, 0x88, 0x09, 0xCF, 0x4F, 0x3C,
        ]
        let vector: [UInt8] = [
            0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
            0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F,
        ]
        let plaintext: [UInt8] = [
            0x6B, 0xC1, 0xBE, 0xE2, 0x2E, 0x40, 0x9F, 0x96,
            0xE9, 0x3D, 0x7E, 0x11, 0x73, 0x93, 0x17, 0x2A,
        ]
        let expected: [UInt8] = [
            0x76, 0x49, 0xAB, 0xAC, 0x81, 0x19, 0xB2, 0x46,
            0xCE, 0xE9, 0x8E, 0x9B, 0x12, 0xE9, 0x19, 0x7D,
        ]

        let helper = AesHelper()
        let encrypted = try helper.encryptRaw(
            Data(plaintext),
            key: key,
            initializationVector: vector,
            padding: false
        )
        XCTAssertEqual([UInt8](encrypted), expected)

        let decrypted = try decryptor.aesDecryptRaw(
            Data(expected),
            key: key,
            initializationVector: vector,
            padding: false
        )
        XCTAssertEqual([UInt8](decrypted), plaintext)
    }

    /// The key length must reach the cipher: a 32 byte key must not give the
    /// same result as the first 16 bytes of it.
    func testAESKeyLengthReachesTheCipher() throws {
        let helper = AesHelper()
        let vector: [UInt8] = [UInt8](repeating: 0, count: 16)
        let plaintext = Data("sixteen bytes!!!".utf8)

        let short = try helper.encryptRaw(
            plaintext,
            key: [UInt8](repeating: 0x11, count: 16),
            initializationVector: vector,
            padding: false
        )
        let long = try helper.encryptRaw(
            plaintext,
            key: [UInt8](repeating: 0x11, count: 32),
            initializationVector: vector,
            padding: false
        )
        XCTAssertNotEqual(short, long, "the key length must change the result")
    }

    // MARK: - Descriptor checks

    func testUnsupportedEncryptionIsTyped() {
        let descriptor = EncryptionDescriptor(cipher: "AES128-ECB")
        XCTAssertThrowsError(try descriptor.validate()) { error in
            guard case HwpxError.unsupportedEncryption(let detail) = error else {
                return XCTFail("expected unsupportedEncryption, got \(error)")
            }
            XCTAssertTrue(detail.contains("AES128-ECB"))
        }
    }

    func testIterationCountIsCapped() {
        var descriptor = EncryptionDescriptor()
        descriptor.iterationCount = 2_000_000
        XCTAssertThrowsError(try descriptor.validate()) { error in
            guard case HwpxError.unsupportedEncryption = error else {
                return XCTFail("expected unsupportedEncryption, got \(error)")
            }
        }
    }

    func testWrongVectorLengthIsRejected() {
        var descriptor = EncryptionDescriptor()
        descriptor.initializationVector = Data([1, 2, 3])
        XCTAssertThrowsError(try descriptor.validate()) { error in
            guard case HwpxError.unsupportedEncryption = error else {
                return XCTFail("expected unsupportedEncryption, got \(error)")
            }
        }
    }

    /// A wrong password must give the typed error, not a crash.
    func testWrongPasswordIsDetected() throws {
        let descriptor = EncryptionDescriptor(
            algorithm: "SHA256",
            keyDerivation: "PBKDF2",
            checksum: "SHA256",
            cipher: "AES256-CBC",
            salt: Data(repeating: 7, count: 16),
            initializationVector: Data(repeating: 3, count: 16),
            iterationCount: 1024,
            keyLength: 32,
            uncompressedSize: 11,
            checksumValue: Data(repeating: 0xAB, count: 32)
        )
        let encrypted = Data(repeating: 0x5A, count: 32)
        XCTAssertThrowsError(
            try decryptor.decrypt(
                part: "Contents/section0.xml",
                encrypted: encrypted,
                password: "not the password",
                descriptor: descriptor
            )
        ) { error in
            guard case HwpxError.wrongPassword = error else {
                return XCTFail("expected wrongPassword, got \(error)")
            }
        }
    }

    /// The round trip of the whole scheme: the encrypted bytes are the
    /// deflated part, and the reader inflates them after decrypting.
    func testEncryptAndDecryptRoundTrip() throws {
        let plaintext = Data("<hp:sec/>".utf8)
        let password = "correct horse battery staple"
        let salt = Data((0..<16).map { UInt8($0) })
        let vector = Data((0..<16).map { UInt8($0 * 3) })
        let deflated = try CompressionDeflate().deflate(plaintext)

        let descriptor = EncryptionDescriptor(
            algorithm: "SHA256",
            keyDerivation: "PBKDF2",
            checksum: "SHA256",
            cipher: "AES256-CBC",
            salt: salt,
            initializationVector: vector,
            iterationCount: 1024,
            keyLength: 32,
            uncompressedSize: plaintext.count,
            checksumValue: Data()
        )
        let key = try decryptor.deriveKey(password: password, descriptor: descriptor)
        let encrypted = try AesHelper().encrypt(deflated, key: key, initializationVector: [UInt8](vector))
        let decrypted = try decryptor.decrypt(
            part: "Contents/section0.xml",
            encrypted: encrypted,
            password: password,
            descriptor: descriptor
        )
        XCTAssertEqual(decrypted, plaintext)
    }

    // MARK: - Helpers

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// PBKDF2 with HMAC SHA1 over the raw password, so the RFC 6070 vectors
    /// apply.
    private func pbkdf2(password: String, salt: String, iterations: Int, length: Int) throws -> [UInt8] {
        var derived = [UInt8](repeating: 0, count: length)
        let passwordBytes = Array(password.utf8)
        let saltBytes = Array(salt.utf8)
        let status = derived.withUnsafeMutableBytes { keyBytes in
            passwordBytes.withUnsafeBytes { passwordBuffer in
                saltBytes.withUnsafeBytes { saltBuffer in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBuffer.baseAddress,
                        passwordBuffer.count,
                        saltBuffer.baseAddress,
                        saltBuffer.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                        UInt32(iterations),
                        keyBytes.baseAddress,
                        length
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            throw HwpxError.unsupportedEncryption("the key derivation failed")
        }
        return derived
    }
}
