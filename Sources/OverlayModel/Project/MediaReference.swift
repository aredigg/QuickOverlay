// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import MovieContainer
public import OverlayFoundation

/// `MediaReference` says which file belongs to a project.
///
/// ## Purpose
///
/// A project does not hold its videos, because they are far too large. It only knows where they
/// are, and how to recognize them.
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
  let bookmark: FileBookmark?

  /// `identity` tells the video from all others.
  ///
  /// `MovieIdentity`. A copy of the file is as good as the file itself.
  let identity: MovieIdentity

  /// `init(_:bookmark:identity:)` creates a reference to a file that is new in the project.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is.
  ///   - bookmark: `FileBookmark?`. Finds the file again later.
  ///   - identity: `MovieIdentity`. Tells the video from all others.
  public init(_ place: URL, bookmark: FileBookmark?, identity: MovieIdentity) {
    self.init(id: UUID(), place: place, bookmark: bookmark, identity: identity)
  }

  /// `init(id:place:bookmark:identity:)` creates a reference to any file.
  ///
  /// - Parameters:
  ///   - id: `UUID`. Stands for the file.
  ///   - place: `URL`. Where the file is.
  ///   - bookmark: `FileBookmark?`. Finds the file again later.
  ///   - identity: `MovieIdentity`. Tells the video from all others.
  private init(id: UUID, place: URL, bookmark: FileBookmark?, identity: MovieIdentity) {
    self.id = id
    self.place = place
    self.bookmark = bookmark
    self.identity = identity
  }

  /// `moved(to:bookmark:)` describes the same video at another place.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is now.
  ///   - bookmark: `FileBookmark?`. Finds the file again later. If there is none, the one from
  ///     before stays.
  /// - Returns: `MediaReference`. Stands for the same file as before.
  func moved(to place: URL, bookmark: FileBookmark?) -> MediaReference {
    MediaReference(
      id: id, place: place, bookmark: bookmark ?? self.bookmark, identity: identity)
  }
}
