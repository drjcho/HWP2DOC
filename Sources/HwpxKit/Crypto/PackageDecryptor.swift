// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The package decryption seam. Section 6.2.
///
/// A protected HWPX keeps its ZIP structure but encrypts the parts, using the
/// package encryption form of the OpenDocument standard.
public protocol PackageDecryptor {
    /// Decrypts one encrypted part.
    ///
    /// - Parameters:
    ///   - part: the path of the part inside the package.
    ///   - encrypted: the encrypted bytes as they sit in the archive.
    ///   - password: the password the caller supplied.
    ///   - descriptor: what the manifest says about the encryption.
    /// - Throws: `HwpxError.wrongPassword` when the checksum does not match,
    ///   `HwpxError.unsupportedEncryption` when the manifest names something
    ///   the reader does not implement.
    func decrypt(
        part: String,
        encrypted: Data,
        password: String,
        descriptor: EncryptionDescriptor
    ) throws -> Data
}

/// What the manifest says about one encrypted part. Section 6.2.
///
/// Every field comes from the manifest, which is hostile input: the lengths
/// and the iteration count are checked before any cryptographic call.
public struct EncryptionDescriptor: Equatable, Sendable {
    /// The algorithm the manifest names.
    public var algorithm: String
    /// The key derivation the manifest names.
    public var keyDerivation: String
    /// The checksum the manifest names.
    public var checksum: String
    /// The cipher the manifest names.
    public var cipher: String
    /// The salt for the key derivation.
    public var salt: Data
    /// The initialization vector of the cipher.
    public var initializationVector: Data
    /// The iteration count of the key derivation.
    public var iterationCount: Int
    /// The size of the derived key, in bytes.
    public var keyLength: Int
    /// The size of the uncompressed part, in bytes.
    public var uncompressedSize: Int
    /// The expected checksum of the first bytes of the decrypted data.
    public var checksumValue: Data

    public init(
        algorithm: String = "",
        keyDerivation: String = "",
        checksum: String = "",
        cipher: String = "",
        salt: Data = Data(),
        initializationVector: Data = Data(),
        iterationCount: Int = 1024,
        keyLength: Int = 32,
        uncompressedSize: Int = 0,
        checksumValue: Data = Data()
    ) {
        self.algorithm = algorithm
        self.keyDerivation = keyDerivation
        self.checksum = checksum
        self.cipher = cipher
        self.salt = salt
        self.initializationVector = initializationVector
        self.iterationCount = iterationCount
        self.keyLength = keyLength
        self.uncompressedSize = uncompressedSize
        self.checksumValue = checksumValue
    }

    /// The largest iteration count the reader accepts. Section 6.2.
    public static let maximumIterationCount = 1_000_000

    /// The size of the initialization vector AES CBC needs, in bytes.
    public static let aesBlockSize = 16

    /// Checks the descriptor against what the reader implements.
    ///
    /// - Throws: `HwpxError.unsupportedEncryption` naming what was found, when
    ///   a name or a length is not what the reader accepts.
    public func validate() throws {
        guard algorithm.isEmpty || algorithm == "SHA256" else {
            throw HwpxError.unsupportedEncryption("the algorithm \(algorithm) is not supported")
        }
        guard keyDerivation.isEmpty || keyDerivation == "PBKDF2" else {
            throw HwpxError.unsupportedEncryption("the key derivation \(keyDerivation) is not supported")
        }
        guard checksum.isEmpty || checksum == "SHA256" else {
            throw HwpxError.unsupportedEncryption("the checksum \(checksum) is not supported")
        }
        guard cipher.isEmpty || cipher == "AES256-CBC" else {
            throw HwpxError.unsupportedEncryption("the cipher \(cipher) is not supported")
        }
        guard iterationCount > 0, iterationCount <= Self.maximumIterationCount else {
            throw HwpxError.unsupportedEncryption("the iteration count \(iterationCount) is out of range")
        }
        guard keyLength == 32 else {
            throw HwpxError.unsupportedEncryption("the key length \(keyLength) is not 32 bytes")
        }
        guard !initializationVector.isEmpty, initializationVector.count == Self.aesBlockSize else {
            throw HwpxError.unsupportedEncryption("the initialization vector is not \(Self.aesBlockSize) bytes")
        }
    }
}
