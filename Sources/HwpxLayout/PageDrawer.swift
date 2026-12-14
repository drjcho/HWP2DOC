// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// Draws the content of one page. Section 9, stages 7 and 8.
///
/// The drawer draws in the coordinate space of the layout, which counts from
/// the top left of the page, and turns it into the coordinate space of the
/// PDF, which counts from the bottom left.
///
/// The logical structure of the page stays available while it is drawn: the
/// drawer builds the list of the items of the page before it draws them, so
/// a tagged PDF can walk that list later.

/// The items of a page, in the order they are drawn.
struct PageItems {
    /// The paragraphs of the page.
    var paragraphs: [PageParagraph]
    /// The tables of the page.
    var tables: [PageTable]

    init(paragraphs: [PageParagraph] = [], tables: [PageTable] = []) {
        self.paragraphs = paragraphs
        self.tables = tables
    }
}

/// One paragraph of a page.
struct PageParagraph {
    /// The text of the paragraph, for the logical structure.
    var text: String
    /// The place the paragraph sits at.
    var frame: LayoutRect
}

/// One table of a page.
struct PageTable {
    /// The place the table sits at.
    var frame: LayoutRect
    /// The text of the table, for the logical structure.
    var text: String
}

/// Draws the content of the pages.
struct PageDrawer {
    /// The shaper the text is shaped with.
    var shaper: TextShaper
    /// The document the pages belong to.
    var document: Document

    init(shaper: TextShaper, document: Document) {
        self.shaper = shaper
        self.document = document
    }

    /// Draws one page.
    ///
    /// - Parameters:
    ///   - page: the page to draw.
    ///   - canvas: the canvas the page is drawn on.
    ///   - warnings: the warnings the drawing produces. A line that is too
    ///     tall is a document that asks for it, so it goes into the report
    ///     and the writing goes on.
    func draw(_ page: Page, on canvas: Canvas, warnings: GeometryWarnings? = nil) {
        let geometry = page.geometry
        var y = geometry.contentTop
        for item in page.content {
            switch item {
            case .paragraph(let fragment):
                y += draw(fragment, at: y, geometry: geometry, on: canvas, warnings: warnings)
            case .table(let fragment):
                y += draw(fragment, at: y, geometry: geometry, on: canvas, warnings: warnings)
            case .box(let fragment):
                y += draw(fragment, at: y, geometry: geometry, on: canvas)
            case .separator:
                break
            }
        }
        drawFurniture(of: page, on: canvas, warnings: warnings)
        drawNumber(of: page, on: canvas)
    }

    /// Draws the header and the footer of the section of a page.
    ///
    /// The header is laid out in the header band of the page and the footer
    /// in the footer band. Both are laid out on every page of their section.
    func drawFurniture(of page: Page, on canvas: Canvas, warnings: GeometryWarnings? = nil) {
        let geometry = page.geometry

        var headerY = geometry.headerBand.top
        for paragraph in page.header {
            // The frame of the paragraph of the header is the content box
            // of the page, the same frame a body paragraph has. The header
            // used to draw every line at the left edge of the content box,
            // so the indents of the paragraph and the alignment of it were
            // lost.
            let frame = LineFrame(
                indentLeft: paragraph.indentLeft,
                indentRight: paragraph.indentRight,
                firstIndent: paragraph.indentFirstLine,
                alignment: paragraph.alignment,
                width: geometry.contentRight - geometry.contentLeft
            )
            let textLeft = geometry.contentLeft + frame.indentLeft
            let textRight = geometry.contentRight - frame.indentRight

            for (index, line) in paragraph.lines.enumerated() {
                let originX = geometry.contentLeft + frame.originX(
                    for: index,
                    textWidth: naturalWidth(of: line)
                )
                draw(
                    placed(line, at: originX),
                    at: LayoutPoint(x: originX, y: headerY + line.baseline),
                    box: box(
                        left: textLeft,
                        right: textRight,
                        top: headerY,
                        bottom: headerY + line.height
                    ),
                    area: geometry.furnitureBox,
                    name: "the header of the section",
                    geometry: geometry,
                    height: geometry.height,
                    on: canvas,
                    warnings: warnings
                )
                headerY += line.height
            }
        }

        var footerY = geometry.footerBand.top
        for paragraph in page.footer {
            let frame = LineFrame(
                indentLeft: paragraph.indentLeft,
                indentRight: paragraph.indentRight,
                firstIndent: paragraph.indentFirstLine,
                alignment: paragraph.alignment,
                width: geometry.contentRight - geometry.contentLeft
            )
            let textLeft = geometry.contentLeft + frame.indentLeft
            let textRight = geometry.contentRight - frame.indentRight

            for (index, line) in paragraph.lines.enumerated() {
                let originX = geometry.contentLeft + frame.originX(
                    for: index,
                    textWidth: naturalWidth(of: line)
                )
                draw(
                    placed(line, at: originX),
                    at: LayoutPoint(x: originX, y: footerY + line.baseline),
                    box: box(
                        left: textLeft,
                        right: textRight,
                        top: footerY,
                        bottom: footerY + line.height
                    ),
                    area: geometry.furnitureBox,
                    name: "the footer of the section",
                    geometry: geometry,
                    height: geometry.height,
                    on: canvas,
                    warnings: warnings
                )
                footerY += line.height
            }
        }
    }

