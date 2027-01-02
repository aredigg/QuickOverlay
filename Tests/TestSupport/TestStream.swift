// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `TestStream` is one sensor of an invented camera.
///
/// ## Purpose
///
/// The rhythm of a real sensor is never known exactly, and what it recorded even less. Here both
/// are chosen by the test, so that every result can be checked.
public struct TestStream {
  /// `rate` is how many readings the sensor makes in a second.
  ///
  /// `Double`. Mostly not a whole number, as in real cameras.
  public var rate: Double

  /// `start` is when the first reading was made.
  ///
  /// `Double`. In seconds from the start of the video.
  public var start = 0.0

  /// `delays` tells how late each second of the recording starts.
  ///
  /// `[Double]`. In seconds, used in turn. Real cameras are never quite on time, so the number of
  /// readings that are stored together changes.
  public var delays = [0.0]

  /// `clock` is what the clock of the camera shows when the video starts.
  ///
  /// `Double?`. In seconds. `nil` for a camera that does not write the time of its readings.
  public var clock: Double?

  /// `first` is the number of the first reading in the video.
  ///
  /// `Int`. Not zero for a later chapter of a long recording.
  public var first = 0

  /// `write` writes the entry with the readings.
  ///
  /// `([Double]) -> [UInt8]`. Gets the times at which they were made, in seconds from the start of
  /// the video.
  private let write: ([Double]) -> [UInt8]

  /// `init(rate:write:)` creates a sensor.
  ///
  /// - Parameters:
  ///   - rate: `Double`. How many readings it makes in a second.
  ///   - write: `([Double]) -> [UInt8]`. Writes the readings of the given times, with everything
  ///     that explains them.
  public init(rate: Double, write: @escaping ([Double]) -> [UInt8]) {
    self.rate = rate
    self.write = write
  }

  /// `speed` is the satellite receiver of a GoPro that moves with 10 meters per second.
  ///
  /// `TestStream`. It knows its place all the time, which is in the sea, one degree north
  /// of the equator.
  public static var speed: TestStream { speed(claiming: 10, for: 0) }

  /// `speed(claiming:for:)` is such a receiver that is wrong at the start.
  ///
  /// - Parameters:
  ///   - mistake: `Int32`. The wrong speed, in meters per second.
  ///   - seconds: `Double`. How long it is wrong. It can hardly see its satellites then, and also
  ///     writes this down.
  /// - Returns: `TestStream`. At the same place as `speed`.
  public static func speed(claiming mistake: Int32, for seconds: Double) -> TestStream {
    TestStream(rate: 18) { times in
      let isWrong = times.first.map { $0 < seconds } == true
      let speed = (isWrong ? mistake : 10) * 1000
      let second = Int(times.first ?? 0)
      let date = "\(240_512_103_000 + second / 60 * 100 + second % 60).000"
      let place: [Int32] = [10_000_000, 0, 0, speed, 1000]
      let entries: [[UInt8]] = [
        .gpmf("GPSU", "U", size: 16, Array(date.utf8)), .gpmf("GPSF", "L", [UInt32(3)]),
        .gpmf("GPSP", "S", [UInt16(isWrong ? 2000 : 150)]),
        .gpmf("SCAL", "l", [Int32(10_000_000), 10_000_000, 1000, 1000, 100]),
        .gpmf("GPS5", "l", axes: 5, times.flatMap { _ in place }),
      ]
      return entries.flatMap(\.self)
    }
  }

  /// `time(of:)` tells when a reading was made.
  ///
  /// - Parameter reading: `Int`. The number of the reading, counted from zero.
  /// - Returns: `Double`. In seconds from the start of the video.
  public func time(of reading: Int) -> Double {
    start + Double(reading) / rate
  }

  /// `entry(second:)` writes what was stored during one second.
  ///
  /// - Parameter second: `Int`. The first one is zero.
  /// - Returns: `[UInt8]`. The entry `STRM`, with the number of readings since the start, and with
  ///   the time of the first one if the camera has a clock.
  public func entry(second: Int) -> [UInt8] {
    let total = count(before: second + 1)
    let times = (count(before: second)..<total).map(time)
    let stamp: [UInt8] =
      clock.map { .gpmf("STMP", "J", [UInt64((((times.first ?? 0) + $0) * 1e6).rounded())]) } ?? []
    return .gpmf(
      "STRM", holding: .gpmf("TSMP", "L", [UInt32(first + total)]), stamp, write(times))
  }

  /// `count(before:)` tells how many readings were stored before a second starts.
  ///
  /// - Parameter second: `Int`. The first one is zero.
  /// - Returns: `Int`. Never less than before an earlier second, if no delay is too long.
  private func count(before second: Int) -> Int {
    guard second > 0 else { return 0 }
    let limit = Double(second) + delays[second % delays.count]
    return max(0, Int(((limit - start) * rate).rounded(.up)))
  }
}
