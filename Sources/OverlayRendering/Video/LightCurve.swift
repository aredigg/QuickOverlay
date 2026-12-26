// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// `LightCurve` tells how much light a number in a video stands for.
///
/// ## Purpose
///
/// Videos give dark colors more numbers than bright ones, because the eye sees small differences
/// better there. Light can only be mixed when this is undone.
///
/// All curves have the same form, so one program can read every video. Up to a limit, the light
/// grows evenly with the number. Above it, the number is multiplied, something is added, and the
/// result is raised to a power.
///
/// The same structure is written in Metal's language in `Video.metal`. A test compares both.
struct LightCurve: BitwiseCopyable {
  /// `hd` is the curve of HD video, in the way in which macOS shows it.
  ///
  /// `LightCurve`. The standards describe what a camera does, but not what a screen makes of it.
  /// Apple's player uses this power and this straight line for dark colors, so a video looks the
  /// same here and there.
  static let hd = LightCurve(power: 1.9609375, slope: 1.0 / 16, limit: pow(1.0 / 16, 1 / 0.9609375))

  /// `sRGB` is the curve of most programs and web pages.
  ///
  /// `LightCurve`. Some screen recordings use it.
  static let sRGB = LightCurve(
    power: 2.4, factor: 1 / 1.055, addend: 0.055 / 1.055, slope: 1 / 12.92, limit: 0.04045)

  /// `even` means that the numbers are light already.
  ///
  /// `LightCurve`. Used by programs for animations.
  static let even = LightCurve(power: 1, slope: 1)

  /// `power` is the exponent.
  ///
  /// `Float`. Larger than 0.
  let power: Float

  /// `factor` is what the number is multiplied with first.
  ///
  /// `Float`. 1 for most curves.
  let factor: Float

  /// `addend` is what is added then.
  ///
  /// `Float`. 0 for most curves.
  let addend: Float

  /// `slope` is how fast the light grows up to the limit.
  ///
  /// `Float`. 0 if there is no light at all.
  let slope: Float

  /// `limit` is the largest number for which the light grows evenly.
  ///
  /// `Float`. 0 if this is only true for numbers that are darker than black.
  let limit: Float

  /// `init(power:factor:addend:slope:limit:)` describes a curve.
  ///
  /// - Parameters:
  ///   - power: `Double`. The exponent.
  ///   - factor: `Double`. What the number is multiplied with first.
  ///   - addend: `Double`. What is added then.
  ///   - slope: `Double`. How fast the light grows up to the limit.
  ///   - limit: `Double`. The largest number for which it grows evenly.
  init(
    power: Double, factor: Double = 1, addend: Double = 0, slope: Double = 0, limit: Double = 0
  ) {
    self.power = Float(power)
    self.factor = Float(factor)
    self.addend = Float(addend)
    self.slope = Float(slope)
    self.limit = Float(limit)
  }
}