    /// Draws the page number of a page.
    ///
    /// The number sits in the top or the bottom margin of the page, centred
    /// in the header or the footer band. A band of zero height has no middle
    /// to centre in, so the number sits in the middle of the margin instead.
    func drawNumber(of page: Page, on canvas: Canvas) {
        guard !page.numberText.isEmpty else { return }
        let geometry = page.geometry
        guard let control = page.numberControl else { return }

        let band = control.position == .header ? geometry.headerBand : geometry.footerBand
        let middle: Double
        if band.bottom - band.top > 0 {
            // The band has a height: the number is centred in it.
            middle = (band.top + band.bottom) / 2
        } else {
            // The band has no height: the number sits in the middle of the
            // margin.
            middle = control.position == .header
                ? geometry.marginTop / 2
                : geometry.height - geometry.marginBottom / 2
        }

        let run = StyledRun(
            text: page.numberText,
            script: .latin,
            properties: CharProps(id: 0, height: 1000)
        )
        let metrics = shaper.measure(run)
        let width = metrics.advance
        let x = (geometry.width - width) / 2
        let shaped = shaper.shape([run], width: width, fit: .asDocumented)
        canvas.draw(
            line: shaped,
            baselineOrigin: flip(LayoutPoint(x: x, y: middle + metrics.ascent / 2), height: geometry.height)
        )
    }

    /// Draws a fragment of a paragraph and returns the height it took.
    func draw(
        _ fragment: ParagraphFragment,
        at y: Double,
        geometry: PageGeometry,
        on canvas: Canvas,
        warnings: GeometryWarnings? = nil
    ) -> Double {
        let start = y
        var y = y + (fragment.startsParagraph ? fragment.spaceBefore : 0)

        // The frame of the paragraph decides where every line starts and
        // how much room it has. The frame is built from the indents the
        // layout stored, which are the clamped ones, so the drawer and the
        // layout read the same value.
        let frame = LineFrame(
            indentLeft: fragment.indentLeft,
            indentRight: fragment.indentRight,
            firstIndent: fragment.indentFirstLine,
            alignment: fragment.alignment,
            width: geometry.contentRight - geometry.contentLeft
        )
        let left = geometry.contentLeft + frame.indentLeft
        let right = geometry.contentRight - frame.indentRight

        for line in fragment.lines {
            // The line starts at the place the frame gives it, and the
            // offset of the alignment of the paragraph is inside the room
            // of the line. The frame wants the number of the line **in the
            // paragraph**, and the line carries it, so a line that the
            // paginator moved onto the next page keeps the frame of the
            // line it is: the first line of a page is not the first line
            // of the paragraph.
            let originX = geometry.contentLeft + frame.originX(
                for: line.lineIndex,
                textWidth: naturalWidth(of: line)
            )
            let baseline = y + line.baseline
            // The line is drawn at this place, so the check measures it
            // here: the line and its runs move to the place they are drawn
            // at, and the offsets of the runs inside the line stay the same.
            draw(
                placed(line, at: originX),
                at: LayoutPoint(x: originX, y: baseline),
                box: box(left: left, right: right, top: y, bottom: y + line.height),
                area: geometry.contentBox,
                name: fragmentName(fragment),
                geometry: geometry,
                height: geometry.height,
                on: canvas,
                warnings: warnings
            )
            y += line.height
        }

        if fragment.endsParagraph {
            y += fragment.spaceAfter
        }
        return y - start
    }

