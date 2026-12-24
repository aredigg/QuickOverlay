// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ClockTimeline` names real time.
///
/// ## Purpose
///
/// Keeps date and time of day apart from times that start with a recording. It starts with the year
/// 1970 in UTC, and does not count leap seconds.
public enum ClockTimeline {}

/// `ClockTime` is a real date and time of day.
///
/// `TimePoint`. Independent of time zones. Reaches from the year 1677 to 2262.
public typealias ClockTime = TimePoint<ClockTimeline>

extension ClockTime {
  /// `init(_:)` reads a date in the form that Apple's frameworks use.
  ///
  /// Whole seconds and the rest are converted separately, because a decimal number cannot hold both
  /// with full precision.
  ///
  /// - Parameter date: `Date`. The result is `nil` if it is not a number, or outside of the years
  ///   that can be stored.
  public init?(_ date: Date) {
    let whole = date.timeIntervalSinceReferenceDate.rounded(.down)
    let rest = date.timeIntervalSinceReferenceDate - whole
    guard let seconds = Int64(exactly: whole + Date.timeIntervalBetween1970AndReferenceDate) else {
      return nil
    }
    let (start, isTooFar) = seconds.multipliedReportingOverflow(by: Self.nanosecondsPerSecond)
    let (sum, isTooLarge) = start.addingReportingOverflow(
      Int64((rest * Double(Self.nanosecondsPerSecond)).rounded()))
    guard !isTooFar, !isTooLarge else { return nil }
    self.init(nanoseconds: sum)
  }

  /// `init(year:month:day:hour:minute:second:)` creates a time from a date in the usual calendar.
  ///
  /// The result is `nil` if there is no such day or time of day, or if the year cannot be stored.
  ///
  /// - Parameters:
  ///   - year: `Int`. With all four digits.
  ///   - month: `Int`. From 1 to 12.
  ///   - day: `Int`. From 1 to 31.
  ///   - hour: `Int`. In UTC, from 0 to 23.
  ///   - minute: `Int`. From 0 to 59.
  ///   - second: `Int`. From 0 to 60. The last one is a leap second, and counts as the start of the
  ///     next minute.
  public init?(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int) {
    guard (1...9999).contains(year), (1...12).contains(month), day >= 1,
      (0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
    else { return nil }
    let today = Self.firstDay(ofMonth: month, in: year) + day - 1
    guard today < Self.firstDay(ofMonth: month + 1, in: year) else { return nil }
    self.init(count: Int64(((today * 24 + hour) * 60 + minute) * 60 + second), timescale: 1)
  }

  /// `firstDay(ofMonth:in:)` counts the days until a month starts.
  ///
  /// The year is counted from March here. The leap day is then the last one of a year, and all
  /// months before it follow one simple rule.
  ///
  /// - Parameters:
  ///   - month: `Int`. From 1 to 13, which is January of the next year.
  ///   - year: `Int`. Positive.
  /// - Returns: `Int`. Days since 1 January 1970.
  private static func firstDay(ofMonth month: Int, in year: Int) -> Int {
    let months = (month + 9) % 12
    let years = month > 2 ? year : year - 1
    let leapDays = years / 4 - years / 100 + years / 400
    return years * 365 + leapDays + (months * 153 + 2) / 5 - 719_468
  }

  /// `date` is the same time in the form that Apple's frameworks use.
  ///
  /// `Date`. Show it with a `Date.FormatStyle` that has the time zone of the recording. The order,
  /// the names and the choice between 12 and 24 hours then follow the region of the Mac.
  public var date: Date {
    let (seconds, rest) = nanoseconds.quotientAndRemainder(dividingBy: Self.nanosecondsPerSecond)
    let start = Double(seconds) - Date.timeIntervalBetween1970AndReferenceDate
    return Date(
      timeIntervalSinceReferenceDate: start + Double(rest) / Double(Self.nanosecondsPerSecond))
  }
}
