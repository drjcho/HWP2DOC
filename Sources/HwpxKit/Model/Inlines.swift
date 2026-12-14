// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One item inside a paragraph. Section 6.3.
public enum Inline: Equatable, Sendable {
    /// A run of text.
    case text(Run)
    /// A tab character.
    case tab
    /// A line break inside the paragraph.
    case lineBreak
    /// A footnote reference, with its text.
    case footnote(Footnote)
    /// An endnote reference, with its text.
    case endnote(Endnote)
    /// A memo field.
    case memo(Memo)
    /// A hyperlink.
    case hyperlink(Hyperlink)
    /// A picture inside the text flow.
    case picture(Picture)
    /// A table inside the text flow. HWPX nests tables in paragraphs.
    case table(Table)
    /// A bullet attached to the paragraph.
    case bullet(Bullet)
    /// A field with a value the document supplies, such as a page number.
    case field(Field)
    /// An object the reader does not model, kept as a placeholder.
    case unsupported(UnsupportedObject)
    /// A composition of other inline items.
    case group([Inline])
}

/// A footnote and its text.
public struct Footnote: Equatable, Sendable {
    /// The number of the footnote.
    public var number: Int
    /// The text of the footnote.
    public var text: String

    public init(number: Int, text: String) {
        self.number = number
        self.text = text
    }
}

/// An endnote and its text.
public struct Endnote: Equatable, Sendable {
    /// The number of the endnote.
    public var number: Int
    /// The text of the endnote.
    public var text: String

    public init(number: Int, text: String) {
        self.number = number
        self.text = text
    }
}

/// A memo field. Section 5, memo fields.
public struct Memo: Equatable, Sendable {
    /// The author of the memo.
    public var author: String
    /// The date of the memo, in the document's date format.
    public var date: String
    /// The time of the memo.
    public var time: String
    /// The body of the memo.
    public var text: String

    public init(author: String, date: String, time: String, text: String) {
        self.author = author
        self.date = date
        self.time = time
        self.text = text
    }
}

/// A hyperlink. Section 5, hyperlinks.
public struct Hyperlink: Equatable, Sendable {
    /// The target of the link.
    public var url: String
    /// The text shown for the link.
    public var text: String

    public init(url: String, text: String) {
        self.url = url
        self.text = text
    }
}

/// A bullet attached to a paragraph. Section 5, bullets.
public struct Bullet: Equatable, Sendable {
    /// The text of the bullet.
    public var text: String
    /// The code point the bullet uses, when the format stores one.
    public var codePoint: Int?

    public init(text: String, codePoint: Int? = nil) {
        self.text = text
        self.codePoint = codePoint
    }
}

/// A field whose value the document supplies.
public struct Field: Equatable, Sendable {
    /// The kind of the field, for example a page number.
    public var kind: String
    /// The text the field shows.
    public var text: String

    public init(kind: String, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// An object the format has but the reader does not model, such as an
/// equation. Section 6.3, the placeholder path.
public struct UnsupportedObject: Equatable, Sendable {
    /// The name of the element that carried the object.
    public var elementName: String
    /// The raw text inside the object, when it has any.
    public var text: String
    /// The size of the object on the page, when the file gives it.
    public var width: Unit = .hwp(0)
    public var height: Unit = .hwp(0)
    /// The gap between the object and its caption.
    public var captionGap: Int = 0

    public init(elementName: String, text: String = "") {
        self.elementName = elementName
        self.text = text
    }
}
