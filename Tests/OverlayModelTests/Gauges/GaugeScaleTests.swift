// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayModel

/// `GaugeScaleTests` guards the ranges and marks of dials and bars.
@Suite struct GaugeScaleTests {
  /// `marksStandOnRoundNumbers(from:to:step:parts:main:all:)` fails if marks are counted from the
  /// lower end instead of from zero, or if a rounding error removes the first or the last one.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The lower end of the scale.
  ///   - highest: `Double`. The upper end of the scale.
  ///   - step: `Double`. The distance between two main marks.
  ///   - parts: `Int`. How many parts the small marks make of it.
  ///   - main: `[Double]`. Where the main marks must be.
  ///   - all: `Int`. How many marks there must be, together with the small ones.
  /// - Throws: `any Error`. If the scale is refused.
  @Test(
    arguments: [
      (-15, 45, 10, 2, [-10, 0, 10, 20, 30, 40], 13),
      (60, 200, 20, 1, [60, 80, 100, 120, 140, 160, 180, 200], 8),
      (-17, 12, 10, 1, [-10, 0, 10], 3),
      (0, 0.3, 0.1, 1, [0, 0.1, 0.2, 0.3], 4),
      (2.1, 3, 0.3, 1, [2.1, 2.4, 2.7, 3], 4),
      (0.2, 0.8, 1, 1, [], 0),
    ] as [(Double, Double, Double, Int, [Double], Int)])
  func marksStandOnRoundNumbers(
    from lowest: Double, to highest: Double, step: Double, parts: Int, main: [Double], all: Int
  ) throws {
    let scale = try #require(GaugeScale(from: lowest, to: highest, step: step, parts: parts))
    let found = scale.marks.filter { $0.step != nil }
    #expect(found.count == main.count)
    #expect(zip(found, main).allSatisfy { abs($0.value - $1) < 1e-9 })
    #expect(scale.marks.count == all)
    for mark in scale.marks {
      let place = (mark.value - lowest) / (highest - lowest)
      #expect(abs(mark.position - place) < 1e-9 && (0...1).contains(mark.position))
    }
  }

  /// `valuesStopAtTheEnds()` fails if a needle could leave its scale, or if a value that is missing
  /// is shown as the lowest one.
  ///
  /// - Throws: `any Error`. If the scale is refused.
  @Test func valuesStopAtTheEnds() throws {
    let scale = try #require(GaugeScale(from: -20, to: 60, step: 20))
    #expect(scale.position(of: 0) == 0.25)
    #expect(scale.position(of: 60) == 1)
    #expect(scale.position(of: 1e9) == 1)
    #expect(scale.position(of: .infinity) == 1)
    #expect(scale.position(of: -21) == 0)
    #expect(scale.position(of: .nan) == nil)
  }

  /// `roundScalesSuitTheHighestValue(_:to:step:)` fails if the fastest moment is beyond the end of
  /// the dial, if most of the dial is never used, or if its numbers are not round.
  ///
  /// - Parameters:
  ///   - value: `Double`. The highest value that is shown.
  ///   - end: `Double`. The upper end that the scale must have.
  ///   - step: `Double`. The distance between two of its numbers.
  @Test(
    arguments: [
      (0, 10, 2), (6.4, 10, 2), (10, 10, 2), (11.2, 12, 2), (17, 20, 5), (40, 40, 5),
      (40.1, 50, 10),
      (81, 100, 20), (160, 160, 20), (161, 200, 50), (950, 1000, 200),
    ] as [(Double, Double, Double)])
  func roundScalesSuitTheHighestValue(_ value: Double, to end: Double, step: Double) {
    let scale = GaugeScale(upTo: value)
    #expect(scale.lowest == 0 && scale.highest == end)
    let numbers = scale.marks.filter { $0.step != nil }.map(\.value)
    #expect(numbers == Array(stride(from: 0, through: end, by: step)))
    #expect(scale.marks.count > numbers.count && scale.decimals == 0)
  }

  /// `damagedValuesGiveAScale(_:)` fails if the app crashes because of a damaged value, or if there
  /// is no dial then.
  ///
  /// - Parameter value: `Double`. Something that no sensor can measure.
  @Test(arguments: [.nan, .infinity, -5, 1e300, .greatestFiniteMagnitude])
  func damagedValuesGiveAScale(_ value: Double) {
    let scale = GaugeScale(upTo: value)
    #expect(scale.lowest == 0 && scale.highest >= 10 && (4...60).contains(scale.marks.count))
  }

  /// `impossibleScalesAreRefused(from:to:step:parts:)` fails if numbers from a damaged project
  /// lead to endless marks or a division by zero.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The lower end of the scale.
  ///   - highest: `Double`. The upper end of the scale.
  ///   - step: `Double`. The distance between two main marks.
  ///   - parts: `Int`. How many parts the small marks make of it.
  @Test(
    arguments: [
      (10, 10, 1, 1), (10, 0, 1, 1), (0, 10, 0, 1), (0, 10, -1, 1), (0, 10, 1, 0), (0, 10, 1, -3),
      (0, 10, 0.001, 1), (0, 10, 1, 101), (1e30, 1.1e30, 1, 1), (1e15, 1e15 + 10, 1, 1),
      (.nan, 10, 1, 1), (0, .nan, 1, 1), (0, 10, .nan, 1), (0, .infinity, 1, 1),
      (-.infinity, 0, 1, 1), (0, 10, .infinity, 1),
      (-.greatestFiniteMagnitude, .greatestFiniteMagnitude, 1e308, 1),
    ] as [(Double, Double, Double, Int)])
  func impossibleScalesAreRefused(
    from lowest: Double, to highest: Double, step: Double, parts: Int
  ) {
    #expect(GaugeScale(from: lowest, to: highest, step: step, parts: parts) == nil)
  }
}
