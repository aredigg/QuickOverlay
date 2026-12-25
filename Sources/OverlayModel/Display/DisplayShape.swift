// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DisplayShape` is one of the simple shapes that gauges are made of.
///
/// ## Purpose
///
/// These shapes are described by a few numbers. The graphics processor calculates their edges for
/// each pixel, so nothing has to be prepared when a value changes. Everything else is an
/// ``Outline``.
///
/// All lengths are in units of 1/1080 of the picture's shorter side. Places count to the right and
/// down. Angles are in radians and count clockwise from straight up, like the hands of a clock.
public enum DisplayShape: Sendable, Hashable {
  /// `Ends` is how a line or an arc stops.
  ///
  /// ## Purpose
  ///
  /// Marks on a scale need flat ends, because their length is read. Bars and arcs often look
  /// better with round ones.
  public enum Ends: Sendable {
    /// `flat` cuts straight across at the exact end.
    case flat

    /// `round` adds half a circle after the end.
    case round
  }

  /// `rectangle(center:size:cornerRadius:)` is a panel or a bar.
  ///
  /// - Parameters:
  ///   - center: `SIMD2<Double>`. The middle.
  ///   - size: `SIMD2<Double>`. The width and the height.
  ///   - cornerRadius: `Double`. How round the corners are. 0 gives sharp corners. The largest
  ///     useful value is half of the shorter side.
  case rectangle(center: SIMD2<Double>, size: SIMD2<Double>, cornerRadius: Double)

  /// `circle(center:radius:)` is a filled circle.
  ///
  /// - Parameters:
  ///   - center: `SIMD2<Double>`. The middle.
  ///   - radius: `Double`. From the middle to the edge.
  case circle(center: SIMD2<Double>, radius: Double)

  /// `ring(center:radius:thickness:start:sweep:ends:)` is a ring or a part of one.
  ///
  /// - Parameters:
  ///   - center: `SIMD2<Double>`. The middle.
  ///   - radius: `Double`. From the middle to the middle of the band.
  ///   - thickness: `Double`. How wide the band is.
  ///   - start: `Double`. The angle where the part begins.
  ///   - sweep: `Double`. The angle from there to its end. Negative angles go the other way. A
  ///     whole turn or more gives a full ring.
  ///   - ends: `Ends`. How it stops at both ends.
  case ring(
    center: SIMD2<Double>, radius: Double, thickness: Double, start: Double, sweep: Double,
    ends: Ends)

  /// `line(from:to:thickness:ends:)` is a straight line.
  ///
  /// - Parameters:
  ///   - from: `SIMD2<Double>`. One end.
  ///   - to: `SIMD2<Double>`. The other end.
  ///   - thickness: `Double`. How wide it is.
  ///   - ends: `Ends`. How it stops at both ends.
  case line(from: SIMD2<Double>, to: SIMD2<Double>, thickness: Double, ends: Ends)

  /// `needle(from:to:width:tip:)` is a line that is wider at one end, with round ends.
  ///
  /// - Parameters:
  ///   - from: `SIMD2<Double>`. The wide end, usually the middle of a dial.
  ///   - to: `SIMD2<Double>`. The end that points at the value.
  ///   - width: `Double`. The width at the wide end.
  ///   - tip: `Double`. The width at the other end. 0 gives a sharp point.
  case needle(from: SIMD2<Double>, to: SIMD2<Double>, width: Double, tip: Double)

  /// `isVisible` tells if there is anything to draw.
  ///
  /// `Bool`. `false` if the shape has no size, or if a number is missing. A bar without length
  /// would otherwise be seen as a thin line, because edges are softened.
  var isVisible: Bool {
    switch self {
    case .rectangle(let center, let size, let cornerRadius):
      center.isFinite && size.isFinite && size.x > 0 && size.y > 0 && cornerRadius.isFinite
    case .circle(let center, let radius):
      center.isFinite && radius.isFinite && radius > 0
    case .ring(let center, let radius, let thickness, let start, let sweep, let ends):
      center.isFinite && radius.isFinite && radius > 0 && thickness.isFinite && thickness > 0
        && start.isFinite && sweep.isFinite && (sweep != 0 || ends == .round)
    case .line(let from, let to, let thickness, let ends):
      from.isFinite && to.isFinite && thickness.isFinite && thickness > 0
        && (from != to || ends == .round)
    case .needle(let from, let to, let width, let tip):
      from.isFinite && to.isFinite && from != to && width.isFinite && width > 0 && tip.isFinite
        && tip >= 0
    }
  }
}
