// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GeodesicSearch` finds the shortest way between places that are far apart.
///
/// ## Purpose
///
/// There is no formula for this way. The search tries directions until one of them hits the goal.
/// It always finds the answer, also for places on opposite sides of the Earth, where the better
/// known method of Vincenty fails.
///
/// The method is from C. F. F. Karney, Algorithms for geodesics, Journal of Geodesy 87, 2013. The
/// code is adapted from his GeographicLib (see `Notices.md`) and is simpler, because it only has to
/// work for the Earth.
struct GeodesicSearch {
  /// `Way` is the answer.
  ///
  /// ## Purpose
  ///
  /// Holds both directions, because the search may run from the end to the start.
  struct Way {
    /// `distance` is the length of the way.
    ///
    /// `Double`. In meters.
    let distance: Double

    /// `outerCourse` is the direction at the outer place.
    ///
    /// `SineCosine`. Clockwise from north, on the way to the inner place.
    let outerCourse: SineCosine

    /// `innerCourse` is the direction at the inner place.
    ///
    /// `SineCosine`. Clockwise from north, on the way from the outer place.
    let innerCourse: SineCosine
  }

  /// `outer` is the latitude of the place with the greatest distance to the equator.
  ///
  /// `SineCosine`. The latitude on the sphere that belongs to the ellipsoid. Never north.
  private let outer: SineCosine

  /// `inner` is the latitude of the other place.
  ///
  /// `SineCosine`. The latitude on the sphere that belongs to the ellipsoid.
  private let inner: SineCosine

  /// `longitude` is how far east the inner place is.
  ///
  /// `SineCosine`. From 0 to 180 degrees.
  private let longitude: SineCosine

  /// `degrees` is how far east the inner place is.
  ///
  /// `Double`. The same as `longitude`, in degrees.
  private let degrees: Double

  /// `init(outer:inner:longitude:)` describes the two places.
  ///
  /// The caller mirrors the Earth and exchanges the places until they fit.
  ///
  /// - Parameters:
  ///   - outer: `Double`. The latitude furthest from the equator, in degrees. Never north.
  ///   - inner: `Double`. The other latitude in degrees.
  ///   - longitude: `Double`. How far east the inner place is, from 0 to 180 degrees.
  init(outer: Double, inner: Double, longitude: Double) {
    self.outer = Self.latitudeOnSphere(outer)
    self.inner = Self.latitudeOnSphere(inner)
    self.longitude = SineCosine(degrees: longitude)
    degrees = longitude
  }

  /// `shortestWay()` finds the answer.
  ///
  /// - Returns: `Way`. The shortest way. One of them if there are several, as between the poles.
  func shortestWay() -> Way {
    if longitude.sine == 0 || outer.cosine == 0 {
      wayAlongMeridian()
    } else if outer.sine == 0 && degrees <= 180 * (1 - Ellipsoid.flattening) {
      wayAlongEquator()
    } else {
      wayAcrossMeridians()
    }
  }

  /// `latitudeOnSphere(_:)` moves a latitude to the sphere that belongs to the ellipsoid.
  ///
  /// A place less than a nanometer away from the equator counts as a place on the equator. The
  /// square of its latitude could otherwise be too small for a `Double`.
  ///
  /// - Parameter degrees: `Double`. The latitude in degrees.
  /// - Returns: `SineCosine`. Normalized.
  private static func latitudeOnSphere(_ degrees: Double) -> SineCosine {
    let latitude = SineCosine(degrees: abs(degrees) < 1e-15 ? 0 : degrees)
    return SineCosine(
      sine: latitude.sine * (1 - Ellipsoid.flattening), cosine: latitude.cosine
    ).normalized
  }

  /// `wayAlongMeridian()` goes straight north, or across a pole.
  ///
  /// - Returns: `Way`. The course at a pole is the longitude that it leads to.
  private func wayAlongMeridian() -> Way {
    let start = SineCosine(sine: outer.sine, cosine: outer.cosine * longitude.cosine).normalized
    let distance = ArcIntegral.distance(Ellipsoid.thirdFlattening)
      .value(over: start.arc(to: inner).radians, from: start, to: inner)
    return Way(
      distance: distance * Ellipsoid.polarRadius, outerCourse: longitude,
      innerCourse: SineCosine(sine: 0, cosine: 1))
  }

  /// `wayAlongEquator()` goes straight east.
  ///
  /// - Returns: `Way`. The way when both places are on the equator, and not almost opposite.
  private func wayAlongEquator() -> Way {
    let east = SineCosine(sine: 1, cosine: 0)
    return Way(
      distance: Ellipsoid.equatorialRadius * degrees * .pi / 180, outerCourse: east,
      innerCourse: east)
  }

  /// `wayAcrossMeridians()` tries directions until one hits the goal.
  ///
  /// Each attempt tells if the course must be larger or smaller, so the answer is always between
  /// two known limits. The next course is found with the method of Newton. If that leads outside of
  /// the limits, the middle between them is tried. The search ends when the error is not larger than
  /// the rounding errors of the calculation.
  ///
  /// - Returns: `Way`. The way when the places have different longitudes.
  private func wayAcrossMeridians() -> Way {
    var low = SineCosine(sine: Self.tiny, cosine: 1)
    var high = SineCosine(sine: Self.tiny, cosine: -1)
    var attempt = Attempt(course: firstCourse, search: self)
    for _ in 0..<100 {
      guard abs(attempt.error) > 4e-16 else { break }
      if attempt.error > 0 { high = attempt.course } else { low = attempt.course }
      let next = attempt.improvedCourse
      let middle = SineCosine(sine: low.sine + high.sine, cosine: low.cosine + high.cosine)
      let isInside = low.isBefore(next) && next.isBefore(high)
      attempt = Attempt(course: (isInside ? next : middle).normalized, search: self)
    }
    return Way(
      distance: attempt.distance * Ellipsoid.polarRadius, outerCourse: attempt.course,
      innerCourse: attempt.innerCourse)
  }

