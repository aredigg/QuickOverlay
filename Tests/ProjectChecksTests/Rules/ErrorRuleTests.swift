// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `ErrorRuleTests` guards that every fault in the app can be told to the user.
@Suite struct ErrorRuleTests {
  /// `errorsWithoutExplanationAreFound(_:)` fails if a module can have errors without a message.
  ///
  /// - Parameter code: `String`. An error that says nothing to the user, on the second line.
  @Test(arguments: [
    "\nenum MovieError: Error { case damaged }",
    "\npublic struct MovieError: Sendable, Swift::Error { }",
    "\nenum MovieError: LocalizedError { case damaged }",
    "enum MovieError { case damaged }\nextension MovieError: Error { }",
    "struct Movie {\n  private enum Fault: Error { case damaged }\n}",
  ])
  func errorsWithoutExplanationAreFound(_ code: String) {
    #expect(ErrorRule().lines(in: code, at: "Sources/MovieContainer/A.swift") == [2])
    #expect(ErrorRule().lines(in: code, at: "App/A.swift") == [2])
  }

  /// `unknownFaultsAreFound(_:)` fails if other modules cannot see how a function can fail.
  ///
  /// - Parameter code: `String`. A declaration for other modules that can throw anything.
  @Test(arguments: [
    "\npublic func load() throws { }",
    "public struct Movie {\n  public init(_ place: URL) async throws { }\n}",
    "public protocol Reader {\n  func read() throws -> Int\n}",
    "public extension Movie {\n  public func load() throws(any Error) { }\n}",
  ])
  func unknownFaultsAreFound(_ code: String) {
    #expect(ErrorRule().lines(in: code, at: "Sources/MovieContainer/A.swift") == [2])
  }

  /// `clearErrorsPass(_:)` fails if code that follows the rule is reported.
  ///
  /// - Parameter code: `String`. One line that is allowed.
  @Test(arguments: [
    "public enum MovieError: ExplainedError { case damaged }",
    "struct ErrorList { let errors: [any Error] }",
    "public func load() throws(MovieError) { }",
    "public func count() -> Int { 1 }",
    "func load() throws { }",
    "protocol Reader { func read() throws }",
    "public struct Movie { func load() throws { } }",
  ])
  func clearErrorsPass(_ code: String) {
    #expect(ErrorRule().lines(in: code, at: "Sources/MovieContainer/A.swift").isEmpty)
  }

  /// `toolsAndTestsAreFree()` fails if code that no user sees needs a message.
  @Test func toolsAndTestsAreFree() {
    let code = "public enum Fault: Error { case wrong }"
    #expect(ErrorRule().lines(in: code, at: "Sources/ProjectChecks/A.swift").isEmpty)
    #expect(ErrorRule().lines(in: code, at: "Tests/TestSupport/A.swift").isEmpty)
    let base = "public protocol ExplainedError: LocalizedError { }"
    #expect(ErrorRule().lines(in: base, at: "Sources/OverlayFoundation/A.swift").isEmpty)
  }
}
