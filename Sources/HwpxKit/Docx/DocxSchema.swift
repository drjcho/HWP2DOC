// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The child element order of the WordprocessingML properties. Section 7.
///
/// Word rejects a file whose properties children are out of schema order, so
/// the order is encoded once here and every writer emits through it. A
/// properties element collects its children and this type sorts them by the
/// schema order before they are written.
public enum DocxSchema {
    /// The children a container allows and the order the schema fixes.
    ///
    /// A property container holds its children in the order of the schema,
    /// and Word refuses a file whose children come in another order. A
    /// block container holds the paragraphs, the tables and the sections of
    /// the document, and the schema lets them repeat in any order, so only
    /// the children it allows are checked.
    public struct ChildRule: Equatable, Sendable {
        /// The children the container allows.
        public let allowed: [String]
        /// The children whose order the schema fixes, in that order.
        ///
        /// A child that the container allows but that is not in this list
        /// has no place the schema fixes, a bookmark for example, so it
        /// never breaks the order of the others.
        public let order: [String]

        /// A rule for a container whose children come in the order of the
        /// schema.
        ///
        /// - Parameter order: the children in the order of the schema.
        public init(ordered order: [String]) {
            self.allowed = order
            self.order = order
        }

        /// A rule for a container whose children come in any order.
        ///
        /// - Parameter allowed: the children the container allows.
        public init(allowed: [String]) {
            self.allowed = allowed
            self.order = []
        }

        /// A rule for a container whose children come in any order, with a
        /// few of them in the order the schema fixes.
        ///
        /// - Parameters:
        ///   - allowed: the children the container allows.
        ///   - order: the children whose order the schema fixes.
        public init(allowed: [String], order: [String]) {
            self.allowed = allowed
            self.order = order
        }
    }

    /// The children of every container the validator checks.
    ///
    /// The table lives here and not in the validator, so the order of the
    /// schema is written down once. A container that is not in the table
    /// is not checked, because the schema does not say what its children
    /// are.
    public static let containerChildren: [String: ChildRule] = [
        // The property containers: the order of their children is fixed.
        "w:pPr": ChildRule(ordered: paragraphProperties),
        "w:rPr": ChildRule(ordered: runProperties),
        "w:tblPr": ChildRule(ordered: tableProperties),
        "w:tcPr": ChildRule(ordered: cellProperties),
        "w:sectPr": ChildRule(ordered: sectionProperties),
        "w:trPr": ChildRule(ordered: rowProperties),
        "w:style": ChildRule(ordered: style),
        "w:styles": ChildRule(ordered: styles),
        "w:docDefaults": ChildRule(ordered: documentDefaults),
        "w:num": ChildRule(ordered: numbering),
        "w:lvl": ChildRule(ordered: listLevel),
        "w:comment": ChildRule(ordered: comment),
        "w:sdtPr": ChildRule(ordered: structuredDocumentTag),
        "w:tblGrid": ChildRule(ordered: tableGrid),
        // The run fonts hold the names of the faces as attributes, so the
        // element holds no child at all.
        "w:rFonts": ChildRule(ordered: runFonts),
        // The block containers: the schema lets their children repeat in
        // any order, so they are checked as the set of the children they
        // allow and not as an order.
        "w:body": ChildRule(allowed: body),
        "w:tc": ChildRule(allowed: tableCell),
        "w:hdr": ChildRule(allowed: headerFooter),
        "w:ftr": ChildRule(allowed: headerFooter),
        // A table and a row keep the order of the schema: the properties
        // of the table come before its grid, and the grid before its rows.
        // The bookmarks of a table have no place the schema fixes.
        "w:tbl": ChildRule(
            allowed: table,
            order: ["w:tblPr", "w:tblGrid", "w:tr"]
        ),
        "w:tr": ChildRule(
            allowed: tableRow,
            order: ["w:tblPrEx", "w:trPr", "w:tc"]
        ),
    ]

    /// The order of the children of `w:pPr`.
    public static let paragraphProperties = [
        "w:pStyle",
        "w:keepNext",
        "w:keepLines",
        "w:pageBreakBefore",
        "w:framePr",
        "w:widowControl",
        "w:numPr",
        "w:suppressLineNumbers",
        "w:pBdr",
        "w:shd",
        "w:tabs",
        "w:suppressAutoHyphens",
        "w:kinsoku",
        "w:wordWrap",
        "w:overflowPunct",
        "w:topLinePunct",
        "w:autoSpaceDE",
        "w:autoSpaceDN",
        "w:bidi",
        "w:adjustRightInd",
        "w:snapToGrid",
        "w:spacing",
        "w:ind",
        "w:contextualSpacing",
        "w:mirrorIndents",
        "w:suppressOverlap",
        "w:jc",
        "w:textDirection",
        "w:textAlignment",
        "w:textboxTightWrap",
        "w:outlineLvl",
        "w:divId",
        "w:cnfStyle",
        "w:rPr",
        "w:sectPr",
        "w:pPrChange",
    ]

