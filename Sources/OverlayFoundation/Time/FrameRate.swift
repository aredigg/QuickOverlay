// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `FrameRate` tells how many pictures a video has in a second.
///
/// ## Purpose
///
/// A rate such as 59.94 can neither be written exactly as a decimal number, nor as a whole one. It
/// is therefore kept as a fraction, so that nothing drifts in long recordings.
public struct FrameRate: Hashable, Sendable {
  /// `pictures` is how many pictures are shown during `seconds`.
  ///
  /// `Int64`. Positive, and without a common divisor with `seconds`.
  public let pictures: Int64

  /// `seconds` is how long these pictures last.
  ///
  /// `Int64`. Positive. 1 if the rate is a whole number.
  public let seconds: Int64

  /// `init(pictures:seconds:)` creates a rate in its shortest form.
  ///
  /// The result is `nil` if one of the numbers is not positive.
  ///
  /// - Parameters:
  ///   - pictures: `Int64`. A number of pictures.
  ///   - seconds: `Int64`. How long they last.
  public init?(pictures: Int64, seconds: Int64) {
    guard pictures > 0, seconds > 0 else { return nil }
    var (divisor, rest) = (pictures, seconds)
    while rest != 0 {
      (divisor, rest) = (rest, divisor % rest)
    }
    self.pictures = pictures / divisor
    self.seconds = seconds / divisor
  }

  /// `perSecond` is the rate as a decimal number.
  ///
  /// `Double`. Such as 59.94. Only for showing it.
  public var perSecond: Double {
    Double(pictures) / Double(seconds)
  }
}
