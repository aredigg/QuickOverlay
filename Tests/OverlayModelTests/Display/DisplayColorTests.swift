// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import Testing

/// `DisplayColorTests` guards the colors that the user chooses.
@Suite struct DisplayColorTests {
  /// `colorsMatchAppleConversion(space:name:)` fails if a color looks different from the same
  /// numbers in other Mac apps.
  ///
  /// - Parameters:
  ///   - space: `DisplayColor.Space`. How the numbers are meant.
  ///   - name: `String`. Apple's name for the same space.
  /// - Throws: `any Error`. If Apple's own conversion is not available.
  @Test(arguments: [
    (DisplayColor.Space.sRGB, CGColorSpace.sRGB as String),
    (.displayP3, CGColorSpace.displayP3 as String),
  ])
  func colorsMatchAppleConversion(space: DisplayColor.Space, name: String) throws {
    let apple = try #require(CGColorSpace(name: name as CFString))
    let linear = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
    for (red, green, blue) in [
      (1, 1, 1), (0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1), (0.03, 0.5, 0.9), (0.2, 0.01, 0.04),
    ] {
      let original = unsafe CGColor(colorSpace: apple, components: [red, green, blue, 1])
      let converted = original?.converted(to: linear, intent: .relativeColorimetric, options: nil)
      let expected = try #require(converted?.components)
      let color = DisplayColor(red: red, green: green, blue: blue, in: space)
      for channel in 0..<3 {
        #expect(abs(color.light[channel] - expected[channel]) < 0.0005)
      }
    }
  }

  /// `numbersStayWithinTheirLimits()` fails if a color that is calculated a little too high glares,
  /// or if a missing number becomes a color.
  @Test func numbersStayWithinTheirLimits() {
    #expect(DisplayColor(red: 1.01, green: 7, blue: 1e300) == .white)
    #expect(DisplayColor(red: -0.01, green: -7, blue: -1e300) == .black)
    #expect(DisplayColor(red: 0, green: .nan, blue: 0).light.y.isNaN)
  }
}