  /// `firstCourse` is the course that would be right if the Earth were a sphere.
  ///
  /// `SineCosine`. Between north and south, on the eastern side. A little south of east if both
  /// places are on the equator, because the calculation has no answer for exactly east.
  private var firstCourse: SineCosine {
    let north = outer.cosine * inner.sine - outer.sine * inner.cosine * longitude.cosine
    return SineCosine(
      sine: inner.cosine * longitude.sine, cosine: outer.sine == 0 ? -Self.tiny : north
    ).normalized
  }

  /// `tiny` is a number that is almost zero, but can still be squared.
  ///
  /// `Double`. Gives an angle a direction without changing its value.
  private static var tiny: Double { 1.5e-154 }

  /// `Attempt` follows one course from the outer place to the latitude of the inner place.
  ///
  /// ## Purpose
  ///
  /// Tells how far beside the goal the course leads, and which course is better.
  private struct Attempt {
    /// `course` is the direction at the outer place.
    ///
    /// `SineCosine`. Normalized.
    let course: SineCosine

    /// `innerCourse` is the direction at the latitude of the inner place.
    ///
    /// `SineCosine`. Never south.
    let innerCourse: SineCosine

    /// `error` is how far beyond the goal the course leads.
    ///
    /// `Double`. A difference in longitude, in radians. Negative if it does not reach the goal.
    let error: Double

    /// `search` holds the two places.
    ///
    /// `GeodesicSearch`. The search that this attempt is a part of.
    private let search: GeodesicSearch

    /// `start` is where the way starts on its great circle.
    ///
    /// `SineCosine`. Counted from the equator, normalized.
    private let start: SineCosine

    /// `end` is where the way ends on its great circle.
    ///
    /// `SineCosine`. Counted from the equator, normalized.
    private let end: SineCosine

    /// `arc` is the length of the way on its great circle.
    ///
    /// `Double`. In radians.
    private let arc: Double

    /// `small` tells how the way crosses the ellipsoid.
    ///
    /// `Double`. 0 along the equator, and the third flattening across the poles.
    private let small: Double

    /// `init(course:search:)` follows a course.
    ///
    /// - Parameters:
    ///   - course: `SineCosine`. The direction at the outer place, normalized.
    ///   - search: `GeodesicSearch`. The search that this attempt is a part of.
    init(course: SineCosine, search: GeodesicSearch) {
      let outer = search.outer
      let inner = search.inner
      let eastAtEquator = course.sine * outer.cosine
      let northAtOuter = course.cosine * outer.cosine
      let difference =
        outer.cosine < -outer.sine
        ? (inner.cosine - outer.cosine) * (inner.cosine + outer.cosine)
        : (outer.sine - inner.sine) * (outer.sine + inner.sine)
      let northAtInner = max(0, northAtOuter * northAtOuter + difference).squareRoot()
      let northAtEquator = 1 - eastAtEquator * eastAtEquator
      let bend = northAtEquator * Ellipsoid.squaredEccentricity
      small = bend / (2 * (1 + (1 + bend).squareRoot()) + bend)
      start = SineCosine(sine: outer.sine, cosine: northAtOuter).normalized
      end = SineCosine(sine: inner.sine, cosine: northAtInner).normalized
      arc = start.arc(to: end).radians
      let longitude = SineCosine(sine: eastAtEquator * outer.sine, cosine: northAtOuter)
        .arc(to: SineCosine(sine: eastAtEquator * inner.sine, cosine: northAtInner))
      let reduction = ArcIntegral.longitude(small).value(over: arc, from: start, to: end)
      error =
        search.longitude.distance(to: longitude).radians
        - Ellipsoid.flattening * eastAtEquator * reduction
      innerCourse = SineCosine(
        sine: eastAtEquator / inner.cosine, cosine: northAtInner / inner.cosine)
      self.course = course
      self.search = search
    }

    /// `distance` is the length of the way.
    ///
    /// `Double`. Divided by the radius at the poles.
    var distance: Double {
      ArcIntegral.distance(small).value(over: arc, from: start, to: end)
    }

    /// `improvedCourse` is the course that would hit the goal if the error changed evenly.
    ///
    /// `SineCosine`. Can be far off, or not a number, if the error hardly changes with the course.
    /// How quickly it changes is calculated without the terms after the first power. This costs
    /// hardly any more attempts.
    var improvedCourse: SineCosine {
      let bend = 2 * small * (arc + start.sine * start.cosine - end.sine * end.cosine)
      let width =
        stretch(at: search.inner) * start.cosine * end.sine
        - stretch(at: search.outer) * start.sine * end.cosine
        - start.cosine * end.cosine * bend
      let slope = width * (1 - Ellipsoid.flattening) / (innerCourse.cosine * search.inner.cosine)
      return course.advanced(by: SineCosine(radians: -error / slope))
    }

    /// `stretch(at:)` compares lengths on the ellipsoid and on the sphere.
    ///
    /// - Parameter latitude: `SineCosine`. The latitude on the sphere, normalized.
    /// - Returns: `Double`. 1 at the equator, and a little more towards the poles.
    private func stretch(at latitude: SineCosine) -> Double {
      (1 + Ellipsoid.squaredEccentricity * latitude.sine * latitude.sine).squareRoot()
    }
  }
}