    /// The order of the children of `w:rPr`.
    public static let runProperties = [
        "w:rStyle",
        "w:rFonts",
        "w:b",
        "w:bCs",
        "w:i",
        "w:iCs",
        "w:caps",
        "w:smallCaps",
        "w:strike",
        "w:dstrike",
        "w:outline",
        "w:shadow",
        "w:emboss",
        "w:imprint",
        "w:noProof",
        "w:snapToGrid",
        "w:vanish",
        "w:webHidden",
        "w:color",
        "w:spacing",
        "w:w",
        "w:kern",
        "w:position",
        "w:sz",
        "w:szCs",
        "w:highlight",
        "w:u",
        "w:effect",
        "w:bdr",
        "w:shd",
        "w:fitText",
        "w:vertAlign",
        "w:rtl",
        "w:cs",
        "w:em",
        "w:lang",
        "w:eastAsianLayout",
        "w:specVanish",
        "w:oMath",
        "w:rPrChange",
    ]

    /// The order of the children of `w:rFonts`.
    ///
    /// The element holds the names of the faces as attributes, so it allows
    /// no child at all.
    public static let runFonts: [String] = []

    /// The order of the children of `w:tblPr`.
    public static let tableProperties = [
        "w:tblStyle",
        "w:tblpPr",
        "w:tblOverlap",
        "w:bidiVisual",
        "w:tblStyleRowBandSize",
        "w:tblStyleColBandSize",
        "w:tblW",
        "w:jc",
        "w:tblCellSpacing",
        "w:tblInd",
        "w:tblBorders",
        "w:shd",
        "w:tblLayout",
        "w:tblCellMar",
        "w:tblLook",
        "w:tblCaption",
        "w:tblDescription",
        "w:tblPrChange",
    ]

    /// The order of the children of `w:tcPr`.
    public static let cellProperties = [
        "w:cnfStyle",
        "w:tcW",
        "w:gridSpan",
        "w:hMerge",
        "w:vMerge",
        "w:tcBorders",
        "w:shd",
        "w:noWrap",
        "w:tcMar",
        "w:textDirection",
        "w:tcFitText",
        "w:vAlign",
        "w:hideMark",
        "w:headers",
        "w:cellIns",
        "w:cellDel",
        "w:cellMerge",
        "w:tcPrChange",
    ]

    /// The order of the children of `w:sectPr`.
    ///
    /// The schema of section 7 puts the header and the footer references
    /// first, before everything else, because they are a group of their own
    /// at the front of the element.
    public static let sectionProperties = [
        "w:headerReference",
        "w:footerReference",
        "w:footnotePr",
        "w:endnotePr",
        "w:type",
        "w:pgSz",
        "w:pgMar",
        "w:paperSrc",
        "w:pgBorders",
        "w:lnNumType",
        "w:pgNumType",
        "w:cols",
        "w:formProt",
        "w:vAlign",
        "w:noEndnote",
        "w:titlePg",
        "w:textDirection",
        "w:bidi",
        "w:rtlGutter",
        "w:docGrid",
        "w:printerSettings",
        "w:sectPrChange",
    ]

    /// The order of the children of `w:trPr`.
    public static let rowProperties = [
        "w:cnfStyle",
        "w:divId",
        "w:gridBefore",
        "w:gridAfter",
        "w:wBefore",
        "w:wAfter",
        "w:cantSplit",
        "w:trHeight",
        "w:tblHeader",
        "w:tblCellSpacing",
        "w:jc",
        "w:hidden",
        "w:ins",
        "w:del",
        "w:trPrChange",
    ]

    /// The order of the children of `w:tblGrid`.
    public static let tableGrid = ["w:gridCol"]

    /// The order of the children of `w:tr`.
    public static let tableRow = ["w:tblPrEx", "w:trPr", "w:tc"]

    /// The order of the children of `w:tc`.
    public static let tableCell = ["w:tcPr", "w:p", "w:tbl", "w:sdt", "w:customXml", "w:altChunk"]

    /// The order of the children of `w:tbl`.
    public static let table = ["w:tblPr", "w:tblGrid", "w:tr", "w:bookmarkStart", "w:bookmarkEnd"]

    /// The order of the children of `w:body`.
    public static let body = ["w:p", "w:tbl", "w:sectPr", "w:bookmarkStart", "w:bookmarkEnd", "w:customXml", "w:sdt", "w:proofErr", "w:permStart", "w:permEnd", "w:ins", "w:del", "w:moveFrom", "w:moveTo"]

