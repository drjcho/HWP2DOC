// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import ImageIO

/// The limit on the size of an image, in pixels per side.
///
/// The limit is the rule of one place, so every path that turns bytes
/// into an image reads the same number and none of them drifts. Section
/// 6.1, treating input as hostile: an image is a document that asks for
/// too much when it asks for more pixels than this.
public enum ImageDimensionLimit {
    /// The most pixels one side of an image may have.
    public static let maximumSide = 20_000

    /// The size the header of an image declares, in pixels.
    ///
    /// The header is read and the image is not decoded: decoding a
    /// hostile image is the cost the limit exists to avoid. The size is
    /// the one the file declares, so a file that lies about it is refused
    /// by the decoder later, not here.
    ///
    /// The formats a HWPX package carries are read from their own
    /// header, which works on a file that is damaged as well. A format
    /// this does not know is read by the system, which reads the header
    /// of a whole file but none of a damaged one.
    ///
    /// - Parameter data: the bytes of the image.
    /// - Returns: the declared width and height in pixels, or nil when
    ///   the bytes are not an image this reads the header of.
    public static func declaredSize(of data: Data) -> (width: Int, height: Int)? {
        if data.count >= 24, data.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            return pngSize(data)
        }
        if data.count >= 10, data.starts(with: [0xFF, 0xD8]) {
            return jpegSize(data)
        }
        if data.count >= 13, data.starts(with: [0x47, 0x49, 0x46]) {
            return gifSize(data)
        }
        if data.count >= 22, data.starts(with: [0x42, 0x4D]) {
            return bmpSize(data)
        }
        return systemSize(of: data)
    }

    /// The size the system reads from the header of an image.
    ///
    /// The system reads the header of the file and not the pixels, so
    /// this is a header read as well. It answers nil for a file it
    /// cannot read the header of.
    private static func systemSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (width: width, height: height)
    }

    /// Whether the size the header of an image declares is within the
    /// limit.
    ///
    /// The paths that cannot raise an error use this one: they refuse to
    /// decode an image over the limit, and the document that holds it is
    /// refused by the reader with a typed error.
    ///
    /// - Parameter data: the bytes of the image.
    /// - Returns: true when the image is within the limit, or when the
    ///   bytes are not an image this reads the header of.
    public static func isWithinLimit(_ data: Data) -> Bool {
        guard let size = declaredSize(of: data) else { return true }
        return size.width <= maximumSide && size.height <= maximumSide
    }

    /// Checks the size the header of an image declares against the limit.
    ///
    /// - Parameter data: the bytes of the image.
    /// - Returns: the declared width and height in pixels, or nil when
    ///   the bytes are not an image this reads the header of.
    /// - Throws: `HwpxError.imageTooLarge` when one side of the image is
    ///   over the limit.
    public static func check(_ data: Data) throws -> (width: Int, height: Int)? {
        guard let size = declaredSize(of: data) else { return nil }
        if size.width > maximumSide || size.height > maximumSide {
            throw HwpxError.imageTooLarge(
                width: size.width,
                height: size.height,
                limit: maximumSide
            )
        }
        return size
    }

    /// The size a PNG header declares.
    ///
    /// The size sits in the IHDR chunk, which follows the signature and
    /// the length of the chunk: the width and the height are four bytes
    /// each, big endian, at a fixed place.
    private static func pngSize(_ data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data.prefix(24))
        guard bytes[12] == 0x49, bytes[13] == 0x48, bytes[14] == 0x44, bytes[15] == 0x52 else { return nil }
        return (width: number(bytes, at: 16), height: number(bytes, at: 20))
    }

    /// The size a JPEG header declares.
    ///
    /// The size sits in the frame header, which is one of the markers
    /// that start with 0xC0 to 0xCF, except the ones that carry no
    /// frame. The markers before it are walked over, and the size is the
    /// two bytes of the height and the two bytes of the width that
    /// follow the marker.
    private static func jpegSize(_ data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data)
        var index = 2
        while index + 4 <= bytes.count {
            guard bytes[index] == 0xFF else { return nil }
            var marker = bytes[index + 1]
            index += 2
            // A marker may be followed by fill bytes of 0xFF.
            while marker == 0xFF, index < bytes.count {
                marker = bytes[index]
                index += 1
            }
            if marker == 0xD8 || marker == 0xD9 { continue }
            guard index + 2 <= bytes.count else { return nil }
            let length = (Int(bytes[index]) << 8) | Int(bytes[index + 1])
            guard length >= 2, index + length <= bytes.count else { return nil }
            let isFrame = (0xC0...0xCF).contains(marker) && marker != 0xC4 && marker != 0xC8 && marker != 0xCC
            if isFrame {
                // The frame header is the length, the precision, the
                // height and the width, each of the first three one or
                // two bytes.
                guard index + 7 <= bytes.count else { return nil }
                return (
                    width: short(bytes, at: index + 5),
                    height: short(bytes, at: index + 3)
                )
            }
            index += length
        }
        return nil
    }

    /// The size a GIF header declares.
    ///
    /// The size sits in the logical screen descriptor, which follows the
    /// signature: the width and the height are two bytes each, little
    /// endian. The image itself may be smaller than the screen, so the
    /// image descriptor is read as well and the larger of the two is
    /// the size that is checked.
    private static func gifSize(_ data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data.prefix(16))
        let screen = (
            width: Int(bytes[6]) | (Int(bytes[7]) << 8),
            height: Int(bytes[8]) | (Int(bytes[9]) << 8)
        )
        // The global colour table follows the descriptor when the flag
        // says so, and the image descriptor comes after it.
        var index = 13
        let hasTable = bytes[10] & 0x80 != 0
        if hasTable {
            index += 3 * (1 << ((bytes[10] & 0x07) + 1))
        }
        guard index + 10 <= bytes.count, bytes[index] == 0x2C else { return screen }
        let image = (
            width: Int(bytes[index + 5]) | (Int(bytes[index + 6]) << 8),
            height: Int(bytes[index + 7]) | (Int(bytes[index + 8]) << 8)
        )
        return (width: max(screen.width, image.width), height: max(screen.height, image.height))
    }

    /// The size a BMP header declares.
    ///
    /// The size sits in the DIB header, which follows the file header.
    /// The width and the height are four bytes each, little endian, and
    /// the height is negative when the rows run from the bottom up. The
    /// older core header holds them as two bytes each.
    private static func bmpSize(_ data: Data) -> (width: Int, height: Int)? {
        let bytes = [UInt8](data.prefix(26))
        let headerSize = Int(bytes[14]) | (Int(bytes[15]) << 8) | (Int(bytes[16]) << 16) | (Int(bytes[17]) << 24)
        if headerSize == 12 {
            return (width: Int(bytes[18]) | (Int(bytes[19]) << 8), height: Int(bytes[20]) | (Int(bytes[21]) << 8))
        }
        // The width is a count of pixels, so it is read as one, and the
        // height is negative when the rows run from the bottom up.
        return (width: abs(signed(bytes, at: 18)), height: abs(signed(bytes, at: 22)))
    }

    /// The number the four bytes at the place hold, little endian.
    ///
    /// The number is signed, because the height of a BMP is negative
    /// when the rows run from the bottom up.
    private static func signed(_ bytes: [UInt8], at index: Int) -> Int {
        guard index + 4 <= bytes.count else { return 0 }
        let value = UInt32(bytes[index])
            | (UInt32(bytes[index + 1]) << 8)
            | (UInt32(bytes[index + 2]) << 16)
            | (UInt32(bytes[index + 3]) << 24)
        return Int(Int32(bitPattern: value))
    }

    /// The number the four bytes at the place hold, big endian.
    ///
    /// The width and the height of a PNG are four bytes each, and they
    /// are a count of pixels, so they are never negative.
    private static func number(_ bytes: [UInt8], at index: Int) -> Int {
        guard index + 4 <= bytes.count else { return 0 }
        let value = UInt32(bytes[index]) << 24
            | UInt32(bytes[index + 1]) << 16
            | UInt32(bytes[index + 2]) << 8
            | UInt32(bytes[index + 3])
        return Int(value)
    }

    /// The number the two bytes at the place hold, big endian.
    ///
    /// The width and the height of a JPEG are two bytes each.
    private static func short(_ bytes: [UInt8], at index: Int) -> Int {
        guard index + 2 <= bytes.count else { return 0 }
        return (Int(bytes[index]) << 8) | Int(bytes[index + 1])
    }
}

/// The ImageIO implementation of the transcoder.
public struct ImageIOTranscoder: ImageTranscoder {
    public init() {}

    public func transcode(_ data: Data) -> TranscodedImage? {
        guard !data.isEmpty else { return nil }
        // The size is read before anything is decoded, so an image over
        // the limit is never decoded. The document that holds it is
        // refused by the reader with a typed error, which is where the
        // conversion stops; here the bytes are simply not an image the
        // transcoder can use.
        guard ImageDimensionLimit.isWithinLimit(data) else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        guard CGImageSourceGetCount(source) > 0 else { return nil }
        let type = CGImageSourceGetType(source) as String?
        if type == "public.jpeg" {
            return TranscodedImage(data: data, pathExtension: "jpg", mediaType: "image/jpeg")
        }
        if type == "public.png" {
            return TranscodedImage(data: data, pathExtension: "png", mediaType: "image/png")
        }
        if let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            if let png = encodePNG(image) {
                return TranscodedImage(data: png, pathExtension: "png", mediaType: "image/png")
            }
        }
        return nil
    }

    /// The bytes of a PNG for the image.
    private func encodePNG(_ image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }
}