    /// The natural width of the text of a line, in points.
    ///
    /// The layout measured the text of the line when it broke it, so the
    /// width of the line is the width of its text. A space at the end of
    /// the line hangs at the end of it, so it is not part of that width.
    func naturalWidth(of line: LaidOutLine) -> Double {
        line.width
    }

    /// Draws a box that holds something that is not text.
    ///
    /// A box with an image in it draws the image at the size of the box. A
    /// box without an image is a gray box with the name of the element it
    /// stands in for, written inside it.
    func draw(
        _ fragment: BoxFragment,
        at y: Double,
        geometry: PageGeometry,
        on canvas: Canvas
    ) -> Double {
        let start = y
        var y = y + fragment.spaceBefore
        // The box stays inside the content box of the page: a picture that
        // is taller than the page is cut off at the bottom of it, and the
        // assertion says so.
        let height = min(fragment.box.size.height, geometry.contentBottom - y)
        let rect = LayoutRect(
            x: geometry.contentLeft,
            y: y,
            width: min(fragment.box.size.width, geometry.contentWidth),
            height: max(0, height)
        )
        if let failure = GeometryCheck.failure(
            of: rect,
            on: geometry,
            name: fragment.box.image == nil ? "the box of an unsupported object" : "a picture"
        ) {
            assertionFailure(failure.message)
        }
        if let image = fragment.box.image {
            let pdfRect = flipRect(rect, height: geometry.height)
            if let crop = fragment.box.crop {
                canvas.draw(image: image, in: pdfRect, crop: crop)
            } else {
                canvas.draw(image: image, in: pdfRect)
            }
        } else {
            canvas.fill(flipRect(rect, height: geometry.height), color: LayoutColor(red: 0.75, green: 0.75, blue: 0.75))
            drawLabel(fragment.box.label, in: rect, geometry: geometry, on: canvas)
        }
        y += rect.height
        if fragment.spaceAfter > 0 {
            y += fragment.spaceAfter
        }
        return y - start
    }

    /// Draws the name of an element inside the gray box that stands in for
    /// it.
    ///
    /// The name is written in the middle of the box, so a reader of the PDF
    /// knows what the box stands in for.
    private func drawLabel(
        _ label: String,
        in rect: LayoutRect,
        geometry: PageGeometry,
        on canvas: Canvas
    ) {
        guard !label.isEmpty else { return }
        var properties = CharProps(id: 0, height: 800)
        let face = CoreTextShaper.fallbackFontName
        properties.fonts = [.latin: face, .hangul: face]
        let run = StyledRun(text: label, script: .latin, properties: properties)
        let metrics = shaper.measure(run)
        let width = min(metrics.advance, rect.width)
        let shaped = shaper.shape([run], width: width, fit: .asDocumented)
        let x = rect.x + (rect.width - metrics.advance) / 2
        let baseline = rect.y + rect.height / 2 + metrics.ascent / 2
        canvas.draw(
            line: shaped,
            baselineOrigin: flip(LayoutPoint(x: x, y: baseline), height: geometry.height)
        )
    }

    /// Draws one line of text with its baseline at a point.
    ///
    /// The line is shaped again here, because the shape of a line is not
    /// kept by the layout: the layout keeps the places the runs sit at, and
    /// the drawing needs the Core Text line the canvas draws.
    func draw(
        _ line: LaidOutLine,
        at baselineOrigin: LayoutPoint,
        box: LayoutRect,
        area: LayoutRect,
        name: String,
        geometry: PageGeometry,
        height: Double,
        on canvas: Canvas,
        warnings: GeometryWarnings? = nil
    ) {
        let runs = line.runs.map { $0.run }
        guard !runs.isEmpty else { return }
        // The highlight of a run is a filled rectangle behind the text of
        // the run, so it is drawn before the text.
        drawHighlights(of: line, in: box, height: height, on: canvas)
        let shaped = shaper.shape(runs, width: line.width, fit: .asDocumented)
        canvas.draw(line: shaped, baselineOrigin: flip(baselineOrigin, height: height))

        // The text stays in the box of its cell or its paragraph, and in the
        // box of its page. The assertion names the paragraph and the box, so
        // the crash says what did not fit and where it had to fit.
        if let failure = GeometryCheck.failure(of: line, in: box, name: name) {
            assertionFailure(failure.message)
        }
        if let failure = GeometryCheck.failure(
            of: line,
            at: baselineOrigin,
            in: box,
            in: area,
            name: name
        ) {
            switch failure.kind {
            case .sideways:
                // The engine put the text outside the page: that is a
                // mistake of the engine, and the assertion says so.
                assertionFailure(failure.message)
            case .vertical:
                // The document asks for a line that is taller than the
                // page: the report says so, and the writing goes on.
                warnings?.add(failure)
            }
        }
    }

