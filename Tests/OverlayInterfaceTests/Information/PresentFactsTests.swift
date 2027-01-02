// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing
import simd

@testable import OverlayInterface
@testable import Telemetry

/// `PresentFactsTests` guards what the user reads about the picture that is seen.
@Suite struct PresentFactsTests {
  /// `moment` is when the picture is seen.
  ///
  /// `VideoTime`. In the middle between two readings.
  private let moment = VideoTime(nanoseconds: 500_000_000)

  /// `series(_:_:)` invents two readings.
  ///
  /// The type parameter `Value` is what was read.
  ///
  /// - Parameters:
  ///   - first: `Value`. At the start.
  ///   - second: `Value`. After a second.
  /// - Returns: `SampleSeries<Value>`. Both of them.
  /// - Throws: `any Error`. If they are refused.
  private func series<Value: Sendable>(
    _ first: Value, _ second: Value
  ) throws -> SampleSeries<Value> {
    let times = [0, 1_000_000_000].map { SourceTime(nanoseconds: $0) }
    let moments = try #require(SampleTimes(times))
    return try #require(SampleSeries(times: moments, values: [first, second]))
  }

  /// `everyValueIsRight()` fails if a value is missing, if it is not that of the picture, or if it
  /// has another unit than the user expects.
  ///
  /// - Throws: `any Error`. If an invented reading is refused.
  @Test func everyValueIsRight() throws {
    let start = try #require(Coordinate(latitude: 59, longitude: 10))
    let end = try #require(Coordinate(latitude: 59.00002, longitude: 10.00004))
    let noon = try #require(
      ClockTime(year: 2024, month: 5, day: 12, hour: 12, minute: 0, second: 0))
    let turns = [-0.2, -0.4].map { simd_quatd(angle: $0, axis: [0, 1, 0]).vector }
    let early = try #require(Orientation(simd_quatd(vector: -turns[0])))
    let late = try #require(Orientation(simd_quatd(vector: -turns[1])))
    let measured: [MeasurementKind: MeasurementValues] = [
      .place: .places(try series(start, end)),
      .height: .numbers(try series(10, 11)), .groundSpeed: .numbers(try series(9, 11)),
      .satelliteTime: .dates(try series(noon, noon.advanced(by: .seconds(1)))),
      .satelliteFix: .fixes(try series(.flat, .full)),
      .acceleration: .vectors(try series([9.80665, 0, -9.80665], [9.80665, 0, 0])),
      .gravity: .vectors(try series([1, 0, 0], [1, 0, 0])),
      .pictureOrientation: .orientations(try series(early, late)),
      .exposureTime: .numbers(try series(0.01, 0.01)),
      .sensitivity: .numbers(try series(1600, 1600)),
      .colorGains: .vectors(try series([1, 2, 3], [1, 2, 3])),
      .faces: .faces(try series([], [])),
      .scenes: .scenes(try series([.snow: 0.2, .beach: 0.7], [:])),
      .hues: .hues(try series([Hue(angle: .pi, weight: 1)], [])),
      .soundLevel: .numbers(try series(-20, -21)),
      .wetMicrophone: .states(try series(false, true)),
    ]
    let zone = try #require(TimeZone(identifier: "Europe/Oslo"))
    let facts = PresentFacts(
      measured, at: moment, locale: Locale(identifier: "en_US"), zone: zone
    ).facts(about: measured.keys + [.brightness])
    #expect(
      facts.map { "\($0.name): \($0.value)".replacing(/\s/, with: " ") } == [
        "Place: 59.00001° · 10.00002°", "Height above sea level: 34.4 ft", "Speed: 22.4 mph",
        "Time from satellites: 2:00:00 PM", "Satellite fix: 2D, without height",
        "Acceleration: 1.00 · 0.00 · -0.50 G", "Direction of gravity: 1.00 · 0.00 · 0.00",
        "Picture orientation: 0° · -17° · 0°", "Exposure time: 1/100 s", "ISO: 1600",
        "Color gains: 1.00 · 2.00 · 3.00", "Brightness: –", "Faces: 0", "Scenes: Beach",
        "Colors: 180°", "Sound level: -20.5 dB", "Wet microphone: No",
      ])
    #expect(facts.count { $0.note != nil } == 4)
  }
}
