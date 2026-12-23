// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `SwiftLexerTests` guards the border between code, texts and comments.
@Suite struct SwiftLexerTests {
  /// `pieces(of:as:)` lists the pieces of one kind in a piece of code.
  ///
  /// - Parameters:
  ///   - code: `String`. The Swift code to split.
  ///   - kind: `Token.Kind`. The kind to list.
  /// - Returns: `[String]`. The text of every piece of that kind, in order.
  private func pieces(of code: String, as kind: Token.Kind) -> [String] {
    SwiftLexer.tokens(in: code).filter { $0.kind == kind }.map(\.text)
  }

  /// `textIsNotCode(_:)` fails if words or comment marks inside a string are taken for code.
  ///
  /// - Parameter code: `String`. A string literal that looks like code inside.
  @Test(arguments: [
    #""func run() // no""#,
    ##"#"func "run"() \(no) // no"#"##,
    "\"\"\"\n  func \"run\"() // no\n  /* no */\n  \"\"\"",
    #""a \" func b""#,
    #""\\""#,
    #""""#,
  ])
  func textIsNotCode(_ code: String) {
    #expect(SwiftLexer.tokens(in: code).map(\.kind) == [.text])
  }

  /// `insertedCodeIsCode()` fails if code inside a string's insertions is overlooked.
  @Test func insertedCodeIsCode() {
    let nested = #""a \(format("b \(count + 1) c", width: 2)) d" + last"#
    #expect(pieces(of: nested, as: .word) == ["format", "count", "width", "last"])
    #expect(pieces(of: nested, as: .number) == ["1", "2"])
    let raw = ##"#"no \(code) but \#(speed) here"#"##
    #expect(pieces(of: raw, as: .word) == ["speed"])
  }

  /// `commentKindsAreSeparated()` fails if documentation and other comments are mixed up.
  @Test func commentKindsAreSeparated() {
    let code = """
      /// Shows `speed`.
      // aside
      //// rule
      /* outer /* inner */ still */ let speed = 1 // end
      """
    #expect(pieces(of: code, as: .documentation) == ["/// Shows `speed`."])
    #expect(
      pieces(of: code, as: .comment) == [
        "// aside", "//// rule", "/* outer /* inner */ still */", "// end",
      ])
    #expect(pieces(of: code, as: .word) == ["let", "speed"])
  }

  /// `divisionIsNotAPattern()` fails if a slash between values hides the code after it.
  @Test func divisionIsNotAPattern() {
    #expect(pieces(of: "a / b / c", as: .word) == ["a", "b", "c"])
    #expect(pieces(of: "(a)/b + d/2", as: .word) == ["a", "b", "d"])
  }

  /// `patternIsText()` fails if quotes or slashes inside a regular expression are taken for code.
  @Test func patternIsText() {
    #expect(pieces(of: #"let quote = /"\/\/ [a-z]/"#, as: .text) == [#"/"\/\/ [a-z]/"#])
    #expect(pieces(of: ##"match(#/"//"/#, in: line)"##, as: .text) == [##"#/"//"/#"##])
    #expect(pieces(of: ##"match(#/"//"/#, in: line)"##, as: .word) == ["match", "in", "line"])
  }

  /// `specialWordsKeepTheirKind()` fails if attributes, directives or escaped names are lost.
  @Test func specialWordsKeepTheirKind() {
    let code = "#if DEBUG\n@Test func `default`() { $0.value += $speed }\n#endif"
    #expect(pieces(of: code, as: .directive) == ["#if", "#endif"])
    #expect(pieces(of: code, as: .attribute) == ["@Test"])
    #expect(pieces(of: code, as: .escapedWord) == ["default"])
    #expect(pieces(of: code, as: .word) == ["DEBUG", "func", "$0", "value", "$speed"])
  }

  /// `numbersEndWhereTheyShould()` fails if a range or a member is swallowed by a number.
  @Test func numbersEndWhereTheyShould() {
    let code = "1...3, 0..<2, 1.5e-3, 0xFE + 1, 1_000.rounded(), 0x1p-2"
    #expect(
      pieces(of: code, as: .number) == [
        "1", "3", "0", "2", "1.5e-3", "0xFE", "1", "1_000", "0x1p-2",
      ])
    #expect(pieces(of: code, as: .word) == ["rounded"])
  }

  /// `positionsSurviveTextsOverSeveralLines()` fails if findings would point to the wrong place.
  @Test func positionsSurviveTextsOverSeveralLines() throws {
    let tokens = SwiftLexer.tokens(in: "let a = \"\"\"\n  one\n  \"\"\"; b\n  c.d")
    let b = try #require(tokens.first { $0.text == "b" })
    #expect(b.position == SourcePosition(line: 3, column: 8))
    #expect(!b.isFirstOnLine)
    let c = try #require(tokens.first { $0.text == "c" })
    #expect(c.position == SourcePosition(line: 4, column: 3))
    #expect(c.isFirstOnLine)
    #expect(!c.followsDirectly)
    let d = try #require(tokens.first { $0.text == "d" })
    #expect(d.followsDirectly)
  }

  /// `unfinishedCodeEnds(_:)` fails if a half-written file makes the check hang or crash.
  ///
  /// - Parameter code: `String`. Code that stops in the middle of something.
  @Test(arguments: [
    "\"abc", "\"a \\(b", "/* open", "#\"abc\"", "\"\"\"\n abc", "`name", "#/ab", "/",
  ])
  func unfinishedCodeEnds(_ code: String) {
    #expect(!SwiftLexer.tokens(in: code).isEmpty)
  }
}
