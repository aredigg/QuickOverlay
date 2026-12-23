// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing

/// `ClockTimeTests` guards that date and time are right, also on the other side of midnight.
@Suite struct ClockTimeTests {
  /// `dateAndTimeAreThoseOfThePlace(zone:text:)` fails if time is counted from the wrong day, or if
  /// the time zone is lost.
  ///
  /// - Parameters:
  ///   - zone: `String`. The time zone where the video was recorded.
  ///   - text: `String`. Date and time there when it is 23:30 in UTC on 23 December 2026.
  @Test(arguments: [("UTC", "23.12.2026, 23:30:00"), ("Europe/Oslo", "24.12.2026, 0:30:00")])
  func dateAndTimeAreThoseOfThePlace(zone: String, text: String) {
    let time = ClockTime(nanoseconds: 1_798_068_600_000_000_000)
    var style = Date.FormatStyle(
      date: .numeric, time: .standard, locale: Locale(identifier: "nb_NO"))
    style.timeZone = TimeZone(identifier: zone) ?? .gmt
    #expect(time.date.formatted(style) == text)
  }

  /// `datesComeBackUnchanged()` fails if a date moves by a nanosecond or more on its way.
  ///
  /// A simple multiplication moves dates by up to 119 nanoseconds.
  @Test func datesComeBackUnchanged() {
    var generator = SeededGenerator(seed: 3)
    let wrong = (0..<10_000).filter { _ in
      let seconds = Double.random(in: -2_000_000_000...4_000_000_000, using: &generator)
      let date = Date(timeIntervalSince1970: seconds)
      guard let back = ClockTime(date)?.date else { return true }
      return abs(back.timeIntervalSince(date)) >= 1e-9
    }
    #expect(wrong.isEmpty)
  }

  /// `impossibleDatesAreRefused(_:)` fails if a damaged file can crash the app.
  ///
  /// - Parameter date: `Date`. Not a date, or further away than 292 years.
  @Test(
    arguments: [
      .distantFuture, .distantPast, Date(timeIntervalSince1970: .nan),
      Date(timeIntervalSince1970: .infinity),
    ] as [Date])
  func impossibleDatesAreRefused(_ date: Date) {
    #expect(ClockTime(date) == nil)
  }
}
