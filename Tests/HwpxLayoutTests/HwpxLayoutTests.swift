// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxLayout

final class HwpxLayoutTests: XCTestCase {
    func testPackageBuilds() {
        XCTAssertEqual(HwpxLayoutVersion.current, "0.1.0")
    }
}
