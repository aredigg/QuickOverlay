// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import Observation
public import OverlayModel

/// `ProjectWorkspace` is everything that belongs to one window.
///
/// ## Purpose
///
/// The menu bar, the document and the views all work with the same project. This brings its parts
/// together, on the Mac as well as on an iPad.
@Observable @MainActor public final class ProjectWorkspace {
  /// `project` is what the user works on.
  ///
  /// `OverlayProject`. A new one is empty.
  public let project: OverlayProject

  /// `media` holds the open videos of the project.
  ///
  /// `ProjectMedia`. Adds new ones too.
  public let media: ProjectMedia

  /// `isChoosingVideos` tells whether the user is choosing videos to add.
  ///
  /// `Bool`. Set it to open the panel with files.
  public var isChoosingVideos = false

  /// `init(_:)` creates a workspace for a project.
  ///
  /// - Parameter project: `OverlayProject`. A new one, or one that was saved.
  public init(_ project: OverlayProject) {
    self.project = project
    media = ProjectMedia(of: project)
  }

  /// `isUnused` tells whether there is nothing in the project yet.
  ///
  /// `Bool`. `false` also while the first videos are being opened.
  public var isUnused: Bool {
    project.snapshot.clips.isEmpty && media.progress == nil
  }

  /// `add(_:)` adds videos to the project, as soon as they are open.
  ///
  /// - Parameter places: `[URL]`. Files, and folders in which to look for videos.
  public func add(_ places: [URL]) {
    media.add(places)
  }
}
