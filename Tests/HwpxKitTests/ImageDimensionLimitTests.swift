// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CoreGraphics
import Foundation
import ImageIO
import XCTest
@testable import HwpxKit

/// The limit on the size of an image. Section 6.1, treating input as
/// hostile: an image may not be wider or taller than 20,000 pixels.
///
/// The tests build headers, not images: the size is read from the header,
/// so a header that declares a huge image is enough to prove the rule and
/// no image is ever decoded.
final class ImageDimensionLimitTests: XCTestCase {
    // MARK: - The headers

    /// The bytes of a PNG header that declares the given size.
    ///
    /// The header is the signature and the IHDR chunk, which is where the
    /// width and the height sit. The pixels are left out on purpose: the
    /// rule is read from the header, so a header alone must be enough.
    static func pngHeader(width: Int, height: Int) -> Data {
        var bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        bytes.append(contentsOf: [0x00, 0x00, 0x00, 0x0D])
        bytes.append(contentsOf: Array("IHDR".utf8))
        bytes.append(contentsOf: bigEndian(width))
        bytes.append(contentsOf: bigEndian(height))
        bytes.append(contentsOf: [0x08, 0x02, 0x00, 0x00, 0x00])
        return bytes
    }

    /// The bytes of a JPEG header that declares the given size.
    ///
    /// The header is the start of the image and the frame header, which is
    /// where the height and the width sit. The scan is left out on
    /// purpose, for the reason the PNG header is.
    static func jpegHeader(width: Int, height: Int) -> Data {
        var bytes = Data([0xFF, 0xD8])
        bytes.append(contentsOf: [0xFF, 0xE0, 0x00, 0x10])
        bytes.append(contentsOf: Array("JFIF".utf8))
        bytes.append(contentsOf: [0x00, 0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00])
        bytes.append(contentsOf: [0xFF, 0xC0, 0x00, 0x11, 0x08])
        bytes.append(contentsOf: bigEndianShort(height))
        bytes.append(contentsOf: bigEndianShort(width))
        bytes.append(contentsOf: [0x03, 0x01, 0x11, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01])
        return bytes
    }

    /// The four bytes of a number, big endian.
    static func bigEndian(_ value: Int) -> [UInt8] {
        [
            UInt8((value >> 24) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF),
        ]
    }

    /// The two bytes of a number, big endian.
    static func bigEndianShort(_ value: Int) -> [UInt8] {
        [UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
    }

    /// The bytes of a PNG that is 20,001 pixels wide and one pixel tall.
    ///
    /// The image is whole, so the system can decode it: without the
    /// limit the transcoder would take it, and with the limit it is
    /// refused before it is decoded. The pixels are stored without
    /// compression, which keeps the bytes of the test small.
    static func widePng(width: Int) -> Data {
        var bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var header = [UInt8]()
        header += bigEndian(width)
        header += bigEndian(1)
        header += [0x08, 0x02, 0x00, 0x00, 0x00]
        bytes.append(contentsOf: chunk("IHDR", header))
        var row = [UInt8]([0x00])
        row += [UInt8](repeating: 0, count: width * 3)
        bytes.append(contentsOf: chunk("IDAT", stored(row)))
        bytes.append(contentsOf: chunk("IEND", []))
        return bytes
    }

    /// A PNG chunk of the given type and bytes.
    static func chunk(_ type: String, _ payload: [UInt8]) -> [UInt8] {
        var out = [UInt8]()
        let length = payload.count
        out += [UInt8((length >> 24) & 0xFF), UInt8((length >> 16) & 0xFF), UInt8((length >> 8) & 0xFF), UInt8(length & 0xFF)]
        let name = Array(type.utf8)
        out += name
        out += payload
        let check = crc32(name + payload)
        out += [UInt8((check >> 24) & 0xFF), UInt8((check >> 16) & 0xFF), UInt8((check >> 8) & 0xFF), UInt8(check & 0xFF)]
        return out
    }

    /// The bytes of a deflate stream that stores the given bytes.
    static func stored(_ raw: [UInt8]) -> [UInt8] {
        var out = [UInt8]([0x78, 0x01])
        var index = 0
        while index < raw.count {
            let count = min(65_535, raw.count - index)
            let last: UInt8 = index + count >= raw.count ? 1 : 0
            out.append(last)
            out.append(UInt8(count & 0xFF))
            out.append(UInt8((count >> 8) & 0xFF))
            out.append(UInt8((~count) & 0xFF))
            out.append(UInt8(((~count) >> 8) & 0xFF))
            out += raw[index..<(index + count)]
            index += count
        }
        let first = ~out.count & 0xFFFF
        out.append(UInt8(first & 0xFF))
        out.append(UInt8((first >> 8) & 0xFF))
        let second = (~out.count - 1) & 0xFFFF
        out.append(UInt8(second & 0xFF))
        out.append(UInt8((second >> 8) & 0xFF))
        return out
    }

    /// The checksum of a PNG chunk.
    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var table = [UInt32](repeating: 0, count: 256)
        for index in 0..<256 {
            var value = UInt32(index)
            for _ in 0..<8 {
                value = (value & 1) != 0 ? (0xEDB88320 ^ (value >> 1)) : (value >> 1)
            }
            table[index] = value
        }
        var check: UInt32 = 0xFFFFFFFF
        for byte in bytes {
            check = table[Int((check ^ UInt32(byte)) & 0xFF)] ^ (check >> 8)
        }
        return check ^ 0xFFFFFFFF
    }

