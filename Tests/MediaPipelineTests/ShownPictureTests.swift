// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import MovieContainer
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

@testable import MediaPipeline

/// `ShownPictureTests` guards that everything which is shown belongs to the picture that is seen.
///
/// The films are written, played and decoded by macOS. The picture is always drawn, and the number
/// in it is read. How many pictures are seen depends on how busy the Mac is. But each of them must
/// be the right one.
@Suite(.timeLimit(Projector.patience)) @MainActor struct ShownPictureTests {
  /// `everyPictureKnowsWhichOneItIs(film:)` fails if the player states a wrong number, or shows
  /// pictures in a wrong order, at any speed and in any direction.
  ///
  /// - Parameter film: `NumberedFilm`. The film.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: NumberedFilm.examples) func everyPictureKnowsWhichOneItIs(
    film: NumberedFilm
  ) async throws {
    let films = try await WrittenFilms([film])
    let viewer = try await FilmViewer(films.places)
    let count = viewer.times.starts.count
    for speed in [1.0, -1, 2, -2, 0.5] {
      let first = speed > 0 ? 0 : count - 1
      try await viewer.stand(at: first)
      viewer.player.play(at: speed)
      let looks = try await viewer.watch(for: 1.3 / max(1, abs(speed)))
      #expect(looks.allSatisfy { $0.drawn == $0.number + film.hiddenCount }, "\(speed)")
      let numbers = looks.map(\.number)
      #expect(numbers == (speed > 0 ? numbers.sorted() : numbers.sorted(by: >)), "\(speed)")
      #expect(Set(numbers).count > 4, "\(speed)")
    }
  }

  /// `quickChangesDoNotConfuseThePictures(film:)` fails if a picture gets a wrong number while
  /// somebody plays with the controls.
  ///
  /// This is the hardest case. After a change of the direction, pictures from before are still on
  /// their way.
  ///
  /// - Parameter film: `NumberedFilm`. The film.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: NumberedFilm.examples) func quickChangesDoNotConfuseThePictures(
    film: NumberedFilm
  ) async throws {
    let films = try await WrittenFilms([film])
    let viewer = try await FilmViewer(films.places)
    let (player, count) = (viewer.player, viewer.times.starts.count)
    #expect(try await viewer.wait(for: 0)?.number == 0)
    var generator = SeededGenerator(seed: 10)
    var numbers: Set<Int> = []
    for _ in 0..<40 {
      switch Int.random(in: 0..<10, using: &generator) {
      case 0..<3: player.play(at: 1)
      case 3..<6: player.play(at: -1)
      case 6: player.stop()
      case 7: player.play(at: [2, -2, 0.5, -0.5].randomElement(using: &generator) ?? 1)
      default: player.go(to: Int.random(in: 0..<count, using: &generator))
      }
      for look in try await viewer.watch(for: .random(in: 0.01...0.12, using: &generator)) {
        #expect(look.drawn == look.number + film.hiddenCount)
        numbers.insert(look.number)
      }
    }
    #expect(numbers.count > 10)
  }

  /// `valuesBelongToThePicture()` fails if a value is shown that was measured when another picture
  /// was taken.
  ///
  /// The sensor measures the time, so its value tells when the picture was taken. The recording has
  /// two files. Both are cut, and the second one was recorded some seconds after the first. The
  /// value must jump with the very first picture of the second file.
  @Test func valuesBelongToThePicture() async throws {
    var sensor = TestStream(rate: 18.169) { .gpmf("ISOE", "d", $0.map(\.bitPattern)) }
    sensor.clock = 0.0568
    var recording = TestRecording()
    recording.sensors = [sensor]
    let starts = (0..<120).map { Int64($0) * 1500 }
    let films = [0, starts.count].map { first in
      var film = NumberedFilm("two seconds", starts: starts, shown: 45_000..<135_000)
      film.first = first
      return film
    }
    let written = try await WrittenFilms(films)
    for (number, place) in written.places.enumerated() {
      var video = TestVideo(continuing: [UInt8](try Data(contentsOf: place)))
      let second = 10 * number
      recording.addTelemetry(of: second..<second + 2, showing: [500..<1500], to: &video)
      try Data(video.bytes).write(to: place)
    }
    let viewer = try await FilmViewer(written.places)
    let measured = try await viewer.video.measurements(of: [.sensitivity]).values
    guard case .numbers(let clock)? = measured[.sensitivity] else {
      Issue.record("The telemetry was not found.")
      return
    }
    let seam = viewer.times.starts.count / 2
    for speed in [1.0, -1] {
      viewer.player.go(to: speed > 0 ? seam - 10 : seam + 10)
      viewer.player.play(at: speed)
      let looks = try await viewer.watch { speed * Double($0.number - seam) > 10 }
      for look in looks {
        let (file, picture) = look.drawn.quotientAndRemainder(dividingBy: starts.count)
        let taken = Double(10 * file) + Double(picture) / 60
        let shown = clock.value(at: SourceTime(look.time)) ?? .infinity
        #expect(abs(shown - taken) < 0.001, "\(look.drawn) at speed \(speed)")
      }
      #expect(Set(looks.map { $0.drawn / starts.count }) == [0, 1])
    }
  }

  /// `everyFileIsShownInItsOwnWay()` fails if the pictures of one file are turned or stretched like
  /// those of another one.
  ///
  /// All of them have the same size on the screen. But they are stored upright, lying on their
  /// side, and with wide pixels.
  @Test func everyFileIsShownInItsOwnWay() async throws {
    let starts = (0..<20).map { Int64($0) * 3000 }
    var films = (0..<3).map { number in
      var film = NumberedFilm("part \(number)", starts: starts, shown: 0..<60_000)
      film.first = number * starts.count
      return film
    }
    (films[1].width, films[1].height) = (192, 320)
    films[1].film.turn = CGAffineTransform(rotationAngle: .pi / 2)
    films[2].width = 240
    films[2].film.pixel = [4, 3]
    let written = try await WrittenFilms(films)
    let viewer = try await FilmViewer(written.places)
    for speed in [2.0, -2] {
      viewer.player.go(to: speed > 0 ? 0 : viewer.times.starts.count)
      viewer.player.play(at: speed)
      let looks = try await viewer.watch { speed > 0 ? $0.number > 45 : $0.number < 15 }
      #expect(looks.allSatisfy { $0.drawn == $0.number }, "\(speed)")
      #expect(Set(looks.map { $0.number / starts.count }) == [0, 1, 2], "\(speed)")
    }
  }

  /// `aPauseShowsThePictureBefore()` fails if nothing or another picture is seen while a recording
  /// pauses.
  ///
  /// The second file starts with a pause. In the list of all pictures, the one before lasts until
  /// the next one appears. So it is seen for longer than all others together. Only if the film is
  /// played backwards from this picture, it does not come to the pause.
  @Test func aPauseShowsThePictureBefore() async throws {
    let starts = (0..<20).map { Int64($0) * 3000 }
    let first = NumberedFilm("first", starts: starts, shown: 0..<60_000)
    var second = NumberedFilm("second", starts: starts.map { $0 + 54_001 }, shown: 0..<114_001)
    second.first = starts.count
    let films = try await WrittenFilms([first, second])
    let viewer = try await FilmViewer(films.places)
    for (start, speed) in [(15, 1.0), (25, -1), (19, 1), (19, -1)] {
      try await viewer.stand(at: start)
      viewer.player.play(at: speed)
      let looks = try await viewer.watch { speed > 0 ? $0.number > 19 : $0.number < 19 }
      #expect(looks.allSatisfy { $0.drawn == $0.number }, "\(start)")
      #expect(looks.last.map { $0.number != 19 } == true, "\(start)")
      if start != 19 || speed > 0 {
        let times = zip(looks, looks.dropFirst()).map { ($0.number, $1.moment - $0.moment) }
        let pause = times.filter { $0.0 == 19 }.map(\.1).reduce(0, +)
        #expect(pause * 2 > times.map(\.1).reduce(0, +), "\(start)")
      }
      viewer.player.stop()
    }
  }

  /// `aSlowScreenNeverTurnsBackTheTime()` fails if the time beside the video goes back because one
  /// of two screens is later than the other.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aSlowScreenNeverTurnsBackTheTime() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let (player, second) = (viewer.player, viewer.player.pictures.forAnotherScreen())
    try await viewer.stand(at: 0)
    player.play(at: 1)
    var gaps = Set<Int>()
    while let look = try await viewer.look(ahead: 0.05), look.number < 50 {
      let late = try second.picture(at: look.moment - 0.1, every: 0.008)
      gaps.insert(look.number - (late?.number ?? 0))
      #expect(player.pictures.place == look.number)
    }
    #expect(gaps.min() ?? -1 >= 0 && gaps.max() ?? 0 > 2)
    player.stop()
  }
}
