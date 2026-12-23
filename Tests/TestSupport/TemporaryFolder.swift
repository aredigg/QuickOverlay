// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `TemporaryFolder` creates folders with test files.
///
/// ## Purpose
///
/// Lets tests read real files without leaving anything behind.
public enum TemporaryFolder {
  /// `use(with:_:)` creates a folder, runs some work, and deletes the folder.
  ///
  /// - Parameters:
  ///   - files: `[String: String]`. The content of each file by its path in the folder. Leave it
  ///     out for an empty folder.
  ///   - work: `(URL) async throws -> Void`. Receives the folder.
  /// - Throws: Errors from the work, and errors from Foundation if the files cannot be written.
  public static func use(
    with files: [String: String] = [:], _ work: (URL) async throws -> Void
  ) async throws {
    let root = URL.temporaryDirectory.appending(path: "QuickOverlayTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    for (path, text) in files {
      let file = root.appending(path: path)
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(text.utf8).write(to: file)
    }
    try await work(root)
  }
}
