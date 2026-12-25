// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation

/// `MediaReference` says which file belongs to a project.
///
/// ## Purpose
///
/// A project does not hold its videos, because they are far too large. It only knows where they
/// are.
public struct MediaReference: Codable, Hashable, Identifiable, Sendable {
  /// `id` stands for this file, wherever it is.
  ///
  /// `UUID`. Stays the same if the file is moved.
  public let id: UUID

  /// `place` is where the file was the last time that the app has seen it.
  ///
  /// `URL`. The real place, without links.
  public let place: URL

  /// `bookmark` finds the file again.
  ///
  /// `FileBookmark?`. `nil` if macOS could not make one. The app then tries `place`.
  private let bookmark: FileBookmark?

  /// `init(_:bookmark:)` creates a reference to a file that is new in the project.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is.
  ///   - bookmark: `FileBookmark?`. Finds the file again later.
  public init(_ place: URL, bookmark: FileBookmark?) {
    self.init(id: UUID(), place: place, bookmark: bookmark)
  }

  /// `init(id:place:bookmark:)` creates a reference to a file that has moved.
  ///
  /// - Parameters:
  ///   - id: `UUID`. Stands for the file.
  ///   - place: `URL`. Where the file is now.
  ///   - bookmark: `FileBookmark?`. Finds the file again later.
  private init(id: UUID, place: URL, bookmark: FileBookmark?) {
    self.id = id
    self.place = place
    self.bookmark = bookmark
  }

  /// `find()` looks for the file.
  ///
  /// - Returns: `(file: MediaReference, access: FileAccess?)`. The same file with its present
  ///   place, and the right to read it. The place is the old one, and the right is `nil`, if the
  ///   file is not found.
  func find() async -> (file: MediaReference, access: FileAccess?) {
    guard let found = await bookmark?.find() else { return (self, nil) }
    let newer = found.isOutdated ? await FileBookmark(found.place) : nil
    let file = MediaReference(id: id, place: found.place, bookmark: newer ?? bookmark)
    return (file, found.access)
  }
}
