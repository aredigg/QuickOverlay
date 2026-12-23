// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import simd

/// `Orientation` is how a camera or another device is turned in space.
///
/// ## Purpose
///
/// Three separate angles jump when a camera points straight up or down. One turn around a slanted
/// axis describes the same without jumps. Cameras store it in the same way.
public struct Orientation: Interpolatable {
  /// `rotation` is the turn from the starting position to this one.
  ///
  /// `simd_quatd`. Always of length 1, so it never stretches anything.
  public let rotation: simd_quatd

  /// `init(_:)` creates an orientation from the four numbers in a file.
  ///
  /// - Parameter rotation: `simd_quatd`. Often rounded in files, so the length is corrected. The
  ///   result is `nil` if the numbers do not describe a turn.
  public init?(_ rotation: simd_quatd) {
    let length = simd_length(rotation)
    guard length > 0, length.isFinite else { return nil }
    self.rotation = simd_quatd(vector: rotation.vector / length)
  }

  /// `init(pure:)` stores a turn that already has length 1.
  ///
  /// - Parameter rotation: `simd_quatd`. The turn.
  private init(pure rotation: simd_quatd) {
    self.rotation = rotation
  }

  /// `value(towards:at:)` turns evenly, and to the side that is nearest.
  ///
  /// - Parameters:
  ///   - next: `Orientation`. The next reading.
  ///   - fraction: `Double`. How much of the time to the next reading has passed, from 0 to 1.
  /// - Returns: `Orientation`. The orientation at that moment.
  public func value(towards next: Orientation, at fraction: Double) -> Orientation {
    Orientation(pure: simd_slerp(rotation, next.rotation, fraction))
  }
}
