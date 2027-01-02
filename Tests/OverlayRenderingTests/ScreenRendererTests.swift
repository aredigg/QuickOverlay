// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreVideo
import Foundation
import IOSurface
import Metal
import MovieContainer
import OverlayModel
import QuartzCore
import Synchronization
import TestSupport
import Testing

@testable import OverlayRendering

/// `ScreenRendererTests` guards the way from a display list to the screen.
///
/// The layers are not in a window. So nobody sees the pictures, but everything else is the same.
@Suite(.timeLimit(.minutes(1))) struct ScreenRendererTests {
  /// `LastPicture` is a thread that draws a picture, and ends before it is finished.
  ///
  /// ## Purpose
  ///
  /// The thread of a screen does the same when its recording is closed.
  private final class LastPicture: Thread {
    /// `isDrawn` tells if the graphics processor has got the picture.
    ///
    /// `Atomic<Bool>`. If not, the test proves nothing.
    private let isDrawn = Atomic<Bool>(false)

    /// `processor` does the work.
    ///
    /// `GraphicsProcessor`. As usual.
    private let processor: GraphicsProcessor

    /// `gate` holds up the graphics processor.
    ///
    /// `any MTLSharedEvent`. Until its value is 1.
    private let gate: any MTLSharedEvent

    /// `init(on:behind:)` prepares the thread.
    ///
    /// - Parameters:
    ///   - processor: `GraphicsProcessor`. Does the work.
    ///   - gate: `any MTLSharedEvent`. Holds it up until its value is 1.
    init(on processor: GraphicsProcessor, behind gate: any MTLSharedEvent) {
      self.processor = processor
      self.gate = gate
    }

    /// `staysUntilTheGateOpens()` starts the thread, and opens the gate after a moment.
    ///
    /// The caller has to wait meanwhile. A task could be held up for some seconds, and then Metal
    /// opens the gate by itself.
    ///
    /// - Returns: `Bool`. `false` if the thread has ended before.
    func staysUntilTheGateOpens() -> Bool {
      start()
      while !isDrawn.load(ordering: .relaxed), !isFinished {}
      Self.sleep(forTimeInterval: 0.05)
      defer { gate.signaledValue = 1 }
      return !isFinished
    }

    /// `main()` draws an empty picture.
    ///
    /// The renderer is gone afterwards.
    override func main() {
      let layer = processor.makeLayer()
      layer.drawableSize = CGSize(width: 64, height: 36)
      guard let renderer = try? ScreenRenderer(on: processor), let drawable = layer.nextDrawable()
      else { return }
      renderer.queue.waitForEvent(gate, value: 1)
      let isDrawn = try? renderer.draw(DisplayList(), over: .nothing, on: drawable)
      self.isDrawn.store(isDrawn == true, ordering: .relaxed)
    }
  }

  /// `size` is how large all pictures are.
  ///
  /// `PictureSize?`. Never `nil`.
  private let size = PictureSize(width: 192, height: 108)

  /// `list` holds something of every kind that needs a program of its own.
  ///
  /// `DisplayList`. A panel that lets the video through, and a faded group.
  private let list = DisplayList([
    .shape(
      .rectangle(center: [700, 500], size: [900, 600], cornerRadius: 80),
      DisplayColor(red: 0.1, green: 0.2, blue: 0.3, opacity: 0.6)),
    .group(
      DisplayGroup(
        DisplayList([
          .shape(.circle(center: [600, 500], radius: 200), .white),
          .shape(.circle(center: [800, 500], radius: 200), .white),
        ]), opacity: 0.5)),
  ])

  /// `layer(for:)` creates a place for pictures that can be read again.
  ///
  /// - Parameter processor: `GraphicsProcessor`. Draws into it.
  /// - Returns: `CAMetalLayer`. It has room for three pictures.
  /// - Throws: `any Error`. If the test itself is wrong.
  private func layer(for processor: GraphicsProcessor) throws -> CAMetalLayer {
    let size = try #require(size)
    let layer = processor.makeLayer()
    layer.framebufferOnly = false
    layer.drawableSize = CGSize(width: size.width, height: size.height)
    return layer
  }

  /// `video()` paints a picture of a video.
  ///
  /// - Returns: `VideoPicture`. Every pixel has a different neighbor.
  /// - Throws: `any Error`. If there is not enough memory.
  private func video() throws -> VideoPicture {
    let size = try #require(size)
    let picture = try TestFootage().picture(width: size.width, height: size.height) { x, y in
      Double((x * 7 + y * 13) % 100) / 100
    }
    return try VideoPicture(picture, framing: .whole)
  }

  /// `finish(_:)` waits until everything is drawn.
  ///
  /// - Parameter renderer: `ScreenRenderer`. Has something to do.
  /// - Throws: `any Error`. If the test takes too long.
  private func finish(_ renderer: ScreenRenderer) async throws {
    while renderer.isBusy {
      try await Task.sleep(for: .milliseconds(1))
      #expect(renderer.settle() == nil)
    }
  }

  /// `theScreenShowsTheSame()` fails if the screen shows something else than an exported picture,
  /// or if macOS takes its numbers for other colors.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func theScreenShowsTheSame() async throws {
    let processor = try await GraphicsProcessor()
    let (size, video) = (try #require(size), try video())
    let expected = try await FrameRenderer(on: processor).picture(of: list, over: video, size: size)
    let layer = try layer(for: processor)
    let renderer = try ScreenRenderer(on: processor)
    for turn in 0..<5 {
      let drawable = try #require(layer.nextDrawable())
      #expect(try renderer.draw(list, over: .video(video), on: drawable))
      try await finish(renderer)
      let found = DrawnPicture(of: drawable.texture, size: size, encoding: .light)
      #expect(found == expected, "\(turn)")
    }
    #expect(layer.colorspace?.name == CGColorSpace.extendedLinearSRGB)
    #expect(layer.isOpaque)
  }

  /// `theSquaresShowWhatIsTransparent()` fails if there are no gray squares behind the overlay, or
  /// if they shine through where the overlay hides the video.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func theSquaresShowWhatIsTransparent() async throws {
    let processor = try await GraphicsProcessor()
    let layer = processor.makeLayer()
    layer.framebufferOnly = false
    layer.drawableSize = CGSize(width: 48, height: 48)
    let renderer = try ScreenRenderer(on: processor)
    let size = try #require(PictureSize(width: 48, height: 48))
    let half = DisplayList([
      .shape(
        .rectangle(center: [180, 540], size: [360, 1080], cornerRadius: 0),
        DisplayColor(red: 0, green: 0, blue: 0, opacity: 0.5))
    ])
    let drawable = try #require(layer.nextDrawable())
    #expect(try renderer.draw(half, over: .checks, on: drawable))
    try await finish(renderer)
    let picture = DrawnPicture(of: drawable.texture, size: size, encoding: .light)
    let (bright, dark) = (picture.pixel(x: 24, y: 24), picture.pixel(x: 40, y: 24))
    #expect(bright.w == 1 && dark.w == 1 && bright.x > 1.3 * dark.x)
    #expect(picture.pixel(x: 24, y: 8) == dark && picture.pixel(x: 40, y: 8) == bright)
    #expect(picture.pixel(x: 31, y: 31) == bright && picture.pixel(x: 32, y: 31) == dark)
    #expect(abs(picture.pixel(x: 8, y: 8).x - bright.x / 2) < 0.01)
  }

  /// `aBusyProcessorLeavesOutPictures()` fails if drawing waits for the graphics processor, or if
  /// it changes a picture that is still drawn.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func aBusyProcessorLeavesOutPictures() async throws {
    let processor = try await GraphicsProcessor()
    let layers = [try layer(for: processor), try layer(for: processor)]
    let renderer = try ScreenRenderer(on: processor)
    let gate = try #require(processor.device.makeSharedEvent())
    renderer.queue.waitForEvent(gate, value: 1)
    for turn in 0..<4 {
      let drawable = try #require(layers[turn / 3].nextDrawable())
      #expect(try renderer.draw(list, over: .nothing, on: drawable) == (turn < 3), "\(turn)")
    }
    #expect(renderer.settle() == nil)
    #expect(renderer.isBusy)
    gate.signaledValue = 1
    try await finish(renderer)
    #expect(try renderer.draw(list, over: .nothing, on: try #require(layers[1].nextDrawable())))
    try await finish(renderer)
  }

  /// `finishedPicturesAreForgotten()` fails if a decoder cannot use the memory of an old picture
  /// for a new one, or if the memory is still held while nothing is drawn.
  ///
  /// As long as pictures follow each other, the graphics processor stays prepared to read the same
  /// memory again.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func finishedPicturesAreForgotten() async throws {
    let processor = try await GraphicsProcessor()
    let layer = try layer(for: processor)
    let renderer = try ScreenRenderer(on: processor)
    let size = try #require(size)
    weak var memory: CVPixelBuffer?
    weak var surface: IOSurface?
    do {
      let picture = try TestFootage().picture(width: size.width, height: size.height) { _, _ in 1 }
      picture.withUnsafeBuffer { memory = $0 }
      picture.withUnsafeBackingIOSurfaceIfPresent { surface = $0 }
      let video = try VideoPicture(picture, framing: .whole)
      let drawable = try #require(layer.nextDrawable())
      #expect(try renderer.draw(list, over: .video(video), on: drawable))
    }
    #expect(memory != nil)
    try await finish(renderer)
    #expect(memory == nil)
    #expect(surface != nil)
    renderer.rest()
    #expect(surface == nil)
  }

  /// `memoryStaysUntilTheLastPictureIsDone()` fails if the graphics processor can still read memory
  /// that is used for something else already.
  ///
  /// When a recording is closed, its last picture is often not finished.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func memoryStaysUntilTheLastPictureIsDone() async throws {
    let processor = try await GraphicsProcessor()
    let gate = try #require(processor.device.makeSharedEvent())
    let thread = LastPicture(on: processor, behind: gate)
    #expect(thread.staysUntilTheGateOpens())
    while !thread.isFinished { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `failuresAreTold()` fails if nobody learns that a picture could not be drawn, or if nothing
  /// can be drawn afterwards.
  ///
  /// The failure is made up, because a real one would disturb all other apps.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func failuresAreTold() async throws {
    let processor = try await GraphicsProcessor()
    let layer = try layer(for: processor)
    let renderer = try ScreenRenderer(on: processor)
    let gate = try #require(processor.device.makeSharedEvent())
    renderer.queue.waitForEvent(gate, value: 1)
    #expect(try renderer.draw(list, over: .nothing, on: try #require(layer.nextDrawable())))
    renderer.record.finish(FrameSlots.count - 1, with: CocoaError(.featureUnsupported))
    #expect(renderer.settle() == .interrupted)
    #expect(!renderer.isBusy)
    #expect(renderer.settle() == nil)
    gate.signaledValue = 1
  }
}
