// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `Highlight` is a moment that somebody marked while recording.
///
/// ## Purpose
///
/// Lets the user jump to the best parts of a long recording.
public struct Highlight: Hashable, Sendable {
  /// `time` is the marked moment.
  ///
  /// `SourceTime`. Counted from the start of the telemetry in the video.
  public let time: SourceTime

  /// `start` is where the interesting part starts.
  ///
  /// `SourceTime`. The same as `time` for a mark that was made by hand.
  public let start: SourceTime

  /// `end` is where the interesting part ends.
  ///
  /// `SourceTime`. Never before `start`.
  public let end: SourceTime

  /// `isAutomatic` tells who made the mark.
  ///
  /// `Bool`. `true` if the camera found the moment itself, for example because of a jump. `false`
  /// if somebody pressed the button.
  public let isAutomatic: Bool
}
