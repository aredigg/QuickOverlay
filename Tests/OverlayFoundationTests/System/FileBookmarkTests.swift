// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing

/// `FileBookmarkTests` guards that a project finds its videos again.
@Suite struct FileBookmarkTests {
  /// `reopen(_:)` does what saving and opening a project do.
  ///
  /// - Parameter bookmark: `FileBookmark`. The one to save.
  /// - Returns: `FileBookmark`. The same one, read from the saved form.
  /// - Throws: Errors from Foundation if it cannot be saved or read.
  private func reopen(_ bookmark: FileBookmark) throws -> FileBookmark {
    try JSONDecoder().decode(FileBookmark.self, from: JSONEncoder().encode(bookmark))
  }

  /// `aFileIsFoundAgain(as:)` fails if a video is lost because it was renamed or moved, or if
  /// nobody learns that it was.
  ///
  /// - Parameter path: `String`. Where the file is after the project was saved.
  /// - Throws: Errors from Foundation if a file cannot be written, moved or read.
  @Test(arguments: ["a.mp4", "Lunch.mp4", "Trip/a.mp4"])
  func aFileIsFoundAgain(as path: String) async throws {
    try await TemporaryFolder.use(with: ["a.mp4": "video", "Trip/notes.txt": ""]) { folder in
      let old = folder.appending(path: "a.mp4")
      let saved = try reopen(try #require(await FileBookmark(old)))
      let new = folder.appending(path: path)
      if new != old { try FileManager.default.moveItem(at: old, to: new) }
      let found = try #require(await saved.find())
      #expect(found.place.pathComponents.suffix(2) == new.pathComponents.suffix(2))
      #expect(try Data(contentsOf: found.place) == Data("video".utf8))
      #expect(found.isOutdated == (new != old))
    }
  }

  /// `aCopyTakesItsPlace()` fails if a video is lost because it was restored from a backup, which
  /// makes a new file with the same name.
  @Test func aCopyTakesItsPlace() async throws {
    try await TemporaryFolder.use(with: ["a.mp4": "video"]) { folder in
      let place = folder.appending(path: "a.mp4")
      let saved = try reopen(try #require(await FileBookmark(place)))
      try FileManager.default.removeItem(at: place)
      #expect(await saved.find()?.place == nil)
      try Data("copy".utf8).write(to: place)
      let found = try #require(await saved.find())
      #expect(try Data(contentsOf: found.place) == Data("copy".utf8) && found.isOutdated)
    }
  }
}
