// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The result of transcoding an image for the DOCX package. Section 7.
public struct TranscodedImage: Equatable, Sendable {
    /// The bytes of the image.
    public var data: Data
    /// The name extension of the part the bytes go into.
    public var pathExtension: String
    /// The media type of the bytes.
    public var mediaType: String

    public init(data: Data, pathExtension: String, mediaType: String) {
        self.data = data
        self.pathExtension = pathExtension
        self.mediaType = mediaType
    }
}

/// The image transcoding seam. Section 4, platform seams.
///
/// The DOCX writer needs the bytes of an image in a format Word reads.
/// JPEG and PNG bytes are kept as they are, every other format the system
/// can decode becomes a PNG, and bytes the system cannot decode become a
/// placeholder with a loss entry.
public protocol ImageTranscoder {
    /// The transcoded image for the given bytes.
    ///
    /// - Parameter data: the bytes of the source image.
    /// - Returns: the transcoded image, or nil when the bytes cannot be
    ///   decoded at all.
    func transcode(_ data: Data) -> TranscodedImage?
}
