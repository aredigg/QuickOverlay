// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport

/// `TenMinuteVideo` is an invented video with the same sensors as a HERO9.
///
/// ## Purpose
///
/// Has as much telemetry as a real video of ten minutes. The pictures are listed, but they are
/// empty, because they are never read together with the telemetry.
enum TenMinuteVideo {
  /// `length` is how long the video lasts.
  ///
  /// `Int`. In seconds.
  static let length = 600

  /// `readings` is how many readings all sensors have together.
  ///
  /// `Int`. The sum of all rates, for the whole video.
  static var readings: Int { sensors.reduce(0) { $0 + Int($1.rate) } * length }

  /// `bytes` is the whole file.
  ///
  /// `[UInt8]`. With 60 pictures and one piece of telemetry each second.
  static var bytes: [UInt8] {
    var video = TestVideo()
    video.add(
      [[UInt8]](repeating: [], count: 60 * length), lasting: 500,
      as: .pictures(width: 3840, height: 2160))
    let sensors = sensors
    video.add(
      (0..<length).map { second in
        .gpmf(
          "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]), .gpmf("DVNM", "HERO9 Black"),
          sensors.flatMap { $0.entry(second: second) })
      }, lasting: 1000, as: TestTrack())
    return video.bytes
  }

  /// `sensors` holds everything that the camera measures.
  ///
  /// `[TestStream]`. The rates are those of a real camera, as whole numbers.
  private static var sensors: [TestStream] {
    [
      sensor("ACCL", rate: 200, axes: 3, scale: 417),
      sensor("GYRO", rate: 200, axes: 3, scale: 939),
      sensor("GRAV", rate: 60, axes: 3, scale: 32767),
      sensor("CORI", rate: 60, axes: 4, scale: 32767),
      sensor("IORI", rate: 60, axes: 4, scale: 32767), sensor("ISOE", rate: 60, axes: 1, scale: 1),
      TestStream(rate: 60) { times in
        .gpmf("SHUT", "f", times.map { _ in Float(0.004).bitPattern })
      },
      satellites,
    ]
  }

  /// `satellites` is the receiver for satellites.
  ///
  /// `TestStream`. The camera moves slowly to the northeast.
  private static var satellites: TestStream {
    TestStream(rate: 18) { times in
      .gpmf("GPSF", "L", [UInt32(3)])
        + .gpmf("GPSU", "U", size: 16, Array("240229120000.000".utf8))
        + .gpmf("GPSP", "S", [UInt16(150)])
        + .gpmf("SCAL", "l", [Int32(10_000_000), 10_000_000, 1000, 1000, 100])
        + .gpmf(
          "GPS5", "l", axes: 5,
          times.flatMap { time in
            let way = Int32(time * 100)
            return [600_000_000 + way, 100_000_000 + way, 50_000, 2000, 200]
          })
    }
  }

  /// `sensor(_:rate:axes:scale:)` creates a sensor with changing values.
  ///
  /// - Parameters:
  ///   - key: `FourCharacterCode`. What it measures.
  ///   - rate: `Double`. How many readings it makes in a second.
  ///   - axes: `Int`. How many numbers belong to one reading.
  ///   - scale: `Int16`. What the numbers must be divided by.
  /// - Returns: `TestStream`. The sensor.
  private static func sensor(
    _ key: FourCharacterCode, rate: Double, axes: Int, scale: Int16
  ) -> TestStream {
    TestStream(rate: rate) { times in
      .gpmf("SCAL", "s", [scale])
        + .gpmf(
          key, "s", axes: axes,
          times.flatMap { time in
            (0..<axes).map { Int16(Int((time * rate).rounded()) % 4000 + $0 + 1) }
          })
    }
  }
}
