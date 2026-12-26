// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayModel
import OverlayRendering
import TestSupport
import Testing

extension SpeedTests {
  /// `Drawing` guards that the overlay is ready in time, from the first frame to the last.
  @Suite struct Drawing {
    /// `twelveGaugesAreDrawnInTime()` fails if a video in 4K with 60 frames each second would
    /// stutter because of its overlay.
    ///
    /// Everything counts that must be done for a frame: planning it, writing the commands, and
    /// waiting for the graphics processor. This test draws one frame right after the other. During
    /// playback, the Mac saves power and needs about three times as long. The goal of the plan is
    /// 4 ms then, so this must be faster.
    ///
    /// - Throws: `any Error`. If this Mac cannot draw.
    @Test func twelveGaugesAreDrawnInTime() async throws {
      let renderer = try FrameRenderer(on: try await GraphicsProcessor())
      let size = try #require(PictureSize(width: 3840, height: 2160))
      let gauges = try TwelveGauges()
      let frames = (0..<60).map(gauges.list)
      let goal = SpeedGoal(name: "Drawing twelve gauges in 4K", limit: .microseconds(1_500))
      let count = await goal.check(pieces: frames.count) {
        try? await renderer.drawingTimes(of: frames, size: size).count
      }
      #expect(count == frames.count)
    }

    /// `videoIsDrawnInTime()` fails if a video in 4K with 60 frames each second would stutter
    /// because the app draws it together with the overlay.
    ///
    /// The video is in the form that decoders prefer, with the full range of numbers. This is what
    /// comes from the recordings of a GoPro.
    ///
    /// - Throws: `any Error`. If this Mac cannot draw.
    @Test func videoIsDrawnInTime() async throws {
      let renderer = try FrameRenderer(on: try await GraphicsProcessor())
      let size = try #require(PictureSize(width: 3840, height: 2160))
      let frames = (0..<60).map(try TwelveGauges().list)
      var footage = TestFootage()
      (footage.storage, footage.isPacked) = (.full, true)
      let video = try VideoPicture(
        footage.picture(width: size.width, height: size.height) { x, y in
          Double((7 * x + 13 * y) % 200) / 200
        }, framing: .whole)
      let goal = SpeedGoal(
        name: "Drawing a video and twelve gauges in 4K", limit: .microseconds(2_500))
      let count = await goal.check(pieces: frames.count) {
        try? await renderer.drawingTimes(of: frames, over: video, size: size).count
      }
      #expect(count == frames.count)
    }

    /// `memoryStaysTheSame()` fails if every frame leaves something behind, which would stop the
    /// export of a long video.
    ///
    /// The first frames fill the memory for letters, which is allowed. After that, 4,000 frames
    /// may take 8 MB, because other parts of the process use memory as well.
    ///
    /// - Throws: `any Error`. If this Mac cannot draw, or does not tell how much memory is used.
    @Test func memoryStaysTheSame() async throws {
      let renderer = try FrameRenderer(on: try await GraphicsProcessor())
      let size = try #require(PictureSize(width: 960, height: 540))
      let frames = (0..<100).map(try TwelveGauges().list)
      for _ in 0..<10 { _ = try await renderer.drawingTimes(of: frames, size: size) }
      let before = try MemoryUse.megabytes
      for _ in 0..<40 { _ = try await renderer.drawingTimes(of: frames, size: size) }
      let growth = try MemoryUse.megabytes - before
      print("Memory for 4,000 more frames: \(growth.rounded()) MB, goal: 8 MB")
      #expect(growth < 8)
    }
  }
}
