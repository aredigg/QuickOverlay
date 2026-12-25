// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import Testing
import simd

/// `GaugeLookTests` guards the colors that gauges have from the start.
@Suite struct GaugeLookTests {
  /// `standardLookCanBeRead(video:)` fails if somebody chooses colors that cannot be read in front
  /// of snow or a night sky.
  ///
  /// Uses the limits of the guidelines for accessible web pages: 4.5 for texts, and 3 for shapes.
  ///
  /// - Parameter video: `DisplayColor`. What is behind the gauge.
  @Test(arguments: [.white, .black] as [DisplayColor]) func standardLookCanBeRead(
    video: DisplayColor
  ) {
    let look = GaugeLook.standard
    func luminance(of color: DisplayColor, over back: Double) -> Double {
      dot(color.light, [0.2126, 0.7152, 0.0722]) * color.opacity + back * (1 - color.opacity)
    }
    let panel = luminance(of: look.panel, over: luminance(of: video, over: 0))
    func contrast(of color: DisplayColor) -> Double {
      (luminance(of: color, over: panel) + 0.05) / (panel + 0.05)
    }
    #expect(contrast(of: look.text) > 4.5)
    #expect(contrast(of: look.detail) > 4.5)
    #expect(contrast(of: look.accent) > 3)
  }
}
