// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SeededGenerator` gives the same row of random numbers every time.
///
/// ## Purpose
///
/// Tests with random data must fail in the same way each time, so that the fault can be found. It
/// uses the published method SplitMix64.
public struct SeededGenerator: RandomNumberGenerator {
  /// `state` decides the next number.
  ///
  /// `UInt64`. Starts as the seed.
  private var state: UInt64

  /// `init(seed:)` starts a new row.
  ///
  /// - Parameter seed: `UInt64`. The same seed always gives the same row.
  public init(seed: UInt64) {
    state = seed
  }

  /// `next()` moves on to the next number.
  ///
  /// - Returns: `UInt64`. Evenly spread over all values.
  public mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var mixed = state
    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
    mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
    return mixed ^ (mixed >> 31)
  }
}