    /// The order of the children of `w:tcBorders`.
    public static let cellBorders = [
        "w:top",
        "w:start",
        "w:left",
        "w:bottom",
        "w:end",
        "w:right",
        "w:insideH",
        "w:insideV",
        "w:tl2br",
        "w:tr2bl",
    ]

    /// The order of the children of `w:tblBorders`.
    public static let tableBorders = [
        "w:top",
        "w:start",
        "w:left",
        "w:bottom",
        "w:end",
        "w:right",
        "w:insideH",
        "w:insideV",
    ]

    /// The order of the children of `w:settings`.
    public static let settings = [
        "w:writeProtection",
        "w:view",
        "w:zoom",
        "w:removePersonalInformation",
        "w:removeDateAndTime",
        "w:doNotDisplayPageBoundaries",
        "w:displayBackgroundShape",
        "w:printPostScriptOverText",
        "w:printFractionalCharacterWidth",
        "w:printFormsData",
        "w:embedTrueTypeFonts",
        "w:embedSystemFonts",
        "w:saveSubsetFonts",
        "w:saveFormsData",
        "w:mirrorMargins",
        "w:alignBordersAndEdges",
        "w:bordersDoNotSurroundHeader",
        "w:bordersDoNotSurroundFooter",
        "w:gutterAtTop",
        "w:hideSpellingErrors",
        "w:hideGrammaticalErrors",
        "w:activeWritingStyle",
        "w:proofState",
        "w:formsDesign",
        "w:attachedTemplate",
        "w:linkStyles",
        "w:stylePaneFormatFilter",
        "w:stylePaneSortMethod",
        "w:documentType",
        "w:mailMerge",
        "w:revisionView",
        "w:trackChanges",
        "w:doNotTrackMoves",
        "w:doNotTrackFormatting",
        "w:documentProtection",
        "w:autoFormatOverride",
        "w:styleLockTheme",
        "w:styleLockQFSet",
        "w:defaultTabStop",
        "w:autoHyphenation",
        "w:consecutiveHyphenLimit",
        "w:hyphenationZone",
        "w:doNotHyphenateCaps",
        "w:showEnvelope",
        "w:summaryLength",
        "w:clickAndTypeStyle",
        "w:defaultTableStyle",
        "w:evenAndOddHeaders",
        "w:bookFoldRevPrinting",
        "w:bookFoldPrinting",
        "w:bookFoldPrintingSheets",
        "w:drawingGridHorizontalSpacing",
        "w:drawingGridVerticalSpacing",
        "w:displayHorizontalDrawingGridEvery",
        "w:displayVerticalDrawingGridEvery",
        "w:doNotUseMarginsForDrawingGridOrigin",
        "w:drawingGridHorizontalOrigin",
        "w:drawingGridVerticalOrigin",
        "w:doNotShadeFormData",
        "w:noPunctuationKerning",
        "w:characterSpacingControl",
        "w:printTwoOnOne",
        "w:strictFirstAndLastChars",
        "w:noLineBreaksAfter",
        "w:noLineBreaksBefore",
        "w:savePreviewPicture",
        "w:doNotValidateAgainstSchema",
        "w:saveInvalidXml",
        "w:ignoreMixedContent",
        "w:alwaysShowPlaceholderText",
        "w:doNotDemarcateInvalidXml",
        "w:saveXmlDataOnly",
        "w:useXSLTWhenSaving",
        "w:saveThroughXslt",
        "w:showXMLTags",
        "w:alwaysMergeEmptyNamespace",
        "w:updateFields",
        "w:hdrShapeDefaults",
        "w:footnotePr",
        "w:endnotePr",
        "w:compat",
        "w:docVars",
        "w:rsids",
        "w:attachedSchema",
        "w:themeFontLang",
        "w:clrSchemeMapping",
        "w:doNotIncludeSubdocsInStats",
        "w:doNotAutoCompressPictures",
        "w:forceUpgrade",
        "w:captions",
        "w:readModeInkLockDown",
        "w:smartTagType",
        "w:shapeDefaults",
        "w:doNotEmbedSmartTags",
        "w:decimalSymbol",
        "w:listSeparator",
    ]

