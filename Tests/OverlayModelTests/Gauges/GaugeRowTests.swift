// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import TestSupport
import Testing

@testable import OverlayModel

/// `GaugeRowTests` guards texts that have less room than they need.
@Suite(.usesFonts) struct GaugeRowTests {
  /// `rowsFitIntoTheirRoom(room:)` fails if a text is wider than its room, if it is upside down
  /// because there is less than nothing, or if it moves away from its place.
  ///
  /// - Parameter room: `Double`. The largest width.
  @Test(arguments: [400, 100, 3, 0, -50] as [Double]) func rowsFitIntoTheirRoom(room: Double) {
    let line = Typesetter().line("48", style: TextStyle(size: 100))
    let row = GaugeRow(line, in: .white)
    for (anchor, share) in [(GaugeRow.Anchor.start, 0), (.middle, 0.5), (.end, 1)] {
      let list = DisplayList([row.element(anchor, at: [7, 9], within: room)])
      let part = PlacedPart.parts(of: list).first
      #expect((part == nil) == (room <= 0))
      guard let part, let end = part.end else { continue }
      let width = min(room, line.width)
      #expect(abs(end.x - (7 + (1 - share) * width)) < 1e-9 && end.y == 9)
      #expect(abs(part.transform.scale * line.width - width) < 1e-9)
    }
  }
}
