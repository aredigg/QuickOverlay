// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `DependencyRuleTests` guards that only Apple's code is used, and each framework in its place.
@Suite struct DependencyRuleTests {
  /// `foreignCodeInThePackageIsFound(_:)` fails if the package can bring in code from others.
  ///
  /// - Parameter line: `String`. One line of a package manifest.
  @Test(arguments: [
    ".package(url: \"https://example.com/a.git\", from: \"1.0.0\"),",
    ".package(path: \"../Other\"),",
    ".binaryTarget(name: \"Tool\", path: \"Tool.xcframework\"),",
    ".systemLibrary(name: \"CFFmpeg\"),",
    ".plugin(name: \"Tool\", package: \"Other\"),",
    ".unsafeFlags([\"-L/opt\"]),",
  ])
  func foreignCodeInThePackageIsFound(_ line: String) {
    let manifest = "let package = Package(name: \"A\", parts: [\n\(line)\n])"
    #expect(DependencyRule().lines(in: manifest, at: "Package.swift") == [2])
  }

  /// `ownCodePasses()` fails if our own targets or functions are taken for code from others.
  @Test func ownCodePasses() {
    let manifest = ".target(name: \"Telemetry\", dependencies: [\"OverlayFoundation\"])"
    #expect(DependencyRule().lines(in: manifest, at: "Package.swift").isEmpty)
    #expect(DependencyRule().lines(in: "func plugin(name: String) { }").isEmpty)
  }

  /// `foreignPartsOfTheXcodeProjectAreFound(_:)` fails if Xcode can bring in code from others.
  ///
  /// - Parameter line: `String`. One line of an Xcode project.
  @Test(arguments: [
    "isa = XCRemoteSwiftPackageReference;",
    "isa = PBXShellScriptBuildPhase;",
    "lastKnownFileType = wrapper.xcframework;",
    "lastKnownFileType = \"compiled.mach-o.dylib\";",
    "lastKnownFileType = archive.ar;",
  ])
  func foreignPartsOfTheXcodeProjectAreFound(_ line: String) {
    let path = "QuickOverlay.xcodeproj/project.pbxproj"
    #expect(DependencyRule().lines(in: "{\n\(line)\n}", at: path) == [2])
    let own = "isa = XCLocalSwiftPackageReference;"
    #expect(DependencyRule().lines(in: "{\n\(own)\n}", at: path).isEmpty)
  }

  /// `copiedLibrariesAreFound(_:)` fails if compiled code can lie in the project.
  ///
  /// - Parameter path: `String`. A compiled library.
  @Test(arguments: ["Vendor/liba.a", "App/b.dylib", "C.xcframework/Info.plist", "D.framework/D"])
  func copiedLibrariesAreFound(_ path: String) {
    #expect(DependencyRule().lines(in: "", at: path) == [1])
  }

  /// `foreignMetalCodeIsFound(_:)` fails if Metal code can bring in code from others.
  ///
  /// - Parameter line: `String`. One line that includes another file.
  @Test(arguments: ["#include <boost/math.h>", "#include \"../Other/Shapes.h\""])
  func foreignMetalCodeIsFound(_ line: String) {
    let path = "Sources/OverlayRendering/A.metal"
    #expect(DependencyRule().lines(in: "\n" + line, at: path) == [2])
    let own = "#include <metal_stdlib>\n#include <simd/simd.h>\n#include \"Shapes.h\""
    #expect(DependencyRule().lines(in: own, at: path) == [3])
    let files = [path: own, "Sources/OverlayRendering/Shapes.h": ""]
    let project = Project(files: files.map { ProjectFile(path: $0.key, text: $0.value) })
    #expect(DependencyRule().findings(in: project).map(\.description) == [])
  }

  /// `frameworksStayInTheirModules()` fails if drawing or interface can spread to other modules.
  @Test func frameworksStayInTheirModules() {
    let metal = "import Foundation\nimport Metal"
    #expect(DependencyRule().lines(in: metal, at: "Sources/Telemetry/A.swift") == [2])
    #expect(DependencyRule().lines(in: metal, at: "Sources/Cartography/A.swift") == [2])
    #expect(DependencyRule().lines(in: metal, at: "Sources/OverlayRendering/A.swift").isEmpty)
    #expect(DependencyRule().lines(in: metal, at: "Tests/OverlayRenderingTests/A.swift").isEmpty)
    let shader = "#include <metal_stdlib>"
    #expect(DependencyRule().lines(in: shader, at: "Sources/OverlayModel/A.metal") == [1])
    #expect(DependencyRule().lines(in: shader, at: "Sources/OverlayRendering/A.metal").isEmpty)
    let swiftUI = "import SwiftUI"
    #expect(DependencyRule().lines(in: swiftUI, at: "Sources/OverlayModel/A.swift") == [1])
    #expect(DependencyRule().lines(in: swiftUI, at: "Sources/OverlayInterface/A.swift").isEmpty)
    #expect(DependencyRule().lines(in: swiftUI, at: "App/A.swift").isEmpty)
    let appKit = "import AppKit"
    #expect(DependencyRule().lines(in: appKit, at: "Sources/OverlayInterface/A.swift") == [1])
    #expect(DependencyRule().lines(in: appKit, at: "App/A.swift").isEmpty)
    #expect(DependencyRule().lines(in: appKit, at: "Sources/MediaPipeline/A.swift") == [1])
    #expect(DependencyRule().lines(in: appKit, at: "Tests/OverlayRenderingTests/A.swift") == [1])
    #expect(DependencyRule().lines(in: appKit, at: "Tests/MediaPipelineTests/A.swift").isEmpty)
  }
}
