// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreMedia
import Foundation
import MediaPipeline
import MovieContainer
import OverlayFoundation
import OverlayModel
import OverlayRendering
import Telemetry
import TestSupport
import Testing

/// `FilmViewer` looks at a film while it is played.
///
/// ## Purpose
///
/// Does the same as the window of the app: asks for the picture that shall be seen, and draws it.
/// This happens on another thread than that of the player.
@MainActor final class FilmViewer {
  /// `Look` is what was seen at one moment.
  ///
  /// `(number: Int, time: VideoTime, drawn: Int, moment: Double)`. Which picture the player says
  /// that it is, when this one appears, the number that is really in the picture, and when it is
  /// seen, in seconds on the clock of the Mac.
  typealias Look = (number: Int, time: VideoTime, drawn: Int, moment: Double)

  /// `player` plays the film.
  ///
  /// `PreviewPlayer`. It stands still at the start.
  let player: PreviewPlayer

  /// `video` is what is played.
  ///
  /// `JoinedVideo`. With its telemetry.
  let video: JoinedVideo

  /// `times` tells when each picture appears.
  ///
  /// `PictureTimes`. In the whole recording.
  let times: PictureTimes

  /// `pictures` hands out the pictures of the player.
  ///
  /// `PlayerPictures`. Any thread can use it.
  private let pictures: PlayerPictures

  /// `renderer` draws the pictures.
  ///
  /// `FrameRenderer`. As the app does it.
  private let renderer: FrameRenderer

  /// `init(_:readyFor:)` opens a recording.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. Its files, in the right order.
  ///   - speed: `Double?`. How fast the test will play it soon. The player is not told if it is
  ///     left out.
  /// - Throws: `any Error`. If it cannot be played.
  convenience init(_ places: [URL], readyFor speed: Double? = nil) async throws {
    try await self.init(try await Self.video(of: places), from: places, readyFor: speed)
  }

  /// `init(_:from:readyFor:pace:)` opens a recording that the app and macOS read in different ways.
  ///
  /// - Parameters:
  ///   - video: `JoinedVideo`. The recording, as the app reads it.
  ///   - places: `[URL]`. Its files, as macOS reads them.
  ///   - speed: `Double?`. How fast the test will play it soon. The player is not told if it is
  ///     left out.
  ///   - pace: `some Clock<Duration>`. Tells the player when to look if the pictures still come.
  /// - Throws: `any Error`. If it cannot be played.
  init(
    _ video: JoinedVideo, from places: [URL], readyFor speed: Double? = nil,
    pace: some Clock<Duration> = .continuous
  ) async throws {
    renderer = try FrameRenderer(on: try await GraphicsProcessor())
    self.video = video
    let recording = try #require(try await PlayableRecording(video, from: places))
    times = recording.times
    player = try await PreviewPlayer(recording, readyFor: speed, pace: pace)
    pictures = player.pictures
  }

  /// `video(of:)` opens the files of a recording.
  ///
  /// - Parameter places: `[URL]`. Its files, in the right order.
  /// - Returns: `JoinedVideo`. The whole recording.
  /// - Throws: `any Error`. If one of them cannot be read.
  static func video(of places: [URL]) async throws -> JoinedVideo {
    var videos: [RecordedVideo] = []
    for place in places { videos.append(try await RecordedVideo(DiskFile(place))) }
    return JoinedVideo(videos)
  }

  /// `look(ahead:)` draws the picture that is on the screen in some milliseconds.
  ///
  /// - Parameter seconds: `Double`. How long it takes until the picture is on the screen.
  /// - Returns: `Look?`. `nil` if the player has none yet.
  /// - Throws: `any Error`. If it cannot be drawn.
  @concurrent nonisolated func look(ahead seconds: Double = 0.008) async throws -> Look? {
    let moment = CMClock.hostTimeClock.time.seconds + seconds
    guard let shown = try pictures.picture(at: moment) else { return nil }
    let size = try #require(NumberedFilm.readingSize)
    let picture = try await renderer.picture(of: DisplayList(), over: shown.picture, size: size)
    return (shown.number, shown.time, NumberedFilm.number(in: picture), moment)
  }

  /// `watch(for:)` looks again and again.
  ///
  /// - Parameter seconds: `Double`. For how long.
  /// - Returns: `[Look]`. Everything that was seen.
  /// - Throws: `any Error`. If it cannot be drawn.
  func watch(for seconds: Double) async throws -> [Look] {
    try await watch(for: seconds) { _ in false }
  }

  /// `watch(for:until:)` looks again and again, until something is seen.
  ///
  /// How long this takes depends on how busy the Mac is.
  ///
  /// - Parameters:
  ///   - seconds: `Double`. For how long at most.
  ///   - isEnough: `(Look) -> Bool`. Returns `true` if this is what the test waits for.
  /// - Returns: `[Look]`. Everything that was seen, with this one at the end.
  /// - Throws: `any Error`. If it cannot be drawn.
  func watch(for seconds: Double = 5, until isEnough: (Look) -> Bool) async throws -> [Look] {
    let end = ContinuousClock.now + .seconds(seconds)
    var looks: [Look] = []
    while true {
      let isOver = ContinuousClock.now >= end
      if let look = try await look() {
        looks.append(look)
        if isEnough(look) { return looks }
      }
      if isOver { return looks }
      try await Task.sleep(for: .milliseconds(1))
    }
  }

  /// `wait(for:)` looks until a picture is there.
  ///
  /// - Parameter number: `Int`. Its place in the list of all pictures.
  /// - Returns: `Look?`. What was seen last. Another picture, or `nil`, if it did not come within
  ///   some seconds.
  /// - Throws: `any Error`. If something cannot be drawn.
  func wait(for number: Int) async throws -> Look? {
    try await watch { $0.number == number }.last
  }

  /// `stand(at:)` stops the film at a picture, and waits until it is seen.
  ///
  /// - Parameter number: `Int`. Its place in the list of all pictures.
  /// - Throws: `any Error`. If the picture does not come, or cannot be drawn.
  func stand(at number: Int) async throws {
    player.stop()
    player.go(to: number)
    try #require(try await wait(for: number)?.number == number)
  }

  /// `waitForTheEnd()` waits until the player stops by itself.
  ///
  /// - Throws: `any Error`. If the test takes too long.
  func waitForTheEnd() async throws {
    while player.speed != 0 { try await Task.sleep(for: .milliseconds(1)) }
  }
}
