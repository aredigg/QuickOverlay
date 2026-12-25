// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
public import simd

/// `DisplayColor` is a color, stored as amounts of light.
///
/// ## Purpose
///
/// The numbers in design programs do not follow the amount of light: half of 255 is only a fifth
/// of the light. Edges and half-transparent colors look right only when light is mixed with light,
/// so the numbers are converted once, here.
public struct DisplayColor: Sendable, Hashable {
  /// `Space` tells how the numbers of a color are meant.
  ///
  /// ## Purpose
  ///
  /// The strongest red of a newer screen is stronger than that of an older one. Both are called 1.
  public enum Space: Sendable {
    /// `sRGB` is what most programs and web pages use.
    case sRGB

    /// `displayP3` has stronger colors. Apple's screens and cameras use it.
    case displayP3

    /// `toSRGB` turns light in the colors of this space into light in the colors of sRGB.
    ///
    /// `simd_double3x3`. Follows from the published colors of both. White stays white.
    public var toSRGB: simd_double3x3 {
      switch self {
      case .sRGB: matrix_identity_double3x3
      case .displayP3:
        simd_double3x3(rows: [
          [1.2249401762805598, -0.2249401762805598, 0],
          [-0.0420569547096881, 1.0420569547096881, 0],
          [-0.0196375545903344, -0.0786360455506319, 1.0982736001409663],
        ])
      }
    }
  }

  /// `white` is the white of the video.
  ///
  /// `DisplayColor`. Not transparent.
  public static let white = DisplayColor(red: 1, green: 1, blue: 1)

  /// `black` is no light at all.
  ///
  /// `DisplayColor`. Not transparent.
  public static let black = DisplayColor(red: 0, green: 0, blue: 0)

  /// `light` is how much red, green and blue light the color has.
  ///
  /// `SIMD3<Double>`. In the colors of sRGB, where 1 is as much as in white. Colors that are
  /// stronger than sRGB allows have parts below 0 or above 1.
  public let light: SIMD3<Double>

  /// `opacity` is how much the color covers what is behind it.
  ///
  /// `Double`. From 0, which cannot be seen, to 1, which hides everything.
  public let opacity: Double

  /// `init(red:green:blue:opacity:in:)` creates a color from the numbers in design programs.
  ///
  /// - Parameters:
  ///   - red: `Double`. From 0 to 1. Numbers outside of that are limited to it.
  ///   - green: `Double`. From 0 to 1. Numbers outside of that are limited to it.
  ///   - blue: `Double`. From 0 to 1. Numbers outside of that are limited to it.
  ///   - opacity: `Double`. From 0 to 1. Numbers outside of that are limited to it.
  ///   - space: `Space`. How the numbers are meant.
  public init(
    red: Double, green: Double, blue: Double, opacity: Double = 1, in space: Space = .sRGB
  ) {
    light = space.toSRGB * SIMD3(Self.light(red), Self.light(green), Self.light(blue))
    self.opacity = Self.limited(opacity)
  }

  /// `init(light:opacity:)` stores a color that is already calculated.
  ///
  /// - Parameters:
  ///   - light: `SIMD3<Double>`. How much red, green and blue light it has.
  ///   - opacity: `Double`. From 0 to 1. Numbers outside of that are limited to it.
  private init(light: SIMD3<Double>, opacity: Double) {
    self.light = light
    self.opacity = Self.limited(opacity)
  }

  /// `isVisible` tells if the color can be seen.
  ///
  /// `Bool`. `false` if it is fully transparent, or if a number is missing.
  var isVisible: Bool {
    opacity > 0 && light.x.isFinite && light.y.isFinite && light.z.isFinite
  }

  /// `faded(to:)` makes the color more transparent.
  ///
  /// - Parameter share: `Double`. How much of the opacity is left, from 0 to 1.
  /// - Returns: `DisplayColor`. The same light, but less of it.
  func faded(to share: Double) -> DisplayColor {
    DisplayColor(light: light, opacity: opacity * share)
  }

  /// `light(_:)` turns the number for one color into an amount of light.
  ///
  /// - Parameter number: `Double`. From 0 to 1, as in design programs.
  /// - Returns: `Double`. From 0 to 1. Follows the curve of the sRGB standard.
  private static func light(_ number: Double) -> Double {
    let number = limited(number)
    return number <= 0.04045 ? number / 12.92 : pow((number + 0.055) / 1.055, 2.4)
  }

  /// `limited(_:)` moves a number into the allowed range.
  ///
  /// - Parameter number: `Double`. Any number.
  /// - Returns: `Double`. From 0 to 1. A missing number stays missing.
  private static func limited(_ number: Double) -> Double {
    number.isNaN ? number : min(max(number, 0), 1)
  }
}
