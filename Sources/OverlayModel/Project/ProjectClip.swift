// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation

/// `ProjectClip` is one recording in a project.
///
/// ## Purpose
///
/// Cameras divide a long recording into several files. For the user, it is still one.
public struct ProjectClip: Codable, Hashable, Identifiable, Sendable {
  /// `id` stands for this recording.
  ///
  /// `UUID`. Stays the same whatever happens to its files.
  public let id: UUID

  /// `files` are the parts of the recording.
  ///
  /// `[MediaReference]`. In the order in which they were recorded. Never empty.
  public internal(set) var files: [MediaReference]

  /// `place` is where the user has seen the recording last.
  ///
  /// `VideoTime?`. When this picture appears. `nil` if it is the first one.
  public internal(set) var place: VideoTime?

  /// `part` is what the user wants to have of the recording.
  ///
  /// `ChosenPart?`. `nil` for everything.
  public var part: ChosenPart?

  /// `name` is what the user calls the recording.
  ///
  /// `String`. The name of the first file, without its ending.
  public var name: String {
    files.first?.place.deletingPathExtension().lastPathComponent ?? ""
  }

  /// `init(_:)` creates a clip from one file.
  ///
  /// - Parameter file: `MediaReference`. The video.
  public init(_ file: MediaReference) {
    id = UUID()
    files = [file]
  }
}
