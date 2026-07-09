// swift-tools-version: 6.2
// SPDX-FileCopyrightText: Copyright © 2026 ReallyMe Technologies Limited. All rights reserved
//
// SPDX-License-Identifier: Apache-2.0

import PackageDescription

let package = Package(
    name: "CSecp256k1",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "CSecp256k1",
            targets: ["CSecp256k1"]
        ),
    ],
    targets: [
        // The url and checksum below are managed by the Release workflow
        // (.github/workflows/release.yml): each release builds the artifact
        // in CI, patches these two lines, and tags that commit. Do not edit
        // them by hand.
        .binaryTarget(
            name: "CSecp256k1",
            url: "https://github.com/reallyme/CSecp256k1/releases/download/0.1.0/CSecp256k1.xcframework.zip",
            checksum: "bfe8cbeb8ffc7b2c7ee88392db2c0ee7f9bebc6f082fb6ec706e95d1ec006781"
        ),
    ]
)
