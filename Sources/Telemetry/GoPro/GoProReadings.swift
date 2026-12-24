// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `GoProReadings` is what one sensor of a camera measured, and when.
///
/// ## Purpose
///
/// Keeps the values together with their times, so that no reading can be shown at the moment of
/// another one.
public struct GoProReadings: Equatable, Sendable {
  /// `times` tells when each row of values was measured.
  ///
  /// `[SourceTime]`. In order, counted from the start of the telemetry in the video. Rows from the
  /// same picture, such as several faces, have the same time.
  public internal(set) var times: [SourceTime]

  /// `columns` holds the values.
  ///
  /// `[GoProColumn]`. One for each axis or member. Each has one value for each time.
  public internal(set) var columns: [GoProColumn]
}
