// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `StatedTime` is a date and a time of day as a file states them.
///
/// ## Purpose
///
/// Some files state the time zone, and others do not. Without it, nobody can know if local time or
/// UTC is meant. This type keeps the doubt, so that such a time is never taken for exact.
public struct StatedTime: Hashable, Sendable {
  /// `time` is the moment.
  ///
  /// `ClockTime`. If `offset` is `nil`, this is what a clock showed, read as if it was UTC.
  public let time: ClockTime

  /// `offset` tells how far local time was ahead of UTC.
  ///
  /// `Duration?`. `nil` if the file does not tell.
  public let offset: Duration?

  /// `init(_:offset:)` creates a time from numbers.
  ///
  /// - Parameters:
  ///   - time: `ClockTime`. The moment.
  ///   - offset: `Duration?`. How far local time was ahead of UTC, if that is known.
  public init(_ time: ClockTime, offset: Duration? = nil) {
    self.time = time
    self.offset = offset
  }

  /// `init(iso8601:)` reads a time such as `2026-07-24T14:03:12+02:00`.
  ///
  /// The result is `nil` if the text is anything else than a complete date with a time of day.
  ///
  /// - Parameter text: `String`. The form that most files use, defined by ISO 8601. A space can
  ///   stand for the letter T, and a comma for the point.
  public init?(iso8601 text: String) {
    var text = TimeText(text)
    guard let clock = text.clock() else { return nil }
    guard !text.isAtEnd else {
      self.init(clock)
      return
    }
    guard let offset = text.offset(), text.isAtEnd else { return nil }
    self.init(clock.advanced(by: .zero - offset), offset: offset)
  }
}
