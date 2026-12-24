// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GoProCollector` understands one kind of stream, and turns it into measurements.
///
/// ## Purpose
///
/// GoPro adds new streams with nearly every camera. Each kind has its own type, so a new one does
/// not change the others.
protocol GoProCollector {
  /// `kinds` tells what the stream measures, before any value is read.
  ///
  /// `[MeasurementKind]`. Never empty.
  var kinds: [MeasurementKind] { get }

  /// `measurements` holds what was collected until now.
  ///
  /// `[MeasurementKind: MeasurementValues]`. Only those that have readings.
  var measurements: [MeasurementKind: MeasurementValues] { get }

  /// `add(_:from:at:)` adds the readings of one piece of telemetry.
  ///
  /// - Parameters:
  ///   - readings: `GoProReadings`. The values with their times.
  ///   - stream: `GPMFStream`. Where they come from, with everything that explains them.
  ///   - beat: `GoProRhythm.Beat`. Tells the time also for pictures without values.
  /// - Throws: `FileError`. `damaged` if the values are not what the stream promises.
  mutating func add(
    _ readings: GoProReadings, from stream: GPMFStream, at beat: GoProRhythm.Beat
  ) throws(FileError)
}