    // MARK: - The rule

    func testTheLimitIsTwentyThousandPixelsPerSide() {
        XCTAssertEqual(ImageDimensionLimit.maximumSide, 20_000)
    }

    func testTheHeaderOfAnImageIsRead() {
        let size = ImageDimensionLimit.declaredSize(of: Self.pngHeader(width: 640, height: 480))
        XCTAssertEqual(size?.width, 640)
        XCTAssertEqual(size?.height, 480)
        let jpeg = ImageDimensionLimit.declaredSize(of: Self.jpegHeader(width: 1024, height: 768))
        XCTAssertEqual(jpeg?.width, 1024)
        XCTAssertEqual(jpeg?.height, 768)
    }

    func testTheSizeOfAPNGIsNeverNegative() {
        // The width of a PNG is a count of pixels and it is four bytes, so
        // a file that declares a huge width must not read as a negative
        // one: a negative size is under the limit and would be accepted.
        let size = ImageDimensionLimit.declaredSize(of: Self.pngHeader(width: 2_000_000_000, height: 1))
        XCTAssertEqual(size?.width, 2_000_000_000)
        XCTAssertGreaterThan(size?.width ?? 0, ImageDimensionLimit.maximumSide)
        XCTAssertFalse(
            ImageDimensionLimit.isWithinLimit(Self.pngHeader(width: 2_000_000_000, height: 1)),
            "a PNG of two billion pixels is over the limit"
        )
    }

    func testTheHeaderOfARealImageIsRead() throws {
        // The header of a real image of one pixel must read as one pixel,
        // so the reader of the header agrees with the system.
        let png = ImageDimensionLimit.declaredSize(of: FixtureLoader.pngBytes)
        XCTAssertEqual(png?.width, 1)
        XCTAssertEqual(png?.height, 1)
        let jpeg = try XCTUnwrap(FixtureLoader.jpegBytes())
        let size = ImageDimensionLimit.declaredSize(of: jpeg)
        XCTAssertEqual(size?.width, 1)
        XCTAssertEqual(size?.height, 1)
    }

    func testTheHeaderOfEveryFormatTheSystemWritesIsRead() throws {
        // The reader of the header must agree with the system for every
        // format, so no format slips past the cap.
        for mediaType in ["public.png", "public.jpeg", "com.microsoft.bmp", "com.compuserve.gif", "public.tiff"] {
            let bytes = try XCTUnwrap(Self.imageBytes(of: mediaType))
            let size = try XCTUnwrap(
                ImageDimensionLimit.declaredSize(of: bytes),
                "the header of a \(mediaType) must be read"
            )
            XCTAssertEqual(size.width, 40, "the width of the \(mediaType)")
            XCTAssertEqual(size.height, 30, "the height of the \(mediaType)")
        }
    }

