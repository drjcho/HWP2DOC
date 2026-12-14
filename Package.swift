// swift-tools-version: 6.0
// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PackageDescription

let package = Package(
    name: "HWP2DOC",
    products: [
        .library(name: "HwpxKit", targets: ["HwpxKit"]),
        .library(name: "HwpxLayout", targets: ["HwpxLayout"]),
        .library(name: "Hwp2docApp", targets: ["Hwp2docApp"]),
        .executable(name: "hwpxconv", targets: ["hwpxconv"]),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "HwpxKit",
            resources: [.process("Resources")]
        ),
        .target(
            name: "HwpxLayout",
            dependencies: ["HwpxKit"]
        ),
        .target(
            name: "Hwp2docApp",
            dependencies: ["HwpxKit", "HwpxLayout"],
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "hwpxconv",
            dependencies: ["HwpxKit", "HwpxLayout"]
        ),
        .testTarget(
            name: "HwpxKitTests",
            dependencies: ["HwpxKit"]
        ),
        .testTarget(
            name: "HwpxLayoutTests",
            dependencies: ["HwpxLayout", "HwpxKit"]
        ),
        .testTarget(
            name: "Hwp2docAppTests",
            dependencies: ["Hwp2docApp", "HwpxKit", "HwpxLayout", "hwpxconv"]
        ),
    ]
)
