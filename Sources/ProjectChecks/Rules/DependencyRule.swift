// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DependencyRule` forbids code from others, and frameworks in modules where they do not belong.
///
/// ## Purpose
///
/// QuickOverlay uses only what Apple ships. Drawing and interface stay in their own modules, so
/// that everything else can be tested without a window.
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
  /// `[String: Set<String>]`. A name that ends with `Tests` stands only for the tests of a module.
  /// A screen only asks for pictures if there is a window, so the tests of playback open one.
  /// Frameworks that are not listed can be used everywhere.
  private static let homes: [String: Set<String>] = {
    let drawing: Set = ["OverlayRendering", "MediaPipeline", "OverlayInterface", "App"]
    return [
      "Metal": drawing, "MetalFX": drawing, "MetalKit": drawing,
      "MetalPerformanceShaders": drawing,
      "SwiftUI": ["OverlayInterface", "App"],
      "AppKit": ["App", "MediaPipelineTests"],
      "UIKit": ["App"],
    ]
  }()

  /// `metalFiles` holds the endings of files with Metal code.
  ///
  /// `Set<String>`. Such files are used in the same modules as the framework.
  private static let metalFiles: Set<String> = ["h", "metal"]

  /// `metalLibraries` holds the libraries that Apple ships for Metal code.
  ///
  /// `Set<String>`. The names after `#include`.
  private static let metalLibraries: Set<String> = ["metal_stdlib", "simd/simd.h"]

  /// `findings(in:)` looks at the manifest, the Xcode project, all file names and all imports.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. In the order of the files.
  func findings(in project: Project) -> [Finding] {
    let paths = Set(project.files.map(\.path))
    return project.files.flatMap { file in
      foreignCode(in: file, among: paths).map { position in
        Finding(
          path: file.path,
          position: position,
          message: "This brings in code from others. QuickOverlay uses only Apple's frameworks."
        )
      } + misplacedImports(in: file)
    }
  }

  /// `foreignCode(in:among:)` finds packages, scripts and libraries from others.
  ///
  /// - Parameters:
  ///   - file: `ProjectFile`. The file to look at.
  ///   - paths: `Set<String>`. All files of the project. Metal code can include those in its own
  ///     folder.
  /// - Returns: `[SourcePosition]`. The start of the file if the file itself is a library.
  private func foreignCode(in file: ProjectFile, among paths: Set<String>) -> [SourcePosition] {
    let folders = file.path.split(separator: "/")
    if folders.contains(where: { name in Self.libraryExtensions.contains { name.hasSuffix($0) } }) {
      return [SourcePosition(line: 1, column: 1)]
    }
    if file.fileExtension == "pbxproj" {
      return file.lines.enumerated()
        .filter { line in Self.projectMarks.contains { line.element.contains($0) } }
        .map { SourcePosition(line: $0.offset + 1, column: 1) }
    }
    if Self.metalFiles.contains(file.fileExtension) {
      let folder = folders.dropLast().map { $0 + "/" }.joined()
      return (file.source?.imports ?? [])
        .filter { !Self.metalLibraries.contains($0.module) && !paths.contains(folder + $0.module) }
        .map(\.position)
    }
    guard file.path == "Package.swift", let code = file.source?.code else { return [] }
    return code.indices.dropLast()
      .filter { Self.manifestCalls.contains(code[$0].text) && code[$0 + 1].text == "(" }
      .map { code[$0].position }
  }

  /// `misplacedImports(in:)` finds frameworks that do not belong in the file's module.
  ///
  /// - Parameter file: `ProjectFile`. The file to look at.
  /// - Returns: `[Finding]`. One for each import, and one for a file with Metal code. Tests can use
  ///   what their module can use.
  private func misplacedImports(in file: ProjectFile) -> [Finding] {
    var imports = file.source?.imports ?? []
    if Self.metalFiles.contains(file.fileExtension) {
      imports = [SourceCode.Import(module: "Metal", position: SourcePosition(line: 1, column: 1))]
    }
    let folder = file.path.split(separator: "/").dropFirst().first.map(String.init)
    let names = [file.module, folder].compactMap(\.self)
    return imports.compactMap { found in
      guard let homes = Self.homes[found.module], homes.isDisjoint(with: names) else { return nil }
      return Finding(
        path: file.path,
        position: found.position,
        message: "\(found.module) is only used in \(homes.sorted().joined(separator: ", "))."
      )
    }
  }
}
