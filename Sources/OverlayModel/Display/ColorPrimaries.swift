// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import simd

/// `ColorPrimaries` tells which red, green and blue a screen, a camera or a file means.
///
/// ## Purpose
///
/// The strongest red of one screen is stronger than that of another, and both are called 1. Colors
/// from different places can only be mixed when this is known.
public struct ColorPrimaries: Sendable {
  /// `sRGB` is what most programs, web pages and HD videos use.
  ///
  /// `ColorPrimaries`. The app mixes all light in these colors.
  public static let sRGB = ColorPrimaries(toSRGB: matrix_identity_double3x3)

  /// `displayP3` has stronger colors, and is used by Apple's screens and cameras.
  ///
  /// `ColorPrimaries`. The same colors as in cinemas, but with the white of daylight.
  public static let displayP3 = ColorPrimaries(
    red: [0.68, 0.32], green: [0.265, 0.69], blue: [0.15, 0.06])

  /// `cinema` is what projectors in cinemas use.
  ///
  /// `ColorPrimaries`. Its white is a little greener than daylight.
  public static let cinema = ColorPrimaries(
    red: [0.68, 0.32], green: [0.265, 0.69], blue: [0.15, 0.06], white: [0.314, 0.351])

  /// `ultraHD` has the strongest colors.
  ///
  /// `ColorPrimaries`. From the standard ITU-R BT.2020. Hardly any screen can show all of them.
  public static let ultraHD = ColorPrimaries(
    red: [0.708, 0.292], green: [0.17, 0.797], blue: [0.131, 0.046])

  /// `daylight` is the white of almost all screens and videos.
  ///
  /// `SIMD2<Double>`. Its place in the CIE 1931 color diagram. Its other name is D65.
  private static let daylight: SIMD2<Double> = [0.3127, 0.329]

  /// `common` tells how much light the red, green and blue of sRGB send out.
  ///
  /// `simd_double3x3`. Turns red, green and blue into the light X, Y and Z of the CIE.
  private static let common = light(
    red: [0.64, 0.33], green: [0.3, 0.6], blue: [0.15, 0.06], white: daylight)

  /// `eye` tells how strongly the three kinds of cells in the eye see a light.
  ///
  /// `simd_double3x3`. The published numbers of Bradford, which Apple uses too.
  private static let eye = simd_double3x3(rows: [
    [0.8951, 0.2664, -0.1614], [-0.7502, 1.7135, 0.0367], [0.0389, -0.0685, 1.0296],
  ])

  /// `toSRGB` turns light in these colors into light in the colors of sRGB.
  ///
  /// `simd_double3x3`. White stays white. Colors that are too strong for sRGB get parts below 0 or
  /// above 1.
  public let toSRGB: simd_double3x3

  /// `init(red:green:blue:white:)` calculates everything from published numbers.
  ///
  /// - Parameters:
  ///   - red: `SIMD2<Double>`. The place of red in the CIE 1931 color diagram.
  ///   - green: `SIMD2<Double>`. The place of green.
  ///   - blue: `SIMD2<Double>`. The place of blue.
  ///   - white: `SIMD2<Double>?`. The place of white. `nil` for daylight.
  public init(
    red: SIMD2<Double>, green: SIMD2<Double>, blue: SIMD2<Double>, white: SIMD2<Double>? = nil
  ) {
    let white = white ?? Self.daylight
    let light = Self.light(red: red, green: green, blue: blue, white: white)
    let change = (Self.eye * Self.light(at: Self.daylight)) / (Self.eye * Self.light(at: white))
    let sameWhite = Self.eye.inverse * simd_double3x3(diagonal: change) * Self.eye
    toSRGB = Self.common.inverse * sameWhite * light
  }

  /// `init(toSRGB:)` stores a conversion that is already known.
  ///
  /// - Parameter toSRGB: `simd_double3x3`. Turns light in these colors into light in the colors of
  ///   sRGB.
  private init(toSRGB: simd_double3x3) {
    self.toSRGB = toSRGB
  }

  /// `light(red:green:blue:white:)` tells how much light each color sends out, so that all three
  /// together give white.
  ///
  /// - Parameters:
  ///   - red: `SIMD2<Double>`. The place of red in the CIE 1931 color diagram.
  ///   - green: `SIMD2<Double>`. The place of green.
  ///   - blue: `SIMD2<Double>`. The place of blue.
  ///   - white: `SIMD2<Double>`. The place of white.
  /// - Returns: `simd_double3x3`. Turns red, green and blue into the light X, Y and Z of the CIE.
  private static func light(
    red: SIMD2<Double>, green: SIMD2<Double>, blue: SIMD2<Double>, white: SIMD2<Double>
  ) -> simd_double3x3 {
    let colors = simd_double3x3(light(at: red), light(at: green), light(at: blue))
    return colors * simd_double3x3(diagonal: colors.inverse * light(at: white))
  }

  /// `light(at:)` turns a place in the color diagram into light.
  ///
  /// - Parameter place: `SIMD2<Double>`. The place in the CIE 1931 color diagram.
  /// - Returns: `SIMD3<Double>`. The light X, Y and Z of the CIE. Y is 1.
  private static func light(at place: SIMD2<Double>) -> SIMD3<Double> {
    [place.x / place.y, 1, (1 - place.x - place.y) / place.y]
  }
}