    /// Draws the highlights of the runs of a line.
    ///
    /// A highlight is the fill behind the text of a run, and the fill takes
    /// the width of the run and the height of the line. The runs that sit
    /// next to each other and carry the same colour are filled as one
    /// rectangle, so a highlight that is broken into runs by the script
    /// classes is one fill and not a row of fills.
    private func drawHighlights(
        of line: LaidOutLine,
        in box: LayoutRect,
        height: Double,
        on canvas: Canvas
    ) {
        var start: Double?
        var end: Double = 0
        var colour: Int?
        for positioned in line.runs {
            let shade = positioned.run.properties.shadeColor
            if shade != colour {
                // The colour changed, so the fill of the runs before is
                // drawn.
                if let colour, let start {
                    drawHighlight(from: start, to: end, colour: colour, in: box, height: height, on: canvas)
                }
                colour = shade
                start = shade == nil ? nil : positioned.origin.x
            }
            if shade != nil {
                end = positioned.origin.x + positioned.width
            }
        }
        if let colour, let start {
            drawHighlight(from: start, to: end, colour: colour, in: box, height: height, on: canvas)
        }
    }

    /// Draws one fill of a highlight.
    private func drawHighlight(
        from start: Double,
        to end: Double,
        colour: Int,
        in box: LayoutRect,
        height: Double,
        on canvas: Canvas
    ) {
        let rect = LayoutRect(
            x: start,
            y: box.y,
            width: max(0, end - start),
            height: box.height
        )
        canvas.fill(
            flipRect(rect, height: height),
            color: LayoutColor(rgb: colour)
        )
    }

    /// The line at the place it is drawn at.
    ///
    /// The layout keeps the place of a line in its own coordinates, and
    /// the drawer draws the line at the place the paragraph asks for. The
    /// line moves to the place it is drawn at, and the runs of the line
    /// move with it, so the offsets of the runs inside the line stay the
    /// same and the check measures the line where it is drawn.
    ///
    /// - Parameters:
    ///   - line: the line the layout made.
    ///   - x: the x of the place the line is drawn at.
    /// - Returns: the line at that place.
    func placed(_ line: LaidOutLine, at x: Double) -> LaidOutLine {
        let move = x - line.origin.x
        return LaidOutLine(
            runs: line.runs.map { run in
                var moved = run
                moved.origin = LayoutPoint(x: run.origin.x + move, y: run.origin.y)
                return moved
            },
            origin: LayoutPoint(x: x, y: line.origin.y),
            width: line.width,
            height: line.height,
            baseline: line.baseline,
            lineIndex: line.lineIndex
        )
    }

    /// The box the text of a line has to stay in.
    func box(left: Double, right: Double, top: Double, bottom: Double) -> LayoutRect {
        LayoutRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// A point of the layout turned into a point of the PDF.
    ///
    /// The layout counts from the top left of the page, the PDF from the
    /// bottom left.
    private func flip(_ point: LayoutPoint, height: Double) -> LayoutPoint {
        LayoutPoint(x: point.x, y: height - point.y)
    }

    /// A rectangle of the layout turned into a rectangle of the PDF.
    ///
    /// The rectangle of the layout has its top edge at the top of the page
    /// and its bottom edge at the bottom of it, so the bottom edge of the
    /// PDF is the top edge of the layout.
    private func flipRect(_ rect: LayoutRect, height: Double) -> LayoutRect {
        LayoutRect(
            x: rect.x,
            y: height - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// The name of a paragraph, for the assertion that names it.
    private func fragmentName(_ fragment: ParagraphFragment) -> String {
        let text = fragment.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
        return text.isEmpty ? "an empty paragraph" : "the paragraph \"\(text)\""
    }
}
