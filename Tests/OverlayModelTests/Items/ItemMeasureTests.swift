// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import Testing

@testable import OverlayModel

/// `ItemMeasureTests` guards that an item shows the number that its name promises.
@Suite struct ItemMeasureTests {
  /// `series(_:)` invents readings.
  ///
  /// The type parameter `Value` is what was read.
  ///
  /// - Parameter values: `[Value]`. One for each second.
  /// - Returns: `SampleSeries<Value>`. The first one is at zero.
  /// - Throws: `any Error`. If the readings are refused.
  private func series<Value: Sendable>(_ values: [Value]) throws -> SampleSeries<Value> {
    let times = values.indices.map { SourceTime(nanoseconds: Int64($0) * 1_000_000_000) }
    let moments = try #require(SampleTimes(times))
    return try #require(SampleSeries(times: moments, values: values))
  }

  /// `everyItemTakesItsOwnNumber()` fails if an item shows another direction or another sensor than
  /// it says.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func everyItemTakesItsOwnNumber() throws {
    let single: [MeasurementKind] = [
      .groundSpeed, .spaceSpeed, .height, .dilution, .sensitivity, .exposureTime,
      .colorTemperature, .brightness, .soundLevel, .sensorTemperature,
    ]
    var measured: [MeasurementKind: MeasurementValues] = [:]
    for (number, kind) in single.enumerated() {
      measured[kind] = .numbers(try series([Double(number)]))
    }
    measured[.acceleration] = .vectors(try series([[2, 3, 6]]))
    measured[.rotation] = .vectors(try series([[0, 3, 4]]))
    let numbers = ItemMeasure.allCases.map { $0.values(in: measured)?.values.first }
    #expect(numbers == [0, 1, 2, 3, 6, 3, 2, 7, 5, 4, 5, 6, 7, 8, 9])
    measured[.groundSpeed] = nil
    #expect(ItemMeasure.speed.values(in: measured)?.values == [1])
    #expect(ItemMeasure.height.values(in: [:]) == nil)
  }

  /// `onlyRealValuesCount()` fails if the library promises something that the recording does not
  /// have, as when the receiver never found a satellite, or if one good value is not enough.
  ///
  /// - Throws: `any Error`. If the readings are refused.
  @Test func onlyRealValuesCount() throws {
    let nothing = SIMD3<Double>(repeating: .nan)
    #expect(!ItemMeasure.speed.isMeasured(in: [:]))
    #expect(!ItemMeasure.speed.isMeasured(in: [.groundSpeed: .numbers(try series([.nan, .nan]))]))
    #expect(ItemMeasure.speed.isMeasured(in: [.groundSpeed: .numbers(try series([.nan, 0]))]))
    #expect(!ItemMeasure.rotation.isMeasured(in: [.rotation: .vectors(try series([nothing]))]))
    #expect(ItemMeasure.rotation.isMeasured(in: [.rotation: .vectors(try series([.zero]))]))
  }

  /// `theScaleSuitsTheRecording(measure:values:lowest:highest:)` fails if a part of the recording
  /// is beyond the end of the scale, if most of it is never used, if a single mistake decides, or
  /// if a push to the left has less room than one to the right.
  ///
  /// - Parameters:
  ///   - measure: `ItemMeasure`. What is shown.
  ///   - values: `[Double]`. What was measured, in standard units. Each of them for a long time.
  ///   - lowest: `Double`. The lower end of the scale.
  ///   - highest: `Double`. The upper end of the scale.
  /// - Throws: `any Error`. If the readings are refused.
  @Test(
    arguments: [
      (.height, [112, 378], 100, 400), (.height, [-3, 2], -6, 6), (.height, [1, 4], 0, 10),
      (.forwardAcceleration, [-9.8, 27], -3, 3), (.forwardAcceleration, [0.1, 0.2], -1, 1),
      (.upAcceleration, [9.8, 30], 0, 3.5), (.upAcceleration, [-9.8, 19], -1, 2),
      (.brightness, [0.3, 0.4], 0, 100), (.soundLevel, [-41, -12], -45, -10),
      (.totalAcceleration, [1, 2], 0, 2), (.sensitivity, [100, 1550], 0, 1600),
      (.exposureTime, [0.02, 0.0005], 0, 2000), (.cameraTemperature, [300, 318], 25, 45),
    ] as [(ItemMeasure, [Double], Double, Double)])
  func theScaleSuitsTheRecording(
    measure: ItemMeasure, values: [Double], lowest: Double, highest: Double
  ) throws {
    var readings = values.flatMap { [Double](repeating: $0, count: 2000) }
    readings[500] = 1e5
    let kind = measure.sources[0]
    let isVector = kind == .acceleration
    let measured: [MeasurementKind: MeasurementValues] = [
      kind: isVector
        ? .vectors(
          try series(
            readings.map { [$0, 0, measure == .forwardAcceleration ? $0 : 0] }))
        : .numbers(try series(readings))
    ]
    let scale = measure.subject(
      for: measure.values(in: measured), in: measured, locale: Locale(identifier: "nb_NO")
    ).scale
    #expect(abs(scale.lowest - lowest) < 1e-9 && abs(scale.highest - highest) < 1e-9)
  }

  /// `withoutValuesThereIsAScale(measure:)` fails if an item cannot be put on a video that has no
  /// such measurement, if its numbers begin at the absolute zero of temperature, or if the needle
  /// does not rest in the middle where two sides are possible.
  ///
  /// - Parameter measure: `ItemMeasure`. What is shown.
  @Test(arguments: ItemMeasure.allCases) func withoutValuesThereIsAScale(measure: ItemMeasure) {
    let subject = measure.subject(for: nil, in: [:], locale: Locale(identifier: "nb_NO"))
    #expect(subject.scale.lowest < subject.scale.highest && !subject.scale.marks.isEmpty)
    #expect(subject.label == String(localized: measure.name))
    #expect(subject.scale.lowest <= 0 && subject.scale.lowest >= -5 && subject.scale.highest <= 100)
    let hasTwoSides = [.forwardAcceleration, .sideAcceleration].contains(measure)
    #expect(hasTwoSides == (subject.scale.lowest == -subject.scale.highest))
  }
}
