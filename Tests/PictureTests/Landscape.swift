// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayModel

/// `Landscape` is a drawing of a road between mountains.
///
/// ## Purpose
///
/// Takes the place of a video behind the gauges. It is bright at the top and dark at the bottom,
/// so it shows if a gauge can be read in front of both. A real recording would show where somebody
/// was.
enum Landscape {
  /// `list` is the whole drawing.
  ///
  /// `DisplayList`. Fills a picture with 1920 × 1080 units.
  static let list = DisplayList([
    .shape(.rectangle(center: [960, 540], size: [1920, 1080], cornerRadius: 0), sky),
    .shape(.circle(center: [1500, 190], radius: 70), .white),
    .outline(ridge(at: 470, rising: 170, every: 610), at: .zero, distance),
    .outline(ridge(at: 620, rising: 110, every: 430), at: .zero, forest),
    .outline(ridge(at: 800, rising: 40, every: 900), at: .zero, meadow),
    .outline(road, at: .zero, asphalt),
    .shape(.line(from: [930, 1080], to: [1033, 850], thickness: 9, ends: .flat), .white),
  ])

  /// `sky` is a very bright blue.
  ///
  /// `DisplayColor`. Almost white, which is the most difficult background for a gauge.
  private static let sky = DisplayColor(red: 0.8, green: 0.9, blue: 0.98)

  /// `distance` is the color of the mountains that are far away.
  ///
  /// `DisplayColor`. Blue, because there is much air in front of them.
  private static let distance = DisplayColor(red: 0.5, green: 0.62, blue: 0.73)

  /// `forest` is the color of the hills.
  ///
  /// `DisplayColor`. A dark green.
  private static let forest = DisplayColor(red: 0.18, green: 0.33, blue: 0.27)

  /// `meadow` is the color of the ground.
  ///
  /// `DisplayColor`. A green of medium brightness.
  private static let meadow = DisplayColor(red: 0.42, green: 0.52, blue: 0.25)

  /// `asphalt` is the color of the road.
  ///
  /// `DisplayColor`. Almost black.
  private static let asphalt = DisplayColor(red: 0.13, green: 0.14, blue: 0.16)

  /// `road` leads from the front into the distance.
  ///
  /// `Outline`. Gets narrower.
  private static let road = Outline(corners: [
    [[560, 1080], [1010, 790], [1060, 790], [1300, 1080]]
  ])

  /// `ridge(at:rising:every:)` draws a chain of mountains.
  ///
  /// - Parameters:
  ///   - height: `Double`. How far its middle is from the top of the picture.
  ///   - rise: `Double`. How much higher the summits are, and how much lower the valleys.
  ///   - width: `Double`. The distance between two summits.
  /// - Returns: `Outline`. Everything from the ridge to the bottom of the picture.
  private static func ridge(at height: Double, rising rise: Double, every width: Double) -> Outline
  {
    let line = stride(from: 0.0, through: 1920, by: 10).map { x in
      let turn = 2 * Double.pi * x / width
      return SIMD2(x, height - rise * (0.7 * sin(turn) + 0.3 * sin(2.7 * turn + 1)))
    }
    return Outline(corners: [line + [[1920, 1080], [0, 1080]]])
  }
}
