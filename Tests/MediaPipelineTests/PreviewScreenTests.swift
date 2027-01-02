// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import MovieContainer
import Observation
import OverlayFoundation
import OverlayModel
import OverlayRendering
import QuartzCore
import Synchronization
import TestSupport
import Testing

/// `PreviewScreenTests` guards that a video is seen, whatever the interface does meanwhile.
///
/// macOS only asks for pictures if there is a window that can be seen. So nothing can be tested
/// while the display is asleep or locked.
@Suite(.timeLimit(Projector.patience)) @MainActor struct PreviewScreenTests {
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

    /// `last` is the picture that was drawn last.
    ///
    /// `VideoTime?`. `nil` before the first one.
    var last: VideoTime? { moments.withLock { $0.last } }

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

  /// `picturesReachTheScreen()` fails if everything is drawn, but nobody ever sees it.
  ///
  /// macOS only tells when a picture was seen if there was another one shortly before. So this goes
  /// on until ten of them were seen.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(.enabled(if: TestWindow.isAwake && !TestWindow.isMirrored))
  func picturesReachTheScreen() async throws {
    let processor = try await GraphicsProcessor()
    let layer = processor.makeLayer()
    layer.drawableSize = CGSize(width: 32, height: 18)
    let window = TestWindow(with: layer, left: 20)
    defer { window.close() }
    let renderer = try ScreenRenderer(on: processor)
    let seen = Mutex(0)
    while seen.withLock({ $0 }) < 10 {
      #expect(renderer.settle() == nil)
      let drawable = try #require(layer.nextDrawable())
      drawable.addPresentedHandler { picture in
        if picture.presentedTime > 0 { seen.withLock { $0 += 1 } }
      }
      _ = try renderer.draw(DisplayList(), over: .nothing, on: drawable)
      try await Task.sleep(for: .milliseconds(10))
    }
  }

  /// `aBusyInterfaceDoesNotStopTheVideo()` fails if the video stands still while the interface is
  /// busy, for example because a menu opens.
  ///
  /// It also fails if the drawing thread does not wake up again after a rest.
  ///
  /// Now and then, macOS gives no app a place to draw for 0.7 seconds. So it is enough if this
  /// works once. If the video needed the interface, it never would.
  ///
  /// No other test plays a film meanwhile, because all of them need the thread of the interface.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(.enabled(if: TestWindow.isAwake)) func aBusyInterfaceDoesNotStopTheVideo() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]], isAlone: true)
    let viewer = try await FilmViewer(films.places)
    let player = viewer.player
    let screen = PreviewScreen(of: player.pictures, on: try await GraphicsProcessor())
    let window = TestWindow(with: screen.layer, left: 0)
    defer { window.close() }
    let witness = Witness()
    screen.show(witness)
    screen.resize(to: PictureSize(width: 32, height: 18))
    while screen.state != .showing { try await Task.sleep(for: .milliseconds(1)) }
    #expect(witness.count == 1)

    var drawn = 0
    for _ in 0..<5 where drawn <= 20 {
      try await viewer.stand(at: 0)
      player.play(at: 1)
      let start = witness.count
      while witness.count < start + 5 { try await Task.sleep(for: .milliseconds(1)) }
      let (before, end) = (witness.count, ContinuousClock.now + .milliseconds(500))
      while ContinuousClock.now < end {}
      drawn = witness.count - before
    }
    #expect(drawn > 20)

    player.stop()
    try await Task.sleep(for: .milliseconds(200))
    let another = Witness()
    screen.show(another)
    while another.count == 0 { try await Task.sleep(for: .milliseconds(1)) }
    let last = witness.moments.withLock { $0.last }
    #expect(another.moments.withLock { $0 } == [last])
  }

  /// `theInterfaceLearnsWhatIsSeen()` fails if the time beside the video does not go on while the
  /// video is played, if it is wrong after a stop or a jump, or if the interface has to do
  /// something for every single picture.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(.enabled(if: TestWindow.isAwake)) func theInterfaceLearnsWhatIsSeen() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let player = try await FilmViewer(films.places).player
    let screen = PreviewScreen(of: player.pictures, on: try await GraphicsProcessor())
    let window = TestWindow(with: screen.layer, left: 60)
    defer { window.close() }
    screen.resize(to: PictureSize(width: 32, height: 18))
    var numbers: [Int] = []
    let news = Observations { (screen.number, player.speed) }
    player.play(at: 1)
    for await (number, speed) in news {
      if let number { numbers.append(number) }
      if numbers.last == player.target, speed == 0 { break }
    }
    #expect(numbers.last == 59 && numbers == numbers.sorted())
    #expect((3...14).contains(Set(numbers).count))
    for target in [58, 20] {
      player.go(to: target)
      #expect(screen.number == nil)
      for await (number, _) in news {
        #expect(number == nil || number == target)
        if number == target { break }
      }
    }
  }

  /// `twoScreensMissNothing()` fails if a picture that is seen on one screen is missing on the
  /// other, or if a screen that is opened later stays black while the video stands still.
  ///
  /// Now and then, macOS gives no app a place to draw for 0.7 seconds. So it is enough if this
  /// works once.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(.enabled(if: TestWindow.isAwake)) func twoScreensMissNothing() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let player = try await FilmViewer(films.places).player
    let processor = try await GraphicsProcessor()
    let screens = [player.pictures, player.pictures.forAnotherScreen()].map {
      PreviewScreen(of: $0, on: processor)
    }
    let windows = zip(screens, [200.0, 220]).map { TestWindow(with: $0.layer, left: $1) }
    defer { for window in windows { window.close() } }
    let witnesses = [Witness(), Witness()]
    for (screen, witness) in zip(screens, witnesses) {
      screen.show(witness)
      screen.resize(to: PictureSize(width: 32, height: 18))
      while screen.state != .showing { try await Task.sleep(for: .milliseconds(1)) }
    }
    var counts: [Int] = []
    for _ in 0..<5 where counts.min() ?? 0 < 58 {
      for witness in witnesses { witness.moments.withLock { $0 = [] } }
      player.play(at: 0.5)
      while player.speed != 0 || witnesses.contains(where: { $0.last != player.times.starts[59] }) {
        try await Task.sleep(for: .milliseconds(1))
      }
      let seen = witnesses.map { witness in witness.moments.withLock { $0 } }
      #expect(seen.allSatisfy { $0 == $0.sorted() })
      counts = seen.map { Set($0).count }
    }
    #expect(counts.allSatisfy { $0 >= 58 }, "\(counts)")
    player.go(to: 30)
    while screens.contains(where: { $0.number != 30 }) {
      try await Task.sleep(for: .milliseconds(1))
    }
    try await Task.sleep(for: .milliseconds(300))
    let late = PreviewScreen(of: player.pictures.forAnotherScreen(), on: processor)
    let window = TestWindow(with: late.layer, left: 240)
    defer { window.close() }
    let witness = Witness()
    late.show(witness)
    late.resize(to: PictureSize(width: 32, height: 18))
    while late.state != .showing { try await Task.sleep(for: .milliseconds(1)) }
    #expect(witness.moments.withLock { $0 } == [player.times.starts[30]])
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
