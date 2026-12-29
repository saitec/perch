// swift-tools-version:5.10
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [
        .library(name: "PerchRemote", targets: ["PerchRemote"]),
    ],
    targets: [
        // Shared by the Mac and the phone. No UI.
        .target(name: "PerchKit"),
        // The orb, the ink, the cards and the ear. Both apps draw with these.
        .target(name: "PerchUI", dependencies: ["PerchKit"]),
        // Everything the phone app shows. It also builds on the Mac, so it can be tested there.
        .target(name: "PerchRemote", dependencies: ["PerchKit", "PerchUI"]),
        // The Mac app, as a library so the checks and the pictures can use it.
        .target(name: "PerchMac", dependencies: ["PerchKit", "PerchUI"]),
        .executableTarget(name: "Perch", dependencies: ["PerchMac"]),
        // `perch` on the command line, and the tools Claude uses to act on the Mac.
        .executableTarget(name: "perch-tool", dependencies: ["PerchKit"]),
        .executableTarget(name: "perch-check", dependencies: ["PerchKit", "PerchMac", "PerchRemote", "PerchUI"]),
        .executableTarget(name: "perch-pictures", dependencies: ["PerchKit", "PerchMac", "PerchRemote", "PerchUI"]),
    ]
)
