// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `TravelledDistance` is how far somebody has moved.
///
/// ## Purpose
///
/// The positions of a receiver tremble, even while it stands still, and now and then they jump. If
/// all steps were added up, a ride would get too long. So a step only counts when it is long
/// enough to be real, and when the measured speed can explain it. Compared with the sensor at the
/// wheel in nine real rides, this was 2.1 % wrong on average, and 4.1 % at worst.
struct TravelledDistance: Sendable {
  /// `shortestStep` is how far apart two positions must be to count as movement.
  ///
  /// `Double`. In meters.
  private static let shortestStep = 3.0

  /// `largestDilution` is how badly the satellites may be placed.
  ///
  /// `Double`. Positions with a larger dilution are left out.
  private static let largestDilution = 10.0

  /// `tolerance` is how much longer a step may be than the speed tells.
  ///
  /// `(factor: Double, rest: Double)`. The distance by speed is multiplied by the factor, and the
  /// rest is added, in meters.
  private static let tolerance = (factor: 1.5, rest: 3.0)

  /// `meters` is the distance.
  ///
  /// `Double`. Along the ground.
  let meters: Double

  /// `line` is the way.
  ///
  /// `RouteLine`. Through all positions that count.
  let line: RouteLine

  /// `duration` is how much time there is between the first and the last position that count.
  ///
  /// `Duration`. With all stops.
  let duration: Duration

  /// `init(along:speeds:dilution:)` measures a route.
  ///
  /// Where positions are missing, the shortest way between both ends counts.
  ///
  /// - Parameters:
  ///   - places: `SampleSeries<Coordinate>`. Where the receiver was.
  ///   - speeds: `SampleSeries<Double>?`. How fast it was, in meters per second. Without it, every
  ///     step is believed.
  ///   - dilution: `SampleSeries<Double>?`. How badly the satellites were placed. Without it, every
  ///     position counts.
  init(
    along places: SampleSeries<Coordinate>, speeds: SampleSeries<Double>?,
    dilution: SampleSeries<Double>?
  ) {
    let moments = places.times.moments
    var (meters, explained) = (0.0, 0.0)
    var (first, last, anchor) = (Int?.none, 0, 0)
    var (pieces, isBroken) = ([[Coordinate]](), false)
    for index in moments.indices {
      let moment = moments[index]
      if let dilution = dilution?.reading(at: moment), dilution > Self.largestDilution { continue }
      guard first != nil else {
        (first, last, anchor) = (index, index, index)
        pieces.append([places.values[index]])
        continue
      }
      let isNext = last == index - 1 && !places.times.isGap(after: last)
      if isNext, let speed = speeds?.value(at: moment),
        let before = speeds?.value(at: moments[last])
      {
        explained += (before + speed) / 2 * (moments[last].duration(to: moment) / .seconds(1))
      } else {
        explained += Geodesic(from: places.values[last], to: places.values[index]).distance
        isBroken = true
      }
      last = index
      let step = Geodesic(from: places.values[anchor], to: places.values[index]).distance
      guard step >= Self.shortestStep else { continue }
      let isCredible = step <= explained * Self.tolerance.factor + Self.tolerance.rest
      meters += isCredible ? step : explained
      if isBroken || !isCredible { pieces.append([]) }
      pieces[pieces.count - 1].append(places.values[index])
      (anchor, explained, isBroken) = (index, 0, false)
    }
    self.meters = meters
    line = RouteLine(pieces, lasting: meters)
    duration = first.map { moments[$0].duration(to: moments[last]) } ?? .zero
  }
}
