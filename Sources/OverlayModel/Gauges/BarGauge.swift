// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `BarGauge` shows a value as a bar that is more or less filled, and as a number above it.
///
/// ## Purpose
///
/// A bar shows at a glance how much of the range is used, like a dial, but fits along the edge of
/// a picture.
public struct BarGauge: Gauge {
  /// `back` holds everything that stays the same.
  ///
  /// `DisplayGroup`. The panel, the marks and all texts except the number.
  private let back: DisplayGroup

  /// `number` is where the value is written.
  ///
  /// `GaugeNumber`. At the right, above the bar.
  private let number: GaugeNumber

  /// `look` holds the colors.
  ///
  /// `GaugeLook`. The bar has the accent color, and the empty part has a little of it.
  private let look: GaugeLook

  /// `middle` is the point in the middle of the bar.
  ///
  /// `SIMD2<Double>`. In units of the gauge.
  private let middle: SIMD2<Double>

  /// `size` is the length and the thickness of the bar when it is full.
  ///
  /// `SIMD2<Double>`. Its ends are round.
  private let size: SIMD2<Double>

  /// `start` is where the bar begins.
  ///
  /// `Double`. From 0 at the left to 1 at the right. This is the place of ``GaugeSubject/origin``.
  /// It is outside of the scale if that value is not between its ends, so that the round end of the
  /// bar is filled.
  private let start: Double

  /// `init(of:look:size:typesetter:)` creates a bar.
  ///
  /// All lengths follow from the height. If the width is not enough for that, everything gets
  /// smaller, and stays in the middle. The name gets at least two fifths of the width, so that a
  /// long number does not push it away.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What it shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `SIMD2<Double>`. The width and height that it fills.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  public init(
    of subject: GaugeSubject, look: GaugeLook = .standard, size: SIMD2<Double>,
    typesetter: Typesetter
  ) {
    let space = GaugeSpace(size)
    let isNamed = subject.isNamed
    func row(height: Double) -> ValueRow {
      ValueRow(of: subject, look: look, size: 0.36 * height, typesetter: typesetter)
    }
    let height = space.height { row(height: $0).width / (isNamed ? 0.6 : 1) + 0.34 * $0 }
    let row = row(height: height)
    let edge = space.size.x / 2 - 0.17 * height
    self.look = look
    self.size = [2 * edge, 0.12 * height]
    middle = [0, 0.11 * height]
    let zero = subject.scale.position(of: subject.origin) ?? 0
    start = zero <= 0 ? -1 : zero >= 1 ? 2 : zero
    let foot = -0.075 * height
    let (unit, number) = row.parts(
      endingAt: [edge, foot], within: isNamed ? row.longest : 2 * edge - row.unitWidth)
    self.number = number
    let name = GaugeRow(naming: subject, look: look, size: 0.18 * height, typesetter: typesetter)
    let numbers = MarkNumbers(
      of: subject, style: look.style(size: 0.125 * height, weight: .semibold), color: look.detail,
      widest: 0.3 * edge, typesetter: typesetter
    ) { position, size in
      let reach = edge - size.x / 2
      return [min(max((2 * position - 1) * edge, -reach), reach), 0.312 * height]
    }
    back = DisplayGroup(
      DisplayList([
        space.panel(in: look), unit,
        name.element(.start, at: [-edge, foot], within: 2 * edge - row.width - 0.1 * height),
        .group(Self.marks(of: subject.scale, look: look, edge: edge, height: height)),
        .group(DisplayGroup(numbers.content)),
      ]))
  }

  /// `list(for:with:)` returns the bar filled up to a value.
  ///
  /// The clip gives the bar round ends. Everything inside of it is larger, because edges that lie
  /// on each other would be softened twice.
  ///
  /// - Parameters:
  ///   - reading: `GaugeReading`. The value. The bar is empty if it has no position.
  ///   - typesetter: `Typesetter`. Arranges the number.
  /// - Returns: `DisplayList`. The whole gauge, from back to front.
  public func list(for reading: GaugeReading, with typesetter: Typesetter) -> DisplayList {
    func bar(from start: Double, to end: Double) -> DisplayShape {
      .rectangle(
        center: middle + [((start + end) / 2 - 0.5) * size.x, 0],
        size: [abs(end - start) * size.x, 2 * size.y], cornerRadius: 0)
    }
    var bars = DisplayList([.shape(bar(from: -1, to: 2), look.accent.faded(to: 0.16))])
    if let position = reading.position {
      bars.add(.shape(bar(from: start, to: position), look.accent))
    }
    let clip = DisplayShape.rectangle(center: middle, size: size, cornerRadius: size.y / 2)
    var list = DisplayList([.group(back), .group(DisplayGroup(bars, clip: clip))])
    if let position = reading.position {
      let end = middle + [(position - 0.5) * size.x, 0]
      let mark = size.y * SIMD2(0.24, 1.5)
      list.add(.shape(.rectangle(center: end, size: mark, cornerRadius: mark.x / 2), look.text))
    }
    list.add(number.element(saying: reading.text, with: typesetter))
    return list
  }

  /// `marks(of:look:edge:height:)` draws the marks below the bar.
  ///
  /// - Parameters:
  ///   - scale: `GaugeScale`. Tells where the marks are.
  ///   - look: `GaugeLook`. The colors.
  ///   - edge: `Double`. How far both ends of the bar are from the middle.
  ///   - height: `Double`. The height that all lengths follow from.
  /// - Returns: `DisplayGroup`. All marks.
  private static func marks(
    of scale: GaugeScale, look: GaugeLook, edge: Double, height: Double
  ) -> DisplayGroup {
    DisplayGroup(
      DisplayList(
        scale.marks.map { mark in
          let x = (2 * mark.position - 1) * edge
          let isMain = mark.step != nil
          return .shape(
            .line(
              from: [x, 0.2 * height], to: [x, (isMain ? 0.255 : 0.23) * height],
              thickness: (isMain ? 0.013 : 0.008) * height, ends: .flat),
            isMain ? look.detail : look.detail.faded(to: 0.7))
        }))
  }
}
