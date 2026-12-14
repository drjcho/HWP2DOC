// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Every failure the reader can raise. Section 6.2.
public enum HwpxError: Error, Equatable {
    /// The package does not hold the part the reader needs.
    case missingPart(String)
    /// The package holds no header part.
    case missingHeader
    /// The package holds no body part, so there is nothing to read.
    case missingSection
    /// The header part is not the XML the reader expects.
    case malformedHeader(String)
    /// A section part is not the XML the reader expects.
    case malformedSection(String)
    /// The XML nests deeper than the limit allows.
    case nestingTooDeep(Int)
    /// The package is encrypted and needs a password.
    case passwordRequired
    /// The archive is encrypted with the legacy ZIP encryption.
    ///
    /// This is not the package protection of section 6.2: the flag sits in
    /// the ZIP structure itself, so the reader cannot open it with a
    /// password. It has its own error, separate from `passwordRequired`.
    case legacyZipEncryption
    /// The password did not open the package.
    case wrongPassword
    /// The package uses an encryption the reader does not support.
    case unsupportedEncryption(String)
    /// The package is locked for distribution and cannot be opened.
    case distributionLocked
    /// An image part failed its checksum, so it is replaced by a placeholder.
    case imageChecksumMismatch(part: String)
    /// An image is wider or taller than the limit allows.
    ///
    /// The size is the one the header of the image declares, so the
    /// image is refused before it is decoded. Section 6.1, treating
    /// input as hostile: a picture over the limit is a document that
    /// asks for too much.
    case imageTooLarge(width: Int, height: Int, limit: Int)
}

extension HwpxError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .missingPart(let part):
            return "the package has no part named \(part)"
        case .missingHeader:
            return "the package has no header part"
        case .missingSection:
            return "the package has no body part"
        case .malformedHeader(let detail):
            return "the header part is damaged: \(detail)"
        case .malformedSection(let detail):
            return "a section part is damaged: \(detail)"
        case .nestingTooDeep(let limit):
            return "the XML nests deeper than \(limit) levels"
        case .passwordRequired:
            return "the package is encrypted and needs a password"
        case .legacyZipEncryption:
            return "the archive is encrypted with the legacy ZIP encryption"
        case .wrongPassword:
            return "the password did not open the package"
        case .unsupportedEncryption(let detail):
            return "the package uses an encryption the reader does not support: \(detail)"
        case .distributionLocked:
            return "the package is locked for distribution"
        case .imageChecksumMismatch(let part):
            return "the image part \(part) failed its checksum"
        case .imageTooLarge(let width, let height, let limit):
            return "the image is \(width) by \(height) pixels, which is over the limit of \(limit) pixels per side"
        }
    }
}
