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
