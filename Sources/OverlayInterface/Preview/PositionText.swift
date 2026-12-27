// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI

/// `PositionText` shows the time of the picture that is seen.
///
/// ## Purpose
///
/// While a video is played, this changes ten times in a second. It never changes its size. So
/// SwiftUI does not have to arrange everything beside it again.
struct PositionText: View {
  /// `Time` is the text itself.
  ///
  /// ## Purpose
  ///
  /// Only this part of the window is made again for every picture.
  private struct Time: View {
    /// `playback` knows the time.
    ///
    /// `Playback`. The text follows it.
    let playback: Playback

    /// `isLong` tells whether the video is longer than an hour.
    ///
    /// `Bool`. Hours are written if it is.
    let isLong: Bool

    /// `body` is the time.
    ///
    /// `some View`. A line of digits.
    var body: some View { Text(verbatim: playback.time.clockText(withHours: isLong)) }
  }

  /// `playback` knows the length of the video.
  ///
  /// `Playback`. Nothing is as wide as this in the time.
  private let playback: Playback

  /// `init(_:)` creates the text.
  ///
  /// - Parameter playback: `Playback`. Knows the time.
  init(_ playback: Playback) {
    self.playback = playback
  }

  /// `body` is the time in the space for the length of the video.
  ///
  /// `some View`. At the right side.
  var body: some View {
    Text(verbatim: playback.end.clockText(withHours: playback.isLong))
      .hidden()
      .overlay(alignment: .trailing) {
        Time(playback: playback, isLong: playback.isLong).fixedSize()
      }
  }
}
