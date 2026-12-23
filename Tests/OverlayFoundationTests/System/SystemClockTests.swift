// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Testing

/// `SystemClockTests` guards the date that is written into files.
@Suite struct SystemClockTests {
  /// `dateIsRight()` fails if time is counted from the wrong year or in the wrong unit.
  @Test func dateIsRight() throws {
    let expected = try #require(ClockTime(Date.now))
    let difference = expected.duration(to: SystemClock().now)
    #expect(abs(difference / .seconds(1)) < 1)
  }
}
