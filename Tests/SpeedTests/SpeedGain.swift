// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

/// `SpeedGain` is how many times faster a difficult method must be than a simple one.
///
/// ## Purpose
///
/// A difficult method needs more code and more care. It should be removed if it is no longer much
/// faster, for example because a new version of Swift has improved the simple one.
struct SpeedGain {
  /// `name` says what is compared.
  ///
  /// `String`. For the person who reads the results.
  let name: String

  /// `factor` is the smallest gain that is worth the trouble.
  ///
  /// `Double`. 2 if the difficult method must take half of the time.
  let factor: Double

  /// `check(sourceLocation:difficult:simple:)` measures both methods, and fails the test if the
  /// gain is too small, or if they give different results.
  ///
  /// - Parameters:
  ///   - sourceLocation: `SourceLocation`. Where a fault is shown.
  ///   - difficult: `() -> Result`. The method that the app uses.
  ///   - simple: `() -> Result`. The method that anybody would write first.
  func check<Result: Equatable>(
    sourceLocation: SourceLocation = #_sourceLocation, difficult: () -> Result,
    simple: () -> Result
  ) async {
    let ours = await Stopwatch.measure(sourceLocation: sourceLocation, difficult)
    let other = await Stopwatch.measure(sourceLocation: sourceLocation, simple)
    let gain = other.time / ours.time
    let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))
      .locale(Locale(identifier: "en"))
    print("\(name): \(gain.formatted(style)) times faster, goal: \(factor.formatted(style))")
    #expect(ours.result == other.result, "\(name)", sourceLocation: sourceLocation)
    #expect(gain >= factor, "\(name)", sourceLocation: sourceLocation)
  }
}
