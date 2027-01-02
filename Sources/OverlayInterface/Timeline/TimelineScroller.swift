// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI

/// `TimelineScroller` lets the user scroll the timeline, and go to any picture.
///
/// ## Purpose
///
/// A recording can be millions of points wide if single pictures are seen. So nothing is drawn
/// here. This only has the width, and macOS scrolls it as everywhere else.
struct TimelineScroller: View {
  /// `Position` is what macOS tells about scrolling.
  ///
  /// ## Purpose
  ///
  /// While the user zooms, macOS still tells the old place for a moment, but already with the new
  /// width. Both together show whether it counts.
  private struct Position: Equatable {
    /// `offset` is how far it is scrolled.
    ///
    /// `Double`. In points.
    let offset: Double

    /// `width` is how wide the content is.
    ///
    /// `Double`. In points.
    let width: Double
  }

  /// `timeline` is what is scrolled.
  ///
  /// `Timeline`. The view follows it.
  private let timeline: Timeline

  /// `playback` is where the user goes.
  ///
  /// `Playback`. It stands still while the mouse is held down.
  private let playback: Playback

  /// `position` tells macOS where to scroll.
  ///
  /// `ScrollPosition`. Only used if the app scrolls, and not the user.
  @State private var position = ScrollPosition(x: 0)

  /// `target` is where the app is scrolling to.
  ///
  /// `Double?`. In points. Until this is reached, other places do not count.
  @State private var target: Double?

  /// `seen` is how far it is scrolled.
  ///
  /// `Double`. In points.
  @State private var seen = 0.0

  /// `isHeld` tells if the mouse is held down.
  ///
  /// `Bool`. The video goes on afterwards, if it was played.
  @State private var isHeld = false

  /// `init(_:playing:)` creates the view.
  ///
  /// - Parameters:
  ///   - timeline: `Timeline`. What is scrolled.
  ///   - playback: `Playback`. Where the user goes.
  init(_ timeline: Timeline, playing playback: Playback) {
    self.timeline = timeline
    self.playback = playback
  }

  /// `body` is an empty space that can be scrolled.
  ///
  /// `some View`. As large as the timeline.
  var body: some View {
    let scale = timeline.scale
    ScrollView(.horizontal) {
      Color.clear.frame(width: CGFloat(scale?.fullWidth ?? 0)).contentShape(.rect)
    }
    .scrollPosition($position)
    .onScrollGeometryChange(for: Position.self) {
      Position(offset: $0.contentOffset.x, width: $0.contentSize.width)
    } action: { _, new in
      note(new)
    }
    .onChange(of: scale) { _, new in
      guard let new, abs(new.offset - (target ?? seen)) > 0.5 else { return }
      target = new.offset
      position.scrollTo(x: new.offset)
    }
    .coordinateSpace(.named(Self.space))
    .gesture(
      DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
        .onChanged { hold(at: $0.location.x) }
        .onEnded { _ in release() }
    )
    .allowsWindowActivationEvents()
  }

  /// `space` is the name of the space in which the mouse is measured.
  ///
  /// `String`. Its left edge is that of the timeline, however far it is scrolled.
  private static let space = "timeline"

  /// `note(_:)` shows what the user has scrolled to.
  ///
  /// - Parameter new: `Position`. What macOS tells.
  private func note(_ new: Position) {
    seen = new.offset
    guard let scale = timeline.scale, abs(new.width - scale.fullWidth) < 1 else { return }
    if let target, abs(new.offset - target) > 1 { return }
    target = nil
    if abs(new.offset - scale.offset) > 0.5 { timeline.scroll(to: new.offset) }
  }

  /// `hold(at:)` goes to the picture under the mouse.
  ///
  /// - Parameter place: `Double`. In points from the left edge.
  private func hold(at place: Double) {
    if !isHeld {
      isHeld = true
      playback.interrupt(true)
    }
    if let time = timeline.scale?.time(at: place) { playback.go(to: time) }
  }

  /// `release()` plays the video again if it was played before.
  private func release() {
    isHeld = false
    playback.interrupt(false)
  }
}
