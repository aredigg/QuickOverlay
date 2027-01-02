// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TelemetryAnalysis

/// `RouteFacts` is what the user can read about the positions of a recording.
///
/// ## Purpose
///
/// Turns a summary into words, apart from the view, so that it can be tested. Everything that the
/// receiver does not tell is left out.
struct RouteFacts {
  /// `route` is the summary.
  ///
  /// `RouteSummary`. With all numbers in standard units.
  private let route: RouteSummary

  /// `zone` decides what a clock shows.
  ///
  /// `TimeZone`. That of this Mac, except in tests. The satellites do not know that of the ride.
  private let zone: TimeZone

  /// `writer` turns numbers and dates into words.
  ///
  /// `FactWriter`. In the way of the user.
  private let writer: FactWriter

  /// `init(of:locale:zone:)` prepares the facts about a route.
  ///
  /// - Parameters:
  ///   - route: `RouteSummary`. The summary.
  ///   - locale: `Locale`. Decides how numbers and dates are written.
  ///   - zone: `TimeZone`. Decides what a clock shows.
  init(of route: RouteSummary, locale: Locale = .current, zone: TimeZone = .current) {
    self.route = route
    self.zone = zone
    writer = FactWriter(locale: locale)
  }

  /// `list` is everything that is known.
  ///
  /// `[Fact]`. First whether the rest can be trusted.
  var list: [Fact] {
    let dilution = route.dilution.map {
      String(localized: .dilutionValue(value: writer.number($0, decimals: 1)))
    }
    let share = route.shareWithFix.map {
      String(localized: .positionKnown(share: writer.share($0)))
    }
    let notes = [dilution, share].compactMap(\.self)
    let distance = route.distance.flatMap {
      writer.text($0, .distance, decimals: $0 < 10_000 ? 2 : 1)
    }
    return [
      writer.fact(
        .quality, route.grade.map { String(localized: name(of: $0)) },
        note: notes.isEmpty ? nil : notes.joined(separator: " · ")),
      writer.fact(
        .start, route.start.map { writer.text($0, in: zone) },
        note: String(localized: .timeOnThisMac)),
      writer.fact(.end, route.end.map { writer.text($0, in: zone) }),
      writer.fact(.distance, distance),
      writer.fact(.highestSpeed, route.highestSpeed.flatMap(speed)),
      writer.fact(
        .averageSpeed, route.averageSpeed.flatMap(speed),
        note: String(localized: .withAllStops)),
    ].compactMap(\.self)
  }

  /// `speed(_:)` writes a speed.
  ///
  /// - Parameter value: `Double`. In meters per second.
  /// - Returns: `String?`. With one decimal.
  private func speed(_ value: Double) -> String? { writer.text(value, .speed, decimals: 1) }

  /// `name(of:)` is what the user calls a grade.
  ///
  /// - Parameter grade: `PositionGrade`. How exact the positions are.
  /// - Returns: `LocalizedStringResource`. One word.
  private func name(of grade: PositionGrade) -> LocalizedStringResource {
    switch grade {
    case .excellent: .gradeExcellent
    case .good: .gradeGood
    case .usable: .gradeUsable
    case .poor: .gradePoor
    }
  }
}
