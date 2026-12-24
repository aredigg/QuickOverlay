// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GoProMoments` holds the readings of one measurement while they are collected.
///
/// ## Purpose
///
/// Every reading that is left out changes the times. So each measurement has its own.
///
/// The type parameter `Value` is the type of the readings.
struct GoProMoments<Value: Sendable> {
  /// `times` tells when each reading was made.
  ///
  /// `[SourceTime]`. In order.
  private var times: [SourceTime] = []

  /// `values` holds the readings.
  ///
  /// `[Value]`. One for each time.
  private var values: [Value] = []

  /// `add(_:at:)` adds a reading, if there is one.
  ///
  /// - Parameters:
  ///   - value: `Value?`. The reading. `nil` is left out.
  ///   - time: `SourceTime`. When it was made.
  mutating func add(_ value: Value?, at time: SourceTime) {
    guard let value else { return }
    times.append(time)
    values.append(value)
  }

  /// `series` is the finished measurement.
  ///
  /// `SampleSeries<Value>?`. `nil` if nothing was measured.
  var series: SampleSeries<Value>? {
    guard !times.isEmpty else { return nil }
    return SampleTimes(times).flatMap { SampleSeries(times: $0, values: values) }
  }
}
