// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import OverlayFoundation

/// `OpenFileLimitTests` checks how many files the app asks for.
@Suite struct OpenFileLimitTests {
  /// `theLimitOnlyGrows(_:highest:raised:)` fails if the app asks for more than the Mac allows,
  /// which macOS refuses as a whole, or if it would get less than it has already.
  ///
  /// - Parameters:
  ///   - current: `UInt64`. How many files may be open before.
  ///   - highest: `UInt64`. What the user of the Mac has set as the most.
  ///   - raised: `UInt64`. How many files may be open afterwards.
  @Test(
    arguments: [
      (256, .max, 10_240), (256, 4096, 4096), (10_240, 10_240, 10_240),
      (1_048_576, .max, 1_048_576),
    ] as [(UInt64, UInt64, UInt64)])
  func theLimitOnlyGrows(_ current: UInt64, highest: UInt64, raised: UInt64) {
    #expect(OpenFileLimit.raised(from: current, highest: highest) == raised)
  }
}
