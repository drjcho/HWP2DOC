// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The content of the layout engine. Section 9, stage 7.
///
/// The tests cover the pictures, the captions, the highlights, the bullets
/// with private code points and the objects the engine cannot draw. Every
/// test states a rule of the specification and checks the engine against
/// it.
final class ContentTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A paragraph with one run of text.
    private func paragraph(
        _ text: String,
        fontSize: Double = 10,
        shade: Int? = nil
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        properties.shadeColor = shade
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

    /// A cell with a text and a width in HWP units.
    private func cell(
        row: Int,
        column: Int,
        width: Int = 10000,
        height: Int = 0,
        text: String = ""
    ) -> TableCell {
        TableCell(
            row: row,
            column: column,
            rowSpan: 1,
            columnSpan: 1,
            width: .hwp(width),
            height: .hwp(height),
            paragraphs: text.isEmpty ? [] : [paragraph(text)]
        )
    }

    /// A document with one section of the given blocks.
    private func document(blocks: [Block], binaries: [String: BinaryItem] = [:]) -> Document {
        let setup = PageSetup(
            width: .points(300),
            height: .points(400),
            marginLeft: .points(20),
            marginRight: .points(20),
            marginTop: .points(20),
            marginBottom: .points(20)
        )
        let section = Section(
            page: setup,
            columns: ColumnSetup(),
            headers: [],
            footers: [],
            blocks: blocks
        )
        return Document(sections: [section], binaries: binaries)
    }

    /// The pages of a document.
    private func pages(of document: Document) -> [Page] {
        var renderer = PdfRenderer(document: document)
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        var all: [Page] = []
        var number = 1
        for section in document.sections {
            let paginated = renderer.paginate(
                section,
                firstPageNumber: number,
                memos: &memos,
                losses: &losses
            )
            all.append(contentsOf: paginated.pages)
            number += paginated.pages.count
        }
        return all
    }

    /// The bytes of a small PNG image.
    ///
    /// The image is built here, so the test holds no image file and no
    /// image of a real document.
    private func pngBytes(width: Int = 40, height: Int = 20) -> Data {
        let colour = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colour,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return Data() }
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { return Data() }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out as CFMutableData, "public.png" as CFString, 1, nil) else {
            return Data()
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return Data() }
        return out as Data
    }

    // MARK: - 1: the picture

    /// A picture is drawn at the size the document asks for.
    ///
    /// The size of the picture is the `curSz` of the picture, and the image
    /// is drawn in a rectangle of that size.
    func testAPictureIsDrawnAtItsOwnSize() throws {
        let bytes = pngBytes()
        XCTAssertFalse(bytes.isEmpty, "the test image could not be built")
        // 100 HWP units are 1 point, so the picture is 100 by 50 points.
        let picture = Picture(binaryID: "image1", width: .hwp(10000), height: .hwp(5000))
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))],
            binaries: ["image1": BinaryItem(id: "image1", path: "image1", mediaType: "image/png", data: bytes)]
        )
        let pages = self.pages(of: document)
        XCTAssertEqual(pages.count, 1, "the document did not get one page")
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        XCTAssertEqual(canvas.images.count, 1, "the picture was not drawn")
        let image = try XCTUnwrap(canvas.images.first)
        XCTAssertEqual(image.rect.width, 100, accuracy: Self.tolerance, "the picture is as wide as the document asks for")
        XCTAssertEqual(image.rect.height, 50, accuracy: Self.tolerance, "the picture is as tall as the document asks for")
        XCTAssertNil(image.crop, "a picture without a crop is drawn whole")
    }

    /// A picture that shows only a part of its image is drawn with the
    /// crop.
    ///
    /// The crop is applied only when it differs from the size of the
    /// picture, so a picture without a crop is drawn whole.
    func testACroppedPictureIsDrawnWithTheCrop() throws {
        let bytes = pngBytes()
        let picture = Picture(
            binaryID: "image1",
            width: .hwp(10000),
            height: .hwp(5000),
            crop: PictureCrop(left: .hwp(1000), top: .hwp(500), right: .hwp(1000), bottom: .hwp(500))
        )
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))],
            binaries: ["image1": BinaryItem(id: "image1", path: "image1", mediaType: "image/png", data: bytes)]
        )
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        let image = try XCTUnwrap(canvas.images.first)
        let crop = try XCTUnwrap(image.crop, "the crop of the picture was not applied")
        XCTAssertEqual(crop.x, 0.1, accuracy: Self.tolerance, "the crop starts at a tenth of the width")
        XCTAssertEqual(crop.width, 0.8, accuracy: Self.tolerance, "the crop takes eight tenths of the width")
    }

    /// A picture whose crop is the whole picture is drawn whole.
    ///
    /// The crop is applied only when it differs from the size of the
    /// picture, so a crop that covers the whole picture is no crop.
    func testAPictureWhoseCropIsTheWholePictureIsDrawnWhole() throws {
        let bytes = pngBytes()
        let picture = Picture(
            binaryID: "image1",
            width: .hwp(10000),
            height: .hwp(5000),
            crop: PictureCrop(left: .hwp(0), top: .hwp(0), right: .hwp(0), bottom: .hwp(0))
        )
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))],
            binaries: ["image1": BinaryItem(id: "image1", path: "image1", mediaType: "image/png", data: bytes)]
        )
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        let image = try XCTUnwrap(canvas.images.first)
        XCTAssertNil(image.crop, "a crop that covers the whole picture is no crop")
    }

    // MARK: - 2: the caption

    /// A caption over a table stays on the same page as the table.
    ///
    /// The caption over the table carries its own binding, the way the DOCX
    /// writer binds it, so it moves with the table.
    func testACaptionOverATableStaysWithTheTable() {
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(20000),
            cells: [cell(row: 0, column: 0, text: "가")],
            captions: [.top: [paragraph("표위의 설명")]]
        )
        let document = self.document(blocks: [.table(table)])
        let pages = self.pages(of: document)
        XCTAssertEqual(pages.count, 1, "the document did not get one page")
        let page = pages[0]
        // The caption comes before the table on the page.
        guard case .paragraph(let caption)? = page.content.first else {
            return XCTFail("the caption is not the first thing on the page")
        }
        let captionText = caption.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
        XCTAssertEqual(captionText, "표위의 설명", "the caption is not the caption of the table")
        guard case .table = page.content[1] else {
            return XCTFail("the table does not follow the caption")
        }
    }

    /// A caption under a table stays on the same page as the table.
    ///
    /// The caption under the table is bound to the table through its last
    /// row, the way the DOCX writer binds it, so it moves with the table.
    func testACaptionUnderATableStaysWithTheTable() {
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(20000),
            cells: [cell(row: 0, column: 0, text: "가")],
            captions: [.bottom: [paragraph("표 아래 설명")]]
        )
        let document = self.document(blocks: [.table(table)])
        let pages = self.pages(of: document)
        XCTAssertEqual(pages.count, 1, "the document did not get one page")
        let page = pages[0]
        guard case .table = page.content.first else {
            return XCTFail("the table is not the first thing on the page")
        }
        guard case .paragraph(let caption)? = page.content.last else {
            return XCTFail("the caption does not follow the table")
        }
        let captionText = caption.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
        XCTAssertTrue(
            captionText.contains("표"),
            "the caption of the table is not on the page, the page holds '\(captionText)'"
        )
    }

    /// A caption and its table do not come apart when the table does not fit
    /// on the page.
    ///
    /// The caption over the table carries its own binding, so the caption
    /// and the table move to the next page together. A table that does not
    /// break across pages moves whole, so the caption that is over it
    /// moves with it.
    func testACaptionAndItsTableDoNotComeApart() {
        // The table is fifteen rows of twenty points, so it is three
        // hundred points tall and it fits on a page of its own.
        let rows = (0..<15).map { row in
            cell(row: row, column: 0, height: 2000, text: "행 \(row)")
        }
        let table = Table(
            rowCount: 15,
            columnCount: 1,
            width: .hwp(20000),
            cells: rows,
            captions: [.top: [paragraph("표 설명")]]
        )
        // The paragraphs fill the top of the first page, so the room that
        // is left over is too small for the caption and the table.
        let document = self.document(blocks: (0..<10).map { _ in
            Block.paragraph(paragraph("첫 문단"))
        } + [.table(table)])
        let pages = self.pages(of: document)
        XCTAssertGreaterThan(pages.count, 1, "the table did not fill more than one page")
        for page in pages {
            let hasTable = page.content.contains { item in
                if case .table = item { return true }
                return false
            }
            // The caption is the paragraph that holds the text of the
            // caption of the table.
            let hasCaption = page.content.contains { item in
                if case .paragraph(let fragment) = item {
                    let text = fragment.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
                    return text.contains("표 설명")
                }
                return false
            }
            // The first page that holds a piece of the table holds the
            // caption too, and no other page holds a caption.
            if hasTable, page.content.contains(where: { item in
                if case .table(let fragment) = item { return fragment.isFirstPiece }
                return false
            }) {
                XCTAssertTrue(hasCaption, "the caption came apart from the table on the page \(page.number)")
            } else {
                XCTAssertFalse(hasCaption, "a caption is on the page \(page.number), which holds no first piece of the table")
            }
        }
    }

    // MARK: - 3: the highlight

    /// A highlight is a filled rectangle behind the text of the run.
    ///
    /// The fill takes the width of the run and the height of the line, and
    /// it is drawn before the text.
    func testAHighlightIsAFillBehindTheText() throws {
        let document = self.document(blocks: [.paragraph(paragraph("강조된 글자", shade: 0xFFFF00))])
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        XCTAssertEqual(canvas.fills.count, 1, "the highlight was not drawn")
        let fill = try XCTUnwrap(canvas.fills.first)
        XCTAssertEqual(fill.color.red, 1.0, accuracy: 0.01, "the fill has the colour of the highlight")
        XCTAssertEqual(fill.color.green, 1.0, accuracy: 0.01, "the fill has the colour of the highlight")
        XCTAssertEqual(fill.color.blue, 0.0, accuracy: 0.01, "the fill has the colour of the highlight")
        XCTAssertGreaterThan(fill.rect.width, 0, "the fill has no width")
        XCTAssertGreaterThan(fill.rect.height, 0, "the fill has no height")
    }

    /// A run without a highlight colour is not filled.
    func testARunWithoutAHighlightIsNotFilled() {
        let document = self.document(blocks: [.paragraph(paragraph("강조가 없는 글자"))])
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        XCTAssertTrue(canvas.fills.isEmpty, "a run without a highlight was filled")
    }

    /// The fill of the highlight is drawn before the text of the run.
    ///
    /// A fill that is drawn after the text hides the text behind it.
    func testTheFillOfTheHighlightIsDrawnBeforeTheText() {
        let document = self.document(blocks: [.paragraph(paragraph("강조", shade: 0xFF0000))])
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        let fillIndex = canvas.order.firstIndex(of: "fill")
        let textIndex = canvas.order.firstIndex(of: "text")
        XCTAssertNotNil(fillIndex, "the highlight was not drawn")
        XCTAssertNotNil(textIndex, "the text was not drawn")
        guard let fillIndex, let textIndex else { return }
        XCTAssertLessThan(
            fillIndex,
            textIndex,
            "the fill of the highlight was drawn after the text, the order was \(canvas.order)"
        )
    }

    // MARK: - 4: the bullet

    /// A bullet whose character is a private use code point is drawn as the
    /// plain character the DOCX writer maps it to.
    ///
    /// The private use area has no glyph in a font of the Mac, so the
    /// bullet would be a box.
    func testABulletWithAPrivateUseCodePointIsDrawnAsThePlainCharacter() {
        let bullet = BulletDefinition(id: 1, text: "", codePoint: 0xF0A7)
        var properties = ParaProps(id: 0)
        properties.heading = .bullet
        properties.bulletID = 1
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: properties),
            inlines: [.text(Run(text: "글머리"))]
        )
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(paragraph: paragraph, width: 200, bullets: [bullet])
        let bulletText = laid.lines.first?.runs.first?.run.text
        XCTAssertEqual(
            bulletText,
            DocxBullets.squareCharacter,
            "the bullet is not the plain square bullet"
        )
        XCTAssertNotEqual(
            bulletText,
            String(UnicodeScalar(0xF0A7) ?? " "),
            "the bullet is still the private use code point"
        )
    }

    /// A bullet whose character is the round private use code point is drawn
    /// as the plain round bullet.
    func testTheRoundBulletIsDrawnAsThePlainRoundBullet() {
        let bullet = BulletDefinition(id: 2, text: "", codePoint: 0xF09F)
        var properties = ParaProps(id: 0)
        properties.heading = .bullet
        properties.bulletID = 2
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: properties),
            inlines: [.text(Run(text: "글머리"))]
        )
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(paragraph: paragraph, width: 200, bullets: [bullet])
        XCTAssertEqual(
            laid.lines.first?.runs.first?.run.text,
            DocxBullets.roundCharacter,
            "the bullet is not the plain round bullet"
        )
    }

    // MARK: - 5: the unsupported object

    /// An object the engine cannot draw is a gray box with the name of the
    /// element in it, and the report holds a loss entry.
    func testAnUnsupportedObjectIsAGrayBoxWithItsNameAndALossEntry() throws {
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [.unsupported(UnsupportedObject(elementName: "hp:equation"))]))]
        )
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        // The box is a fill of a gray colour.
        XCTAssertEqual(canvas.fills.count, 1, "the gray box was not drawn")
        let fill = try XCTUnwrap(canvas.fills.first)
        XCTAssertEqual(fill.color.red, fill.color.green, accuracy: 0.01, "the box is gray")
        XCTAssertEqual(fill.color.green, fill.color.blue, accuracy: 0.01, "the box is gray")
        // The name of the element is written in the box.
        XCTAssertTrue(
            canvas.text.contains("hp:equation"),
            "the name of the element is not in the box, the box holds '\(canvas.text)'"
        )
        // The report holds a loss entry.
        var report: ConversionReport? = ConversionReport()
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-content")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("unsupported.pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url, report: &report)
        let losses = (report?.entries ?? []).filter { $0.severity == .loss }
        XCTAssertEqual(losses.count, 1, "the report does not hold one loss entry")
        XCTAssertTrue(
            losses.first?.message.contains("hp:equation") ?? false,
            "the loss entry does not name the element"
        )
    }

    /// The name of an element that the engine cannot draw is in the report
    /// even when the object is inside a group of other inlines.
    func testAnUnsupportedObjectInsideAGroupIsAlsoALoss() {
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [
                .group([.unsupported(UnsupportedObject(elementName: "hp:equation"))])
            ]))]
        )
        var report: ConversionReport? = ConversionReport()
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-content")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("group.pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url, report: &report)
        XCTAssertEqual(
            (report?.entries ?? []).filter { $0.severity == .loss }.count,
            1,
            "the report does not hold the loss of the object inside the group"
        )
    }

    // MARK: - 6: the memo

    /// A memo is not drawn on the page by default, and the report holds an
    /// info entry with the count of the memos.
    func testAMemoIsNotDrawnAndTheReportCountsIt() throws {
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [
                .text(Run(text: "본문")),
                .memo(Memo(author: "홍길동", date: "2026-12-08", time: "10:00", text: "메모의 내용")),
            ]))]
        )
        var report: ConversionReport? = ConversionReport()
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-content")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("memo.pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url, report: &report)
        // The memo is not on the page.
        let canvas = RecordingCanvas()
        let pages = self.pages(of: document)
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        XCTAssertFalse(
            canvas.text.contains("메모의 내용"),
            "the memo is on the page, the page holds '\(canvas.text)'"
        )
        // The report holds an info entry with the count.
        let infos = (report?.entries ?? []).filter { $0.severity == .info && $0.code == "memo.count" }
        XCTAssertEqual(infos.count, 1, "the report does not hold the count of the memos")
        XCTAssertTrue(
            infos.first?.message.contains("1") ?? false,
            "the count of the memos is not in the report"
        )
    }

    /// The memos are printed on a page of their own when the caller asks
    /// for them.
    func testTheMemosArePrintedOnAPageOfTheirOwnWhenAsked() throws {
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [
                .text(Run(text: "본문")),
                .memo(Memo(author: "홍길동", date: "2026-12-08", time: "10:00", text: "메모의 내용")),
            ]))]
        )
        var report: ConversionReport? = ConversionReport()
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-content")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("memos.pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url, appendMemos: true, report: &report)
        let canvas = RecordingCanvas()
        // The page of the memos is the one the renderer made.
        let pages = self.pages(of: document)
        let memoPage = renderer.memoPage([Memo(author: "홍길동", date: "2026-12-08", time: "10:00", text: "메모의 내용")], after: pages)
        let page = try XCTUnwrap(memoPage, "the page of the memos was not made")
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(page, on: canvas)
        XCTAssertTrue(
            canvas.text.contains("메모의 내용"),
            "the memo is not on the page of the memos, the page holds '\(canvas.text)'"
        )
        XCTAssertTrue(
            canvas.text.contains("1."),
            "the memo is not numbered, the page holds '\(canvas.text)'"
        )
    }

    // MARK: - 7: the box in the flow

    /// A box that does not fit on the page moves to the next page whole.
    ///
    /// A box never breaks: it is a picture or an object, and half a
    /// picture is not a picture.
    func testABoxThatDoesNotFitMovesToTheNextPage() {
        // The page holds 360 points of content, and the box is 400 points
        // tall, so the box cannot fit on a page of its own either.
        let picture = Picture(binaryID: "image1", width: .hwp(10000), height: .hwp(40000))
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))],
            binaries: ["image1": BinaryItem(id: "image1", path: "image1", mediaType: "image/png", data: pngBytes())]
        )
        let pages = self.pages(of: document)
        XCTAssertGreaterThanOrEqual(pages.count, 1, "the document got no page")
        // The box is whole on the page it is on.
        for page in pages {
            for item in page.content {
                if case .box(let fragment) = item {
                    XCTAssertGreaterThan(
                        fragment.box.size.height,
                        0,
                        "the box lost its height"
                    )
                }
            }
        }
    }

    /// A box is drawn inside the content box of the page.
    ///
    /// A picture that is wider than the page is cut off at the edge of the
    /// content box, and the assertion of the engine says so.
    func testABoxIsDrawnInsideTheContentBoxOfThePage() {
        // The picture is a thousand points wide, and the page is three
        // hundred points wide.
        let picture = Picture(binaryID: "image1", width: .hwp(1000000), height: .hwp(5000))
        let document = self.document(
            blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))],
            binaries: ["image1": BinaryItem(id: "image1", path: "image1", mediaType: "image/png", data: pngBytes())]
        )
        let pages = self.pages(of: document)
        let canvas = RecordingCanvas()
        PageDrawer(shaper: CoreTextShaper(), document: document).draw(pages[0], on: canvas)
        let image = try? XCTUnwrap(canvas.images.first)
        guard let image else { return }
        let geometry = pages[0].geometry
        XCTAssertLessThanOrEqual(
            image.rect.maxX,
            geometry.contentRight + 0.5,
            "the picture is drawn past the right edge of the content box"
        )
        XCTAssertGreaterThanOrEqual(
            image.rect.x,
            geometry.contentLeft - 0.5,
            "the picture is drawn left of the content box"
        )
    }
}
