// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

/// `AwakeDisplayTests` guards that the display stays on when it should, and only then.
@Suite struct AwakeDisplayTests {
  /// `theDisplayStaysAwakeAsLongAsNeeded()` fails if the display goes dark although somebody looks
  /// at it, or if it never goes dark again.
  @Test func theDisplayStaysAwakeAsLongAsNeeded() {
    let reason = "AwakeDisplayTests"
    do {
      let display = AwakeDisplay(for: reason)
      let isAwake = withExtendedLifetime(display) { WakefulReasons.now().contains(reason) }
      #expect(isAwake)
    }
    #expect(!WakefulReasons.now().contains(reason))
  }
}
