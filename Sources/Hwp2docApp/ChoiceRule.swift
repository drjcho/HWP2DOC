// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The rule of the choice of the output. Section 11.
///
/// The rule is a function of its own, so it can be proved without a window:
///
/// - a remembered choice starts the conversion at once;
/// - holding Option while opening shows the choice window again;
/// - when there is no remembered choice, the window always comes.
public enum ChoiceRule {
    /// What the app does when a file is opened.
    public enum Decision: Equatable, Sendable {
        /// The conversion starts at once with this format.
        case convert(OutputFormat)
        /// The choice window is shown.
        case ask
    }

    /// The decision for a file.
    ///
    /// - Parameters:
    ///   - remembered: the format the user remembered, when there is one.
    ///   - optionHeld: whether the option key was held down while the file
    ///     was opened.
    public static func decision(
        remembered: OutputFormat?,
        optionHeld: Bool
    ) -> Decision {
        if optionHeld { return .ask }
        if let remembered { return .convert(remembered) }
        return .ask
    }
}
