// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import OverlayFoundation
import OverlayModel
import OverlayRendering
import SwiftUI
import TestSupport
import Testing

@testable import OverlayInterface

extension ProjectPreviewTests {
  /// `theVideoFollowsTheProject()` fails if an item that the user adds or removes does not appear
  /// on the video or does not go away, if it has no values, or if undoing does not reach the video.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func theVideoFollowsTheProject() async throws {
    let folder = try await ride(isMeasured: true, seconds: 3)
    let workspace = await workspace(with: ["ride"], from: folder.place)
    let (preview, project) = (workspace.preview, workspace.project)
    let work = Task.immediate { await preview.show(project.snapshot.clips[0]) }
    defer { work.cancel() }
    while preview.next?.telemetry.isFinished != true { try await Task.sleep(for: .milliseconds(1)) }
    let clip = try #require(preview.next)
    let (moment, typesetter) = (VideoTime(nanoseconds: 2_000_000_000), Typesetter())
    let add = { workspace.add(ItemTemplate(.speed, as: .bar), at: [500, 900], in: [1080, 1920]) }
    for (count, change) in [
      (2, add), (1, { project.undoManager.undo() }), (2, { project.undoManager.redo() }),
      (0, { project.change("Remove") { $0.items = [] } }),
    ] {
      change()
      let items = project.snapshot.items
      #expect(items.count == count)
      let expected = ItemOverlay(
        items, in: clip.telemetry.measured, layout: project.layout(in: clip.size.space),
        locale: .current
      ).list(at: moment, with: typesetter)
      while clip.screen.overlay?.list(at: moment, with: typesetter) != expected {
        try await Task.sleep(for: .milliseconds(1))
      }
    }
  }

  /// `pixels(of:)` takes a picture of a view.
  ///
  /// - Parameter view: `NSView`. Must be in a window.
  /// - Returns: `Data?`. `nil` if the view cannot be drawn.
  private func pixels(of view: NSView) -> Data? {
    guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    view.cacheDisplay(in: view.bounds, to: image)
    return image.tiffRepresentation
  }

  /// `theLibraryFollowsTheVideo()` fails if an item in the library shows nothing, or another moment
  /// than the one that is seen, or if it is pale although there are values for it, or the other way
  /// round.
  ///
  /// The camera did not know its speed during the first second.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(.enabled(if: TestWindow.isAwake)) func theLibraryFollowsTheVideo() async throws {
    let folder = try await ride(isMeasured: true, seconds: 3)
    let workspace = await workspace(with: ["ride"], from: folder.place)
    let screen = NSHostingView(rootView: PreviewArea(workspace))
    screen.sizingOptions = []
    let item = NSHostingView(
      rootView: ItemRow(ItemTemplate(.speed, as: .digits), in: workspace))
    let windows = [TestWindow(with: screen, left: 40), TestWindow(with: item, left: 80)]
    defer { for window in windows { window.close() } }
    let empty = pixels(of: item)
    func isMissing(_ measure: ItemMeasure) -> Bool {
      ItemRow(ItemTemplate(measure, as: .digits), in: workspace).isMissing
    }
    #expect(!isMissing(.speed) && !isMissing(.rotation))
    await workspace.preview.show(workspace.project.snapshot.clips[0])
    let clip = try #require(workspace.preview.visible)
    while !clip.telemetry.isFinished { try await Task.sleep(for: .milliseconds(1)) }
    #expect(!isMissing(.speed) && isMissing(.rotation))
    var (still, calm) = (pixels(of: item), 0)
    while calm < 30 {
      try await Task.sleep(for: .milliseconds(10))
      let picture = pixels(of: item)
      (still, calm) = (picture, picture == still ? calm + 1 : 0)
    }
    #expect(still != nil && still != empty)
    clip.player.go(to: 2)
    while pixels(of: item) == still { try await Task.sleep(for: .milliseconds(5)) }
    clip.player.go(to: 0)
    while pixels(of: item) != still { try await Task.sleep(for: .milliseconds(5)) }
  }
}
