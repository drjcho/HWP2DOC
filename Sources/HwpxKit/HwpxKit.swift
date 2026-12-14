// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The neutral document model.
///
/// Section 4, design rule 2: the model follows the KS X 6101 standard, not the
/// reference sample, and carries unsupported elements as an `unsupported` node
/// so writers can emit a visible placeholder and a report entry.
public enum HwpxKitVersion {
    public static let current = "0.1.0"
}
