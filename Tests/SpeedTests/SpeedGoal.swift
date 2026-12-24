// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

/// `SpeedGoal` is the longest time that a piece of work may take.
///
/// ## Purpose
///
/// Shows every result next to its goal, also when the goal is met.
struct SpeedGoal {
  /// `name` says what is measured.
  ///
  /// `String`. For the person who reads the results.
  let name: String

  /// `limit` is the longest time for one piece.
  ///
  /// `Duration`. For the Mac that the plan describes, with a good margin.
  let limit: Duration

  /// `check(pieces:sourceLocation:_:)` measures some work, and fails the test if it is too slow.
  ///
  /// - Parameters:
  ///   - pieces: `Int`. How many pieces the work consists of.
  ///   - sourceLocation: `SourceLocation`. Where a fault is shown.
  ///   - work: `nonisolated(nonsending) () async -> Result`. Does all pieces.
  /// - Returns: `Result`. What the work gives, so that the test can check it.
  func check<Result: Equatable>(
    pieces: Int, sourceLocation: SourceLocation = #_sourceLocation,
    _ work: nonisolated(nonsending) () async -> Result
  ) async -> Result {
    let (time, result) = await Stopwatch.measure(sourceLocation: sourceLocation, work)
    let each = time / pieces
    let style = Duration.UnitsFormatStyle(
      allowedUnits: [.milliseconds, .microseconds, .nanoseconds], width: .abbreviated,
      maximumUnitCount: 1, fractionalPart: .show(length: 1)
    ).locale(Locale(identifier: "en"))
    print("\(name): \(each.formatted(style)), goal: \(limit.formatted(style))")
    #expect(each <= limit, "\(name)", sourceLocation: sourceLocation)
    return result
  }
}
