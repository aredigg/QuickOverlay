// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GPMFCount` is what a camera tells about the number and the time of some readings.
///
/// ## Purpose
///
/// Cameras do not write a time for each reading. The times are calculated from this, without
/// reading the values.
struct GPMFCount: Equatable, Sendable {
  /// `rows` is how many rows of values each entry has.
  ///
  /// `[Int]`. Mostly one number. More of them if the camera writes a list for each picture, such as
  /// all faces.
  var rows: [Int]

  /// `total` is how many readings there were since the start of the recording.
  ///
  /// `Int?`. Counts these readings as well. `nil` if the camera does not tell.
  var total: Int?

  /// `stamp` is when the first reading was made.
  ///
  /// `Double?`. In seconds, on a clock of the camera that starts anywhere. `nil` for older models.
  var stamp: Double?

  /// `delay` is how much later than the pictures the readings were written.
  ///
  /// `Double`. In seconds. Finding faces takes time, for example.
  var delay = 0.0

  /// `readings` is how many times the sensor was read.
  ///
  /// `Int`. A list for a picture is one reading, no matter how long it is. Can be zero.
  var readings: Int { rows.count > 1 ? rows.count : rows.first ?? 0 }

  /// `places` tells to which reading each row of values belongs.
  ///
  /// `[Int]`. The first reading is zero. All rows in the list of a picture have the same number.
  var places: [Int] {
    guard rows.count > 1 else { return Array(0..<readings) }
    return rows.enumerated().flatMap { [Int](repeating: $0, count: $1) }
  }
}
