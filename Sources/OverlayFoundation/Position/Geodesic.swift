// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin

/// `Geodesic` is the shortest way between two places along the surface of the Earth.
///
/// ## Purpose
///
/// Distance, speed, routes and directions are all calculated from GPS positions with this type. It
/// uses the ellipsoid of WGS 84. On a sphere, distances would be wrong by up to 0.6 percent.
///
/// The distance differs by less than 20 nanometers from the official test set for this problem.
/// Steps between GPS points take about ten nanoseconds, and other ways less than two microseconds.
public struct Geodesic: Sendable {
  /// `distance` is the length of the way.
  ///
  /// `Double`. In meters. Differences in height are not included.
  public let distance: Double

  /// `east` is how far the way leads to the east at its middle, or at its start if `turn` is 0.
  ///
  /// `Double`. Only the relation to `north` has a meaning.
  private let east: Double

  /// `north` is how far the way leads to the north at its middle, or at its start if `turn` is 0.
  ///
  /// `Double`. Only the relation to `east` has a meaning.
  private let north: Double

  /// `turn` is how much the course grows from the start to the middle.
  ///
  /// `Double`. In radians. The course changes because meridians meet at the poles.
  private let turn: Double

  /// `init(from:to:)` finds the shortest way.
  ///
  /// - Parameters:
  ///   - start: `Coordinate`. Where the way starts.
  ///   - end: `Coordinate`. Where the way ends.
  public init(from start: Coordinate, to end: Coordinate) {
    let longitude = remainder(end.longitude - start.longitude, 360)
    if max(abs(longitude), abs(end.latitude - start.latitude)) < 0.15 {
      self.init(stepFrom: start.latitude, to: end.latitude, longitude: longitude)
    } else {
      self.init(searchFrom: start.latitude, to: end.latitude, longitude: longitude)
    }
  }

  /// `init(stepFrom:to:longitude:)` uses the mid-latitude formula of Gauss.
  ///
  /// The formula has every term of the second order. The next ones are smaller than ten nanometers
  /// for steps within 0.15 degrees.
  ///
  /// - Parameters:
  ///   - start: `Double`. The latitude of the start in degrees.
  ///   - end: `Double`. The latitude of the end in degrees.
  ///   - longitude: `Double`. How far east the end is, in degrees.
  private init(stepFrom start: Double, to end: Double, longitude: Double) {
    let middle = SineCosine(degrees: (start + end) / 2)
    let latitudeStep = (end - start) * .pi / 180
    let longitudeStep = longitude * .pi / 180
    let sine = middle.sine * middle.sine
    let cosine = middle.cosine * middle.cosine
    let shape = Ellipsoid.squaredEccentricity
    let bend = 1 + shape * cosine
    let latitudeSquare = latitudeStep * latitudeStep / (24 * bend * bend)
    let longitudeSquare = longitudeStep * longitudeStep / 24
    let radius = Ellipsoid.polarCurvature / bend.squareRoot()
    let eastFactor = 1 - longitudeSquare * sine + latitudeSquare * (bend - 9 * shape * sine)
    let northFactor =
      1 - longitudeSquare * (3 * sine + 2 * bend * cosine)
      + latitudeSquare * 3 * shape * ((cosine - sine) * bend + 5 * shape * sine * cosine)
    let turnFactor =
      1 + longitudeSquare * 2 * bend * cosine + latitudeSquare * bend * (5 * bend - 2)
    east = radius * middle.cosine * longitudeStep * eastFactor
    north = radius / bend * latitudeStep * northFactor
    turn = longitudeStep / 2 * middle.sine * turnFactor
    distance = (east * east + north * north).squareRoot()
  }

  /// `init(searchFrom:to:longitude:)` searches for the way.
  ///
  /// The search needs the place furthest from the equator first, south of it, and the other one to
  /// the east. The Earth is mirrored for this, and the course is mirrored back.
  ///
  /// - Parameters:
  ///   - start: `Double`. The latitude of the start in degrees.
  ///   - end: `Double`. The latitude of the end in degrees.
  ///   - longitude: `Double`. How far east the end is, in degrees.
  private init(searchFrom start: Double, to end: Double, longitude: Double) {
    let isBackward = abs(start) < abs(end)
    let mirror = (isBackward ? end : start) < 0 ? 1.0 : -1.0
    let way = GeodesicSearch(
      outer: (isBackward ? end : start) * mirror, inner: (isBackward ? start : end) * mirror,
      longitude: abs(longitude)
    ).shortestWay()
    let course = isBackward ? way.innerCourse : way.outerCourse
    distance = way.distance
    east = longitude < 0 ? -course.sine : course.sine
    north = course.cosine * (isBackward ? -mirror : mirror)
    turn = 0
  }

  /// `course` is the direction at the start.
  ///
  /// `Double?`. In radians clockwise from north, from 0 up to, but not including, a full turn. `nil`
  /// if both places are the same.
  public var course: Double? {
    guard distance > 0 else { return nil }
    let full = 2 * Double.pi
    let angle = atan2(east, north) - turn
    let positive = angle < 0 ? angle + full : angle
    return positive < full ? positive : 0
  }
}
