// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import OverlayModel
import SwiftUI
import TestSupport

@testable import OverlayInterface

/// `PreviewStage` is a tiny window with a project that has some films.
///
/// ## Purpose
///
/// Tests can play these films as the user does. A video is only seen if there is a window, so this
/// does not work while the display is asleep or locked.
@MainActor final class PreviewStage {
  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. All films are open.
  let workspace: ProjectWorkspace

  /// `folder` holds the films.
  ///
  /// `TemporaryFolder`. It is deleted together with this.
  private let folder: TemporaryFolder

  /// `window` shows the video.
  ///
  /// `TestWindow`. It is closed together with this.
  private let window: TestWindow

  /// `clips` are the films.
  ///
  /// `[ProjectClip]`. In the order of the project.
  var clips: [ProjectClip] { workspace.project.snapshot.clips }

  /// `init(_:left:)` writes some films, and opens them.
  ///
  /// - Parameters:
  ///   - lengths: `[Int]`. How many pictures each film has. There are 60 of them in a second. If
  ///     two were equal, the project would have only one of them.
  ///   - left: `Double`. How far the window is from the edge of the display. If one window covers
  ///     another, macOS hardly asks for pictures. So each suite has its own place.
  /// - Throws: `any Error`. If this Mac cannot write them.
  init(_ lengths: [Int], left: Double) async throws {
    folder = try TemporaryFolder()
    workspace = ProjectWorkspace(OverlayProject())
    let picture = try TestFootage().picture(width: 320, height: 180) { _, _ in 1 }
    var places: [URL] = []
    for (number, length) in lengths.enumerated() {
      var film = TestFilm()
      film.starts = (0..<length).map { Int64($0) * 1500 }
      film.shown = 0..<Int64(length) * 1500
      let place = folder.place.appending(path: "\(number).mov")
      try await film.write(Array(repeating: picture, count: length), to: place)
      places.append(place)
    }
    workspace.add(places)
    let content = NSHostingView(rootView: PreviewArea(workspace))
    content.sizingOptions = []
    window = TestWindow(with: content, left: left)
    let states = Observations { [media = workspace.media] in media.progress == nil }
    for await isReady in states where isReady { break }
  }

  /// `deinit` closes the window.
  isolated deinit { window.close() }
}
