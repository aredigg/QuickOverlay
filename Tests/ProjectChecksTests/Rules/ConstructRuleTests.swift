// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `ConstructRuleTests` guards that shortcuts are found, and that similar code is not.
@Suite struct ConstructRuleTests {
  /// `shortcutsAreFound(_:)` fails if a forbidden shortcut passes.
  ///
  /// - Parameter code: `String`. One line with exactly one forbidden construct.
  @Test(arguments: [
    "if #available(macOS 28, *) { }",
    "guard #unavailable(macOS 28) else { return }",
    "@available(macOS 28, *) func new() { }",
    "@diagnose(DeprecatedDeclaration, as: ignored) func old() { }",
    "@preconcurrency import AVFoundation",
    "final class Box: @unchecked Sendable { }",
    "nonisolated(unsafe) var count = 0",
    "unowned(unsafe) let owner: Box",
    "let data = try! load()",
    "let view = item as! Dial",
    "let first = list.first!",
    "let url = URL(string: text)!",
    "let name = names[0]!.count",
    "let text = \"value \\(speed!)\"",
    "var player: Player!",
    "var list: Array<Int>!",
    "let ffmpeg = Process()",
  ])
  func shortcutsAreFound(_ code: String) {
    #expect(ConstructRule().lines(in: "\n" + code) == [2])
  }

  /// `onlyTheTestDiskStartsOtherPrograms()` fails if any other file can start a program, also if it
  /// only has a similar name, or if the disk for tests can use other shortcuts as well.
  @Test func onlyTheTestDiskStartsOtherPrograms() {
    let (rule, code) = (ConstructRule(), "let tool = Process()\nlet data = try! load()")
    #expect(rule.lines(in: code, at: "Tests/TestSupport/TestDisk.swift") == [2])
    for path in ["App/TestDisk.swift", "Tests/TestSupport/TestDisk2.swift", "Sources/A/A.swift"] {
      #expect(rule.lines(in: code, at: path) == [1, 2], "\(path)")
    }
  }

  /// `warningsInMetalCannotBeSilenced(_:)` fails if Metal code can hide a warning.
  ///
  /// - Parameter code: `String`. One line that silences the compiler.
  @Test(arguments: [
    "#pragma clang diagnostic ignored \"-Wunused-variable\"", "[[maybe_unused]] float size = 1;",
  ])
  func warningsInMetalCannotBeSilenced(_ code: String) {
    #expect(ConstructRule().lines(in: "\n" + code, at: "Sources/A/A.metal") == [2])
  }

  /// `similarCodePasses(_:)` fails if correct code is mistaken for a shortcut.
  ///
  /// - Parameter code: `String`. One line without any forbidden construct.
  @Test(arguments: [
    "if a != b && !isOn { run(!isOff) }",
    "let data = try? load() ?? [!isOn]",
    "let dial = item as? Dial",
    "let text = \"Stop! #available try! \\(a ? b : c)\"",
    "let info = ProcessInfo.processInfo",
    "nonisolated let size = 1",
    "return !list.isEmpty",
    "@Test(.disabled(if: a !== b)) func run() { }",
  ])
  func similarCodePasses(_ code: String) {
    #expect(ConstructRule().lines(in: code).isEmpty)
  }
}
