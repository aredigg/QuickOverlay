// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import simd

/// `DialGauge` shows a value with a needle on a round dial, and as a number below it.
///
/// ## Purpose
///
/// A needle shows at a glance how much of the range is used, and how quickly the value changes.
/// The scale covers two thirds of the circle. The needle never reaches the rest, so that is where
/// the name, the number and the unit are.
public struct DialGauge: Gauge {
  /// `sweep` is the angle from the lower to the upper end of the scale.
  ///
  /// `Double`. In radians. The middle of the scale is at the top.
  private static let sweep = 4 * Double.pi / 3

  /// `radius` is the distance from the middle to the edge of the dial.
  ///
  /// `Double`. All other lengths are shares of it.
  private let radius: Double

  /// `accent` is the color of the needle.
  ///
  /// `DisplayColor`. From the look.
  private let accent: DisplayColor

  /// `back` holds what is behind the needle.
  ///
  /// `DisplayGroup`. The panel and the marks.
  private let back: DisplayGroup

  /// `front` holds what is in front of the needle.
  ///
  /// `DisplayGroup`. The hub, and the numbers of the marks, so that they can always be read.
  private let front: DisplayGroup

  /// `texts` holds the name and the unit.
  ///
  /// `DisplayGroup`. In the lower third, which the needle never reaches.
  private let texts: DisplayGroup

  /// `number` is where the value is written.
  ///
  /// `GaugeNumber`. Between the name and the unit.
  private let number: GaugeNumber

  /// `init(of:look:size:typesetter:)` creates a dial.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What it shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - size: `SIMD2<Double>`. The width and height that it may use. The dial is a circle in the
  ///     middle.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  public init(
    of subject: GaugeSubject, look: GaugeLook = .standard, size: SIMD2<Double>,
    typesetter: Typesetter
  ) {
    let radius = GaugeSpace(size).radius
    self.radius = radius
    accent = look.accent
    back = Self.back(of: subject.scale, look: look, radius: radius)
    front = Self.front(of: subject, look: look, radius: radius, typesetter: typesetter)
    let rooms = (name: 0.64 * radius, number: 1.16 * radius, unit: 0.7 * radius)
    let height = GaugeSpace([rooms.number, 0.4 * radius]).height { size in
      subject.longestNumber(in: look.style(size: size, weight: .bold), with: typesetter)
    }
    let column = ValueColumn(
      of: subject, look: look, size: height, foot: [0, 0.71 * radius], rooms: rooms,
      typesetter: typesetter)
    texts = column.texts
    number = column.number
  }

  /// `list(for:with:)` returns the dial with the needle at a value.
  ///
  /// - Parameters:
  ///   - reading: `GaugeReading`. The value. There is no needle if it has no position.
  ///   - typesetter: `Typesetter`. Arranges the number.
  /// - Returns: `DisplayList`. The whole dial, from back to front.
  public func list(for reading: GaugeReading, with typesetter: Typesetter) -> DisplayList {
    var list = DisplayList([.group(back)])
    if let position = reading.position {
      let direction = radius * Self.direction(at: position)
      list.add(
        .shape(
          .needle(
            from: -0.17 * direction, to: 0.92 * direction, width: 0.06 * radius,
            tip: 0.018 * radius), accent))
    }
    list.add(.group(front))
    list.add(.group(texts))
    list.add(number.element(saying: reading.text, with: typesetter))
    return list
  }

  /// `direction(at:)` finds the way from the middle of the dial to a value.
  ///
  /// - Parameter position: `Double`. From 0 at the lower end of the scale to 1 at the upper end.
  /// - Returns: `SIMD2<Double>`. To the right and down. Its length is 1.
  private static func direction(at position: Double) -> SIMD2<Double> {
    let angle = (position - 0.5) * sweep
    return [sin(angle), -cos(angle)]
  }

  /// `back(of:look:radius:)` draws the panel and the marks.
  ///
  /// - Parameters:
  ///   - scale: `GaugeScale`. Tells where the marks are.
  ///   - look: `GaugeLook`. The colors.
  ///   - radius: `Double`. The size of the dial.
  /// - Returns: `DisplayGroup`. The part behind the needle.
  private static func back(
    of scale: GaugeScale, look: GaugeLook, radius: Double
  ) -> DisplayGroup {
    var list = DisplayList([.shape(.circle(center: .zero, radius: radius), look.panel)])
    for mark in scale.marks {
      let direction = radius * direction(at: mark.position)
      let isMain = mark.step != nil
      list.add(
        .shape(
          .line(
            from: 0.94 * direction, to: (isMain ? 0.83 : 0.88) * direction,
            thickness: (isMain ? 0.022 : 0.011) * radius, ends: .flat),
          isMain ? look.detail : look.detail.faded(to: 0.7)))
    }
    return DisplayGroup(list)
  }

  /// `front(of:look:radius:typesetter:)` draws the hub and the numbers of the marks.
  ///
  /// Numbers with four digits or more are drawn smaller. A number is placed so that its corners
  /// just stay inside of a circle, which leaves a little space to the marks. That gives a square
  /// equation for its distance from the middle.
  ///
  /// - Parameters:
  ///   - subject: `GaugeSubject`. What the dial shows.
  ///   - look: `GaugeLook`. The colors.
  ///   - radius: `Double`. The size of the dial.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  /// - Returns: `DisplayGroup`. The part in front of the needle.
  private static func front(
    of subject: GaugeSubject, look: GaugeLook, radius: Double, typesetter: Typesetter
  ) -> DisplayGroup {
    let numbers = MarkNumbers(
      of: subject, style: look.style(size: 0.16 * radius, weight: .semibold), color: look.detail,
      widest: 0.34 * radius, typesetter: typesetter
    ) { position, size in
      let direction = direction(at: position)
      let half = dot(abs(direction), size) / 2
      let reach = 0.785 * radius
      return ((half * half + reach * reach - dot(size, size) / 4).squareRoot() - half) * direction
    }
    return DisplayGroup(
      DisplayList([
        .shape(.circle(center: .zero, radius: 0.085 * radius), look.accent),
        .shape(.circle(center: .zero, radius: 0.042 * radius), .black),
        .group(DisplayGroup(numbers.content)),
      ]))
  }
}
