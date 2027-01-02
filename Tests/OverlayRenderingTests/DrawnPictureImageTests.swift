// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import Testing

@testable import OverlayRendering

/// `DrawnPictureImageTests` guards that a drawn picture looks the same in a window.
@Suite struct DrawnPictureImageTests {
  /// `theWindowShowsWhatWasDrawn()` fails if the picture is upside down, mirrored, too dark or not
  /// as transparent as it was drawn.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func theWindowShowsWhatWasDrawn() async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 200, height: 100))
    let red = DisplayColor(red: 0.8, green: 0.2, blue: 0.4, opacity: 0.5)
    let list = DisplayList([
      .shape(.rectangle(center: [540, 270], size: [1080, 540], cornerRadius: 0), red)
    ])
    let picture = try await renderer.picture(of: list, size: size)
    let shown = try AppleLight(of: try #require(picture.image))
    for (x, y) in [(50, 25), (150, 25), (50, 75), (150, 75)] {
      let (found, drawn) = (shown.pixel(x: x, y: y), SIMD4<Float>(picture.pixel(x: x, y: y)))
      #expect((found - drawn).max() < 0.002 && (drawn - found).max() < 0.002, "\(x), \(y)")
      #expect((drawn.w > 0.4) == (x == 50 && y == 25))
    }
  }
}
