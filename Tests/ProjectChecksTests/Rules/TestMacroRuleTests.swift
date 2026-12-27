// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `TestMacroRuleTests` guards that tests which can run the wrong code are found, and no others.
@Suite struct TestMacroRuleTests {
  /// `macrosInClosuresAreFound(_:)` fails if a macro inside a closure passes.
  ///
  /// - Parameter code: `String`. Some lines with one such macro, in the last one.
  @Test(arguments: [
    "items.forEach { #expect($0 > 1) }",
    "try await run { value in try #require(value) }",
    "let lists = try names.map { name in try #require(table[name]) }",
    "lazy var check = { #expect(isOn) }()",
    "run(for: 1, { #expect(isOn) })",
    "self.init { #expect(isOn) }",
    "Task { for item in items { if item.isOn { #expect(item.size > 1) } } }",
    "Task { let item = try list.map { $0 }.first; #expect(item != nil) }",
    "#expect(throws: Problem.self) { try run(try #require(item)) }",
    "repeat { } while isOn\nrun { #expect(isOn) }",
    "repeat { } while run(1)\n[1, 2].forEach { #expect($0 > 1) }",
    "run {\n  print(\"\\(item)\")\n  #expect(isOn) }",
    "func check() { items.forEach { item in switch item { default: #expect(item) } } }",
  ])
  func macrosInClosuresAreFound(_ code: String) {
    #expect(TestMacroRule().lines(in: code) == [code.split(separator: "\n").count])
  }

  /// `otherMacrosPass(_:)` fails if a macro is reported although the compiler treats it well.
  ///
  /// - Parameter code: `String`. Some lines without a macro inside a closure.
  @Test(arguments: [
    "func check() { #expect(isOn) }",
    "func check() { #expect(items.allSatisfy { $0 > 1 }) }",
    "func check() { run([try #require(item)]) }",
    "@Test(arguments: [1, 2].map { $0 * 2 }) func check(_ item: Int) { #expect(item > 1) }",
    "func check(_ work: () -> Void = { }) async throws { #expect(isOn) }",
    "func check<Item>(_ item: Item)\nwhere Item.ID == Int {\n  #expect(isOn)\n}",
    "init() throws { try #require(isOn) }",
    "deinit { #expect(isOn) }",
    "subscript(item: Int) -> Int { #expect(item > 1); return 1 }",
    "var isRight: Bool { #expect(isOn); return true }",
    "var count: Int {\n  get { #expect(isOn); return 1 }\n  set { #expect(isOn) }\n}",
    "var count = 1 {\n  willSet { #expect(isOn) }\n  didSet { #expect(isOn) }\n}",
    "if let item = items.first { #expect(item > 1) } else { #expect(isOn) }",
    "if isOn,\n  items.isEmpty\n{\n  #expect(items.count == 0)\n}",
    "guard let item = items.first(where: { $0 > 1 }) else {\n  #expect(isOn)\n  return\n}",
    "for item in items.map({ $0 + 1 }) where item > 1 { #expect(item < 9) }",
    "while isOn { #expect(isOn) }",
    "repeat { #expect(isOn) } while isOn",
    "do { #expect(isOn) }\ncatch { #expect(error is Problem) }",
    "switch item { default: #expect(isOn) }",
    "defer { #expect(isOn) }",
    "let size = if isOn { try #require(sizes.first) } else { 0 }",
    "let items = list.map { $0 + 1 }\n#expect(items == [2])",
    "run { struct Check { func run() { #expect(isOn) } } }",
    "run { func check() { #expect(isOn) }; check() }",
    "let text = \"run { #expect(isOn) }\"",
  ])
  func otherMacrosPass(_ code: String) {
    #expect(TestMacroRule().lines(in: code).isEmpty)
  }
}
