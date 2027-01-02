// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI

/// `Playhead` shows on the timeline which picture is seen.
///
/// ## Purpose
///
/// This is the only part of the timeline that moves while a video is played. It moves in steps of a
/// point, because nobody would see smaller ones, and each step is work.
struct Playhead: View {
  /// `timeline` tells where each moment is.
  ///
  /// `Timeline`. It scrolls if the playhead leaves it.
  private let timeline: Timeline

  /// `playback` knows the time.
  ///
  /// `Playback`. The view follows it.
  private let playback: Playback

  /// `init(on:playing:)` creates the line.
  ///
  /// - Parameters:
  ///   - timeline: `Timeline`. Tells where each moment is.
  ///   - playback: `Playback`. Knows the time.
  init(on timeline: Timeline, playing playback: Playback) {
    self.timeline = timeline
    self.playback = playback
  }

  /// `body` is a line with a small head.
  ///
  /// `some View`. Nothing if the picture is not on this part of the timeline.
  var body: some View {
    if let scale = timeline.scale {
      let time = playback.place(inStepsOf: scale.point)
      ZStack(alignment: .topLeading) {
        if scale.contains(time) {
          VStack(spacing: 0) {
            UnevenRoundedRectangle(
              bottomLeadingRadius: 4.5, bottomTrailingRadius: 4.5
            )
            .frame(width: 9, height: 9)
            Rectangle().frame(width: 1)
          }
          .foregroundStyle(.red)
          .offset(x: scale.place(of: time) - 4.5)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .onChange(of: time) { old, new in timeline.follow(from: old, to: new) }
      .accessibilityHidden(true)
      .allowsHitTesting(false)
    }
  }
}
