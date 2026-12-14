// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// Whether the PDF output is in this build.
///
/// The choice of the PDF is behind the build setting `PDF_ENABLED`,
/// and the code path is compiled out rather than merely disabled at run
/// time.
///
/// The condition is set by the build, so a build without it carries no
/// PDF code at all: the button of the choice window is not in the
/// binary, and the list of the formats of the build holds the DOCX
/// only.
public enum PDFSupport {
    /// Whether the PDF output is in this build.
    public static let enabled: Bool = {
        #if PDF_ENABLED
        return true
        #else
        return false
        #endif
    }()

    /// The formats the app offers.
    ///
    /// The PDF is not in the list when the build does not write it.
    public static var offeredFormats: [OutputFormat] {
        #if PDF_ENABLED
        return [.docx, .pdf]
        #else
        return [.docx]
        #endif
    }
}
