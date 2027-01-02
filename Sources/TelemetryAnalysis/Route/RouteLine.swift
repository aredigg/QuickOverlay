// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `RouteLine` is a route that can be drawn.
///
/// ## Purpose
///
/// A receiver writes up to half a million positions in a day. A map needs only as many as can be
/// seen, and it must not draw a line where nobody knows the way.
public struct RouteLine: Hashable, Sendable {
  /// `largestCount` is about how many points there can be.
  ///
  /// `Double`. A small map cannot show more.
  private static let largestCount = 2000.0

  /// `pieces` are lines from one place to the next.
  ///
  /// `[[Coordinate]]`. A new one begins after each gap. Each has at least two points.
  public let pieces: [[Coordinate]]

  /// `init(_:lasting:)` leaves out what cannot be seen.
  ///
  /// The first and the last point of each piece always stay.
  ///
  /// - Parameters:
  ///   - pieces: `[[Coordinate]]`. All points.
  ///   - meters: `Double`. How long the route is.
  init(_ pieces: [[Coordinate]], lasting meters: Double) {
    let step = meters / Self.largestCount
    self.pieces = pieces.filter { $0.count > 1 }.map { piece in
      var kept = [piece[0]]
      for point in piece.dropFirst().dropLast()
      where Geodesic(from: kept[kept.count - 1], to: point).distance >= step {
        kept.append(point)
      }
      return kept + [piece[piece.count - 1]]
    }
  }
}
