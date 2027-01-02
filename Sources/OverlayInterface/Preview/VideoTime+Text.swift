// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation

extension VideoTime {
  /// `clockText(withHours:isExact:in:)` writes a moment as a clock shows it.
  ///
  /// The hundredths are rounded down. So the time never gets ahead of the picture.
  ///
  /// - Parameters:
  ///   - withHours: `Bool`. Whether hours are written, even if there are none. Then a time looks
  ///     like the length of a long video beside it.
  ///   - isExact: `Bool`. Whether hundredths are written.
  ///   - locale: `Locale`. Knows the decimal separator. That of the user if it is left out.
  /// - Returns: `String`. Such as "0:12.34" or "0:00:12.34".
  func clockText(
    withHours: Bool, isExact: Bool = true, in locale: Locale = .autoupdatingCurrent
  ) -> String {
    let digits = isExact ? 2 : 0
    let pattern: Duration.TimeFormatStyle.Pattern =
      withHours
      ? .hourMinuteSecond(
        padHourToLength: 1, fractionalSecondsLength: digits, roundFractionalSeconds: .down)
      : .minuteSecond(
        padMinuteToLength: 1, fractionalSecondsLength: digits, roundFractionalSeconds: .down)
    return Duration.nanoseconds(nanoseconds)
      .formatted(Duration.TimeFormatStyle(pattern: pattern, locale: locale))
  }

  /// `spokenText(in:)` writes a moment as VoiceOver can read it.
  ///
  /// - Parameter locale: `Locale`. Knows the language. That of the user if it is left out.
  /// - Returns: `String`. Such as "1 minute, 12.34 seconds".
  func spokenText(in locale: Locale = .autoupdatingCurrent) -> String {
    Duration.nanoseconds(nanoseconds).formatted(
      .units(width: .wide, fractionalPart: .show(length: 2, rounded: .down)).locale(locale))
  }
}