    /// The order of the children of `w:compat`.
    public static let compatibility = [
        "w:useSingleBorderforContiguousCells",
        "w:wpJustification",
        "w:noTabHangInd",
        "w:noLeading",
        "w:spaceForUL",
        "w:noColumnBalance",
        "w:balanceSingleByteDoubleByteWidth",
        "w:noExtraLineSpacing",
        "w:doNotLeaveBackslashAlone",
        "w:ulTrailSpace",
        "w:doNotExpandShiftReturn",
        "w:spacingInWholePoints",
        "w:lineWrapLikeWord6",
        "w:printBodyTextBeforeHeader",
        "w:printColBlack",
        "w:wpSpaceWidth",
        "w:showBreaksInFrames",
        "w:subFontBySize",
        "w:suppressBottomSpacing",
        "w:suppressTopSpacing",
        "w:suppressSpacingAtTopOfPage",
        "w:suppressTopSpacingWP",
        "w:suppressSpBfAfterPgBrk",
        "w:swapBordersFacingPages",
        "w:convMailMergeEsc",
        "w:truncateFontHeightsLikeWP6",
        "w:mwSmallCaps",
        "w:usePrinterMetrics",
        "w:doNotSuppressParagraphBorders",
        "w:wrapTrailSpaces",
        "w:footnoteLayoutLikeWW8",
        "w:shapeLayoutLikeWW8",
        "w:alignTablesRowByRow",
        "w:forgetLastTabAlignment",
        "w:adjustLineHeightInTable",
        "w:autoSpaceLikeWord95",
        "w:noSpaceRaiseLower",
        "w:doNotUseHTMLParagraphAutoSpacing",
        "w:layoutRawTableWidth",
        "w:layoutTableRowsApart",
        "w:useWord97LineBreakRules",
        "w:doNotBreakWrappedTables",
        "w:doNotSnapToGridInCell",
        "w:selectFldWithFirstOrLastChar",
        "w:applyBreakingRules",
        "w:doNotWrapTextWithPunct",
        "w:doNotUseEastAsianBreakRules",
        "w:useWord2002TableStyleRules",
        "w:growAutofit",
        "w:useFELayout",
        "w:useNormalStyleForList",
        "w:doNotUseIndentAsNumberingTabStop",
        "w:useAltKinsokuLineBreakRules",
        "w:allowSpaceOfSameStyleInTable",
        "w:doNotSuppressIndentation",
        "w:doNotAutofitConstrainedTables",
        "w:autofitToFirstFixedWidthCell",
        "w:underlineTabInNumList",
        "w:displayHangulFixedWidth",
        "w:splitPgBreakAndParaMark",
        "w:doNotVertAlignCellWithSp",
        "w:doNotBreakConstrainedForcedTable",
        "w:doNotVertAlignInTxbx",
        "w:useAnsiKerningPairs",
        "w:cachedColBalance",
        "w:compatSetting",
    ]

    /// The order of the children of `w:styles`.
    public static let styles = [
        "w:docDefaults",
        "w:latentStyles",
        "w:style",
    ]

    /// The order of the children of `w:style`.
    public static let style = [
        "w:name",
        "w:aliases",
        "w:basedOn",
        "w:next",
        "w:link",
        "w:autoRedefine",
        "w:hidden",
        "w:uiPriority",
        "w:semiHidden",
        "w:unhideWhenUsed",
        "w:qFormat",
        "w:locked",
        "w:personal",
        "w:personalCompose",
        "w:personalReply",
        "w:rsid",
        "w:pPr",
        "w:rPr",
        "w:tblPr",
        "w:trPr",
        "w:tcPr",
        "w:tblStylePr",
    ]

    /// The order of the children of `w:docDefaults`.
    public static let documentDefaults = ["w:rPrDefault", "w:pPrDefault"]

    /// The order of the children of `w:num`.
    public static let numbering = ["w:abstractNumId", "w:lvlOverride"]

    /// The order of the children of `w:lvl`.
    public static let listLevel = [
        "w:start",
        "w:numFmt",
        "w:lvlRestart",
        "w:pStyle",
        "w:isLgl",
        "w:suff",
        "w:lvlText",
        "w:lvlPicBulletId",
        "w:legacy",
        "w:lvlJc",
        "w:pPr",
        "w:rPr",
    ]

    /// The order of the children of `w:comment`.
    public static let comment = ["w:p"]

    /// The order of the children of `w:hdr` and `w:ftr`.
    public static let headerFooter = ["w:p", "w:tbl", "w:sectPr"]

    /// The order of the children of `w:sdtPr`.
    public static let structuredDocumentTag = [
        "w:rPr",
        "w:alias",
        "w:tag",
        "w:id",
        "w:lock",
        "w:placeholder",
        "w:temporary",
        "w:showingPlcHdr",
        "w:dataBinding",
        "w:label",
        "w:tabIndex",
    ]

    /// Whether the name of an element is malformed.
    ///
    /// A name of the wordprocessingml namespace carries the prefix once,
    /// and the part after it is the name of the element. A name with a
    /// second colon in it is a name whose prefix was written twice, which
    /// is what a doubled prefix looks like, and Word does not know such a
    /// name: it opens the file with a repair prompt. The XML is well
    /// formed all the same, so the parser does not catch it.
    public static func isMalformedName(_ name: String) -> Bool {
        guard name.hasPrefix("w:") else { return false }
        let rest = name.dropFirst(2)
        return rest.contains(":")
    }
}
