// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import MediaPipeline
import OverlayFoundation
import OverlayModel
import OverlayRendering
import Synchronization
import Testing

/// `PreviewScreenTests` guards that a video is seen, whatever the interface does meanwhile.
///
/// macOS only asks for pictures if there is a window that can be seen. So nothing can be tested
/// while the display is asleep or locked.
@Suite(.timeLimit(.minutes(1))) @MainActor struct PreviewScreenTests {
  /// `Witness` is an overlay that notices when it is drawn.
  ///
  /// ## Purpose
  ///
  /// Shows what the drawing thread does. The overlay itself is empty.
  private final class Witness: Overlay {
    /// `moments` tells which pictures were drawn.
    ///
    /// `Mutex<[VideoTime]>`. The drawing thread writes it.
    let moments = Mutex<[VideoTime]>([])

    /// `count` is how many pictures were drawn.
    ///
    /// `Int`. Grows from 0.
    var count: Int { moments.withLock { $0.count } }

    /// `list(at:with:)` remembers the moment.
    ///
    /// - Parameters:
    ///   - moment: `VideoTime`. When the picture appears.
    ///   - typesetter: `Typesetter`. Not needed.
    /// - Returns: `DisplayList`. Always empty.
    func list(at moment: VideoTime, with typesetter: Typesetter) -> DisplayList {
      moments.withLock { $0.append(moment) }
      return DisplayList()
    }
  }

  /// `isAwake` tells if windows can be seen now.
  ///
  /// `Bool`. `false` if the display is asleep, or if the Mac is locked.
  nonisolated private static var isAwake: Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    let isLocked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    return CGDisplayIsAsleep(CGMainDisplayID()) == 0 && !isLocked
  }

  /// `window(with:left:)` opens a window that is always in front, but hardly larger than a dot.
  ///
  /// It does not take the place of the window in which somebody works.
  ///
  /// - Parameters:
  ///   - layer: `CALayer`. Fills the window.
  ///   - left: `Double`. How far the window is from the edge of the display. If one window covers
  ///     another, macOS hardly asks for pictures.
  /// - Returns: `NSWindow`. It must be closed at the end.
  private func window(with layer: CALayer, left: Double) -> NSWindow {
    NSApplication.shared.setActivationPolicy(.accessory)
    let window = NSWindow(
      contentRect: CGRect(x: left, y: 0, width: 16, height: 9), styleMask: [.borderless],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.ignoresMouseEvents = true
    window.level = .screenSaver
    let view = NSView(frame: CGRect(x: 0, y: 0, width: 16, height: 9))
    view.wantsLayer = true
    view.layer?.addSublayer(layer)
    layer.frame = view.bounds
    window.contentView = view
    window.orderFrontRegardless()
    CATransaction.flush()
    return window
  }

  /// `picturesReachTheScreen()` fails if everything is drawn, but nobody ever sees it.
  ///
  /// macOS only tells when a picture was seen if there was another one shortly before. So this goes
  /// on until ten of them were seen.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(.enabled(if: isAwake)) func picturesReachTheScreen() async throws {
    let processor = try await GraphicsProcessor()
    let layer = processor.makeLayer()
    layer.drawableSize = CGSize(width: 32, height: 18)
    let window = window(with: layer, left: 20)
    defer { window.close() }
    let renderer = try ScreenRenderer(on: processor)
    let seen = Mutex(0)
    while seen.withLock({ $0 }) < 10 {
      #expect(renderer.settle() == nil)
      let drawable = try #require(layer.nextDrawable())
      drawable.addPresentedHandler { picture in
        if picture.presentedTime > 0 { seen.withLock { $0 += 1 } }
      }
      _ = try renderer.draw(DisplayList(), over: nil, on: drawable)
      try await Task.sleep(for: .milliseconds(10))
    }
  }

  /// `aBusyInterfaceDoesNotStopTheVideo()` fails if the video stands still while the interface is
  /// busy, for example because a menu opens.
  ///
  /// It also fails if the drawing thread does not wake up again after a rest.
  ///
  /// No other test plays a film meanwhile, because all of them need the thread of the interface.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(.enabled(if: isAwake)) func aBusyInterfaceDoesNotStopTheVideo() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]], isAlone: true)
    let viewer = try await FilmViewer(films.places)
    let player = viewer.player
    let screen = PreviewScreen(of: player.pictures, on: try await GraphicsProcessor())
    let window = window(with: screen.layer, left: 0)
    defer { window.close() }
    let witness = Witness()
    screen.show(witness)
    screen.resize(to: PictureSize(width: 32, height: 18))
    while screen.state != .showing { try await Task.sleep(for: .milliseconds(1)) }
    #expect(witness.count == 1)

    player.play(at: 1)
    while witness.count < 5 { try await Task.sleep(for: .milliseconds(1)) }
    let (before, end) = (witness.count, ContinuousClock.now + .milliseconds(500))
    while ContinuousClock.now < end {}
    #expect(witness.count - before > 20)

    player.stop()
    try await Task.sleep(for: .milliseconds(200))
    let another = Witness()
    screen.show(another)
    while another.count == 0 { try await Task.sleep(for: .milliseconds(1)) }
    let last = witness.moments.withLock { $0.last }
    #expect(another.moments.withLock { $0 } == [last])
  }

  /// `aForgottenScreenLetsGoOfEverything(isPlaying:)` fails if the thread of a recording goes on
  /// after the recording was closed.
  ///
  /// It would also hold on to the pictures.
  ///
  /// - Parameter isPlaying: `Bool`. If `true`, the thread waits for the screen, which never calls
  ///   because there is no window. If `false`, the thread rests.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: [false, true]) func aForgottenScreenLetsGoOfEverything(
    isPlaying: Bool
  ) async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    var viewer: FilmViewer? = try await FilmViewer(films.places)
    let processor = try await GraphicsProcessor()
    var screen = viewer.map { PreviewScreen(of: $0.player.pictures, on: processor) }
    if isPlaying {
      screen?.resize(to: PictureSize(width: 64, height: 36))
      viewer?.player.play(at: 1)
    }
    weak let layer = screen?.layer
    weak let pictures = viewer?.player.pictures
    #expect(layer != nil && pictures != nil)
    try await Task.sleep(for: .milliseconds(100))
    (viewer, screen) = (nil, nil)
    while layer != nil || pictures != nil { try await Task.sleep(for: .milliseconds(1)) }
  }
}
