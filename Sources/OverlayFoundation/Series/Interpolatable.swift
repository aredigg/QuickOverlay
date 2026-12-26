// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Interpolatable` is a kind of reading that also has a meaning between two readings.
///
/// ## Purpose
///
/// Most sensors record more seldom than a video shows pictures. Each kind of reading knows what the
/// sensor would have measured in between, so that everything moves smoothly. Readings that change
/// in steps, such as gears and settings, do not conform.
public protocol Interpolatable: Sendable {
  /// `value(towards:at:)` calculates what would have been measured between two readings.
  ///
  /// - Parameters:
  ///   - next: `Self`. The next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `Self`. The value at that moment.
  func value(towards next: Self, at fraction: Double) -> Self
}

extension Double: Interpolatable {
  /// `value(towards:at:)` follows a straight line.
  ///
  /// - Parameters:
  ///   - next: `Double`. The next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `Double`. The value at that moment. Not a number if one of the readings is not.
  public func value(towards next: Double, at fraction: Double) -> Double {
    self + (next - self) * fraction
  }
}

extension SIMD3: Interpolatable where Scalar == Double {
  /// `value(towards:at:)` follows a straight line in space.
  ///
  /// - Parameters:
  ///   - next: `SIMD3<Double>`. The next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `SIMD3<Double>`. The value at that moment.
  public func value(towards next: SIMD3<Double>, at fraction: Double) -> SIMD3<Double> {
    self + (next - self) * fraction
  }
}

extension TimePoint: Interpolatable {
  /// `value(towards:at:)` lets a clock run evenly.
  ///
  /// - Parameters:
  ///   - next: `Self`. What the clock shows at the next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `Self`. What the clock shows at that moment.
  public func value(towards next: Self, at fraction: Double) -> Self {
    advanced(by: duration(to: next) * fraction)
  }
}
