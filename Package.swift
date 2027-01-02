// swift-tools-version: 6.4
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import PackageDescription

/// `strict` holds the compiler settings that every target uses.
///
/// `[SwiftSetting]`. Turns on every upcoming language feature that is not yet part of language
/// mode 6, checks memory safety, and treats all warnings as errors.
let strict: [SwiftSetting] = [
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("ImmutableWeakCaptures"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("InternalImportsByDefault"),
  .enableUpcomingFeature("MemberImportVisibility"),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .strictMemorySafety(),
  .treatAllWarnings(as: .error),
]

/// `package` describes all shared code of QuickOverlay.
///
/// `Package`. Each target lists every module it may import. A module never imports one that is
/// listed after it, so dependencies only point downwards.
let package = Package(
  name: "QuickOverlay",
  defaultLocalization: "en",
  platforms: [.macOS(.v27), .iOS(.v27)],
  products: [
    .library(name: "OverlayInterface", targets: ["OverlayInterface"])
  ],
  targets: [
    .target(
      name: "OverlayFoundation",
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: strict
    ),
    .target(
      name: "MovieContainer",
      dependencies: ["OverlayFoundation"],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: strict
    ),
    .target(
      name: "Telemetry",
      dependencies: ["OverlayFoundation", "MovieContainer"],
      swiftSettings: strict
    ),
    .target(
      name: "TelemetryAnalysis",
      dependencies: ["OverlayFoundation", "MovieContainer", "Telemetry"],
      swiftSettings: strict
    ),
    .target(
      name: "Cartography",
      dependencies: ["OverlayFoundation"],
      swiftSettings: strict
    ),
    .target(
      name: "OverlayModel",
      dependencies: ["OverlayFoundation", "MovieContainer", "Telemetry", "TelemetryAnalysis"],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: strict
    ),
    .target(
      name: "OverlayRendering",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "TelemetryAnalysis", "Cartography",
        "OverlayModel",
      ],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: strict
    ),
    .target(
      name: "MediaPipeline",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "TelemetryAnalysis", "Cartography",
        "OverlayModel", "OverlayRendering",
      ],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: strict
    ),
    .target(
      name: "OverlayInterface",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "TelemetryAnalysis", "Cartography",
        "OverlayModel", "OverlayRendering", "MediaPipeline",
      ],
      resources: [.process("Localizable.xcstrings")],
      swiftSettings: strict
    ),
    .executableTarget(name: "ProjectChecks", swiftSettings: strict),
    .target(
      name: "TestSupport",
      dependencies: ["OverlayFoundation"],
      path: "Tests/TestSupport",
      swiftSettings: strict
    ),
    .testTarget(
      name: "OverlayFoundationTests",
      dependencies: ["OverlayFoundation", "TestSupport"],
      resources: [.copy("Data/GeodesicLines.txt")],
      swiftSettings: strict
    ),
    .testTarget(
      name: "MovieContainerTests",
      dependencies: ["OverlayFoundation", "MovieContainer", "TestSupport"],
      swiftSettings: strict
    ),
    .testTarget(
      name: "TelemetryTests",
      dependencies: ["OverlayFoundation", "MovieContainer", "Telemetry", "TestSupport"],
      resources: [.copy("Data")],
      swiftSettings: strict
    ),
    .testTarget(
      name: "TelemetryAnalysisTests",
      dependencies: ["OverlayFoundation", "Telemetry", "TelemetryAnalysis", "TestSupport"],
      swiftSettings: strict
    ),
    .testTarget(
      name: "OverlayModelTests",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "OverlayModel", "TestSupport",
      ],
      swiftSettings: strict
    ),
    .testTarget(
      name: "OverlayRenderingTests",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "OverlayModel", "OverlayRendering", "TestSupport",
      ],
      swiftSettings: strict
    ),
    .testTarget(
      name: "MediaPipelineTests",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "OverlayModel", "OverlayRendering",
        "MediaPipeline", "TestSupport",
      ],
      swiftSettings: strict
    ),
    .testTarget(
      name: "OverlayInterfaceTests",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "OverlayModel", "OverlayInterface",
        "TestSupport",
      ],
      swiftSettings: strict
    ),
    .testTarget(
      name: "PictureTests",
      dependencies: ["OverlayFoundation", "OverlayModel", "OverlayRendering", "TestSupport"],
      resources: [.copy("References")],
      swiftSettings: strict
    ),
    .testTarget(
      name: "ProjectChecksTests",
      dependencies: ["ProjectChecks", "TestSupport"],
      swiftSettings: strict
    ),
    .testTarget(
      name: "SpeedTests",
      dependencies: [
        "OverlayFoundation", "MovieContainer", "Telemetry", "OverlayModel", "OverlayRendering",
        "TestSupport",
      ],
      swiftSettings: strict
    ),
  ],
  swiftLanguageModes: [.v6]
)
