// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import Foundation
import Metal
import MovieContainer
import OverlayFoundation
import OverlayModel
import QuartzCore
import Testing

@testable import MediaPipeline
@testable import OverlayRendering

/// `HiddenScreen` is a screen that nobody sees.
///
/// ## Purpose
///
/// Calls a painter as macOS does it, and reads what was drawn. It does not need a window, so it
/// also works if the display of the Mac is asleep.
@MainActor final class HiddenScreen {
  /// `NumberOverlay` writes the number of the picture that belongs to a moment.
  ///
  /// ## Purpose
  ///
  /// Shows if an overlay is drawn for the right moment.
  struct NumberOverlay: Overlay {
    /// `times` tells when each picture appears.
    ///
    /// `PictureTimes`. In the whole recording.
    let times: PictureTimes

    /// `difference` is added to each number.
    ///
    /// `Int`. Another number makes another overlay.
    var difference = 0

    /// `list(at:with:)` writes the number.
    ///
    /// - Parameters:
    ///   - moment: `VideoTime`. When the picture appears.
    ///   - typesetter: `Typesetter`. Not needed.
    /// - Returns: `DisplayList`. The bars.
    func list(at moment: VideoTime, with typesetter: Typesetter) -> DisplayList {
      NumberedFilm.bars(for: times.index(at: moment) + difference)
    }
  }

  /// `mailbox` tells the painter what to do.
  ///
  /// `ScreenMailbox`. The tests use it as the interface does.
  let mailbox: ScreenMailbox

  /// `painter` draws.
  ///
  /// `ScreenPainter`. It thinks that it is called by macOS.
  let painter: ScreenPainter

  /// `layer` hands out the places for the pictures.
  ///
  /// `CAMetalLayer`. It is not in a window.
  let layer: CAMetalLayer

  /// `states` is what the painter has reported.
  ///
  /// `[PreviewScreen.State]`. The oldest one first.
  private(set) var states: [PreviewScreen.State] = []

  /// `changes` tells how often the painter has reported another picture of the video.
  ///
  /// `Int`. Several reports in quick succession count as one.
  private(set) var changes = 0

  /// `init(of:)` prepares a screen with a size of 16 × 4 pixels.
  ///
  /// - Parameter pictures: `PlayerPictures`. What is shown.
  /// - Throws: `any Error`. If this Mac cannot draw.
  init(of pictures: PlayerPictures) async throws {
    let processor = try await GraphicsProcessor()
    layer = processor.makeLayer()
    layer.framebufferOnly = false
    mailbox = ScreenMailbox(ringing: pictures.bell)
    painter = try ScreenPainter(of: pictures, for: layer, on: processor, with: mailbox)
    mailbox.resize(to: PictureSize(width: 16, height: 4))
    #expect(painter.adjust())
    Task { [weak self, news = mailbox.states] in
      for await state in news { self?.states.append(state) }
    }
    Task { [weak self, news = mailbox.changes] in
      for await _ in news { self?.changes += 1 }
    }
  }

  /// `wait(until:)` waits for a report of the painter.
  ///
  /// It needs a moment, because it comes from another thread. If it never comes, the time limit of
  /// the test counts.
  ///
  /// - Parameter isHere: `() -> Bool`. Returns `true` as soon as the test can go on.
  /// - Throws: `CancellationError` if it takes too long.
  func wait(until isHere: () -> Bool) async throws {
    while !isHere() { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `refresh(at:)` asks the painter for the next picture, and waits until it is drawn.
  ///
  /// On a real screen, a picture is also seen about three refreshes later.
  ///
  /// - Parameter moment: `TimeInterval?`. When the picture is seen, on the clock of the screen.
  ///   `nil` for a little later than now.
  /// - Returns: `(isGoingOn: Bool, picture: DrawnPicture?)`. Whether the painter wants to be called
  ///   again, and what it has drawn. `nil` for nothing.
  /// - Throws: `any Error`. If something could not be drawn.
  func refresh(at moment: TimeInterval? = nil) async throws -> (
    isGoingOn: Bool, picture: DrawnPicture?
  ) {
    let now = CMClock.hostTimeClock.time.seconds
    let drawable = try #require(layer.nextDrawable())
    let isGoingOn = painter.refresh(
      at: moment ?? now + 0.04, before: now + 0.014, on: drawable)
    guard painter.renderer.isBusy else {
      try await Task.sleep(for: .milliseconds(1))
      return (isGoingOn, nil)
    }
    while painter.renderer.isBusy {
      try await Task.sleep(for: .milliseconds(1))
      #expect(painter.renderer.settle() == nil)
    }
    let texture = drawable.texture
    let size = try #require(PictureSize(width: texture.width, height: texture.height))
    return (isGoingOn, DrawnPicture(of: texture, size: size, encoding: .light))
  }

  /// `refreshInVain()` asks the painter for the next picture, and lets the drawing fail.
  ///
  /// The failure is made up, because a real one would disturb all other apps.
  ///
  /// - Throws: `any Error`. If the test itself is wrong.
  func refreshInVain() async throws {
    let renderer = painter.renderer
    let gate = try #require(layer.device?.makeSharedEvent())
    renderer.queue.waitForEvent(gate, value: 1)
    let drawable = try #require(layer.nextDrawable())
    #expect(painter.refresh(at: 0, before: 0, on: drawable))
    #expect(renderer.isBusy)
    #expect(renderer.record.empty().isEmpty)
    gate.signaledValue = 1
    var finished: [(slot: Int, error: RenderingError?)] = []
    while finished.isEmpty {
      try await Task.sleep(for: .milliseconds(1))
      finished = renderer.record.empty()
    }
    for (slot, _) in finished {
      renderer.record.finish(slot, with: CocoaError(.featureUnsupported))
    }
  }

  /// `untilRest()` calls the painter until it wants to rest.
  ///
  /// - Returns: `[DrawnPicture]`. Everything that it has drawn.
  /// - Throws: `any Error`. If something could not be drawn.
  func untilRest() async throws -> [DrawnPicture] {
    var pictures: [DrawnPicture] = []
    while true {
      let (isGoingOn, picture) = try await refresh()
      if let picture { pictures.append(picture) }
      if !isGoingOn { return pictures }
    }
  }
}