    /// The bytes of an image of 40 by 30 in the given format.
    static func imageBytes(of mediaType: String) -> Data? {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: 40,
            height: 30,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        guard let image = context.makeImage() else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            out as CFMutableData,
            mediaType as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }

    // MARK: - The refusal

    func testAnImageOverTheLimitIsRefusedWithATypedError() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.widePng(width: 20_001)]
        )
        XCTAssertThrowsError(try HwpxPackage.read(data: archive, report: &report)) { error in
            guard case HwpxError.imageTooLarge(let width, let height, let limit) = error else {
                return XCTFail("expected imageTooLarge, got \(error)")
            }
            XCTAssertEqual(width, 20_001)
            XCTAssertEqual(height, 1)
            XCTAssertEqual(limit, 20_000)
        }
    }

    func testAnImageOfTwentyThousandPixelsIsAccepted() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.widePng(width: 20_000)]
        )
        let document = try HwpxPackage.read(data: archive, report: &report)
        XCTAssertNotNil(document.binaries["image1"], "the image is in the document")
        XCTAssertEqual(report.entries(of: .loss).count, 0, "nothing is lost")
    }

    func testATallImageOverTheLimitIsRefusedWithATypedError() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.pngHeader(width: 1, height: 20_001)]
        )
        XCTAssertThrowsError(try HwpxPackage.read(data: archive, report: &report)) { error in
            guard case HwpxError.imageTooLarge(_, let height, _) = error else {
                return XCTFail("expected imageTooLarge, got \(error)")
            }
            XCTAssertEqual(height, 20_001)
        }
    }

    func testAJpegOverTheLimitIsRefusedWithATypedError() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.jpegHeader(width: 30_000, height: 20)]
        )
        XCTAssertThrowsError(try HwpxPackage.read(data: archive, report: &report)) { error in
            guard case HwpxError.imageTooLarge(let width, _, _) = error else {
                return XCTFail("expected imageTooLarge, got \(error)")
            }
            XCTAssertEqual(width, 30_000)
        }
    }

    // MARK: - The images that are allowed

    func testAnImageUnderTheLimitIsAccepted() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.pngHeader(width: 20_000, height: 1)]
        )
        let document = try HwpxPackage.read(data: archive, report: &report)
        XCTAssertEqual(document.binaries["image1"]?.data.count, 29, "the image is in the document")
        XCTAssertEqual(report.entries(of: .loss).count, 0, "nothing is lost")
    }

    func testAnImageOfTwentyThousandByOneIsAccepted() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.pngHeader(width: 20_000, height: 1)]
        )
        let document = try HwpxPackage.read(data: archive, report: &report)
        XCTAssertNotNil(document.binaries["image1"])
    }

    func testAnImageOnePixelOverTheLimitIsRefused() throws {
        var report = ConversionReport()
        let archive = try FixtureLoader.package(
            bodyPart: "picture-equation.xml",
            images: ["image1": Self.pngHeader(width: 20_001, height: 1)]
        )
        XCTAssertThrowsError(try HwpxPackage.read(data: archive, report: &report))
    }

    // MARK: - The paths that decode

    func testTheTranscoderRefusesAnImageOverTheLimit() {
        let transcoder = ImageIOTranscoder()
        XCTAssertNil(
            transcoder.transcode(Self.widePng(width: 20_001)),
            "an image over the limit is not transcoded"
        )
    }

    func testTheTranscoderTakesAnImageUnderTheLimit() {
        let transcoder = ImageIOTranscoder()
        XCTAssertNotNil(
            transcoder.transcode(FixtureLoader.pngBytes),
            "an image under the limit is transcoded"
        )
    }

    func testTheTranscoderTakesAnImageOfTwentyThousandPixels() {
        // The image of 20,000 pixels is within the limit, so it is taken.
        let transcoder = ImageIOTranscoder()
        XCTAssertNotNil(
            transcoder.transcode(Self.widePng(width: 20_000)),
            "an image of 20,000 pixels is within the limit"
        )
    }
}
