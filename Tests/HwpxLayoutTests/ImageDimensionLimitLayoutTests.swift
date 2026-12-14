// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The limit on the size of an image, on the paths of the layout engine.
///
/// Section 6.1, treating input as hostile: an image may not be wider or
/// taller than 20,000 pixels. The paths of the layout engine decode an
/// image, so they read the same limit the kit does, and an image over
/// the limit is never decoded.
final class ImageDimensionLimitLayoutTests: XCTestCase {
    /// The bytes of a PNG of one pixel.
    static let pngBytes = Data([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
        0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
        0x00, 0x03, 0x01, 0x01, 0x00, 0xC9, 0xFE, 0x92,
        0xEF, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E,
        0x44, 0xAE, 0x42, 0x60, 0x82,
    ])

    /// The bytes of a PNG that is 20,001 pixels wide and one pixel tall.
    ///
    /// The image is whole, so the system can decode it: without the
    /// limit the canvas would draw it, and with the limit it is refused
    /// before it is decoded. The pixels are stored without compression,
    /// which keeps the bytes of the test small.
    static func widePng(width: Int) -> Data {
        var bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var header = [UInt8]()
        header += [UInt8((width >> 24) & 0xFF), UInt8((width >> 16) & 0xFF), UInt8((width >> 8) & 0xFF), UInt8(width & 0xFF)]
        header += [0x00, 0x00, 0x00, 0x01]
        header += [0x08, 0x02, 0x00, 0x00, 0x00]
        bytes.append(contentsOf: chunk("IHDR", header))
        // The row is a filter byte and three bytes for every pixel.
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

    // MARK: - The size of an image

    func testTheSizeOfAnImageOverTheLimitIsNotRead() {
        XCTAssertNil(
            ImageDecoder.size(of: Self.widePng(width: 20_001)),
            "the size of an image over the limit is not read"
        )
    }

    func testTheSizeOfAnImageUnderTheLimitIsRead() {
        let size = ImageDecoder.size(of: Self.pngBytes)
        XCTAssertEqual(size?.width, 1)
        XCTAssertEqual(size?.height, 1)
    }

    // MARK: - The canvas

    /// The PDF a canvas draws the given image into.
    func pdf(drawing image: ImageData) -> PDFDocument? {
        let data = NSMutableData()
        guard let canvas = CoreGraphicsPdfCanvas.file(
            data: data,
            box: CGRect(x: 0, y: 0, width: 100, height: 100),
            info: [:]
        ) else { return nil }
        canvas.beginPage(size: LayoutSize(width: 100, height: 100))
        canvas.draw(image: image, in: LayoutRect(x: 0, y: 0, width: 100, height: 100))
        canvas.endPage()
        canvas.close()
        return PDFDocument(data: data as Data)
    }

    func testAnImageOverTheLimitIsNotDrawn() throws {
        let pdf = try XCTUnwrap(
            self.pdf(drawing: ImageData(bytes: Self.widePng(width: 20_001), width: 100, height: 100)),
            "the PDF must be made"
        )
        let page = try XCTUnwrap(pdf.page(at: 0), "the page must be there")
        XCTAssertFalse(
            page.contentContainsImage(),
            "an image over the limit is not drawn on the page"
        )
    }

    func testAnImageUnderTheLimitIsDrawn() throws {
        let pdf = try XCTUnwrap(
            self.pdf(drawing: ImageData(bytes: Self.pngBytes, width: 100, height: 100)),
            "the PDF must be made"
        )
        let page = try XCTUnwrap(pdf.page(at: 0), "the page must be there")
        XCTAssertTrue(
            page.contentContainsImage(),
            "an image under the limit is drawn on the page"
        )
    }
}

extension PDFPage {
    /// Whether the page holds an image.
    ///
    /// An image the canvas draws is an image object of the page, so the
    /// page names one.
    func contentContainsImage() -> Bool {
        guard let content = dataRepresentation else { return false }
        let text = String(decoding: content, as: UTF8.self)
        return text.contains("/Image")
    }
}
