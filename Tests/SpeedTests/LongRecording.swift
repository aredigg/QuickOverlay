// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport

/// `LongRecording` is an invented recording with one million readings.
///
/// ## Purpose
///
/// Long recordings differ in how regular they are, which decides how hard it is to find a reading.
enum LongRecording: CaseIterable {
  /// `steady` has 200 readings a second, with small irregularities.
  case steady

  /// `slow` has a reading every one to five seconds, like a watch that saves power.
  case slow

  /// `interrupted` has 200 readings a second, and 20 pauses of minutes or hours.
  case interrupted

  /// `uneven` changes between a million readings a second and one every 100 seconds, which is worse
  /// than any real recording.
  case uneven

  /// `count` is the number of readings.
  ///
  /// `Int`. About 80 minutes of data from the motion sensor of a camera.
  static let count = 1_000_000

  /// `route` holds a position for each reading.
  ///
  /// `[Coordinate]`. A straight way to the northeast with steps of about a centimeter.
  static var route: [Coordinate] {
    (0..<count).compactMap { number in
      let way = Double(number) * 1e-7
      return Coordinate(latitude: 60 + way, longitude: 10 + way)
    }
  }

  /// `moments` holds the time of each reading.
  ///
  /// `[SourceTime]`. Always the same, so that results can be compared.
  var moments: [SourceTime] {
    var generator = SeededGenerator(seed: 5)
    var time: Int64 = 0
    return (0..<Self.count).map { number in
      switch self {
      case .interrupted where number % 50_000 == 49_999:
        time += .random(in: 60...10_000, using: &generator) * 1_000_000_000
      case .steady, .interrupted:
        time += .random(in: 4_950_000...5_050_000, using: &generator)
      case .slow:
        time += .random(in: 1...5, using: &generator) * 1_000_000_000
      case .uneven:
        time += number % 100_000 < 90_000 ? 1_000 : 100_000_000_000
      }
      return SourceTime(nanoseconds: time)
    }
  }
}
