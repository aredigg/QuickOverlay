// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import simd

/// `Envelope` knows the lowest and highest value in any period of a measurement.
///
/// ## Purpose
///
/// A chart has a few thousand columns, but a recording can have millions of readings. Each column
/// must show the lowest and highest value of its period, or short peaks would be lost.
///
/// The limits of every 16 readings are stored, then the limits of every 16 of those, and so on. The
/// limits of any period are put together from a few of them, and are exact. A chart with 2000
/// columns takes 0.2 milliseconds, also with one million readings. One byte is needed for each
/// reading.
public struct Envelope: Sendable {
  /// `series` holds the readings.
  ///
  /// `SampleSeries<Double>`. The measurement that this envelope belongs to.
  public let series: SampleSeries<Double>

  /// `steps` holds the limits, from fine to coarse.
  ///
  /// `[[Limits]]`. Each entry covers 16 entries of the step before it, or 16 readings in the first.
  private let steps: [[Limits]]

  /// `init(_:)` stores the limits.
  ///
  /// This takes about half a millisecond for one million readings.
  ///
  /// - Parameter series: `SampleSeries<Double>`. The readings. Those that are not numbers are left
  ///   out.
  public init(_ series: SampleSeries<Double>) {
    let values = series.values
    var steps = [Self.step(over: values.count) { Limits(values[$0]) }]
    while let fine = steps.last, fine.count > 16 {
      steps.append(Self.step(over: fine.count) { fine[$0] })
    }
    self.series = series
    self.steps = steps
  }

  /// `range(in:)` finds the lowest and highest value in a period.
  ///
  /// - Parameter period: `ClosedRange<SourceTime>`. The first and the last moment.
  /// - Returns: `ClosedRange<Double>?`. Covers all readings in the period, and the values at its
  ///   ends. The curves of two periods that touch are therefore connected. `nil` if there is no
  ///   value.
  public func range(in period: ClosedRange<SourceTime>) -> ClosedRange<Double>? {
    let first = series.times.index(at: period.lowerBound).map { $0 + 1 } ?? 0
    let last = series.times.index(at: period.upperBound).map { $0 + 1 } ?? 0
    var limits = limits(of: first..<last, step: 0)
    for end in [period.lowerBound, period.upperBound] {
      if let value = series.value(at: end) { limits.include(Limits(value)) }
    }
    return limits.range
  }

  /// `step(over:entry:)` joins every 16 entries.
  ///
  /// - Parameters:
  ///   - count: `Int`. The number of entries in the finer step.
  ///   - entry: `(Int) -> Limits`. Reads one of them.
  /// - Returns: `[Limits]`. The last one can cover fewer entries.
  private static func step(over count: Int, entry: (Int) -> Limits) -> [Limits] {
    stride(from: 0, to: count, by: 16).map { start in
      (start..<min(start + 16, count)).reduce(into: Limits()) { $0.include(entry($1)) }
    }
  }

  /// `limits(of:step:)` joins neighboring entries of one step.
  ///
  /// Whole groups of 16 are taken from the next step. Only the entries before and after them are
  /// read here.
  ///
  /// - Parameters:
  ///   - places: `Range<Int>`. The entries to join.
  ///   - step: `Int`. 0 for the readings, 1 for the finest stored step.
  /// - Returns: `Limits`. The limits of all these entries.
  private func limits(of places: Range<Int>, step: Int) -> Limits {
    let first = (places.lowerBound + 15) / 16
    let last = places.upperBound / 16
    guard step < steps.count, first < last else { return entries(places, step: step) }
    var limits = limits(of: first..<last, step: step + 1)
    limits.include(entries(places.lowerBound..<first * 16, step: step))
    limits.include(entries(last * 16..<places.upperBound, step: step))
    return limits
  }

  /// `entries(_:step:)` reads entries one by one.
  ///
  /// - Parameters:
  ///   - places: `Range<Int>`. The entries to read.
  ///   - step: `Int`. 0 for the readings, 1 for the finest stored step.
  /// - Returns: `Limits`. The limits of all these entries.
  private func entries(_ places: Range<Int>, step: Int) -> Limits {
    places.reduce(into: Limits()) { limits, place in
      limits.include(step == 0 ? Limits(series.values[place]) : steps[step - 1][place])
    }
  }

  /// `Limits` holds the lowest and the highest of some values.
  ///
  /// ## Purpose
  ///
  /// Compares both at the same time, and leaves out values that are not numbers.
  private struct Limits {
    /// `numbers` holds the lowest value, and the highest one with the opposite sign.
    ///
    /// `SIMD2<Double>`. With the opposite sign, the smaller number is the right one for both.
    private var numbers = SIMD2<Double>(repeating: .infinity)

    /// `init()` creates limits without any value.
    init() {}

    /// `init(_:)` creates the limits of a single value.
    ///
    /// - Parameter value: `Double`. Both the lowest and the highest value.
    init(_ value: Double) {
      numbers = SIMD2(value, -value)
    }

    /// `include(_:)` joins two limits.
    ///
    /// - Parameter other: `Limits`. The limits of other values.
    mutating func include(_ other: Limits) {
      numbers = simd_min(numbers, other.numbers)
    }

    /// `range` leads from the lowest to the highest value.
    ///
    /// `ClosedRange<Double>?`. `nil` if there is no value.
    var range: ClosedRange<Double>? {
      numbers.x <= -numbers.y ? numbers.x ... -numbers.y : nil
    }
  }
}
