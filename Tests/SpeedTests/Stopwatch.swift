// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

/// `Stopwatch` measures how long work takes.
///
/// ## Purpose
///
/// All speed tests measure in the same way, so that their results can be compared.
enum Stopwatch {
  /// `measure(sourceLocation:_:)` does the work seven times, and takes the fastest.
  ///
  /// Other programs can only make the work slower. The fastest time is therefore the best one. The
  /// results are compared, because the compiler may leave out work with a result that nobody reads.
  ///
  /// - Parameters:
  ///   - sourceLocation: `SourceLocation`. Where a fault is shown.
  ///   - work: `nonisolated(nonsending) () async -> Result`. The work. It must give the same each
  ///     time.
  /// - Returns: `(time: Duration, result: Result)`. The time for all of the work, and what it
  ///   gives.
  static func measure<Result: Equatable>(
    sourceLocation: SourceLocation, _ work: nonisolated(nonsending) () async -> Result
  ) async -> (time: Duration, result: Result) {
    let clock = ContinuousClock()
    var start = clock.now
    let first = await work()
    var time = start.duration(to: clock.now)
    for _ in 0..<6 {
      start = clock.now
      let next = await work()
      time = min(time, start.duration(to: clock.now))
      #expect(next == first, sourceLocation: sourceLocation)
    }
    return (time, first)
  }
}
