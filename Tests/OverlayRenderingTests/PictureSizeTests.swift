// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayRendering
import Testing

/// `PictureSizeTests` guards how large pictures are.
@Suite struct PictureSizeTests {
  /// `sizesHaveLimits()` fails if a size that no picture can have stops the app.
  @Test func sizesHaveLimits() {
    #expect(PictureSize(width: 0, height: 100) == nil)
    #expect(PictureSize(width: 100, height: -1) == nil)
    #expect(PictureSize(width: 16_385, height: 100) == nil)
    #expect(PictureSize(width: 16_384, height: 1) != nil)
  }

  /// `videosFillTheirPlace(_:_:_:)` fails if a video is distorted or cut off in the window, or if
  /// it is smaller than it could be.
  ///
  /// - Parameters:
  ///   - video: `SIMD2<Int>`. The width and the height of the video.
  ///   - place: `SIMD2<Int>`. The width and the height of the place for it.
  ///   - expected: `SIMD2<Int>`. The width and the height that the user should see.
  /// - Throws: `any Error`. If one of the sizes is not possible.
  @Test(arguments: [
    (SIMD2(3840, 2160), SIMD2(1920, 1080), SIMD2(1920, 1080)),
    (SIMD2(3840, 2160), SIMD2(1000, 1500), SIMD2(1000, 563)),
    (SIMD2(3840, 2160), SIMD2(1500, 500), SIMD2(889, 500)),
    (SIMD2(1080, 1920), SIMD2(1000, 1000), SIMD2(563, 1000)),
    (SIMD2(320, 180), SIMD2(5120, 3000), SIMD2(5120, 2880)),
    (SIMD2(4000, 1), SIMD2(100, 100), SIMD2(100, 1)),
    (SIMD2(1, 4000), SIMD2(100, 100), SIMD2(1, 100)),
  ])
  func videosFillTheirPlace(
    _ video: SIMD2<Int>, _ place: SIMD2<Int>, _ expected: SIMD2<Int>
  ) throws {
    let size = try #require(PictureSize(width: video.x, height: video.y))
    let space = try #require(PictureSize(width: place.x, height: place.y))
    let result = size.fitted(into: space)
    #expect(SIMD2(result.width, result.height) == expected)
  }
}
