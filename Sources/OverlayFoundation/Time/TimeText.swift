// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `TimeText` reads a written time from left to right.
///
/// ## Purpose
///
/// Every part of such a text has a fixed number of digits, so nothing has to be searched for. Each
/// step takes what it understands, and leaves the rest for the next one.
struct TimeText {
  /// `rest` is what has not been read yet.
  ///
  /// `ArraySlice<UInt8>`. In UTF-8.
  private var rest: ArraySlice<UInt8>

  /// `init(_:)` starts at the first character.
  ///
  /// - Parameter text: `String`. The whole text.
  init(_ text: String) {
    rest = ArraySlice(text.utf8)
  }

  /// `isAtEnd` tells if everything has been read.
  ///
  /// `Bool`. `false` if there is more.
  var isAtEnd: Bool { rest.isEmpty }

  /// `clock()` reads the date and the time of day.
  ///
  /// - Returns: `ClockTime?`. What the clock showed, as if it was UTC. Digits after the ninth
  ///   decimal place are ignored. `nil` if the text is different or if there is no such time.
  mutating func clock() -> ClockTime? {
    guard let year = number(digits: 4), skip("-"), let month = number(digits: 2), skip("-"),
      let day = number(digits: 2), skip("T", "t", " "), let hour = number(digits: 2), skip(":"),
      let minute = number(digits: 2), skip(":"), let second = number(digits: 2),
      let time = ClockTime(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second)
    else { return nil }
    guard skip(".", ",") else { return time }
    let decimals = rest.prefix { Self.digits.contains($0) }
    guard !decimals.isEmpty else { return nil }
    rest = rest.dropFirst(decimals.count)
    let zeros = repeatElement(UInt8(ascii: "0"), count: 9)
    let nanoseconds = Self.value(of: (decimals + zeros).prefix(9))
    return time.advanced(by: .nanoseconds(nanoseconds))
  }

  /// `offset()` reads the time zone.
  ///
  /// - Returns: `Duration?`. How far local time is ahead of UTC. `nil` if the text is different, or
  ///   if no place on Earth has such a time.
  mutating func offset() -> Duration? {
    if skip("Z", "z") { return .zero }
    let isBehind = rest.first == UInt8(ascii: "-")
    guard skip("+", "-"), let hours = number(digits: 2), hours <= 14 else { return nil }
    guard !isAtEnd else { return .seconds(hours * (isBehind ? -3600 : 3600)) }
    _ = skip(":")
    guard let minutes = number(digits: 2), minutes < 60 else { return nil }
    return .seconds((hours * 60 + minutes) * (isBehind ? -60 : 60))
  }

  /// `number(digits:)` reads a number of fixed width.
  ///
  /// - Parameter count: `Int`. How many digits it has, with zeros at the start.
  /// - Returns: `Int?`. The number. `nil` if there is anything else than digits.
  private mutating func number(digits count: Int) -> Int? {
    let part = rest.prefix(count)
    guard part.count == count, part.allSatisfy(Self.digits.contains) else { return nil }
    rest = rest.dropFirst(count)
    return Self.value(of: part)
  }

  /// `skip(_:)` steps over one character.
  ///
  /// - Parameter allowed: `Unicode.Scalar...`. Any of these.
  /// - Returns: `Bool`. `false` if another one follows. Nothing is skipped then.
  private mutating func skip(_ allowed: Unicode.Scalar...) -> Bool {
    guard let first = rest.first, allowed.contains(Unicode.Scalar(first)) else { return false }
    rest = rest.dropFirst()
    return true
  }

  /// `digits` holds the characters of numbers.
  ///
  /// `ClosedRange<UInt8>`. From 0 to 9.
  private static let digits = UInt8(ascii: "0")...UInt8(ascii: "9")

  /// `value(of:)` turns digits into a number.
  ///
  /// - Parameter digits: `some Sequence<UInt8>`. The most significant one is first.
  /// - Returns: `Int`. The number.
  private static func value(of digits: some Sequence<UInt8>) -> Int {
    digits.reduce(0) { $0 * 10 + Int($1 - self.digits.lowerBound) }
  }
}
