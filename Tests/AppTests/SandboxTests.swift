// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Security
import Testing

/// `SandboxTests` guards the promise that the app reaches only what the user has chosen.
///
/// The tests run inside the finished app. While they run, Xcode itself lets the app read all files,
/// so only writing can be tried.
@Suite struct SandboxTests {
  /// `otherFilesCannotBeChanged()` fails if the app can write where nobody has allowed it.
  @Test func otherFilesCannotBeChanged() {
    let file = URL(filePath: #filePath).appendingPathExtension("tmp")
    defer { try? FileManager.default.removeItem(at: file) }
    let error = #expect(throws: CocoaError.self) { try Data().write(to: file) }
    #expect(error?.code == .fileWriteNoPermission)
  }

  /// `theAppHasNoOtherRights()` fails if the app is given a right that the plan does not mention.
  ///
  /// The two temporary exceptions and `get-task-allow` are added by Xcode for tests and debugging.
  @Test func theAppHasNoOtherRights() throws {
    var code: SecCode?
    var file: SecStaticCode?
    var details: CFDictionary?
    unsafe SecCodeCopySelf([], &code)
    unsafe SecCodeCopyStaticCode(try #require(code), [], &file)
    unsafe SecCodeCopySigningInformation(
      try #require(file), SecCSFlags(rawValue: kSecCSSigningInformation), &details)
    let signature = try #require(details as? [String: Any])
    let rights = try #require(signature[kSecCodeInfoEntitlementsDict as String] as? [String: Any])
    #expect(
      rights.keys.sorted() == [
        "com.apple.security.app-sandbox",
        "com.apple.security.files.user-selected.read-write",
        "com.apple.security.get-task-allow",
        "com.apple.security.network.client",
        "com.apple.security.temporary-exception.files.absolute-path.read-only",
        "com.apple.security.temporary-exception.mach-lookup.global-name",
      ])
  }
}
