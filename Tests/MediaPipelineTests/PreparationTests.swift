// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import Testing

@testable import MediaPipeline

/// `PreparationTests` guards what happens before a recording is played for the first time.
@Suite(.timeLimit(Projector.patience)) @MainActor struct PreparationTests {
  /// `nothingIsGivenUpHalfway()` fails if a recording is given up while macOS still prepares it,
  /// because the user has chosen another one meanwhile.
  ///
  /// The app then crashes in one of some thousand cases. So this does not try that itself. The
  /// first player only makes sure that macOS tells about its players.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func nothingIsGivenUpHalfway() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places)
    let recording = try #require(try await PlayableRecording(viewer.video, from: films.places))
    let item = AVPlayerItem(asset: recording.sequence)
    let player = AVPlayer(playerItem: item)
    let work = Task.immediate { await item.whenPrepared() }
    work.cancel()
    #expect(item.status == .unknown)
    await work.value
    #expect(item.status == .readyToPlay)
    withExtendedLifetime(player) {}
  }

  /// `aRecordingCanStartAtOnce()` fails if macOS only begins to decode the pictures of a recording
  /// when it is played, or if this moves a recording that stands still.
  ///
  /// With a video in 3840 × 2160, the user would have to wait for about a tenth of a second.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aRecordingCanStartAtOnce() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places, readyFor: 1)
    let player = viewer.player
    let first = try await viewer.watch { _ in player.pictures.isMoreComing }
    #expect(player.pictures.isMoreComing && player.speed == 0)
    #expect(first.allSatisfy { $0.number == 0 && $0.drawn == 0 })
    player.play(at: 1)
    let looks = try await viewer.watch { $0.number == 59 }
    #expect(looks.last?.number == 59 && looks.allSatisfy { $0.drawn == $0.number })
    #expect(looks.map(\.number) == looks.map(\.number).sorted())
  }

  /// `aPreparedRecordingCanBeMoved()` fails if a recording that has just been prepared for playing
  /// cannot show another picture any more.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aPreparedRecordingCanBeMoved() async throws {
    let films = try await WrittenFilms([NumberedFilm.examples[0]])
    let viewer = try await FilmViewer(films.places, readyFor: 1)
    viewer.player.go(to: 30)
    let look = try await viewer.wait(for: 30)
    #expect(look?.number == 30 && look?.drawn == 30)
  }
}
