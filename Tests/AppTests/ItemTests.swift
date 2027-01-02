// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import OverlayModel
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `ItemTests` guards that the user can put items on the video.
///
/// The tests run inside the finished app, because only macOS can drag something.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ItemTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `picture(of:in:)` finds the picture of the video in the window.
  ///
  /// - Parameters:
  ///   - layer: `CALayer`. What the video is drawn on.
  ///   - view: `NSView?`. Where to look.
  /// - Returns: `CGRect?`. From the bottom left corner of the window. `nil` if it is not there.
  private func picture(of layer: CALayer, in view: NSView?) -> CGRect? {
    guard let view else { return nil }
    if view.layer === layer { return view.convert(view.bounds, to: nil) }
    return view.subviews.lazy.compactMap { picture(of: layer, in: $0) }.first
  }

  /// `aDroppedItemIsUnderTheMouse()` fails if nothing happens when the user drops an item of the
  /// library on the video, if it is somewhere else than the mouse, or if the change has no name
  /// that helps the user to undo it.
  ///
  /// The first rows are the titles of the library and of the speed, and the speed dial.
  @Test func aDroppedItemIsUnderTheMouse() async throws {
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let preview = project.workspace.preview
    try await projects.wait(in: window) { preview.visible != nil }
    let screen = try #require(preview.visible?.screen)
    let frame = try #require(picture(of: screen.layer, in: window.contentView))
    let place = CGPoint(x: frame.minX + frame.width / 4, y: frame.maxY - frame.height / 4)
    let drag = try TestDrag(libraryRow: 3, to: place, in: window)
    #expect(drag.drop())
    let content = project.workspace.project
    try await projects.wait(in: window) { content.snapshot.items.count == 2 }
    let item = try #require(content.snapshot.items.last)
    let found = item.place.point(in: [1920, 1080])
    #expect(item.measure == .speed && item.style == .digits)
    #expect(abs(found.x - 480) < 4 && abs(found.y - 270) < 4)
    #expect(project.undoManager?.undoMenuItemTitle == "Undo Add Speed Digits")
    project.undoManager?.undo()
    #expect(content.snapshot.items.map(\.style) == [.dial])
  }
}
