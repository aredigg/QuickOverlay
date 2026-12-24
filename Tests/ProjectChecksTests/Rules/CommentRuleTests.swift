// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `CommentRuleTests` guards that explanations stand in the documentation, not inside the code.
@Suite struct CommentRuleTests {
  /// `commentsInsideCodeAreFound()` fails if a comment can hide in the code.
  @Test func commentsInsideCodeAreFound() {
    let code =
      LicenseRule.notice.joined(separator: "\n") + """


        // MARK: - Section
        /// `a` is documented.
        let a = 1 // why
        func run() {
          /// explains the next line
          a + 1
          /* let old = 2 */
        }
        """
    #expect(CommentRule().lines(in: code) == [5, 7, 9, 11])
  }

  /// `commentsInMetalAreFound()` fails if a comment can hide in code for the graphics processor.
  @Test func commentsInMetalAreFound() {
    let code =
      LicenseRule.notice.joined(separator: "\n") + """

        #include <metal_stdlib>
        /// `half_pi` is documented.
        constant float half_pi = 1.57; // why
        float twice(float value) {
          /* explains the next line */
          return value * 2 /* and this one */;
        }
        """
    #expect(CommentRule().lines(in: code, at: "Sources/A/A.metal") == [6, 8, 9])
    #expect(CommentRule().lines(in: code, at: "Sources/A/A.h") == [6, 8, 9])
  }

  /// `noticeAndToolsVersionPass()` fails if comments that must exist are reported.
  @Test func noticeAndToolsVersionPass() {
    let notice = LicenseRule.notice.joined(separator: "\n")
    let manifest = "// swift-tools-version: 6.4\n" + notice + "\n\nlet a = 1\n"
    #expect(CommentRule().lines(in: manifest, at: "Package.swift").isEmpty)
    #expect(CommentRule().lines(in: notice + "\n\nlet a = 1\n").isEmpty)
  }

  /// `noticeFurtherDownIsFound()` fails if the notice can be pasted anywhere in a file.
  @Test func noticeFurtherDownIsFound() {
    let notice = LicenseRule.notice.joined(separator: "\n")
    #expect(CommentRule().lines(in: notice + "\n\nlet a = 1\n" + notice) == [6, 7, 8])
  }
}
