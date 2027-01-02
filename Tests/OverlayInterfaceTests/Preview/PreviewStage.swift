// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import OverlayModel
import SwiftUI
import Telemetry
import TestSupport

@testable import OverlayInterface

/// `PreviewStage` is a tiny window with a project that has some films.
///
/// ## Purpose
///
/// Tests can play these films as the user does. A video is only seen if there is a window, so this
/// does not work while the display is asleep or locked.
@MainActor final class PreviewStage {
  /// `Content` is the video, without the list beside it.
  ///
  /// ## Purpose
  ///
  /// The whole content of a window would not fit into such a tiny one.
  private struct Content: View {
    /// `workspace` holds the project.
    ///
    /// `ProjectWorkspace`. The view follows it.
    let workspace: ProjectWorkspace

    /// `isFollowing` tells who decides what is seen.
    ///
    /// `Bool`. `true` for the selection, as in the app. `false` for the test.
    let isFollowing: Bool

    /// `body` is the place for the video.
    ///
    /// `some View`. Fills the window.
    var body: some View {
      PreviewArea(workspace).task(id: workspace.request) {
        if isFollowing { await workspace.preview.show(workspace.shown) }
      }
    }
  }

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. All films are open.
  let workspace: ProjectWorkspace

  /// `places` tells where the films are.
  ///
  /// `[URL]`. In the order of the project.
  let places: [URL]

  /// `folder` holds the films, unless the test has chosen another place.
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

  /// `init(_:left:isFollowing:isNoisy:in:loader:)` writes some films, and opens them.
  ///
  /// - Parameters:
  ///   - lengths: `[Int]`. How many pictures each film has. There are 60 of them in a second. If
  ///     two were equal, the project would have only one of them.
  ///   - left: `Double`. How far the window is from the edge of the display. If one window covers
  ///     another, macOS hardly asks for pictures. So each suite has its own place.
  ///   - isFollowing: `Bool`. `true` if the window shows what is selected, as in the app. If
  ///     `false`, the test chooses what is seen.
  ///   - isNoisy: `Bool`. `true` if the files must be as large as those of a real camera, because
  ///     macOS does not read all of such a file at once.
  ///   - place: `URL?`. The folder for the films. One that is deleted afterwards if it is left out.
  ///   - loader: `VideoLoader`. Opens the files for the app. From the disk if it is left out.
  /// - Throws: `any Error`. If this Mac cannot write them.
  init(
    _ lengths: [Int], left: Double, isFollowing: Bool = false, isNoisy: Bool = false,
    in place: URL? = nil, loader: VideoLoader = VideoLoader()
  ) async throws {
    let folder = try TemporaryFolder()
    workspace = ProjectWorkspace(OverlayProject(), loader: loader)
    let pictures = try (0..<(isNoisy ? 4 : 1)).map { number in
      try TestFootage().picture(width: 320, height: 180) { x, y in
        isNoisy ? TestFootage.noise(x: x, y: y, number: number) : 1
      }
    }
    var places: [URL] = []
    for (number, length) in lengths.enumerated() {
      var film = TestFilm()
      film.starts = (0..<length).map { Int64($0) * 1500 }
      film.shown = 0..<Int64(length) * 1500
      if isNoisy { film.groupLength = 30 }
      let file = (place ?? folder.place).appending(path: "\(number).mov")
      try await film.write((0..<length).map { pictures[$0 % pictures.count] }, to: file)
      places.append(file)
    }
    self.places = places
    self.folder = folder
    workspace.add(places)
    let content = NSHostingView(
      rootView: Content(workspace: workspace, isFollowing: isFollowing))
    content.sizingOptions = []
    window = TestWindow(with: content, left: left)
    let states = Observations { [media = workspace.media] in media.progress == nil }
    for await isReady in states where isReady { break }
  }

  /// `hide()` lets nobody see the window any more, although it is still open.
  func hide() { window.hide() }

  /// `deinit` closes the window.
  isolated deinit { window.close() }
}
