// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import CoreVideo
import Foundation
import IOSurface
import Metal
import MovieContainer
import OverlayModel
import QuartzCore
import TestSupport
import Testing

@testable import MediaPipeline
@testable import OverlayRendering

/// `ScreenPainterTests` guards that the screen always shows the right thing, and no more often than
/// needed.
///
/// The films are played by macOS, and all pictures are really drawn. Only the calls of the screen
/// come from the tests.
@Suite(.timeLimit(Projector.patience)) @MainActor struct ScreenPainterTests {
  /// `theOverlayFitsThePicture(film:)` fails if anything that is drawn onto a video belongs to
  /// another picture.
  ///
  /// - Parameter film: `NumberedFilm`. The film.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: NumberedFilm.examples) func theOverlayFitsThePicture(
    film: NumberedFilm
  ) async throws {
    let films = try await WrittenFilms([film])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    screen.mailbox.show(HiddenScreen.NumberOverlay(times: viewer.times))
    _ = try await screen.untilRest()
    for speed in [1.0, -1, 2] {
      viewer.player.play(at: speed)
      var numbers: Set<Int> = []
      while viewer.player.speed != 0 {
        guard let picture = try await screen.refresh().picture else { continue }
        let number = NumberedFilm.number(in: picture)
        #expect(NumberedFilm.number(in: picture, row: 3) == number - film.hiddenCount, "\(speed)")
        #expect(numbers.insert(number).inserted, "\(speed)")
      }
      #expect(numbers.count > 4, "\(speed)")
    }
  }

  /// `aForgottenRefreshLosesNothing(speed:moments:step:)` fails if the painter loses a picture
  /// because macOS has not asked for a while, or if it shows one that is much too late.
  ///
  /// The Mac can be so busy that macOS itself drops some pictures. So it is enough if this works
  /// once. With a mistake in the app, it never does.
  ///
  /// - Parameters:
  ///   - speed: `Double`. How fast the film is played.
  ///   - moments: `[Double]`. When the screen asks, in parts of a second.
  ///   - step: `Int`. How far the numbers of two pictures in a row must be apart at most.
  /// - Throws: `any Error`. If the film cannot be played or drawn.
  @Test(
    arguments: [(1, [0, 1, 2, 6, 7, 8], 1), (0.5, [0, 1, 2, 10, 11, 12], 2)]
      as [(Double, [Double], Int)])
  func aForgottenRefreshLosesNothing(
    speed: Double, moments: [Double], step: Int
  ) async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    var (isDone, end) = (false, 0.0)
    for _ in 0..<8 where !isDone {
      try await viewer.stand(at: 0)
      _ = try await screen.untilRest()
      viewer.player.play(at: speed)
      while viewer.player.speed != 0, !isDone {
        let start = max(CMClock.hostTimeClock.time.seconds + 0.02, end + 1 / 60)
        var numbers: [Int] = []
        for moment in moments {
          end = start + moment / 120
          guard let picture = try await screen.refresh(at: end).picture else { continue }
          numbers.append(NumberedFilm.number(in: picture))
        }
        let steps = zip(numbers, numbers.dropFirst()).map { $1 - $0 }
        isDone = steps.max() == step && steps.reduce(0, +) >= 3
      }
    }
    #expect(isDone)
  }

  /// `onlyNewThingsAreDrawn()` fails if the same picture is drawn again and again while a film
  /// stands still, if something new is not drawn, or if the interface is not told when another
  /// picture of the video is seen, and only then.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func onlyNewThingsAreDrawn() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    #expect(try await screen.untilRest().map { NumberedFilm.number(in: $0) } == [0])
    #expect(try await screen.untilRest().isEmpty)
    for difference in [1, 2] {
      screen.mailbox.show(HiddenScreen.NumberOverlay(times: viewer.times, difference: difference))
      let drawn = try await screen.untilRest()
      #expect(drawn.map { NumberedFilm.number(in: $0, row: 3) } == [difference])
      #expect(try await screen.untilRest().isEmpty)
    }
    for isHidden in [true, false] {
      screen.mailbox.hideVideo(isHidden)
      let drawn = try await screen.untilRest()
      #expect(drawn.map { NumberedFilm.number(in: $0, row: 3) } == [2])
      #expect(drawn.map { abs($0.pixel(x: 0, y: 0).x - 0.35) < 0.01 } == [isHidden])
    }
    let large = try #require(PictureSize(width: 64, height: 16))
    screen.mailbox.resize(to: large)
    #expect(try await screen.untilRest().map(\.size) == [large])
    try await screen.wait { screen.changes > 0 }
    #expect(screen.changes == 1)
    viewer.player.go(to: 20)
    while !viewer.player.pictures.isMoreComing { try await Task.sleep(for: .milliseconds(1)) }
    #expect(try await screen.untilRest().count == 1)
    #expect(try viewer.player.pictures.picture(at: 0)?.number == 20)
    try await screen.wait { screen.changes > 1 }
    #expect(screen.changes == 2)
    screen.mailbox.resize(to: nil)
    #expect(try await !screen.refresh().isGoingOn)
  }

  /// `everySizeIsDrawnWhileItChanges()` fails if a picture stays soft after the size of a window
  /// was changed, or if nothing is drawn as long as it changes.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func everySizeIsDrawnWhileItChanges() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    _ = try await screen.untilRest()
    let sizes = (1...14).compactMap { PictureSize(width: 16 + $0 / 2, height: 4 + ($0 + 1) / 2) }
    var drawn: [PictureSize] = []
    for size in sizes {
      screen.mailbox.resize(to: size)
      if let picture = try await screen.refresh().picture { drawn.append(picture.size) }
    }
    drawn += try await screen.untilRest().map(\.size)
    #expect(drawn == sizes)
  }

  /// `aMissingFirstPictureIsNotWaitedForForEver()` fails if the screen shows an old recording for
  /// ever, because the first picture of the new one is damaged.
  ///
  /// It also fails if it does not wait at all, because the screen would flash then.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aMissingFirstPictureIsNotWaitedForForEver() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let video = try await FilmViewer.video(of: films.places)
    let recording = try #require(try await PlayableRecording(video, from: films.places))
    let pictures = PlayerPictures(of: recording, from: PictureReceiver())
    let screen = try await HiddenScreen(of: pictures)
    for turn in 0..<30 {
      let (isGoingOn, picture) = try await screen.refresh()
      #expect(isGoingOn && picture == nil, "\(turn)")
    }
    #expect(screen.states.isEmpty)
    let drawn = try await screen.untilRest()
    #expect(drawn.count == 1)
    #expect(drawn.first?.pixels.allSatisfy { $0.x == 0 && $0.y == 0 && $0.z == 0 } == true)
    try await screen.wait { !screen.states.isEmpty }
    #expect(screen.states == [.showing])
  }

  /// `theFirstPictureIsReportedWhenItIsSeen()` fails if the interface takes the old recording away
  /// before the new one is really on the screen, or if it waits for longer because more is drawn.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func theFirstPictureIsReportedWhenItIsSeen() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    #expect(try await viewer.wait(for: 0)?.number == 0)
    let start = CMClock.hostTimeClock.time.seconds
    for (turn, isSeen) in [false, false, false, false, true, true].enumerated() {
      let now = start + Double(turn) / 100
      if !isSeen { screen.mailbox.show(nil) }
      let drawable = try #require(screen.layer.nextDrawable())
      let isGoingOn = screen.painter.refresh(at: now + 0.045, before: now + 0.01, on: drawable)
      #expect(isGoingOn != isSeen, "\(turn)")
      try await Task.sleep(for: .milliseconds(20))
      if isSeen { try await screen.wait { !screen.states.isEmpty } }
      #expect(screen.states == (isSeen ? [.showing] : []), "\(turn)")
    }
  }

  /// `failuresAreToldUntilSomethingWorksAgain()` fails if the user never learns that a picture
  /// could not be drawn, if the message stays although everything works again, or if something new
  /// is overlooked because of a failure.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func failuresAreToldUntilSomethingWorksAgain() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    let overlays = (0..<5).map { HiddenScreen.NumberOverlay(times: viewer.times, difference: $0) }
    _ = try await screen.untilRest()
    for overlay in overlays.prefix(2) {
      screen.mailbox.show(overlay)
      try await screen.refreshInVain()
      #expect(try await screen.untilRest().isEmpty)
      try await screen.wait { screen.states.count > 1 }
      #expect(screen.states == [.showing, .failed(.interrupted)])
    }
    screen.mailbox.show(overlays[2])
    #expect(try await screen.untilRest().count == 1)
    try await screen.wait { screen.states.count > 2 }
    #expect(screen.states == [.showing, .failed(.interrupted), .showing])
    screen.mailbox.show(overlays[3])
    try await screen.refreshInVain()
    screen.mailbox.show(overlays[4])
    #expect(try await screen.untilRest().map { NumberedFilm.number(in: $0, row: 3) } == [4])
    try await screen.wait { screen.states.count > 3 && screen.states.last == .showing }
  }

  /// `aBusyProcessorDoesNotLoseTheLastPicture()` fails if an old picture stays on the screen
  /// because the graphics processor had too much to do for a moment.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aBusyProcessorDoesNotLoseTheLastPicture() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    _ = try await screen.untilRest()
    let spare = try await GraphicsProcessor().makeLayer()
    spare.drawableSize = screen.layer.drawableSize
    let gate = try #require(spare.device?.makeSharedEvent())
    screen.painter.renderer.queue.waitForEvent(gate, value: 1)
    for difference in 1...4 {
      screen.mailbox.show(HiddenScreen.NumberOverlay(times: viewer.times, difference: difference))
      let layer = difference < 4 ? screen.layer : spare
      let drawable = try #require(layer.nextDrawable())
      #expect(screen.painter.refresh(at: 0, before: 0, on: drawable))
    }
    gate.signaledValue = 1
    while screen.painter.renderer.isBusy {
      try await Task.sleep(for: .milliseconds(1))
      #expect(screen.painter.renderer.settle() == nil)
    }
    #expect(try await screen.untilRest().map { NumberedFilm.number(in: $0, row: 3) } == [4])
  }

  /// `aRestLastsUntilThereIsSomethingNew()` fails if the thread does not rest although nothing
  /// changes, or although there is no place for the video, for example because the window is too
  /// small.
  ///
  /// It would use a whole processor core then.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aRestLastsUntilThereIsSomethingNew() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    let (mailbox, painter) = (screen.mailbox, screen.painter)
    _ = try await screen.untilRest()
    for hasPlace in [true, false] {
      if !hasPlace {
        mailbox.resize(to: nil)
        painter.rest()
      }
      #expect(painter.adjust() == hasPlace)
      let start = ContinuousClock.now
      Task.detached {
        try? await Task.sleep(for: .milliseconds(50))
        mailbox.show(nil)
      }
      painter.rest()
      #expect(ContinuousClock.now - start > .milliseconds(40), "\(hasPlace)")
    }
  }

  /// `aLongRestNeedsNoMemory()` fails if a video that stands still needs as much memory as one that
  /// is played.
  ///
  /// With a video in 4K, this can be 400 MB. But if a film is played fast, there are many short
  /// rests, and the memory must be kept then.
  ///
  /// Here, a thread really rests. It is not that of the interface, because other tests need it.
  ///
  /// - Throws: `any Error`. If this Mac cannot write the film.
  @Test @concurrent func aLongRestNeedsNoMemory() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let video = try await FilmViewer.video(of: films.places)
    let recording = try #require(try await PlayableRecording(video, from: films.places))
    let pictures = PlayerPictures(of: recording, from: PictureReceiver())
    let processor = try await GraphicsProcessor()
    let (layer, mailbox) = (processor.makeLayer(), ScreenMailbox(ringing: pictures.bell))
    layer.drawableSize = CGSize(width: 16, height: 16)
    let painter = try ScreenPainter(of: pictures, for: layer, on: processor, with: mailbox)
    weak var surface: IOSurface?
    do {
      let picture = try TestFootage().picture(width: 16, height: 16) { _, _ in 0 }
      picture.withUnsafeBackingIOSurfaceIfPresent { surface = $0 }
      let video = try VideoPicture(picture, framing: .whole)
      let drawable = try #require(layer.nextDrawable())
      #expect(try painter.renderer.draw(DisplayList(), over: .video(video), on: drawable))
    }
    while painter.renderer.isBusy {
      try await Task.sleep(for: .milliseconds(1))
      #expect(painter.renderer.settle() == nil)
    }
    for time in [Duration.milliseconds(50), .milliseconds(1500)] {
      #expect(surface != nil)
      let start = ContinuousClock.now
      Task.detached {
        try? await Task.sleep(for: time)
        mailbox.show(nil)
      }
      painter.rest()
      #expect(ContinuousClock.now - start > time - .milliseconds(10))
    }
    #expect(surface == nil)
  }

  /// `waitingPicturesAreNotForgotten()` fails if the thread rests although some pictures are not
  /// due yet.
  ///
  /// The end of a film would never be seen then.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func waitingPicturesAreNotForgotten() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let screen = try await HiddenScreen(of: viewer.player.pictures)
    _ = try await screen.untilRest()
    viewer.player.play(at: 0.1)
    try await Task.sleep(for: .milliseconds(200))
    var result = try await screen.refresh()
    while result.picture != nil { result = try await screen.refresh() }
    #expect(result.isGoingOn)
  }
}
