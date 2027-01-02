// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import OverlayModel
import SwiftUI
import TestSupport
import Testing

@testable import OverlayInterface

/// `TimelineTests` guards that the timeline shows what the user looks for.
///
/// A video is only played if it can be seen, so this does not work while the display is asleep.
@Suite(.serialized, .timeLimit(.minutes(1)), .enabled(if: TestWindow.isAwake)) @MainActor
struct TimelineTests {
  /// `stage()` opens a film of two seconds, with 1000 points for the timeline.
  ///
  /// - Returns: `(PreviewStage, ProjectWorkspace)`. The window, and what it shows.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  private func stage() async throws -> (PreviewStage, ProjectWorkspace) {
    let stage = try await PreviewStage([120], left: 160)
    let workspace = stage.workspace
    await workspace.preview.show(stage.clips[0])
    workspace.timeline.adapt(to: whole())
    return (stage, workspace)
  }

  /// `whole(width:seconds:)` shows a whole film.
  ///
  /// - Parameters:
  ///   - width: `Double`. In points.
  ///   - seconds: `Int64`. How long the film is.
  /// - Returns: `TimelineScale`. For 60 pictures in a second.
  private func whole(width: Double = 1000, seconds: Int64 = 2) -> TimelineScale {
    TimelineScale(
      length: VideoTime(nanoseconds: seconds * 1_000_000_000), pictures: Int(seconds) * 60,
      width: width)
  }

  /// `zoomingKeepsThePresentPicture()` fails if the picture that is seen leaves the timeline when
  /// the user zooms, or if a command is offered that does nothing.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func zoomingKeepsThePresentPicture() async throws {
    let (_, workspace) = try await stage()
    let timeline = workspace.timeline
    workspace.playback.go(to: VideoTime(nanoseconds: 1_500_000_000))
    #expect(timeline.canZoomIn && !timeline.canZoomOut)
    timeline.zoomIn()
    #expect(timeline.scale?.zoom == 2 && timeline.canZoomOut)
    #expect(abs((timeline.scale?.place(of: workspace.playback.time) ?? 0) - 750) < 1)
    while timeline.canZoomIn { timeline.zoomIn() }
    #expect(timeline.scale?.contains(workspace.playback.time) == true)
    timeline.showAll()
    #expect(timeline.scale == whole())
  }

  /// `theUserCanLookElsewhere()` fails if the timeline goes back to the present picture while the
  /// user looks at another part of a playing video, or if it does not follow the video otherwise.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func theUserCanLookElsewhere() async throws {
    let (_, workspace) = try await stage()
    let timeline = workspace.timeline
    let (start, end) = (VideoTime(nanoseconds: 0), VideoTime(nanoseconds: 1_900_000_000))
    timeline.zoom(by: 2.5, around: 0)
    timeline.follow(from: start, to: end)
    #expect(timeline.scale?.contains(end) == true && timeline.scale?.contains(start) == false)
    workspace.playback.play(at: 0.25)
    timeline.follow(from: start, to: start)
    #expect(timeline.scale?.contains(start) == false)
    timeline.follow(from: end, to: start)
    #expect(timeline.scale?.contains(start) == true)
  }

  /// `scroller(in:)` finds what can be scrolled.
  ///
  /// - Parameter view: `NSView`. Where to look.
  /// - Returns: `NSScrollView?`. `nil` if there is nothing yet.
  private func scroller(in view: NSView) -> NSScrollView? {
    view as? NSScrollView ?? view.subviews.lazy.compactMap(scroller).first
  }

  /// `scrollingAndZoomingAgree()` fails if macOS has scrolled to another place than the timeline
  /// shows, after the user has zoomed or scrolled.
  ///
  /// A click would then go to a wrong picture. A finger scrolls again and again. A single scroll in
  /// the same moment as a zoom does not count.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func scrollingAndZoomingAgree() async throws {
    let (_, workspace) = try await stage()
    let timeline = workspace.timeline
    let frame = CGRect(x: 0, y: 0, width: 800, height: 120)
    let (content, view) = (
      NSView(frame: frame), NSHostingView(rootView: RecordingTimelineView(workspace))
    )
    view.frame = frame
    content.addSubview(view)
    let window = TestWindow(with: content, left: 180)
    defer { window.close() }
    while scroller(in: view) == nil || timeline.scale?.width == 1000 {
      try await Task.sleep(for: .milliseconds(1))
    }
    let clip = try #require(scroller(in: view)).contentView
    workspace.playback.go(to: VideoTime(nanoseconds: 1_200_000_000))
    for factor in [2, 1.5, 0.6, 3] {
      timeline.zoom(by: factor, around: 300)
      let offset = try #require(timeline.scale?.offset)
      while abs(clip.bounds.minX - offset) > 1 { try await Task.sleep(for: .milliseconds(1)) }
      #expect(timeline.scale?.offset == offset)
    }
    while abs((timeline.scale?.offset ?? 0) - 50) > 1 {
      clip.scroll(to: CGPoint(x: 50, y: 0))
      try await Task.sleep(for: .milliseconds(1))
    }
    timeline.showAll()
    while clip.bounds.minX != 0 { try await Task.sleep(for: .milliseconds(1)) }
    #expect(timeline.scale?.start == 0 && timeline.scale?.zoom == 1)
  }

  /// `anotherVideoIsSeenAsAWhole()` fails if the timeline of a new video begins somewhere in the
  /// middle, or if the user has to zoom again because the window got wider.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func anotherVideoIsSeenAsAWhole() async throws {
    let (_, workspace) = try await stage()
    let timeline = workspace.timeline
    timeline.zoomIn()
    timeline.adapt(to: whole(width: 1200))
    #expect(timeline.scale?.zoom == 2 && timeline.scale?.width == 1200)
    timeline.adapt(to: whole(seconds: 9))
    #expect(timeline.scale == whole(seconds: 9))
    timeline.adapt(to: nil)
    #expect(timeline.scale == nil && !timeline.canZoomIn && !timeline.canZoomOut)
  }

  /// `theMostUsefulCurveIsFirst()` fails if the user sees something else than the speed at first
  /// although it was measured, or if the own choice is ignored.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func theMostUsefulCurveIsFirst() throws {
    let timeline = ProjectWorkspace(OverlayProject()).timeline
    #expect(timeline.suggestion(among: [.height, .soundLevel, .speed]) == .speed)
    #expect(timeline.suggestion(among: [.height, .sensitivity]) == .height)
    #expect(timeline.suggestion(among: []) == nil)
    timeline.measure = .height
    #expect(timeline.suggestion(among: [.height, .speed]) == .height)
    #expect(timeline.suggestion(among: [.speed]) == .speed)
  }
}
