// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `TemporaryFolder` is a folder for the files of a test.
///
/// ## Purpose
///
/// Lets tests read real files without leaving anything behind. The folder is deleted at the end of
/// the function that has created it, also if there is an error.
public struct TemporaryFolder: ~Copyable {
  /// `place` is where the folder is.
  ///
  /// `URL`. No other test uses it.
  public let place: URL

  /// `init(with:)` creates a folder.
  ///
  /// - Parameter files: `[String: String]`. The content of each file by its path in the folder.
  ///   Leave it out for an empty folder.
  /// - Throws: `any Error`. If the files cannot be written.
  public init(with files: [String: String] = [:]) throws {
    place = URL.temporaryDirectory.appending(path: "QuickOverlayTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
    for (path, text) in files {
      let file = place.appending(path: path)
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(text.utf8).write(to: file)
    }
  }

  /// `deinit` deletes the folder with everything in it.
  deinit { try? FileManager.default.removeItem(at: place) }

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
    let folder = try TemporaryFolder(with: files)
    try await work(folder.place)
  }
}
