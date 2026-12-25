// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `MarkNumbers` holds the numbers beside the main marks of a scale.
///
/// ## Purpose
///
/// A small gauge, or one with long numbers, has no room for a number at every mark. Some are left
/// out then, and those that remain still stand on round numbers.
struct MarkNumbers {
  /// `Number` is a number in its place.
  ///
  /// ## Purpose
  ///
  /// Finds out whether two numbers can be told apart.
  private struct Number {
    /// `line` is the number.
    ///
    /// `TextLine`. Without a unit.
    let line: TextLine

    /// `middle` is where the middle of the digits goes.
    ///
    /// `SIMD2<Double>`. In units of the gauge.
    let middle: SIMD2<Double>

    /// `isApart(from:)` tells if two numbers have enough space between them.
    ///
    /// Two thirds of a digit are enough if they stand side by side, and half of their height if
    /// one is above the other. On a round dial it is often a little of both.
    ///
    /// - Parameter other: `Number`. The next number on the scale.
    /// - Returns: `Bool`. `false` if they could be taken for one number.
    func isApart(from other: Number) -> Bool {
      let away = other.middle - middle
      let gap = max(abs(away.x) - (line.width + other.line.width) / 2, 0)
      return gap / 0.6 + abs(away.y) / 1.4 > line.capitalHeight
    }
  }

  /// `intervals` lists how many main marks can share a number.
  ///
  /// `[Int]`. If every second or fifth number is shown, all of them are still round.
  private static let intervals = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1_000]

  /// `content` holds the numbers.
  ///
  /// `DisplayList`. In units of the gauge.
  let content: DisplayList

  /// `init(of:style:color:widest:typesetter:middle:)` chooses the numbers and puts them in their
  /// places.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. Has the scale, and knows how numbers are written.
  ///   - style: `TextStyle`. How the numbers look.
  ///   - color: `DisplayColor`. The color of the digits.
  ///   - widest: `Double`. How wide a number may be. If one of them is wider, all are drawn
  ///     smaller.
  ///   - typesetter: `Typesetter`. Arranges the digits.
  ///   - middle: `(Double, SIMD2<Double>) -> SIMD2<Double>`. Finds the place for the middle of a
  ///     number. It gets the position on the scale, from 0 to 1, and the size of the number.
  init(
    of subject: GaugeSubject, style: TextStyle, color: DisplayColor, widest: Double,
    typesetter: Typesetter, middle: (Double, SIMD2<Double>) -> SIMD2<Double>
  ) {
    let marks = subject.scale.marks.filter { $0.step != nil }
    let size = GaugeSpace([widest, style.size]).height { size in
      let style = TextStyle(size: size, weight: style.weight)
      return marks.reduce(0) {
        max($0, typesetter.line(subject.text(at: $1), style: style).width)
      }
    }
    let style = TextStyle(size: size, weight: style.weight)
    for interval in Self.intervals {
      let numbers = marks.filter { $0.step?.isMultiple(of: interval) == true }.map { mark in
        let line = typesetter.line(subject.text(at: mark), style: style)
        return Number(line: line, middle: middle(mark.position, [line.width, line.capitalHeight]))
      }
      if zip(numbers, numbers.dropFirst()).allSatisfy({ $0.isApart(from: $1) }) {
        content = DisplayList(
          numbers.map { number in
            let size = SIMD2(-number.line.width, number.line.capitalHeight)
            return .text(number.line, at: number.middle + size / 2, color)
          })
        return
      }
    }
    content = DisplayList()
  }
}
