// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import ProjectChecks

/// `LicenseRuleTests` guards that no source file is published without its license notice.
@Suite struct LicenseRuleTests {
  /// `notice` is a correct notice.
  ///
  /// `String`. Three lines without a line break at the end.
  private let notice = LicenseRule.notice.joined(separator: "\n")

  /// `noticeIsTheOneFromTheLicense()` fails if our notice differs from the text in the license.
  @Test func noticeIsTheOneFromTheLicense() throws {
    let root = URL(filePath: #filePath).appending(path: "../../../../").standardizedFileURL
    let license = try String(contentsOf: root.appending(path: "LICENSE"), encoding: .utf8)
    #expect(LicenseRule.notice.count == 3)
    #expect(
      license.contains(LicenseRule.notice.map { "  " + $0.dropFirst(3) }.joined(separator: "\n")))
  }

  /// `filesWithNoticePass(_:)` fails if correct files are reported.
  ///
  /// - Parameter path: `String`. A file that has the notice, or does not need it.
  @Test(arguments: ["Sources/A/A.swift", "Sources/A/A.metal", "Package.swift", "README.md"])
  func filesWithNoticePass(_ path: String) {
    let first = path == "Package.swift" ? "// swift-tools-version: 6.4\n" : ""
    let text = path == "README.md" ? "# Title" : first + notice + "\n\nlet a = 1\n"
    #expect(LicenseRule().lines(in: text, at: path).isEmpty)
  }

  /// `noticeMustStandFirst()` fails if anything but the tools version can stand above the notice.
  @Test func noticeMustStandFirst() {
    let manifest = "// swift-tools-version: 6.4\n" + notice
    #expect(LicenseRule().lines(in: manifest, at: "Sources/A/A.swift") == [1])
  }

  /// `filesWithoutNoticeAreFound(_:)` fails if a source file can lack the notice.
  ///
  /// - Parameter path: `String`. A kind of file that needs the notice.
  @Test(arguments: [
    "App/A.swift", "Sources/A/A.metal", "Sources/A/A.h", "Package.swift", "App/A.xcconfig",
  ])
  func filesWithoutNoticeAreFound(_ path: String) {
    #expect(LicenseRule().lines(in: "", at: path) == [1])
    #expect(LicenseRule().lines(in: "let a = 1\nlet b = 2\n" + notice, at: path) == [1])
    let changed = notice.replacing("v. 2.0", with: "v. 2.1")
    #expect(LicenseRule().lines(in: changed, at: path) == [1])
  }
}
