// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
import HwpxKit

/// The fixture parts of the tests of the layout layer.
///
/// The layout tests read the same synthetic fixtures as the kit tests, and
/// build the same package around them.
enum LayoutFixture {
    /// The folder the fixture parts live in.
    static var partsFolder: URL {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxLayoutTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
        return root.appendingPathComponent("Tests/Fixtures/parts")
    }

    /// The bytes of a fixture part.
    static func part(_ name: String) throws -> Data {
        try Data(contentsOf: partsFolder.appendingPathComponent(name))
    }

    /// A package of the header fixture and one body fixture.
    static func package(bodyPart: String) throws -> Data {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try part(bodyPart))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        return writer.build()
    }

    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// A paragraph with one run of text.
    static func paragraph(_ text: String, fontSize: Double = 10) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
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
    static func document(paragraphs: [Paragraph]) -> Document {
        let setup = PageSetup(
            width: .points(300),
            height: .points(400),
            marginLeft: .points(20),
            marginRight: .points(20),
            marginTop: .points(20),
            marginBottom: .points(20)
        )
        var metadata = DocumentMetadata()
        metadata.title = "문서 제목"
        let section = Section(
            page: setup,
            columns: ColumnSetup(),
            headers: [],
            footers: [],
            blocks: paragraphs.map { .paragraph($0) }
        )
        return Document(metadata: metadata, sections: [section])
    }
}
