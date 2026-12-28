// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import OverlayFoundation
import System
import TestSupport
import Testing

/// `FailingDiskTests` guards that a film waits for a disk that rests, and that the user learns why
/// it does not go on if a disk is gone.
@Suite(.timeLimit(Projector.patience)) @MainActor struct FailingDiskTests {
  /// `aMissingPartIsExplained()` fails if a film just freezes where a file ends too early, if the
  /// user does not learn why, or if the rest of the film cannot be seen any more.
  ///
  /// The next film must not follow, because this one is not over.
  @Test func aMissingPartIsExplained() async throws {
    let disk = try await FilmDisk()
    let viewer = try await disk.open()
    let player = viewer.player
    #expect(try await viewer.wait(for: 0)?.number == 0)
    let count = try await disk.loseTheEnd()
    try #require((40..<80).contains(count))
    player.go(to: count + 30)
    let looks = try await viewer.watch { _ in player.problem != nil }
    #expect(player.problem == .incomplete && looks.allSatisfy { $0.number == 0 })
    for speed in [1.0, 2] {
      try await viewer.stand(at: 20)
      #expect(player.problem == nil)
      player.play(at: speed)
      let seen = try await viewer.watch { _ in player.speed == 0 }.map(\.number)
      #expect(player.problem == .incomplete && player.endSpeed == nil && !player.isWaiting)
      #expect(seen == seen.sorted() && (count - 4..<count + 2).contains(seen.last ?? 0))
      #expect(player.target == seen.last)
      #expect(try await viewer.watch(for: 0.4).allSatisfy { $0.number == seen.last })
      #expect(player.problem == .incomplete)
    }
    player.play(at: -2)
    #expect(player.problem == nil)
    try await viewer.waitForTheEnd()
    #expect(try await viewer.wait(for: 0)?.number == 0 && player.problem == nil)
  }

  /// `aBadSpotIsExplained()` fails if the user does not learn that a part of the disk cannot be
  /// read, or if nothing else of the film can be seen any more.
  ///
  /// The picture where the user goes can be read. But it depends on one that is lost.
  @Test func aBadSpotIsExplained() async throws {
    let disk = try await FilmDisk()
    let viewer = try await disk.openBroken(55..<62)
    let player = viewer.player
    try await viewer.stand(at: 20)
    player.go(to: 80)
    _ = try await viewer.watch { _ in player.problem != nil }
    #expect(player.problem == .unreadable(.ioError))
    try await viewer.stand(at: 130)
    #expect(player.problem == nil)
  }

  /// `aRestingDiskLosesNothing(speed:)` fails if a part of a film is left out because its disk must
  /// wake up first, or if the user cannot see that the app waits for it.
  ///
  /// The clock of macOS's player goes on without pictures. At a start, two of them can be left out
  /// at normal speed.
  ///
  /// - Parameter speed: `Double`. How fast the film is played. Backwards, it starts in the next
  ///   file.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [1.0, 2, -1]) func aRestingDiskLosesNothing(speed: Double) async throws {
    let disk = try await FilmDisk()
    let (viewer, file) = try await disk.openSleepy(isLong: true)
    let player = viewer.player
    try await viewer.stand(at: speed > 0 ? 20 : 205)
    let count = try await disk.loseTheEnd()
    file.fallAsleep()
    player.play(at: speed)
    let before = try await viewer.watch { _ in player.isWaiting }
    let last = try #require(before.last?.number)
    #expect((speed > 0 ? count - 4..<count + 2 : 178..<182).contains(last))
    let pause = try await viewer.watch(for: 0.6)
    #expect(player.isWaiting && player.speed == speed && player.problem == nil)
    #expect(pause.allSatisfy { $0.number == last })
    try disk.repair()
    file.wakeUp()
    let way = { (look: FilmViewer.Look) in (look.number - last) * (speed > 0 ? 1 : -1) }
    let after = try await viewer.watch { way($0) > 40 }.map(way)
    let next = try #require(after.first { $0 != 0 })
    #expect((1...Int(6 * abs(speed))).contains(next) && after == after.sorted())
    #expect(!player.isWaiting && player.speed == speed && after.last.map { $0 > 40 } == true)
  }

  /// `aHiddenFilmLosesNothing(speed:)` fails if a part of a film is left out because nobody has
  /// looked at it when its disk fell asleep.
  ///
  /// The clock of macOS's player is far ahead of the last picture then, and also of the last one
  /// that somebody has seen.
  ///
  /// - Parameter speed: `Double`. How fast the film is played. Backwards, it starts in the next
  ///   file.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [1.0, -1]) func aHiddenFilmLosesNothing(speed: Double) async throws {
    let disk = try await FilmDisk()
    let clock = AlarmClock()
    let (viewer, file) = try await disk.openSleepy(isLong: true, pace: clock)
    let player = viewer.player
    try await viewer.stand(at: speed > 0 ? 20 : 205)
    let count = try await disk.loseTheEnd()
    file.fallAsleep()
    player.play(at: speed)
    try await Task.sleep(for: .seconds(1.5))
    try await clock.ring { player.isWaiting }
    #expect((speed > 0 ? count - 4..<count + 2 : 178..<182).contains(player.target))
  }

  /// `aRestingDiskKeepsTheTarget(isPlaying:speed:)` fails if a film waits for its disk at another
  /// place than the one that the user has gone to, or if it leaves out something there afterwards.
  ///
  /// Nothing has come from this place yet, and the clock of macOS's player goes on.
  ///
  /// - Parameters:
  ///   - isPlaying: `Bool`. `true` if the film is already played when the user goes there.
  ///   - speed: `Double`. How fast it is played there.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [(false, 1.0), (true, 1), (false, -1)])
  func aRestingDiskKeepsTheTarget(isPlaying: Bool, speed: Double) async throws {
    let disk = try await FilmDisk()
    let (viewer, file) = try await disk.openSleepy()
    let player = viewer.player
    try await viewer.stand(at: 20)
    let target = try await disk.loseTheEnd() + 30
    file.fallAsleep()
    if isPlaying {
      player.play(at: 1)
      _ = try await viewer.watch { $0.number > 22 }
    }
    player.go(to: target)
    player.play(at: speed)
    _ = try await viewer.watch { _ in player.isWaiting }
    #expect(player.isWaiting && player.target == target && player.speed == speed)
    try disk.repair()
    file.wakeUp()
    let way = { (look: FilmViewer.Look) in (look.number - target) * (speed > 0 ? 1 : -1) }
    let after = try await viewer.watch { $0.number > 30 && way($0) > 20 }
      .filter { $0.number > 30 }.map(way)
    #expect(after.first.map { (0...6).contains($0) } == true && after == after.sorted())
    #expect(!player.isWaiting && player.speed == speed)
  }

  /// `aRestingDiskHoldsUpNobody()` fails if the controls do nothing while a disk wakes up, or if
  /// the film goes on afterwards although the user has stopped it.
  ///
  /// It must not go on before that either, because the disk still delivers nothing.
  @Test func aRestingDiskHoldsUpNobody() async throws {
    let disk = try await FilmDisk()
    let (viewer, file) = try await disk.openSleepy(isLong: true)
    let player = viewer.player
    try await viewer.stand(at: 20)
    let count = try await disk.loseTheEnd()
    file.fallAsleep()
    player.go(to: count + 30)
    _ = try await viewer.watch { _ in player.isWaiting }
    #expect(player.isWaiting && player.speed == 0)
    player.go(to: 25)
    #expect(!player.isWaiting)
    #expect(try await viewer.wait(for: 25)?.drawn == 25)
    player.play(at: 2)
    _ = try await viewer.watch { _ in player.isWaiting }
    player.play(at: 1)
    #expect(player.isWaiting && player.speed == 1)
    _ = try await viewer.watch(for: 0.6) { _ in !player.isWaiting }
    #expect(player.isWaiting && player.speed == 1)
    player.stop()
    #expect(player.speed == 0)
    _ = try await viewer.watch { _ in !player.isWaiting }
    let last = player.target
    #expect(!player.isWaiting && (count - 6..<count + 2).contains(last))
    try disk.repair()
    file.wakeUp()
    #expect(try await viewer.watch(for: 0.4).allSatisfy { $0.number == last })
    player.go(to: count + 30)
    #expect(try await viewer.wait(for: count + 30)?.drawn == count + 30)
    #expect(player.problem == nil && player.speed == 0)
  }

  /// `damageIsNoFaultOfTheDisk()` fails if a film stops at pictures that cannot be decoded,
  /// although its disk is fine.
  ///
  /// Two thirds of a second are missing. That is long enough to ask the disk about it.
  @Test func damageIsNoFaultOfTheDisk() async throws {
    let disk = try await FilmDisk()
    try await disk.damage(60..<150)
    let viewer = try await disk.open()
    let player = viewer.player
    try await viewer.stand(at: 40)
    player.play(at: 1)
    var isDisturbed = false
    let looks = try await viewer.watch { look in
      isDisturbed = isDisturbed || player.isWaiting || player.problem != nil
      return look.number > 155
    }
    #expect(!isDisturbed && looks.last.map { $0.number > 155 && $0.drawn == $0.number } == true)
    #expect(looks.map(\.number) == looks.map(\.number).sorted())
    player.stop()
    player.go(to: 100)
    let still = try await viewer.watch(for: 0.8)
    #expect(still.allSatisfy { $0.number > 155 } && player.problem == nil && !player.isWaiting)
  }

  /// `aLostEndIsNoEnd()` fails if a film counts as over although its end is missing, or if the user
  /// does not learn why.
  ///
  /// The clock of macOS's player comes to the end before anybody has noticed that no pictures come
  /// any more. The window would go on with the next film.
  @Test func aLostEndIsNoEnd() async throws {
    let disk = try await FilmDisk()
    let clock = AlarmClock()
    let viewer = try await disk.open(pace: clock)
    let player = viewer.player
    try await viewer.stand(at: 130)
    let count = try await disk.loseTheEnd(from: 0.9)
    player.play(at: 4)
    let last = try await viewer.watch(for: 0.8).last?.number
    #expect(player.speed == 4 && player.problem == nil && player.endSpeed == nil)
    try await clock.ring { player.problem != nil }
    #expect(player.problem == .incomplete && player.speed == 0 && player.endSpeed == nil)
    #expect(player.target == last && (131..<count + 2).contains(last ?? 0) && count < 170)
  }

  /// `aRestingDiskDelaysTheEnd()` fails if the end of a film is left out because its disk must wake
  /// up first.
  @Test func aRestingDiskDelaysTheEnd() async throws {
    let disk = try await FilmDisk()
    let (viewer, file) = try await disk.openSleepy()
    let player = viewer.player
    try await viewer.stand(at: 130)
    let count = try await disk.loseTheEnd(from: 0.9)
    file.fallAsleep()
    player.play(at: 4)
    let last = try await viewer.watch { _ in player.isWaiting }.last?.number
    #expect(player.isWaiting && player.endSpeed == nil && (131..<count + 2).contains(last ?? 0))
    try disk.repair()
    file.wakeUp()
    let after = Set(try await viewer.watch { $0.number == 179 }.map(\.number))
    try await viewer.waitForTheEnd()
    #expect(player.endSpeed == 4 && player.target == 179 && after.count > 2)
  }

  /// `aDamagedEndIsAnEnd(speed:)` fails if the next film never follows because the last pictures of
  /// this one cannot be decoded.
  ///
  /// - Parameter speed: `Double`. How fast the film is played. Backwards, it ends with its first
  ///   pictures.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [2.0, -2]) func aDamagedEndIsAnEnd(speed: Double) async throws {
    let disk = try await FilmDisk()
    try await disk.damage(speed > 0 ? 150..<180 : 0..<30)
    let viewer = try await disk.open()
    let player = viewer.player
    try await viewer.stand(at: speed > 0 ? 130 : 80)
    player.play(at: speed)
    try await viewer.waitForTheEnd()
    #expect(player.endSpeed == speed && player.target == (speed > 0 ? 179 : 0))
    #expect(player.problem == nil && !player.isWaiting)
  }
}
