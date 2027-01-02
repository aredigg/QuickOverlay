// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import TestSupport
import Testing

@testable import MediaPipeline

/// `DiskInquiryTests` guards that a disk is asked whenever this is needed, and never otherwise.
///
/// The player looks from time to time if the pictures still come. In most of these tests, the test
/// decides when it does.
@Suite(.timeLimit(Projector.patience)) @MainActor struct DiskInquiryTests {
  /// `theDiskIsOnlyAskedIfNothingComes(speed:)` fails if a disk has more work than needed, or if a
  /// film stands still because its pictures are a little late.
  ///
  /// At a quarter of its speed, a film does not have a new picture each time that the player looks.
  /// This is no reason to ask. Even if a picture is late, only the next look counts, because
  /// everything can have come until then.
  ///
  /// If a film is played fast, the app always reads in advance. This is one more reader.
  ///
  /// The disk is asked for enough, so that the next look can wait for the same answer. A fast film
  /// is already far from there by then.
  ///
  /// - Parameter speed: `Double`. How fast the film is played when the pictures stay away.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [1.0, 4]) func theDiskIsOnlyAskedIfNothingComes(speed: Double) async throws {
    let disk = try await FilmDisk(isSlow: speed > 1)
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(pace: clock)
    let player = viewer.player
    try await viewer.stand(at: 20)
    let count = try await disk.loseTheEnd()
    file.fallAsleep()
    player.play(at: 0.25)
    _ = try await viewer.watch { $0.number > 20 }
    for _ in 0..<4 { try await clock.ring() }
    #expect(try await viewer.watch(for: 0.1).allSatisfy { $0.number < 30 })
    #expect(file.waitingCount == 0)
    player.play(at: speed)
    let looks = try await viewer.watch(for: 1.2)
    #expect(looks.last.map { (count - 4..<count + 2).contains($0.number) } == true)
    try await clock.ring()
    _ = try await viewer.watch(for: 0.1)
    let others = speed > 1 ? 1 : 0
    #expect(file.waitingCount == others)
    try await clock.ring()
    while file.waitingCount == others { try await Task.sleep(for: .milliseconds(1)) }
    try await Task.sleep(for: .milliseconds(300))
    #expect(player.speed == speed && !player.isWaiting)
    try await clock.ring()
    while !player.isWaiting { try await Task.sleep(for: .milliseconds(1)) }
    #expect(file.waitingCount == others + 1)
  }

  /// `everyJumpGetsItsTime()` fails if a slow disk has even more to do because the user drags the
  /// slider.
  ///
  /// Nothing comes for a long time then, but this is no wonder.
  @Test func everyJumpGetsItsTime() async throws {
    let disk = try await FilmDisk()
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(pace: clock)
    try await viewer.stand(at: 20)
    let count = try await disk.loseTheEnd()
    file.fallAsleep()
    for number in count + 30..<count + 40 {
      viewer.player.go(to: number)
      try await clock.ring()
      try await clock.waitForPause()
    }
    _ = try await viewer.watch(for: 0.1)
    #expect(file.waitingCount == 0)
    try await clock.ring { file.waitingCount == 1 }
  }

  /// `everyCommandIsFollowed()` fails if nobody learns why a picture stays away, because the film
  /// stood still before, or if the app looks again and again although it is not waiting for
  /// anything.
  ///
  /// That would cost power, and a disk with a problem would be asked for ever.
  @Test func everyCommandIsFollowed() async throws {
    let disk = try await FilmDisk()
    try await disk.damage(30..<60)
    let clock = AlarmClock()
    let viewer = try await disk.open(pace: clock)
    let player = viewer.player
    try await viewer.stand(at: 20)
    try await clock.ringUntilNobodySleeps()
    player.go(to: 40)
    try await clock.ringUntilNobodySleeps()
    #expect(player.problem == nil && !player.isWaiting)
    let count = try await disk.loseTheEnd()
    for command in [{ player.go(to: count + 30) }, { player.play(at: 1) }] {
      try await viewer.stand(at: 20)
      try await clock.ringUntilNobodySleeps()
      #expect(player.problem == nil)
      command()
      try await clock.ring { player.problem != nil }
      #expect(player.problem == .incomplete && player.speed == 0)
      try await clock.ringUntilNobodySleeps()
    }
  }

  /// `aFilmAtRestIsReadInAdvance()` fails if a film in a slow disk only begins to move after a
  /// second, because nothing was read before the user has pressed the key.
  ///
  /// It also fails if the disk has more work than needed: while the user still goes from picture to
  /// picture, if everything is read, or if it goes on although the film is somewhere else.
  @Test func aFilmAtRestIsReadInAdvance() async throws {
    let disk = try await FilmDisk(isSlow: true)
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(pace: clock)
    let (player, times) = (viewer.player, viewer.times)
    try await clock.ringUntilNobodySleeps()
    while player.needsDisk { try await Task.sleep(for: .milliseconds(1)) }
    file.fallAsleep()
    for number in [60, 20] {
      try await viewer.stand(at: number)
      try await clock.waitForPause()
      _ = try await viewer.watch(for: 0.1)
      #expect(file.waitingCount == 0)
      try await clock.ring { file.waitingCount == 1 }
      #expect(player.needsDisk && !player.isWaiting && player.speed == 0)
      if number == 60 {
        player.go(to: 30)
        file.answerOne()
      }
    }
    var count = 0
    while player.needsDisk {
      if file.waitingCount > 0 { count += 1 }
      file.answerOne()
      try await Task.sleep(for: .milliseconds(1))
    }
    let end = times.starts[20].advanced(by: .seconds(3))
    #expect(count == times.starts[20...].count { $0 < end } && count < times.starts.count - 20)
  }

  /// `onlyTheUnusualIsReadInAdvance()` fails if a film in a slow disk stands still again and again
  /// when it is played fast or backwards, or if the disk has more work than needed at normal speed.
  ///
  /// It also fails if this goes on when the film has stopped, or if the wrong side is read. The
  /// film is so small that the disk is asked for the same piece in both directions.
  @Test func onlyTheUnusualIsReadInAdvance() async throws {
    let disk = try await FilmDisk(isSlow: true)
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(pace: clock)
    let player = viewer.player
    for (speed, count) in [(1.0, 0), (2, 1), (0.5, 0), (-0.5, 1)] {
      try await viewer.stand(at: 90)
      try await clock.ringUntilNobodySleeps()
      while player.needsDisk { try await Task.sleep(for: .milliseconds(1)) }
      file.fallAsleep()
      player.play(at: speed)
      try await clock.ring()
      try await clock.waitForPause()
      _ = try await viewer.watch(for: 0.1)
      #expect(file.waitingCount == count, "\(speed)")
      #expect(player.readAhead?.isBackwards == (count > 0 ? speed < 0 : nil))
      player.stop()
      #expect(player.readAhead == nil)
      file.wakeUp()
    }
  }

  /// `theFirstPictureIsFollowedToo()` fails if nobody can see that the app waits for a disk when a
  /// film has just been opened.
  @Test func theFirstPictureIsFollowedToo() async throws {
    let disk = try await FilmDisk()
    try await disk.damage(0..<30)
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(pace: clock)
    file.fallAsleep()
    try await clock.ring { viewer.player.isWaiting }
    file.wakeUp()
    while viewer.player.isWaiting { try await Task.sleep(for: .milliseconds(1)) }
    #expect(viewer.player.problem == nil)
  }

  /// `theEndIsNotDelayed()` fails if there is a pause at the end of every film, because the app
  /// only notices the end when it looks the next time.
  @Test func theEndIsNotDelayed() async throws {
    let disk = try await FilmDisk()
    let viewer = try await disk.open(pace: AlarmClock())
    try await viewer.stand(at: 130)
    viewer.player.play(at: 2)
    try await viewer.waitForTheEnd()
    #expect(viewer.player.endSpeed == 2 && viewer.player.target == 179)
  }

  /// `anOldAnswerDoesNotCount()` fails if a film stops because of a place where it is not any more,
  /// or if a slow disk goes on reading what nobody needs.
  @Test func anOldAnswerDoesNotCount() async throws {
    let disk = try await FilmDisk()
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(pace: clock)
    let player = viewer.player
    try await viewer.stand(at: 20)
    let count = try await disk.loseTheEnd()
    for error in [FileError.incomplete, nil] {
      file.fallAsleep()
      player.go(to: count + 30)
      try await clock.ring { file.waitingCount > 0 }
      try await clock.waitForPause()
      player.go(to: 25)
      file.wakeUp(with: error)
      file.fallAsleep()
      #expect(try await viewer.wait(for: 25)?.drawn == 25)
      _ = try await viewer.watch(for: 0.1)
      #expect(player.problem == nil && file.waitingCount == 0)
      file.wakeUp()
    }
  }

  /// `aLongDamageHidesNothing()` fails if a film just comes to its end, because its disk was still
  /// fine when it was asked the first time.
  ///
  /// The missing end begins where the damaged pictures end, so nothing comes in between.
  @Test func aLongDamageHidesNothing() async throws {
    let disk = try await FilmDisk()
    try await disk.damage(30..<180)
    let viewer = try await disk.open()
    let player = viewer.player
    try await viewer.stand(at: 10)
    let count = try await disk.loseTheEnd(from: 0.7)
    try #require((110..<140).contains(count))
    player.play(at: 1)
    try await viewer.waitForTheEnd()
    #expect(player.problem == .incomplete && player.endSpeed == nil)
  }
}
