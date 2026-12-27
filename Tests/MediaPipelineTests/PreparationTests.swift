// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import Testing

@testable import MediaPipeline

/// `PreparationTests` guards that the app does not crash when the user goes through the list
/// quickly.
@Suite(.timeLimit(.minutes(1))) @MainActor struct PreparationTests {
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
}
