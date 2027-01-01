// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import QuartzCore

/// `ScreenRhythm` finds out how often the screen shows another picture.
///
/// ## Purpose
///
/// macOS tells when each picture will be seen, but not how much time there is between two of them.
/// Some screens change this while they are used.
struct ScreenRhythm {
  /// `memory` is how many intervals are remembered.
  ///
  /// `Int`. So the rhythm is still known if macOS has forgotten to ask once or twice. If the screen
  /// gets slower, it is known after four pictures.
  private static let memory = 4

  /// `last` is when the newest picture is seen.
  ///
  /// `TimeInterval?`. On the clock of the screen. `nil` before the first one.
  private var last: TimeInterval?

  /// `intervals` are the seconds between the last pictures.
  ///
  /// `[TimeInterval]`. The newest one is at the end.
  private var intervals: [TimeInterval] = []

  /// `interval` is how many seconds there are between two pictures.
  ///
  /// `TimeInterval?`. The shortest of those that are remembered, because a pause says nothing about
  /// the screen. `nil` before the second picture.
  var interval: TimeInterval? { intervals.min() }

  /// `add(_:)` remembers a picture.
  ///
  /// - Parameter moment: `TimeInterval`. When it is seen, on the clock of the screen. It does not
  ///   count if it is not later than the one before.
  mutating func add(_ moment: TimeInterval) {
    if let last, moment > last { intervals = intervals.suffix(Self.memory - 1) + [moment - last] }
    last = moment
  }
}
