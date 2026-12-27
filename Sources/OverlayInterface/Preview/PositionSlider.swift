// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import SwiftUI

/// `PositionSlider` shows how far the video has been played, and lets the user go anywhere.
///
/// ## Purpose
///
/// While a video is played, the knob only moves when it gets at least one point further. In a video
/// of five minutes, that is about twice a second. So this costs hardly anything.
struct PositionSlider: View {
  /// `Knob` is the slider itself.
  ///
  /// ## Purpose
  ///
  /// SwiftUI only makes a view again if one of its values has changed.
  private struct Knob: View {
    /// `playback` is where the user goes.
    ///
    /// `Playback`. The knob does not follow it by itself.
    let playback: Playback

    /// `place` is where the knob is.
    ///
    /// `VideoTime`. Not larger than `end`.
    let place: VideoTime

    /// `end` is the last place.
    ///
    /// `VideoTime`. When the last picture appears.
    let end: VideoTime

    /// `body` is a slider of the system.
    ///
    /// `some View`. It counts in nanoseconds. So a picture is never taken for its neighbor.
    var body: some View {
      let position = Binding {
        Double(place.nanoseconds)
      } set: { nanoseconds in
        playback.go(to: VideoTime(nanoseconds: Int64(nanoseconds)))
      }
      Slider(value: position, in: 0...max(1, Double(end.nanoseconds))) {
        Text(.position)
      } onEditingChanged: { isStart in
        playback.interrupt(isStart)
      }
      .labelsHidden()
      .accessibilityValue(Text(verbatim: place.spokenText()))
    }
  }

  /// `playback` knows the time.
  ///
  /// `Playback`. The view follows it.
  private let playback: Playback

  /// `width` is how long the slider is.
  ///
  /// `CGFloat`. In points. 0 until it is seen for the first time.
  @State private var width: CGFloat = 0

  /// `init(_:)` creates the slider.
  ///
  /// - Parameter playback: `Playback`. Knows the time.
  init(_ playback: Playback) {
    self.playback = playback
  }

  /// `body` is the slider.
  ///
  /// `some View`. As wide as possible.
  var body: some View {
    Knob(playback: playback, place: playback.place(on: width), end: playback.lastTime)
      .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
  }
}
