// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import OverlayFoundation
import Testing

@testable import OverlayInterface
@testable import QuickOverlay

/// `TimelineTests` guards that mouse and menu reach the timeline in a real window.
@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor struct TimelineTests {
  /// `projects` opens and closes the projects of a test.
  ///
  /// `TestProjects`. Each test has its own.
  private let projects = TestProjects()

  /// `scroller(in:width:)` finds what scrolls the timeline.
  ///
  /// - Parameters:
  ///   - view: `NSView?`. Where to look.
  ///   - width: `Double`. How wide the timeline is.
  /// - Returns: `NSScrollView?`. `nil` if the timeline is not in the window.
  private func scroller(in view: NSView?, width: Double) -> NSScrollView? {
    guard let view else { return nil }
    if let found = view as? NSScrollView, abs(found.frame.width - width) < 1 { return found }
    return view.subviews.lazy.compactMap { scroller(in: $0, width: width) }.first
  }

  /// `theMouseReachesTheTimeline()` fails if a click on the timeline does not go to the picture at
  /// this place.
  ///
  /// - Throws: `any Error`. If the video does not appear, or if macOS cannot move the mouse.
  @Test func theMouseReachesTheTimeline() async throws {
    let stored = StoredChoices(named: ["isTimelineShown"])
    defer { stored.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (timeline, playback) = (project.workspace.timeline, project.workspace.playback)
    timeline.isShown = true
    try await projects.wait(in: window) {
      timeline.scale.map { scroller(in: window.contentView, width: $0.width) != nil } == true
    }
    let width = try #require(timeline.scale?.width)
    let view = try #require(scroller(in: window.contentView, width: width))
    let frame = view.convert(view.bounds, to: nil)
    try TestClick(in: window).click(CGPoint(x: frame.minX + 0.75 * width, y: frame.midY))
    let target = Int64(0.75 * (timeline.scale?.length ?? 0))
    let picture = (timeline.scale?.length ?? 0) / 10
    try await projects.wait(in: window) {
      abs(Double(playback.time.nanoseconds - target)) <= picture
    }
  }

  /// `theTimelineIsRemembered()` fails if the timeline cannot be hidden, if a new window does not
  /// follow the last choice, or if the menu offers to zoom something that is not there.
  ///
  /// - Throws: `any Error`. If the video does not appear.
  @Test func theTimelineIsRemembered() async throws {
    let stored = StoredChoices(named: ["isTimelineShown"])
    defer { stored.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let item = NSMenuItem()
    item.action = #selector(ProjectDocument.showTimeline(_:))
    project.workspace.timeline.isShown = true
    for (isShown, title) in [(false, "Show Timeline"), (true, "Hide Timeline")] {
      project.showTimeline(nil)
      #expect(project.validateUserInterfaceItem(item) && item.title == title)
      #expect(try projects.openNew().workspace.timeline.isShown == isShown)
      if !isShown {
        #expect(!project.workspace.timeline.canZoomIn && !project.workspace.timeline.canZoomOut)
      }
    }
  }
}
