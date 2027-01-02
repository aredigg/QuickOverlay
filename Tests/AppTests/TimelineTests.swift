// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MovieContainer
import OverlayFoundation
import OverlayModel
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

  /// `keysAndHandlesMarkThePart()` fails if I and O do not mark the picture that is seen, or if a
  /// handle on the timeline cannot be dragged to another picture.
  ///
  /// A window in the background needs up to a second until it listens to the mouse there. So it is
  /// tried several times.
  ///
  /// - Throws: `any Error`. If the video does not appear, or if macOS cannot press a key.
  @Test func keysAndHandlesMarkThePart() async throws {
    let stored = StoredChoices(named: ["isTimelineShown"])
    defer { stored.restore() }
    let project = try await projects.make(with: ["a.mp4"])
    let window = try await projects.watch(project)
    let (timeline, playback) = (project.workspace.timeline, project.workspace.playback)
    timeline.isShown = true
    try await projects.wait(in: window) {
      timeline.scale.map { scroller(in: window.contentView, width: $0.width) != nil } == true
    }
    let menus = NSApplication.shared.mainMenu?.items.compactMap(\.submenu) ?? []
    let commands = menus.flatMap(\.items).filter {
      [#selector(ProjectDocument.markStart(_:)), #selector(ProjectDocument.markEnd(_:))]
        .contains($0.action)
    }
    for command in commands { command.target = project }
    defer { for command in commands { command.target = nil } }
    let times = try #require(playback.visibleTimes?.starts)
    for (key, steps) in [(TestKey.i, 2), (.o, 4)] {
      playback.step(by: steps)
      try TestClick(in: window).press(key)
    }
    #expect(playback.visiblePart.first == times[2] && playback.visiblePart.last == times[6])
    let scale = try #require(timeline.scale)
    let view = try #require(scroller(in: window.contentView, width: scale.width))
    let frame = view.convert(view.bounds, to: nil)
    let y = frame.maxY - TimelinePicture.rulerHeight - TimelinePicture.partHeight / 2
    let places = [times[2], times[4].advanced(by: .milliseconds(20))].map {
      CGPoint(x: frame.minX + scale.place(of: $0) + 3, y: y)
    }
    while playback.visiblePart.first != times[4] {
      try TestClick(in: window).drag(from: places[0], to: places[1])
      try await Task.sleep(for: .milliseconds(100))
    }
    #expect(playback.visiblePart.last == times[6] && playback.time == times[4])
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
