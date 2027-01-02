// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import MediaPipeline
import MovieContainer
import OverlayFoundation
import Synchronization
import Telemetry
import TestSupport
import Testing

/// `PreviewPlayerTests` guards that the player does what the controls ask for.
///
/// Apple's player is not reliable when it is stopped and sent to another picture in quick
/// succession. Several films are played at the same time, because this makes it worse.
@Suite(.timeLimit(Projector.patience)) @MainActor struct PreviewPlayerTests {
  /// `film` has 60 pictures in a second, for one second.
  ///
  /// `NumberedFilm`. The number that is seen in a picture is its place in the list.
  nonisolated private static let film = NumberedFilm.examples[0]

  /// `longFilm` has 60 pictures in a second, for four seconds.
  ///
  /// `NumberedFilm`. If the Mac is very busy, a test can stand still for half a second. A film that
  /// is played from its middle has not ended by then.
  nonisolated private static let longFilm = NumberedFilm(
    "four seconds", starts: (0..<240).map { $0 * 1500 }, shown: 0..<360_000)

  /// `fastFilm` has 1000 pictures in a second.
  ///
  /// `NumberedFilm`. It is over after a moment, but a jump must find each of its pictures.
  nonisolated private static let fastFilm = NumberedFilm(
    "1000 pictures in a second", starts: (0..<60).map { $0 * 90 }, shown: 0..<5400)

  /// `singlePicture` has only one picture.
  ///
  /// `NumberedFilm`. A camera that takes one picture in a while can record this.
  nonisolated private static let singlePicture = NumberedFilm(
    "a single picture", starts: [0], shown: 0..<9000)

  /// `jumpsArriveAtTheRightPicture(film:)` fails if a jump ends at a neighbor of the picture.
  ///
  /// - Parameter film: `NumberedFilm`. The film.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: NumberedFilm.examples + [fastFilm, singlePicture])
  func jumpsArriveAtTheRightPicture(
    film: NumberedFilm
  ) async throws {
    let films = try await WrittenFilms([film])
    let viewer = try await FilmViewer(films.places)
    let last = viewer.times.starts.count - 1
    var generator = SeededGenerator(seed: 2)
    let far = (0..<10).map { _ in Int.random(in: 0...last, using: &generator) }
    let near = [5, 6, 7, 8, 7, 6, 5]
    for number in far + near + [-1, last + 1] {
      viewer.player.go(to: number)
      let nearest = min(max(number, 0), last)
      let look = try await viewer.wait(for: nearest)
      #expect(look?.number == nearest && look?.drawn == nearest + film.hiddenCount, "\(number)")
    }
  }

  /// `aJumpRightAfterOpeningArrives()` fails if the first picture is seen instead of the one that
  /// was asked for.
  ///
  /// macOS makes this mistake about every second time, if its decoder is still busy with the first
  /// picture.
  @Test func aJumpRightAfterOpeningArrives() async throws {
    let films = try await WrittenFilms([Self.film])
    for number in stride(from: 4, to: 60, by: 5) {
      let viewer = try await FilmViewer(films.places)
      viewer.player.go(to: number)
      let look = try await viewer.wait(for: number)
      #expect(look?.number == number && look?.drawn == number)
    }
  }

  /// `aStepBackAtTheEndArrives()` fails if the last picture stays when the user steps back.
  ///
  /// macOS itself always makes this mistake, if the player was sent to one of the last pictures and
  /// then played until the end.
  @Test func aStepBackAtTheEndArrives() async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for (start, number) in [(58, 57), (59, 58), (59, 57)] {
      try await viewer.stand(at: start)
      viewer.player.play(at: 1)
      try await viewer.waitForTheEnd()
      viewer.player.go(to: number)
      #expect(try await viewer.wait(for: number)?.drawn == number)
    }
  }

  /// `aStepBackToTheStartArrives(player:)` fails if the second picture stays when the user steps
  /// back to the first one.
  ///
  /// macOS itself makes this mistake every fourth time, if the clock of the player is already
  /// within the first picture. Each picture is seen for 67 ms here, and the clock is 8 ms late.
  ///
  /// - Parameter player: `Int`. The number of the player.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: 0..<4) func aStepBackToTheStartArrives(player: Int) async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for round in 0..<6 {
      try await viewer.stand(at: 3)
      viewer.player.play(at: -0.25)
      #expect(try await viewer.watch { $0.number < 2 }.last.map { $0.number < 2 } == true)
      try await Task.sleep(for: .milliseconds(80 + 10 * round))
      viewer.player.stop()
      viewer.player.go(to: 0)
      #expect(try await viewer.wait(for: 0)?.drawn == 0, "\(round)")
    }
  }

  /// `theFilmGoesOnAfterAJump(player:)` fails if the picture stands still although the film is
  /// played.
  ///
  /// macOS itself makes this mistake now and then, if the film was played backwards before the
  /// jump.
  ///
  /// - Parameter player: `Int`. The number of the player.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: 0..<6) func theFilmGoesOnAfterAJump(player: Int) async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    for round in 0..<8 {
      viewer.player.go(to: 200)
      viewer.player.play(at: -2)
      _ = try await viewer.watch(for: 0.1)
      viewer.player.stop()
      viewer.player.go(to: 4 * round)
      viewer.player.play(at: 1)
      let looks = try await viewer.watch { (4 * round + 4..<150).contains($0.number) }
      #expect((4 * round + 4..<150).contains(looks.last?.number ?? 0), "\(round)")
    }
  }

  /// `aJumpWhilePlayingGoesOn(speed:)` fails if the film stops where the user jumps to, or if
  /// something else is seen on the way.
  ///
  /// In every second round, nobody looks until the film has gone on after the jump.
  ///
  /// - Parameter speed: `Double`. How fast the film is played.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [1.0, -1, 2, -2]) func aJumpWhilePlayingGoesOn(speed: Double) async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    let isForwards = speed > 0
    for round in 0..<4 {
      let start = isForwards ? 5 : 234
      try await viewer.stand(at: start)
      viewer.player.play(at: speed)
      let before = try await viewer.watch { isForwards ? $0.number >= 8 : $0.number <= 231 }
      viewer.player.go(to: isForwards ? 135 : 104)
      #expect(viewer.player.speed == speed)
      if round % 2 == 1 { try await Task.sleep(for: .milliseconds(60)) }
      let after = try await viewer.watch { isForwards ? $0.number >= 141 : $0.number <= 98 }
      let numbers = after.map(\.number).drop { $0 == before.last?.number }
      #expect(numbers.first.map { isForwards ? $0 >= 135 : $0 <= 104 } == true)
      #expect(numbers.elementsEqual(isForwards ? numbers.sorted() : numbers.sorted(by: >)))
      #expect(numbers.last.map { isForwards ? $0 >= 141 : $0 <= 98 } == true)
    }
  }

  /// `aStopKeepsThePicture(player:)` fails if another picture is seen when the film is stopped, or
  /// if the next step does not start from this picture.
  ///
  /// Without our help, a neighbor flashes up in one of ten times.
  ///
  /// - Parameter player: `Int`. The number of the player.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: 0..<4) func aStopKeepsThePicture(player: Int) async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    for speed in [1.0, -1, 2, -2, 0.5, -0.5, 1, -1, 2, -2] {
      try await viewer.stand(at: 120)
      viewer.player.play(at: speed)
      let seen = try #require(try await viewer.watch(for: 0.15).last).number
      viewer.player.stop()
      #expect(viewer.player.speed == 0)
      let looks = try await viewer.watch(for: 0.06)
      #expect(looks.allSatisfy { $0.number == seen && $0.drawn == seen }, "\(speed)")
      #expect(viewer.player.target == seen)
      viewer.player.go(to: seen + 1)
      #expect(try await viewer.wait(for: seen + 1)?.drawn == seen + 1, "\(speed)")
    }
  }

  /// `everyStepCounts()` fails if the film does not stop at the next picture when the user steps
  /// while it is played, or if some steps are lost when a key is held down.
  @Test func everyStepCounts() async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    for step in [1, -1] {
      try await viewer.stand(at: 120)
      viewer.player.play(at: 1)
      let seen = try #require(try await viewer.watch(for: 0.1).last).number
      viewer.player.step(by: step)
      #expect(viewer.player.speed == 0)
      #expect(try await viewer.wait(for: seen + step)?.drawn == seen + step)
      let looks = try await viewer.watch(for: 0.05)
      #expect(looks.allSatisfy { $0.number == seen + step })
      for _ in 0..<5 {
        viewer.player.step(by: step)
        try await Task.sleep(for: .milliseconds(3))
      }
      #expect(try await viewer.wait(for: seen + 6 * step)?.drawn == seen + 6 * step)
    }
    for (end, step) in [(0, -1), (239, 1)] {
      try await viewer.stand(at: end)
      viewer.player.step(by: step)
      #expect(viewer.player.target == end)
    }
  }

  /// `aFilmStartsAgainWhenItIsOver()` fails if nothing happens when the user wants to see a film
  /// once more, or if it starts again without being asked.
  ///
  /// If it is still played, it must only get faster, also at its last picture.
  @Test func aFilmStartsAgainWhenItIsOver() async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for _ in 0..<3 {
      viewer.player.play(at: 1)
      let early = try #require(try await viewer.watch { (1..<50).contains($0.number) }.last?.number)
      #expect((1..<50).contains(early))
      viewer.player.go(to: 59)
      viewer.player.play(at: 2)
      #expect(viewer.player.target == 59 && viewer.player.speed == 2)
      let looks = try await viewer.watch { _ in viewer.player.speed == 0 }
      #expect(Set(looks.map(\.number)).isSubset(of: [early, 59]))
      try await viewer.waitForTheEnd()
      #expect(viewer.player.target == 59)
      #expect(try await viewer.watch(for: 0.1).last?.drawn == 59)
    }
    try await viewer.stand(at: 0)
    viewer.player.play(at: -1)
    try await viewer.waitForTheEnd()
    #expect(try await viewer.watch(for: 0.1).last?.drawn == 0)
  }

  /// `theFilmTurnsAroundWhereItIs(player:)` fails if other pictures flash up when the user changes
  /// the direction.
  ///
  /// - Parameter player: `Int`. The number of the player.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: 0..<4) func theFilmTurnsAroundWhereItIs(player: Int) async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    for speed in [1.0, -1, 2, -2] {
      try await viewer.stand(at: 120)
      viewer.player.play(at: speed)
      let seen = try #require(try await viewer.watch(for: 0.12).last).number
      viewer.player.play(at: -speed)
      let looks = try await viewer.watch {
        speed > 0 ? $0.number < seen - 4 : $0.number > seen + 4
      }
      let numbers = looks.map(\.number)
      #expect(numbers.first == seen, "\(speed)")
      #expect(numbers == (speed > 0 ? numbers.sorted(by: >) : numbers.sorted()), "\(speed)")
      #expect(numbers.last.map { abs($0 - seen) > 4 } == true, "\(speed)")
    }
  }

  /// `theDisplayStaysAwakeWhileAFilmIsPlayed()` fails if the display goes dark in the middle of a
  /// film, or if it stays on although the film stands still.
  ///
  /// No other test plays a film meanwhile, because macOS only knows what the whole process wants.
  @Test func theDisplayStaysAwakeWhileAFilmIsPlayed() async throws {
    let films = try await WrittenFilms([Self.film], isAlone: true)
    let viewer = try await FilmViewer(films.places)
    #expect(WakefulReasons.now().isEmpty)
    for speed in [1.0, 4] {
      viewer.player.play(at: speed)
      #expect(WakefulReasons.now().count == 1)
      if speed == 1 { viewer.player.stop() } else { try await viewer.waitForTheEnd() }
      while !WakefulReasons.now().isEmpty { try await Task.sleep(for: .milliseconds(1)) }
      #expect(viewer.player.speed == 0)
    }
  }

  /// `picturesAreChosenAhead()` fails if it does not matter when a picture will be on the screen.
  ///
  /// This is some time after it was asked for, so the pictures would come later than the sound. In
  /// a tenth of a second, six pictures are seen. If the Mac is very busy, they can be decoded too
  /// late, but not every time.
  @Test func picturesAreChosenAhead() async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    var most = 0
    for _ in 0..<5 {
      try await viewer.stand(at: 5)
      viewer.player.play(at: 1)
      let near = try await viewer.watch { $0.number > 9 }.last
      let far = try await viewer.look(ahead: 0.108)
      most = max(most, try #require(far).number - (try #require(near).number))
    }
    #expect(most > 4)
  }

  /// `aSlowerFilmDoesNotGoBack(speed:)` fails if the picture before comes back for a moment when
  /// the film gets slower.
  ///
  /// The picture on the screen is always chosen a little ahead. In a slower film, this is less far
  /// ahead, so one that was already replaced would be chosen again.
  ///
  /// - Parameter speed: `Double`. How fast the film is played before.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [4.0, -4]) func aSlowerFilmDoesNotGoBack(speed: Double) async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for _ in 0..<4 {
      try await viewer.stand(at: speed > 0 ? 5 : 54)
      viewer.player.play(at: speed)
      var looks = try await viewer.watch { speed > 0 ? $0.number > 20 : $0.number < 39 }
      viewer.player.play(at: speed / 8)
      looks += try await viewer.watch(for: 0.1)
      let numbers = looks.map(\.number)
      #expect(numbers == (speed > 0 ? numbers.sorted() : numbers.sorted(by: >)))
    }
  }

  /// `theFilmEndsWithItsLastPicture(film:)` fails if the last picture is left out, or if another
  /// one flashes up.
  ///
  /// If the film is played backwards, it ends with its first picture. macOS itself sometimes leaves
  /// out the last picture.
  ///
  /// - Parameter film: `NumberedFilm`. The film.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: NumberedFilm.examples + [singlePicture]) func theFilmEndsWithItsLastPicture(
    film: NumberedFilm
  ) async throws {
    let films = try await WrittenFilms([film])
    let viewer = try await FilmViewer(films.places)
    let last = viewer.times.starts.count - 1
    let speeds: [Double] = [1, -1, 2, -2, 4, -4]
    for speed in speeds + speeds {
      let (start, end) = speed > 0 ? (max(0, last - 8), last) : (min(8, last), 0)
      try await viewer.stand(at: start)
      viewer.player.play(at: speed)
      var looks = try await viewer.watch { _ in viewer.player.speed == 0 }
      looks += try await viewer.watch { $0.number == end }
      looks += try await viewer.watch(for: 0.05)
      let numbers = looks.map(\.number)
      #expect(numbers.last == end, "\(speed)")
      #expect(numbers == (speed > 0 ? numbers.sorted() : numbers.sorted(by: >)), "\(speed)")
      #expect(looks.allSatisfy { $0.drawn == $0.number + film.hiddenCount }, "\(speed)")
    }
  }

  /// `theEndIsTold()` fails if nobody learns that a film has come to its end by itself, or if this
  /// still counts after the user has done something else.
  ///
  /// The window goes on with the next recording then. It must not do that if the user has stopped
  /// the film, or has gone to its last picture.
  @Test func theEndIsTold() async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    let player = viewer.player
    let commands: [(speed: Double, next: () -> Void)] = [
      (1, player.stop), (-1, { player.step(by: 1) }), (2, { player.go(to: 59) }),
      (-2, { player.play(at: 1) }),
    ]
    for (speed, next) in commands {
      player.go(to: speed > 0 ? 40 : 20)
      player.play(at: speed)
      #expect(player.endSpeed == nil, "\(speed)")
      try await viewer.waitForTheEnd()
      #expect(player.endSpeed == speed)
      next()
      #expect(player.endSpeed == nil, "\(speed)")
    }
    player.stop()
    #expect(player.endSpeed == nil)
  }

  /// `onlyTheAppStopsAFilm()` fails if macOS may stop a film at its end.
  ///
  /// It would then also stop one of some thousand films that have just been started again. If macOS
  /// stops a film by itself, it does not tell a reason.
  @Test func onlyTheAppStopsAFilm() async throws {
    let reasons = Mutex<[AVPlayer.RateDidChangeReason?]>([])
    let key = AVPlayer.rateDidChangeReasonKey
    let observer = NotificationCenter.default.addObserver(
      forName: AVPlayer.rateDidChangeNotification, object: nil, queue: nil
    ) { message in
      let reason = message.userInfo?[key] as? AVPlayer.RateDidChangeReason
      reasons.withLock { $0.append(reason) }
    }
    defer { NotificationCenter.default.removeObserver(observer) }
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for speed in [2.0, -2] {
      viewer.player.play(at: speed)
      try await viewer.waitForTheEnd()
      #expect(try await viewer.wait(for: speed > 0 ? 59 : 0)?.number == (speed > 0 ? 59 : 0))
    }
    #expect(reasons.withLock { $0.count { $0 == .setRateCalled } } >= 4)
    #expect(reasons.withLock { $0.allSatisfy { $0 == .setRateCalled } })
  }

  /// `aStopWorksWithoutAnybodyLooking()` fails if a film that was only heard goes back to the
  /// picture that somebody has seen long ago.
  @Test func aStopWorksWithoutAnybodyLooking() async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    #expect(try await viewer.wait(for: 0)?.number == 0)
    viewer.player.play(at: 1)
    try await Task.sleep(for: .seconds(1.5))
    viewer.player.stop()
    let look = try #require(try await viewer.watch(for: 0.2).last)
    #expect(look.number > 60 && look.drawn == look.number)
  }

  /// `aStopIsNeverAhead()` fails if a film goes on to a picture that is not due yet, when the user
  /// stops it right after a jump.
  ///
  /// Nobody has seen anything of the new place then, and macOS has about ten pictures ready.
  @Test func aStopIsNeverAhead() async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    #expect(try await viewer.wait(for: 0)?.number == 0)
    viewer.player.go(to: 100)
    let start = ContinuousClock.now
    viewer.player.play(at: 0.25)
    try await Task.sleep(for: .milliseconds(150))
    viewer.player.stop()
    let most = 101 + Int((ContinuousClock.now - start) / .seconds(1) * 15)
    #expect((100...most).contains(viewer.player.target))
  }

  /// `aStopDuringAJumpArrives()` fails if a jump is forgotten because the film is stopped before
  /// the new picture is there.
  ///
  /// It also fails if the telemetry is read at full speed during the jump, or never again.
  @Test func aStopDuringAJumpArrives() async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    viewer.player.play(at: 1)
    _ = try await viewer.watch(for: 0.1)
    viewer.player.go(to: 45)
    viewer.player.stop()
    #expect(viewer.player.speed == 0 && viewer.player.needsDisk)
    #expect(try await viewer.wait(for: 45)?.drawn == 45)
    while viewer.player.needsDisk { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `aStopAfterAJumpStaysThere(isPlaying:)` fails if the film goes back to where it was before a
  /// jump, if it is stopped before anybody has seen the new pictures.
  ///
  /// It is sent to two pictures at once. In every second round, the first one is seen on the way.
  /// But the film must not go back there either.
  ///
  /// - Parameter isPlaying: `Bool`. Whether the film is played before the jump.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [true, false]) func aStopAfterAJumpStaysThere(isPlaying: Bool) async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for round in 0..<20 {
      try await viewer.stand(at: 5)
      if isPlaying {
        viewer.player.play(at: 1)
        _ = try await viewer.watch { $0.number >= 8 }
      }
      viewer.player.go(to: 15)
      viewer.player.go(to: 35)
      viewer.player.play(at: 1)
      if round.isMultiple(of: 2) { _ = try await viewer.watch { $0.number >= 15 } }
      try await Task.sleep(for: .milliseconds(5 * round))
      viewer.player.stop()
      let look = try #require(try await viewer.watch { $0.number >= 35 }.last)
      #expect(look.number >= 35 && look.drawn == look.number, "\(round)")
    }
  }

  /// `aStopAfterATurnKeepsThePicture()` fails if another picture is seen after a stop, although
  /// nobody has seen it before.
  ///
  /// The film was just turned around, and the pictures for the new direction have not come yet.
  @Test func aStopAfterATurnKeepsThePicture() async throws {
    let films = try await WrittenFilms([Self.longFilm])
    let viewer = try await FilmViewer(films.places)
    for round in 0..<8 {
      try await viewer.stand(at: 120)
      viewer.player.play(at: 1)
      let seen = try #require(try await viewer.watch(for: 0.1).last).number
      viewer.player.play(at: -1)
      try await Task.sleep(for: .milliseconds(5 * round))
      viewer.player.stop()
      let looks = try await viewer.watch(for: 0.1)
      #expect(looks.allSatisfy { $0.number == seen && $0.drawn == seen }, "\(round)")
    }
  }

  /// `draggingShowsThePicturesOnTheWay()` fails if nothing new is seen until the user lets go.
  ///
  /// The user is much faster here than the player.
  @Test func draggingShowsThePicturesOnTheWay() async throws {
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    #expect(try await viewer.wait(for: 0)?.number == 0)
    var numbers: [Int] = []
    for number in 1..<60 {
      viewer.player.go(to: number)
      numbers += try await viewer.watch(for: 0.001).map(\.number)
    }
    numbers += try await viewer.watch { $0.number == 59 }.map(\.number)
    #expect(numbers.last == 59)
    #expect(numbers == numbers.sorted())
    #expect(Set(numbers).count > 4)
  }

  /// `theLastWishCounts(player:)` fails if the player forgets what was asked for last, or never
  /// comes to rest, when somebody uses all controls in quick succession.
  ///
  /// The last picture is always one that was not seen just before, and that no other jump goes to.
  ///
  /// - Parameter player: `Int`. The number of the player.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: 0..<6) func theLastWishCounts(player: Int) async throws {
    var generator = SeededGenerator(seed: UInt64(player))
    let films = try await WrittenFilms([Self.film])
    let viewer = try await FilmViewer(films.places)
    for round in 0..<20 {
      for _ in 0..<5 {
        let speed: Double = [1, -1, 2, -2].randomElement(using: &generator) ?? 1
        switch Int.random(in: 0..<4, using: &generator) {
        case 0: viewer.player.stop()
        case 1: viewer.player.play(at: speed)
        default: viewer.player.go(to: Int.random(in: 0..<40, using: &generator))
        }
        let pause = Double.random(in: -8...8, using: &generator)
        if pause > 0 { try await Task.sleep(for: .milliseconds(pause)) }
      }
      let wish = 50 + round % 10
      viewer.player.stop()
      viewer.player.go(to: wish)
      #expect(viewer.player.speed == 0)
      #expect(try await viewer.wait(for: wish)?.drawn == wish, "\(round)")
      #expect(try await viewer.watch(for: 0.02).allSatisfy { $0.number == wish }, "\(round)")
    }
  }

  /// `aDamagedStartDoesNotStopTheFilm(player:)` fails if nothing is ever seen of a film with a
  /// damaged start, or if it cannot be used after it was played backwards.
  ///
  /// The first ten pictures cannot be decoded, because the one that they depend on is broken. macOS
  /// itself then sometimes stops for ever, if the film is started very soon.
  ///
  /// - Parameter player: `Int`. The number of the player.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: 0..<6) func aDamagedStartDoesNotStopTheFilm(player: Int) async throws {
    var film = Self.film
    film.film.groupLength = 10
    let films = try await WrittenFilms([film])
    try await Self.damage(0..<1, in: films.places[0])
    for round in 0..<6 {
      let viewer = try await FilmViewer(films.places)
      try await Task.sleep(for: .milliseconds(round))
      viewer.player.play(at: 1)
      let look = try await viewer.watch { (14..<45).contains($0.number) }.last
      #expect(look.map { (14..<45).contains($0.number) } == true, "\(round)")
      #expect(look.map { $0.drawn == $0.number } == true, "\(round)")
      viewer.player.play(at: -1)
      let back = try await viewer.watch { $0.number <= 12 }.last
      #expect(back.map { $0.number <= 12 && $0.drawn == $0.number } == true, "\(round)")
      viewer.player.stop()
      viewer.player.go(to: 25)
      #expect(try await viewer.wait(for: 25)?.drawn == 25, "\(round)")
    }
  }

  /// `aSecondWishForTheSamePictureArrives()` fails if the old picture stays for ever when the user
  /// goes to the same picture several times.
  ///
  /// This happens if macOS has already handed over the picture, but it was refused, and the app was
  /// too busy to repeat the jump before the second wish. macOS itself does nothing if the player
  /// already is where it shall go. The start of the film is damaged, because the first pictures
  /// after a stop are then always refused.
  @Test func aSecondWishForTheSamePictureArrives() async throws {
    var film = Self.film
    film.film.groupLength = 10
    let films = try await WrittenFilms([film])
    try await Self.damage(0..<1, in: films.places[0])
    let viewer = try await FilmViewer(films.places)
    for round in 0..<12 {
      viewer.player.play(at: 1)
      _ = try await viewer.watch(for: 0.05)
      viewer.player.stop()
      viewer.player.go(to: 40)
      for _ in 0..<4 {
        try await Task.sleep(for: .milliseconds(round / 2))
        Self.beBusy(for: .milliseconds(20))
        viewer.player.go(to: 40)
      }
      #expect(try await viewer.wait(for: 40)?.drawn == 40, "\(round)")
    }
  }

  /// `beBusy(for:)` keeps the thread of the interface from doing anything else.
  ///
  /// - Parameter duration: `Duration`. For how long.
  private static func beBusy(for duration: Duration) {
    let end = ContinuousClock.now + duration
    while ContinuousClock.now < end {}
  }

  /// `aDamagedPictureLeavesTheOldOne()` fails if a wrong picture is seen in the place of a damaged
  /// one, or if the player gives up.
  ///
  /// The old one must also be there if nobody has looked since it came. Steps must lead on to the
  /// pictures behind the damaged ones.
  @Test func aDamagedPictureLeavesTheOldOne() async throws {
    var film = Self.film
    film.film.groupLength = 10
    let films = try await WrittenFilms([film])
    try await Self.damage(15..<35, in: films.places[0])
    let viewer = try await FilmViewer(films.places)
    for (good, damaged) in [(50, 25), (5, 24), (55, 26)] {
      try await viewer.stand(at: good)
      viewer.player.go(to: damaged)
      let looks = try await viewer.watch(for: 0.15)
      let others = looks.filter { $0.number != good || $0.drawn != good }
      #expect(others.isEmpty, "\(damaged)")
    }
    for number in [10, 25] {
      viewer.player.go(to: number)
      try await Task.sleep(for: .milliseconds(200))
    }
    #expect(try await viewer.look()?.drawn == 10)
    for _ in 0..<20 { viewer.player.step(by: 1) }
    #expect(try await viewer.wait(for: 45)?.drawn == 45)
  }

  /// `damage(_:in:)` makes pictures unreadable.
  ///
  /// - Parameters:
  ///   - pictures: `Range<Int>`. In the order in which they are stored. This can be a little
  ///     different from the order in which they are shown.
  ///   - place: `URL`. The film.
  /// - Throws: `any Error`. If the film cannot be read or written.
  private static func damage(_ pictures: Range<Int>, in place: URL) async throws {
    let video = try await FilmViewer.video(of: [place])
    let track = try #require(video.parts.first?.video.pictures)
    var problems: [FileError] = []
    var bytes = [UInt8](try Data(contentsOf: place))
    for sample in track.samples(noting: &problems).dropFirst(pictures.lowerBound)
      .prefix(pictures.count)
    {
      for place in sample.range.dropFirst(5) { bytes[place] = 0xA5 }
    }
    try Data(bytes).write(to: place)
  }

  /// `aForgottenPlayerFallsSilent()` fails if a film is still heard after its window was closed.
  @Test func aForgottenPlayerFallsSilent() async throws {
    let films = try await WrittenFilms([Self.film])
    var viewer: FilmViewer? = try await FilmViewer(films.places)
    viewer?.player.play(at: 1)
    weak let player = viewer?.player
    viewer = nil
    #expect(player == nil)
  }
}
