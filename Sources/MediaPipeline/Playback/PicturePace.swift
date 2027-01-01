// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia

/// `PicturePace` tells how quickly pictures are needed.
///
/// ## Purpose
///
/// Decides if pictures that are a little late can still be seen. Now and then, macOS forgets to
/// ask for a picture. If the screen has more pictures in a second than the film, nothing needs to
/// be lost: the film is late for a moment, and then on time again.
struct PicturePace {
  /// `patience` is how late a picture may be seen.
  ///
  /// `Double`. In seconds. Nobody notices that it does not quite fit its sound. At the start of a
  /// film, two pictures of a sixtieth of a second are due when the drawing begins.
  private static let patience = 0.04

  /// `delay` is how far the clock may be after a picture that is still seen.
  ///
  /// `CMTime`. On the clock of the player.
  let delay: CMTime

  /// `step` is how far the clock goes until the screen asks again.
  ///
  /// `CMTime`. On the clock of the player. A little less, because no clock is quite exact.
  let step: CMTime

  /// `init(speed:interval:)` creates a pace.
  ///
  /// - Parameters:
  ///   - speed: `Double`. How fast the film is played. Negative if it is played backwards.
  ///   - interval: `Double`. How many seconds there are between two pictures of the screen.
  init(speed: Double, interval: Double) {
    delay = CMTime(seconds: Self.patience * abs(speed), preferredTimescale: CMTime.precision)
    step = CMTime(seconds: 0.98 * interval * abs(speed), preferredTimescale: CMTime.precision)
  }
}
