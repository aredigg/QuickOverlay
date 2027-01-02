// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation

/// `GaugeScale` is the range that a gauge can show, and where its marks are.
///
/// ## Purpose
///
/// Dials and bars place values and marks by the same rule, so a needle always stands at the right
/// mark. All numbers are in the unit that is shown, because marks belong on round numbers.
public struct GaugeScale: Sendable, Hashable {
  /// `Mark` is one of the lines that divide a scale.
  ///
  /// ## Purpose
  ///
  /// Tells dials and bars where to draw a line, and which lines need a number.
  struct Mark: Sendable {
    /// `value` is what the mark stands for.
    ///
    /// `Double`. In the unit that is shown.
    let value: Double

    /// `position` is where the mark is.
    ///
    /// `Double`. From 0 at the lower end to 1 at the upper end.
    let position: Double

    /// `step` counts the main marks from zero.
    ///
    /// `Int?`. Negative for values below zero. `nil` for a small mark.
    let step: Int?
  }

  /// `tolerance` is how far a mark may be outside of the range.
  ///
  /// `Double`. In marks. A thousandth is more than any rounding error, and less than anybody can
  /// see.
  private static let tolerance = 0.001

  /// `lowest` is the value at the lower end.
  ///
  /// `Double`. In the unit that is shown.
  let lowest: Double

  /// `highest` is the value at the upper end.
  ///
  /// `Double`. In the unit that is shown. Always more than ``lowest``.
  let highest: Double

  /// `step` is the distance between two main marks.
  ///
  /// `Double`. In the unit that is shown. Always more than 0.
  private let step: Double

  /// `parts` is how many parts the small marks make of each step.
  ///
  /// `Int`. 1 or more. There are no small marks if it is 1.
  private let parts: Int

  /// `init(from:to:step:parts:)` creates a scale.
  ///
  /// The result is `nil` if the numbers do not describe a scale, if there would be more than a
  /// thousand marks, or if the scale is so far from zero that they cannot be placed exactly.
  ///
  /// - Parameters:
  ///   - lowest: `Double`. The value at the lower end.
  ///   - highest: `Double`. The value at the upper end.
  ///   - step: `Double`. The distance between two main marks. They stand on multiples of it.
  ///   - parts: `Int`. How many parts the small marks make of each step.
  public init?(from lowest: Double, to highest: Double, step: Double, parts: Int = 1) {
    guard lowest < highest, step > 0, step.isFinite, parts > 0 else { return nil }
    let marks = Double(parts) / step
    guard (highest - lowest) * marks <= 1_000, max(-lowest, highest) * marks < 1e9 else {
      return nil
    }
    self.lowest = lowest
    self.highest = highest
    self.step = step
    self.parts = parts
  }

  /// `init(upTo:)` creates a scale from zero, whose end and numbers are round.
  ///
  /// There are four to eight steps, so the numbers have enough room on a dial. The scale never ends
  /// below 10. Otherwise, the needle would dance across the whole dial while nothing moves, because
  /// no sensor is quite exact.
  ///
  /// - Parameter value: `Double`. The highest value that is shown, in the unit to show. Above a
  ///   million, or if it is not a number, the scale does not depend on it.
  public init(upTo value: Double) {
    self.init(covering: 0...(value.isNaN ? 10 : min(max(value, 10), 1_000_000)), atLeast: 10)
  }

  /// `init(covering:atLeast:)` creates a scale with round ends and numbers.
  ///
  /// There are about four to eight steps, so the numbers have enough room on a dial.
  ///
  /// - Parameters:
  ///   - range: `ClosedRange<Double>`. What is shown, in the unit to show. What is beyond a million
  ///     is left out.
  ///   - least: `Double`. How long the scale is at least, so that the needle does not dance while
  ///     nothing happens.
  init(covering range: ClosedRange<Double>, atLeast least: Double) {
    let limit = 1_000_000.0
    let start = min(max(range.lowerBound, -limit), limit)
    let end = min(max(range.upperBound, -limit), limit)
    let missing = max(0, least - (end - start)) / 2
    let (low, high) =
      start >= 0 && start < missing
      ? (0, max(end, least)) : (start - missing, end + missing)
    let length = high - low
    let power = pow(10, log10(length / 8).rounded(.down))
    let (size, parts) = [(1, 5), (2, 4), (5, 5)].first { length <= 8 * $0.0 * power } ?? (10, 5)
    step = size * power
    lowest = (low / step + Self.tolerance).rounded(.down) * step
    highest = (high / step - Self.tolerance).rounded(.up) * step
    self.parts = parts
  }

  /// `init(between:in:)` makes a scale with the ends that the user wants.
  ///
  /// They are rounded, so that there is a number at both ends.
  ///
  /// - Parameters:
  ///   - limits: `ItemSettings.Limits`. The ends.
  ///   - unit: `MeasurementUnit`. The unit on the scale.
  init(between limits: ItemSettings.Limits, in unit: MeasurementUnit) {
    let ends = [limits.lowest, limits.highest].map(unit.value(fromStandard:))
    let (low, high) = (min(ends[0], ends[1]), max(ends[0], ends[1]))
    self.init(covering: low...high, atLeast: high - low)
  }

  /// `marks` lists all lines on the scale.
  ///
  /// `[Mark]`. From the lower to the upper end. Main marks stand on multiples of the step, so there
  /// is not always one at the ends.
  var marks: [Mark] {
    let part = step / Double(parts)
    let first = (lowest / part - Self.tolerance).rounded(.up)
    let last = (highest / part + Self.tolerance).rounded(.down)
    return stride(from: first, through: last, by: 1).compactMap { number in
      let value = number * part
      let (steps, rest) = Int(number).quotientAndRemainder(dividingBy: parts)
      return position(of: value).map {
        Mark(value: value, position: $0, step: rest == 0 ? steps : nil)
      }
    }
  }

  /// `decimals` is how many decimals the numbers of the marks need.
  ///
  /// `Int`. As few as possible, and at most 6.
  var decimals: Int {
    (0..<6).first { count in
      let number = step * pow(10, Double(count))
      return number > 0.5 && abs(number - number.rounded()) < Self.tolerance
    } ?? 6
  }

  /// `position(of:)` finds where a value is on the scale.
  ///
  /// - Parameter value: `Double`. In the unit that is shown.
  /// - Returns: `Double?`. From 0 at the lower end to 1 at the upper end. Values beyond the ends
  ///   are placed at the ends. `nil` if the value is missing.
  func position(of value: Double) -> Double? {
    value.isNaN ? nil : min(max((value - lowest) / (highest - lowest), 0), 1)
  }
}
