// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Resolves the images of a document into data URIs. Section 8.
///
/// One HTML file per document, so an image travels inside the file as a base64
/// data URI. The picture names the binary item that holds its bytes, and the
/// binary item lives in the document, so the writer looks it up there and
/// never builds a path of its own.
public struct HtmlImageResolver {
    /// The binary items of the document, by identifier.
    public var binaries: [String: BinaryItem]
    /// The transcoder that turns the bytes into PNG.
    public var transcoder: ImageTranscoder

    public init(binaries: [String: BinaryItem], transcoder: ImageTranscoder = ImageIOTranscoder()) {
        self.binaries = binaries
        self.transcoder = transcoder
    }

    /// The data URI of the image a picture names.
    ///
    /// The identifier of a picture is the identifier of a binary item. The
    /// item may be stored under that identifier with or without its
    /// extension, so both are tried. A picture whose bytes are missing, or
    /// that cannot be decoded, has no image.
    ///
    /// The media type of the data URI is the media type of the bytes it
    /// carries, because the bytes decide: the transcoder hands a JPEG
    /// through unchanged and writes everything it decodes as a PNG.
    public func dataURI(for picture: Picture) -> String? {
        guard let item = binaryItem(for: picture.binaryID) else { return nil }
        guard let image = transcoder.transcode(item.data) else {
            return nil
        }
        return "data:\(Self.mediaType(of: image.data));base64,\(image.data.base64EncodedString())"
    }

    /// The media type of the given bytes.
    ///
    /// The bytes are looked at, not at the name of the file they came from,
    /// so the label always tells the truth about the content. A PNG and a
    /// JPEG are recognised by their signature; anything else is a PNG,
    /// because that is what the transcoder writes when it decodes a picture.
    static func mediaType(of bytes: Data) -> String {
        let signature = [UInt8](bytes.prefix(4))
        if signature.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
            return "image/png"
        }
        if signature.starts(with: [0xFF, 0xD8, 0xFF]) {
            return "image/jpeg"
        }
        return "image/png"
    }

    /// The binary item a picture names.
    ///
    /// The identifier of a binary item may carry an extension, as
    /// "image1.png", while a picture names the item without one, as
    /// "image1". The two are matched on the name without the extension, so
    /// the item is found either way round.
    public func binaryItem(for id: String) -> BinaryItem? {
        if id.isEmpty { return nil }
        if let item = binaries[id] { return item }
        let stem = (id as NSString).deletingPathExtension
        for (key, item) in binaries where (key as NSString).deletingPathExtension == stem {
            return item
        }
        return nil
    }
}
