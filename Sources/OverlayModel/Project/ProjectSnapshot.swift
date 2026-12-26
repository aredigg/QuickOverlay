// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ProjectSnapshot` is everything that a project holds at one moment.
///
/// ## Purpose
///
/// Saving, preview and export work with a copy that nobody changes. The user can go on with the
/// project meanwhile.
public struct ProjectSnapshot: Codable, Equatable, Sendable {
  /// `clips` are the recordings.
  ///
  /// `[ProjectClip]`. In the order in which they are played. Each file is there only once.
  public var clips: [ProjectClip] = []

  /// `init()` creates an empty project.
  public init() {}

  /// `files` are the files of all recordings.
  ///
  /// `[MediaReference]`. In the order in which they are played.
  var files: [MediaReference] { clips.flatMap(\.files) }

  /// `replace(_:)` exchanges files.
  ///
  /// Everything else about the recordings stays as it is.
  ///
  /// - Parameter files: `[MediaReference.ID: MediaReference]`. The new files, by the ones that they
  ///   replace.
  mutating func replace(_ files: [MediaReference.ID: MediaReference]) {
    clips = clips.map { clip in
      var clip = clip
      clip.files = clip.files.map { files[$0.id] ?? $0 }
      return clip
    }
  }
}
