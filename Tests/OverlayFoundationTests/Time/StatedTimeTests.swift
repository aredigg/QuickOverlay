// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `StatedTimeTests` guards that times in files are read right, and never taken for more exact than
/// they are.
@Suite struct StatedTimeTests {
  /// `everyFormIsUnderstood(_:_:_:)` fails if the time of a recording is wrong, or lost because its
  /// maker writes it in another form.
  ///
  /// - Parameters:
  ///   - text: `String`. What a file states.
  ///   - milliseconds: `Int64`. The same time, counted from 1970.
  ///   - offset: `Int?`. How many seconds the clock was ahead of UTC. `nil` if nobody knows.
  @Test(
    arguments: [
      ("2026-07-24T14:03:12Z", 1_784_901_792_000, 0),
      ("2026-07-24T16:03:12+0200", 1_784_901_792_000, 7200),
      ("2026-07-24T16:03:12+02:00", 1_784_901_792_000, 7200),
      ("2026-07-24T16:03:12+02", 1_784_901_792_000, 7200),
      ("2026-07-24T09:33:12-04:30", 1_784_901_792_000, -16_200),
      ("2026-07-24T07:03:12-07", 1_784_901_792_000, -25_200),
      ("2026-07-25T04:03:12+14:00", 1_784_901_792_000, 50_400),
      ("2026-07-24 14:03:12", 1_784_901_792_000, nil),
      ("2026-07-24t14:03:12.5z", 1_784_901_792_500, 0),
      ("2026-07-24T14:03:12,045", 1_784_901_792_045, nil),
      ("2026-07-24T14:03:12.12300000099Z", 1_784_901_792_123, 0),
      ("2016-12-31T23:59:60Z", 1_483_228_800_000, 0),
      ("1969-12-31T23:59:59.25Z", -750, 0),
    ] as [(String, Int64, Int?)])
  func everyFormIsUnderstood(_ text: String, _ milliseconds: Int64, _ offset: Int?) {
    let stated = StatedTime(iso8601: text)
    #expect(stated?.time == ClockTime(nanoseconds: milliseconds * 1_000_000))
    #expect(stated?.offset == offset.map { Duration.seconds($0) })
  }

  /// `otherTextIsRefused(_:)` fails if something else is taken for a time, or if it crashes the
  /// app.
  ///
  /// - Parameter text: `String`. Not a complete time.
  @Test(
    arguments: [
      "", "2026", "2026-07-24", "2026-07-24T14:03", "2026-07-24T14:03Z", "2026-07-24T14:03:1Z",
      "2026-02-29T00:00:00Z", "2026-07-24T24:00:00Z", "2026-07-24T14:03:12+2",
      "2026-07-24T14:03:12+15:00", "2026-07-24T14:03:12+02:60", "2026-07-24T14:03:12+02:",
      "2026-07-24T14:03:12.Z", "2026-07-24T14:03:12Z ", " 2026-07-24T14:03:12Z",
      "26-07-24T14:03:12Z", "2026/07/24T14:03:12Z", "+026-07-24T14:03:12Z",
      "٢٠٢٦-٠٧-٢٤T١٤:٠٣:١٢Z",
    ])
  func otherTextIsRefused(_ text: String) {
    #expect(StatedTime(iso8601: text) == nil)
  }
}
