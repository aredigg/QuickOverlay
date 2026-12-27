// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `UnusedDeclarationRuleTests` guards that dead code is found, and that living code is left alone.
@Suite struct UnusedDeclarationRuleTests {
  /// `unusedNames(in:)` checks a small project.
  ///
  /// - Parameter files: `[String: String]`. The content of each file by its path.
  /// - Returns: `[String]`. The first word between backticks in each message, sorted.
  private func unusedNames(in files: [String: String]) -> [String] {
    let project = Project(files: files.map { ProjectFile(path: $0.key, text: $0.value) })
    return UnusedDeclarationRule().findings(in: project)
      .map { String($0.message.split(separator: "`")[0]) }
      .sorted()
  }

  /// `unusedCodeIsFound()` fails if dead code can stay in the project.
  @Test func unusedCodeIsFound() {
    let code = """
      struct Dial {
        let size = 1
        let note = "size and Dial, but note only here" // note
        func draw() { size }
        func again() { again() }
        enum Way { case up, down }
      }
      func start(way: Dial.Way) { Dial([way], note: 1).draw(); way == .up }
      typealias Old = Int
      """
    #expect(
      unusedNames(in: ["Sources/A/A.swift": code]) == ["Old", "again", "down", "note", "start"])
  }

  /// `everyWayToUseANameCounts(_:)` fails if living code is called unused because of how it is
  /// used.
  ///
  /// - Parameter use: `String`. A line that uses the name `size`.
  @Test(arguments: [
    "\"\\(size)\"", "$size", "`size`", "\\A.size", "[size: 1]", "run([1: 2, size: 3])",
  ])
  func everyWayToUseANameCounts(_ use: String) {
    let code = "@main struct A { static let size = 1; static func main() { \(use) } }"
    #expect(unusedNames(in: ["Sources/A/A.swift": code]) == [])
  }

  /// `typesUsedAsAttributesCount(_:)` fails if an own actor or property wrapper is called unused.
  ///
  /// - Parameter attribute: `String`. One way to write the attribute.
  @Test(arguments: ["@Limited", "@Limited(1)", "@Sample.Limited", "@Sample::Limited"])
  func typesUsedAsAttributesCount(_ attribute: String) {
    let code = "struct Limited { }\n@main struct Start { \(attribute) static func main() { } }"
    #expect(unusedNames(in: ["Sources/A/A.swift": code]) == [])
  }

  /// `useInAnotherFileCounts()` fails if files are judged one at a time.
  @Test func useInAnotherFileCounts() {
    let files = [
      "Sources/A/A.swift": "public func shared() { }",
      "App/App.swift": "@main struct Start { static func main() { shared() } }",
    ]
    #expect(unusedNames(in: files) == [])
  }

  /// `internalCodeForTestsOnlyIsFound()` fails if code can live on only because a test calls it.
  @Test func internalCodeForTestsOnlyIsFound() {
    let files = [
      "Sources/A/A.swift": "func inner() { }\npublic func outer() { }",
      "Tests/ATests/ATests.swift":
        "@Test func run() { inner(); outer(); help() }\nfunc help() { }",
    ]
    #expect(unusedNames(in: files) == ["inner"])
  }

  /// `membersCanBeAsPublicAsTheirType()` fails if the access of a case or a requirement is misread.
  @Test func membersCanBeAsPublicAsTheirType() {
    let code = """
      public enum Way { case up }
      enum Side { case left }
      public protocol Reader { func read() }
      protocol Writer { func write() }
      public struct Point { let x = 1 }
      """
    let files = [
      "Sources/A/A.swift": code,
      "Tests/ATests/ATests.swift":
        "@Test func run(way: Way, side: Side) { way == .up; side == .left; read(); write(); x }",
    ]
    #expect(
      unusedNames(in: files) == ["Point", "Reader", "Side", "Writer", "left", "write", "x"])
  }

  /// `codeCalledByTheSystemIsLeftAlone()` fails if code that Apple's frameworks call is reported.
  @Test func codeCalledByTheSystemIsLeftAlone() {
    let code = """
      @main struct Start { static func main() { Delegate() } }
      class Delegate: NSObject, NSApplicationDelegate {
        func applicationWillFinishLaunching(_ notification: Notification) { Window() }
      }
      struct Window: SwiftUI::View, CustomStringConvertible, Hashable {
        let description = "window"
        func hash(into hasher: inout Hasher) { }
        init() { }
        deinit { }
        subscript(index: Int) -> Int { index }
        static func == (left: Self, right: Self) -> Bool { true }
        override func layout() { }
        enum Code: String { case first, second }
      }
      @Suite struct Checks { @Test func works() { } }
      enum Choice: CaseIterable { case yes, no }
      @Suite actor Lane { var unownedExecutor: UnownedSerialExecutor { queue } }
      let all = [Window.Code(rawValue: ""), Choice.allCases, all]
      """
    let thread = "class Lane: Thread { override func main() { } }; let all = [Lane(), all]"
    #expect(unusedNames(in: ["Sources/A/A.swift": code]) == ["all"])
    #expect(unusedNames(in: ["Sources/A/A.swift": thread]) == ["all"])
  }

  /// `metalFunctionsAreUsedByName()` fails if dead Metal code can stay, or if a function that Swift
  /// asks for by its name is called unused.
  @Test func metalFunctionsAreUsedByName() {
    let metal = """
      constant float limit = 1.0;
      constant float forgotten = 1.0;
      float edge(float place) { return place * limit; }
      float dead(float place) { return dead(place); }
      vertex float4 corner(uint number [[vertex_id]]) { return edge(number); }
      [[fragment]] half4 paint() { return 1; }
      fragment half4 old() { return 1; }
      kernel void count() { }
      """
    let swift = """
      @main struct Start { static func main() { load("corner"); load("paint"); edges("dead, old") } }
      """
    let files = ["Sources/A/A.metal": metal, "Sources/A/A.swift": swift]
    #expect(unusedNames(in: files) == ["count", "dead", "forgotten", "old"])
  }

  /// `protocolsOfAnExtensionCount()` fails if only the first line of a type decides what it is.
  @Test func protocolsOfAnExtensionCount() {
    let code = """
      @main struct Start { let description = "start" }
      extension Start: CustomStringConvertible { }
      extension Start: View { var body: Int { 1 } }
      """
    #expect(unusedNames(in: ["Sources/A/A.swift": code]) == [])
  }

  /// `classesNamedInTheInformationFileCount()` fails if a class is called unused although macOS
  /// creates it by its name.
  @Test func classesNamedInTheInformationFileCount() {
    let files = [
      "App/Info.plist": "<string>$(PRODUCT_MODULE_NAME).Report</string><string>Other</string>",
      "App/App.swift": "class Report { }\nclass Other { }",
    ]
    #expect(unusedNames(in: files) == ["Other"])
  }

  /// `aNameAloneProtectsNothing()` fails if dead code can hide behind a name that Apple uses.
  @Test func aNameAloneProtectsNothing() {
    let code = """
      @main struct Start { let body = 1; static func main() { Other() }
        let unownedExecutor = 1 }
      struct Other { static func main() { } }
      class Helper { func applicationWillFinishLaunching() { Helper() } }
      """
    #expect(
      unusedNames(in: ["Sources/A/A.swift": code])
        == ["Helper", "applicationWillFinishLaunching", "body", "main", "unownedExecutor"])
  }

  /// `manifestIsLeftAlone()` fails if the package description is called unused.
  @Test func manifestIsLeftAlone() {
    #expect(unusedNames(in: ["Package.swift": "let package = Package(name: \"A\")"]) == [])
  }
}
