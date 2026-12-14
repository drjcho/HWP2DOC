// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The fonts of the PDF. Section 9 and section 10.
///
/// The PDF holds the fonts it needs, so the document looks the same on a
/// Mac that does not have the fonts of the writer. The test reads the PDF
/// the engine wrote and says which fonts are in it.
final class FontEmbeddingTests: XCTestCase {
    /// The folder of the bundled fonts.
    static var fontsFolder: URL {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxLayoutTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
        return root.appendingPathComponent("Fonts")
    }

    /// The names of the fonts the PDF holds.
    ///
    /// The names are the ones the PDF names them by, which are the names
    /// of the faces with the six letters of the subset name in front of
    /// them, so the name of a face is in the name.
    private func embeddedFonts(in data: Data) -> [String] {
        // The PDF names its fonts in the font dictionaries, and the names
        // are in the bytes of the file. The names are read as the text of
        // the file, which is enough to say which faces are in it.
        guard let text = String(data: data, encoding: .isoLatin1) else { return [] }
        var names: [String] = []
        var rest = text[...]
        while let range = rest.range(of: "/BaseFont /") {
            rest = rest[range.upperBound...]
            let name = rest.prefix { $0 != "/" && $0 != " " && $0 != "[" && $0 != "<" && $0 != ">" }
            let face = String(name)
            // The name of a face is the name without the six letters of the
            // subset name in front of it.
            let trimmed = face.count > 7 ? String(face.dropFirst(6)) : face
            if !trimmed.isEmpty, !names.contains(trimmed) {
                names.append(trimmed)
            }
        }
        return names
    }

    /// A paragraph with one run of text in the given face.
    private func paragraph(_ text: String, face: String) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: face, .latin: face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 200
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// A document with one section of the given paragraphs.
    private func document(paragraphs: [Paragraph]) -> Document {
        LayoutFixture.document(paragraphs: paragraphs)
    }

    /// Writes a document into a file and returns the bytes of the file.
    private func write(_ document: Document, named name: String) throws -> Data {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-fonts")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        return try Data(contentsOf: url)
    }

    /// The bundled fonts are in the PDF the engine writes.
    ///
    /// The PDF holds the fonts it needs, so the document looks the same on
    /// a Mac that does not have the fonts of the writer.
    func testTheBundledFontsAreEmbeddedInThePDF() throws {
        try SystemFontResolver.register(folder: Self.fontsFolder)
        let document = self.document(paragraphs: [
            paragraph("나눔고딕으로 쓴 글자", face: "NanumGothic"),
            paragraph("나눔명조로 쓴 글자", face: "NanumMyeongjo"),
        ])
        let data = try self.write(document, named: "fonts")
        let fonts = self.embeddedFonts(in: data)
        XCTAssertTrue(
            fonts.contains { $0.contains("NanumGothic") },
            "the PDF does not hold NanumGothic, it holds \(fonts)"
        )
        XCTAssertTrue(
            fonts.contains { $0.contains("NanumMyeongjo") },
            "the PDF does not hold NanumMyeongjo, it holds \(fonts)"
        )
    }

    /// The PDF of the engine holds the font of the text it draws.
    func testTheFontOfTheTextIsInThePDF() throws {
        try SystemFontResolver.register(folder: Self.fontsFolder)
        let document = self.document(paragraphs: [
            paragraph("나눔고딕으로 쓴 글자", face: "NanumGothic"),
        ])
        let data = try self.write(document, named: "one-font")
        let fonts = self.embeddedFonts(in: data)
        XCTAssertTrue(
            fonts.contains { $0.contains("NanumGothic") },
            "the PDF does not hold NanumGothic, it holds \(fonts)"
        )
    }

    /// The PDF of the engine can be read back and holds the text.
    ///
    /// A PDF that holds a font it cannot show is not a PDF that works, so
    /// the file is read back with PDFKit.
    func testThePDFWithTheBundledFontsCanBeReadBack() throws {
        try SystemFontResolver.register(folder: Self.fontsFolder)
        let document = self.document(paragraphs: [
            paragraph("나눔고딕으로 쓴 글자", face: "NanumGothic"),
        ])
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-fonts")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("read-back.pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        guard let pdf = PDFDocument(url: url) else {
            return XCTFail("the PDF of the engine cannot be read back")
        }
        XCTAssertEqual(pdf.pageCount, 1, "the PDF does not hold one page")
        let text = pdf.page(at: 0)?.string ?? ""
        XCTAssertTrue(
            text.contains("나눔고딕"),
            "the PDF does not hold the text, it holds '\(text)'"
        )
    }
}
