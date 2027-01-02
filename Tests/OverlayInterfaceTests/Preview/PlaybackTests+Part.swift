// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import MovieContainer
import OverlayFoundation
import OverlayModel
import Testing

@testable import OverlayInterface

extension PlaybackTests {
  /// `marksCanBeUndone()` fails if a mark is at another picture than the one that is seen, if it
  /// belongs to another recording, or if it cannot be undone.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  @Test func marksCanBeUndone() async throws {
    let (stage, playback) = try await stage([120, 60])
    let project = stage.workspace.project
    let times = try #require(playback.visibleTimes?.starts)
    playback.markStart()
    #expect(playback.canMark && !playback.canClearMarks)
    #expect(project.undoManager.undoActionName != "Mark Start")
    playback.step(by: 30)
    playback.markStart()
    playback.step(by: 20)
    playback.markEnd()
    #expect(stage.clips[0].part?.first == times[30] && stage.clips[0].part?.last == times[50])
    #expect(stage.clips[1].part == nil && playback.canClearMarks)
    #expect(project.undoManager.undoActionName == "Mark End")
    playback.goToEnd()
    playback.markEnd()
    #expect(stage.clips[0].part?.first == times[30] && stage.clips[0].part?.last == nil)
    project.undoManager.undo()
    #expect(stage.clips[0].part?.last == times[50])
    playback.clearMarks()
    #expect(stage.clips[0].part == nil && !playback.canClearMarks)
  }

  /// `theLoopStaysInThePart(first:last:speed:)` fails if something outside of the part is played
  /// for long, if the recording stops at the end of the part, or if it cannot be stopped.
  ///
  /// If this Mac is busy, it can take a while until the end of the part is noticed.
  ///
  /// - Parameters:
  ///   - first: `Int?`. The first picture of the part. `nil` if it is not marked.
  ///   - last: `Int?`. The last one.
  ///   - speed: `Double`. How fast the recording is played.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(
    arguments: [(40, 60, 1), (40, 60, -1), (90, nil, 2), (nil, nil, 4)]
      as [(Int?, Int?, Double)])
  func theLoopStaysInThePart(first: Int?, last: Int?, speed: Double) async throws {
    let (stage, playback) = try await stage()
    let player = try #require(stage.workspace.preview.visible?.player)
    for (picture, mark) in [(first, playback.markStart), (last, playback.markEnd)] {
      guard let picture else { continue }
      player.go(to: picture)
      mark()
    }
    let (start, end) = (first ?? 0, last ?? 119)
    playback.isLooping = true
    playback.play(at: speed)
    var (rounds, before) = (0, speed > 0 ? start : end)
    while rounds < 3 {
      let number = player.times.index(at: playback.time)
      if (number - before).signum() == (speed > 0 ? -1 : 1) { rounds += 1 }
      if rounds > 0 { #expect((start - 39...end + 39).contains(number)) }
      before = number
      try await Task.sleep(for: .milliseconds(2))
    }
    playback.stop()
    try await Task.sleep(for: .milliseconds(300))
    #expect(playback.speed == 0)
  }

  /// `aStoppedVideoStaysStopped()` fails if the video starts by itself when the user switches the
  /// loop on, steps to its end or chooses another recording, or if it goes round again although the
  /// loop was switched off.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test func aStoppedVideoStaysStopped() async throws {
    let (stage, playback) = try await stage([30, 31])
    let player = try #require(stage.workspace.preview.visible?.player)
    playback.play(at: 4)
    while playback.isPlaying { try await Task.sleep(for: .milliseconds(1)) }
    playback.isLooping = true
    try await Task.sleep(for: .milliseconds(200))
    #expect(!playback.isPlaying && player.target == 29)
    for leave in [{ playback.step(by: 40) }, playback.goToEnd] {
      playback.goToStart()
      playback.play(at: 0.25)
      leave()
      try await Task.sleep(for: .milliseconds(200))
      #expect(!playback.isPlaying && player.target == 29)
    }
    playback.isLooping = false
    playback.play(at: 4)
    while playback.isPlaying { try await Task.sleep(for: .milliseconds(1)) }
    try await Task.sleep(for: .milliseconds(200))
    #expect(!playback.isPlaying && player.target == 29)
    await stage.workspace.preview.show(stage.clips[1])
    playback.goToEnd()
    await stage.workspace.preview.show(stage.clips[0])
    playback.goToStart()
    playback.isLooping = true
    playback.play(at: 0.25)
    await stage.workspace.preview.show(stage.clips[1])
    try await Task.sleep(for: .milliseconds(200))
    #expect(!playback.isPlaying && playback.time == playback.lastTime)
  }

  /// `aRecordingWaitsForTheUser()` fails if a recording that was left while it was played starts by
  /// itself when the user returns, because its marks were changed meanwhile.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  @Test func aRecordingWaitsForTheUser() async throws {
    let (stage, playback) = try await stage([60, 31])
    playback.step(by: 5)
    playback.markEnd()
    playback.clearMarks()
    playback.step(by: 20)
    playback.isLooping = true
    playback.play(at: 0.25)
    await stage.workspace.preview.show(stage.clips[1])
    stage.workspace.project.undoManager.undo()
    await stage.workspace.preview.show(stage.clips[0])
    try await Task.sleep(for: .milliseconds(200))
    #expect(playback.canClearMarks && !playback.isPlaying)
  }
}
