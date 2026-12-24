// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `MovieSample` is one piece of a track, such as a picture or a second of telemetry.
///
/// ## Purpose
///
/// Tells what to read, and when it is valid. The content stays in the file until it is needed.
public struct MovieSample: Equatable, Sendable {
  /// `range` is where the content is.
  ///
  /// `Range<Int>`. In bytes from the start of the file. Never outside of it.
  public let range: Range<Int>

  /// `time` is when the content is valid.
  ///
  /// `Range<TrackTime>`. Ends where the next sample starts. If pictures are stored in another order
  /// than they are shown, only the start is exact.
  public let time: Range<TrackTime>
}
