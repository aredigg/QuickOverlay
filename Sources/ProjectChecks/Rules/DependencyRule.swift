// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DependencyRule` forbids code from others, and frameworks in modules where they do not belong.
///
/// ## Purpose
///
/// QuickOverlay uses only what Apple ships. Drawing and interface stay in their own modules, so that
/// everything else can be tested without a window.
struct DependencyRule: ProjectRule {
  /// `manifestCalls` holds the parts of a package manifest that bring in code from others.
  ///
  /// `Set<String>`. Names of functions, without the dot in front.
  private static let manifestCalls: Set<String> = [
    "binaryTarget", "package", "plugin", "systemLibrary", "unsafeFlags",
  ]

  /// `projectMarks` holds the texts in an Xcode project that bring in code from others.
  ///
  /// `[String]`. Remote packages, scripts and compiled libraries.
  private static let projectMarks = [
    "XCRemoteSwiftPackageReference", "PBXShellScriptBuildPhase", "wrapper.xcframework",
    "compiled.mach-o.dylib", "archive.ar",
  ]

  /// `libraryExtensions` holds the endings of compiled libraries.
  ///
  /// `[String]`. With the dot, for files and folders.
  private static let libraryExtensions = [".a", ".dylib", ".framework", ".xcframework"]

  /// `homes` tells which modules can use a framework.
  ///
  /// `[String: Set<String>]`. Frameworks that are not listed can be used everywhere.
  private static let homes: [String: Set<String>] = {
    let drawing: Set = ["OverlayRendering", "MediaPipeline", "OverlayInterface", "App"]
    return [
      "Metal": drawing, "MetalFX": drawing, "MetalKit": drawing,
      "MetalPerformanceShaders": drawing,
      "SwiftUI": ["OverlayInterface", "App"],
      "AppKit": ["App"],
      "UIKit": ["App"],
    ]
  }()

  /// `findings(in:)` looks at the manifest, the Xcode project, all file names and all imports.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. In the order of the files.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file in
      foreignCode(in: file).map { position in
        Finding(
          path: file.path,
          position: position,
          message: "This brings in code from others. QuickOverlay uses only Apple's frameworks."
        )
      } + misplacedImports(in: file)
    }
  }

  /// `foreignCode(in:)` finds packages, scripts and compiled libraries from others.
  ///
  /// - Parameter file: `ProjectFile`. The file to look at.
  /// - Returns: `[SourcePosition]`. The start of the file if the file itself is a library.
  private func foreignCode(in file: ProjectFile) -> [SourcePosition] {
    let folders = file.path.split(separator: "/")
    if folders.contains(where: { name in Self.libraryExtensions.contains { name.hasSuffix($0) } }) {
      return [SourcePosition(line: 1, column: 1)]
    }
    if file.fileExtension == "pbxproj" {
      let lines = file.text.split(separator: "\n", omittingEmptySubsequences: false)
      return lines.indices
        .filter { index in Self.projectMarks.contains { lines[index].contains($0) } }
        .map { SourcePosition(line: $0 + 1, column: 1) }
    }
    guard file.path == "Package.swift", let code = file.swift?.code else { return [] }
    return code.indices.dropLast()
      .filter { Self.manifestCalls.contains(code[$0].text) && code[$0 + 1].text == "(" }
      .map { code[$0].position }
  }

  /// `misplacedImports(in:)` finds frameworks that do not belong in the file's module.
  ///
  /// - Parameter file: `ProjectFile`. The file to look at.
  /// - Returns: `[Finding]`. One for each import. Tests can use what their module can use.
  private func misplacedImports(in file: ProjectFile) -> [Finding] {
    (file.swift?.imports ?? []).compactMap { found in
      guard let homes = Self.homes[found.module], !homes.contains(file.module ?? "") else {
        return nil
      }
      return Finding(
        path: file.path,
        position: found.position,
        message: "\(found.module) is only used in \(homes.sorted().joined(separator: ", "))."
      )
    }
  }
}
