// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayFoundation
import OverlayModel
import OverlayRendering

/// `ItemPainter` draws the small pictures in the library.
///
/// ## Purpose
///
/// The same program draws an item here and on the video, so the library shows exactly what the user
/// gets. All pictures share one renderer, which is made when the first of them is needed, and the
/// main thread never waits for it.
actor ItemPainter {
  /// `preparation` makes the renderer.
  ///
  /// `Task<FrameRenderer?, Never>?`. `nil` before the first picture. Its result is `nil` if this
  /// Mac cannot draw.
  private var preparation: Task<FrameRenderer?, Never>?

  /// `typesetter` arranges the numbers.
  ///
  /// `Typesetter`. Keeps what it has arranged, so the next picture is ready sooner.
  private let typesetter = Typesetter()

  /// `picture(of:at:size:scale:)` draws an item.
  ///
  /// - Parameters:
  ///   - overlay: `GaugeOverlay`. The item, in the middle of the space.
  ///   - moment: `VideoTime`. The value of this moment is shown.
  ///   - size: `SIMD2<Double>`. The width and height of the space, in units of the overlay.
  ///   - scale: `Double`. How many pixels a unit has.
  /// - Returns: `CGImage?`. Transparent around the item. `nil` if it could not be drawn.
  func picture(
    of overlay: GaugeOverlay, at moment: VideoTime, size: SIMD2<Double>, scale: Double
  ) async -> CGImage? {
    let pixels = (size * scale).rounded(.up)
    guard let pixels = PictureSize(width: Int(pixels.x), height: Int(pixels.y)),
      let renderer = await renderer()
    else { return nil }
    let enlarged = DisplayGroup(
      overlay.list(at: moment, with: typesetter),
      transform: DisplayTransform(scale: pixels.space.min() / size.min()))
    return try? await renderer.picture(of: DisplayList([.group(enlarged)]), size: pixels).image
  }

  /// `renderer()` returns the renderer, and makes it the first time.
  ///
  /// - Returns: `FrameRenderer?`. `nil` if this Mac cannot draw.
  private func renderer() async -> FrameRenderer? {
    let preparation =
      preparation ?? Task { try? FrameRenderer(on: try await GraphicsProcessor()) }
    self.preparation = preparation
    return await preparation.value
  }
}
