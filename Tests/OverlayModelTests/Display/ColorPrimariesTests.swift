// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import Testing
import simd

/// `ColorPrimariesTests` guards that a color keeps its look when it moves to another device.
@Suite struct ColorPrimariesTests {
  /// `colorsAgreeWithApple(primaries:name:)` fails if red, green or blue of a video or a screen are
  /// taken for another red, green or blue, or if white is no longer white.
  ///
  /// - Parameters:
  ///   - primaries: `ColorPrimaries`. The colors to check.
  ///   - name: `String`. What Apple calls the same ones.
  /// - Throws: `any Error`. If macOS does not know them.
  @Test(arguments: [
    (ColorPrimaries.sRGB, CGColorSpace.sRGB as String),
    (.displayP3, CGColorSpace.displayP3 as String),
    (.cinema, CGColorSpace.dcip3 as String),
    (.ultraHD, CGColorSpace.itur_2020 as String),
  ])
  func colorsAgreeWithApple(primaries: ColorPrimaries, name: String) throws {
    let space = try #require(CGColorSpace(name: name as CFString))
    let light = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
    for color: SIMD3<Double> in [[1, 0, 0], [0, 1, 0], [0, 0, 1], [1, 1, 1], [1, 1, 0]] {
      let parts: [CGFloat] = [color.x, color.y, color.z, 1]
      let original = unsafe CGColor(colorSpace: space, components: parts)
      let converted = original?.converted(to: light, intent: .relativeColorimetric, options: nil)
      let expected = try #require(converted?.components)
      let found = primaries.toSRGB * color
      for channel in 0..<3 { #expect(abs(found[channel] - expected[channel]) < 0.0005) }
    }
  }
}
