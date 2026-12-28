// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import Observation
import OverlayFoundation
import OverlayModel
import Synchronization
import Telemetry
import TestSupport
import Testing

@testable import MediaPipeline
@testable import OverlayInterface

/// `PlaybackTests` guards that the keys and buttons for playing do what everybody expects.
///
/// All tests share one place on the display, so they run one after the other.
@Suite(.timeLimit(.minutes(1)), .serialized, .enabled(if: TestWindow.isAwake))
@MainActor struct PlaybackTests {
  /// `stage(_:)` opens a project with films, and shows the first one.
  ///
  /// - Parameter lengths: `[Int]`. How many pictures each film has.
  /// - Returns: `(PreviewStage, Playback)`. The window, and what the tests use.
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  private func stage(_ lengths: [Int] = [120]) async throws -> (PreviewStage, Playback) {
    let stage = try await PreviewStage(lengths, left: 80)
    await stage.workspace.preview.show(stage.clips[0])
    return (stage, stage.workspace.playback)
  }

  /// `theKeysWorkAsInOtherPrograms()` fails if a key plays in the wrong direction, or at another
  /// speed than people who edit videos are used to.
  @Test func theKeysWorkAsInOtherPrograms() async throws {
    let (stage, playback) = try await stage()
    playback.step(by: 60)
    let (space, j, k, l) = (
      playback.toggle, playback.playBackwards, playback.stop, playback.playForwards
    )
    let presses: [(key: () -> Void, speed: Double)] = [
      (space, 1), (space, 0), (l, 1), (l, 2), (l, 4), (l, 4), (j, -1), (j, -2), (j, -4), (j, -4),
      (l, 1), (k, 0), (k, 0), (j, -1), (space, 0), (space, 1), (l, 2), (space, 0), (space, 1),
    ]
    for (number, press) in presses.enumerated() {
      press.key()
      #expect(
        playback.speed == press.speed && playback.isPlaying == (press.speed != 0), "\(number)")
    }
    playback.changeSpeed(to: 0.5)
    #expect(playback.speed == 0.5)
    for (number, press) in [(l, 1.0), (space, 0), (space, 0.5), (j, -0.5), (j, -1)].enumerated() {
      press.0()
      #expect(playback.speed == press.1, "\(number)")
    }
    playback.changeSpeed(to: 2)
    #expect(playback.speed == -2)
    playback.stop()
    playback.changeSpeed(to: 1)
    #expect(playback.speed == 0 && playback.chosenSpeed == 1)
    withExtendedLifetime(stage) {}
  }

  /// `theTimeBelongsToThePicture()` fails if the time beside the video, or the place of the slider,
  /// is another one than that of the picture.
  ///
  /// It also fails if the slider moves for nothing. If the user goes somewhere and plays at once,
  /// the old picture is still seen for a moment. Its time must not come back.
  @Test func theTimeBelongsToThePicture() async throws {
    let (stage, playback) = try await stage()
    let screen = try #require(stage.workspace.preview.visible?.screen)
    let times = try #require(stage.workspace.preview.visible?.player.times)
    #expect(playback.time == times.starts[0] && playback.end == times.end)
    #expect(playback.lastTime == times.starts[119])
    for (number, step) in [(3, 3), (2, -1), (0, -5)] {
      playback.step(by: step)
      #expect(playback.time == times.starts[number])
    }
    playback.goToStart()
    #expect(playback.time == times.starts[0])
    playback.goToEnd()
    #expect(playback.time == times.starts[119])
    while screen.number != 119 { try await Task.sleep(for: .milliseconds(1)) }
    playback.go(to: times.starts[50].advanced(by: .milliseconds(3)))
    #expect(playback.time == times.starts[50])
    #expect(playback.place(on: 4) == times.starts[50])
    playback.toggle()
    let point = playback.lastTime.nanoseconds / 4
    let states = Observations { (playback.time, playback.place(on: 4), playback.isPlaying) }
    var (seen, places): ([VideoTime], Set<VideoTime>) = ([], [])
    for await (time, place, isPlaying) in states {
      seen.append(time)
      places.insert(place)
      #expect((0..<point).contains(time.nanoseconds - place.nanoseconds))
      if !isPlaying { break }
    }
    #expect(seen == seen.sorted() && Set(seen).count > 5)
    #expect(seen.last == times.starts[119] && places.count <= 5, "\(places.count) of \(seen.count)")
  }

  /// `draggingInterruptsTheVideo(speed:)` fails if the video is played while the user drags the
  /// slider, or if it does not go on as before afterwards.
  ///
  /// - Parameter speed: `Double`. How fast the video is played before. 0 if it stands still.
  /// - Throws: `any Error`. If this Mac cannot write or play it.
  @Test(arguments: [0, 1, -2.0]) func draggingInterruptsTheVideo(speed: Double) async throws {
    let (stage, playback) = try await stage()
    let times = try #require(stage.workspace.preview.visible?.player.times)
    playback.step(by: 60)
    for _ in 0..<abs(Int(speed)) {
      if speed < 0 { playback.playBackwards() } else { playback.playForwards() }
    }
    #expect(playback.speed == speed)
    playback.interrupt(true)
    for number in [70, 80, 40] {
      playback.go(to: times.starts[number])
      #expect(playback.speed == 0 && playback.time == times.starts[number])
    }
    playback.interrupt(false)
    #expect(playback.speed == speed)
    for (end, sign) in [(0, FloatingPointSign.minus), (119, .plus)] {
      playback.interrupt(true)
      playback.go(to: times.starts[end])
      playback.interrupt(false)
      #expect(playback.speed == (speed.sign == sign ? 0 : speed), "\(end)")
      if speed != 0 { playback.play(at: speed) }
    }
  }

  /// `aWishWaitsUntilTheVideoIsOpen()` fails if a key does nothing because a slow disk has not
  /// delivered the video yet, if the display goes dark meanwhile, or if a video begins to play
  /// although nobody wants it any more.
  ///
  /// This also has to work for the very first video, when nothing else is seen meanwhile.
  @Test func aWishWaitsUntilTheVideoIsOpen() async throws {
    let (stage, playback) = try await stage([120, 100, 80])
    let preview = stage.workspace.preview
    await preview.show(nil)
    for (turn, (presses, speed)) in [(1, 1.0), (2, 0), (3, 1)].enumerated() {
      let clip = stage.clips[(turn + 1) % 2]
      let work = Task.immediate { await preview.show(clip) }
      #expect(preview.isOpening && playback.isPossible && !playback.isPlaying)
      while !WakefulReasons.now().isEmpty { try await Task.sleep(for: .microseconds(100)) }
      for press in 1...presses {
        playback.toggle()
        let isWanted = !press.isMultiple(of: 2)
        #expect(playback.isPlaying == isWanted && WakefulReasons.now().isEmpty != isWanted)
      }
      await work.value
      #expect(preview.visible?.name == clip.name && playback.speed == speed, "\(turn)")
    }
    let hasty = Task.immediate { await preview.show(stage.clips[0]) }
    playback.toggle()
    #expect(preview.isOpening && playback.isPlaying)
    hasty.cancel()
    await preview.show(stage.clips[2])
    #expect(preview.visible?.name == "2" && !playback.isPlaying)
  }

  /// `onlyOneVideoIsHeard()` fails if the video before goes on while the next one is opened, or if
  /// a video goes on after its window is closed.
  @Test func onlyOneVideoIsHeard() async throws {
    let (stage, playback) = try await stage([120, 100])
    let preview = stage.workspace.preview
    let first = try #require(preview.visible)
    playback.toggle()
    #expect(first.player.speed == 1)
    let work = Task.immediate { await preview.show(stage.clips[1]) }
    #expect(first.player.speed == 0 && preview.visible?.id == first.id)
    await work.value
    #expect(!playback.isPlaying)
    let second = try #require(preview.visible)
    playback.toggle()
    #expect(second.player.speed == 1)
    preview.close()
    #expect(second.player.speed == 0 && !playback.isPossible)
  }

  /// `aLostDiskIsExplained()` fails if the window shows a frozen picture without a word when the
  /// disk of a video is gone while it is played, or if the list still offers the video.
  ///
  /// It also fails if the user has to find the place again after the disk was connected once more.
  /// Another video must not take its place meanwhile. Here, only the end of the file is gone.
  @Test func aLostDiskIsExplained() async throws {
    let stage = try await PreviewStage([180, 40], left: 80, isFollowing: true, isNoisy: true)
    let (media, preview) = (stage.workspace.media, stage.workspace.preview)
    let playback = stage.workspace.playback
    for await isSeen in Observations({ preview.visible != nil }) where isSeen { break }
    let content = try Data(contentsOf: stage.places[0])
    let file = try FileHandle(forWritingTo: stage.places[0])
    try file.truncate(atOffset: UInt64(content.count / 2))
    playback.toggle()
    var last = playback.time
    for await (time, isSeen) in Observations({ (playback.time, preview.visible != nil) }) {
      guard isSeen else { break }
      last = time
    }
    for await isKnown in Observations({ !media.missingFiles.isEmpty }) where isKnown { break }
    #expect(media.missingFiles == stage.clips[0].files && !playback.isPossible)
    #expect((500_000_000..<1_600_000_000).contains(last.nanoseconds))
    try file.seek(toOffset: UInt64(content.count / 2))
    try file.write(contentsOf: content[(content.count / 2)...])
    try file.close()
    media.retry()
    for await isSeen in Observations({ preview.visible != nil }) where isSeen { break }
    #expect(stage.workspace.shown?.id == stage.clips[0].id && preview.problem == nil)
    #expect(playback.time == last && !playback.isPlaying)
    stage.workspace.selection = [stage.clips[1].id]
    for await name in Observations({ preview.visible?.name }) where name == "1" { break }
    stage.workspace.selection = [stage.clips[0].id]
    for await name in Observations({ preview.visible?.name }) where name == "0" { break }
    #expect(playback.time.nanoseconds == 0)
  }

  /// `aRestingDiskIsSeen()` fails if nobody can see that the app waits for a disk, or if the button
  /// shows meanwhile that the video stands still.
  ///
  /// It also fails if the display never goes dark any more, although the user has stopped the video
  /// meanwhile. The disk may never answer. The user needs a moment for this, so the player has come
  /// to rest by then.
  @Test func aRestingDiskIsSeen() async throws {
    let files = Mutex<[SleepyFile]>([])
    let loader = VideoLoader { (place) async throws(FileError) in
      let disk = try await DiskFile(place)
      let file = SleepyFile(MemoryFile(try await disk.bytes(in: 0..<disk.size)))
      files.withLock { $0.append(file) }
      return file
    }
    let stage = try await PreviewStage([180], left: 80, isNoisy: true, loader: loader)
    let (preview, playback) = (stage.workspace.preview, stage.workspace.playback)
    let work = Task.immediate { await preview.show(stage.clips[0]) }
    #expect(preview.isWaiting)
    await work.value
    #expect(!preview.isWaiting)
    let content = try Data(contentsOf: stage.places[0])
    let file = try FileHandle(forWritingTo: stage.places[0])
    try file.truncate(atOffset: UInt64(content.count / 2))
    for sleepy in files.withLock({ $0 }) { sleepy.fallAsleep() }
    playback.toggle()
    for await isWaiting in Observations({ preview.isWaiting }) where isWaiting { break }
    #expect(playback.speed == 1 && !preview.isOpening && preview.problem == nil)
    playback.go(to: VideoTime(nanoseconds: 2_500_000_000))
    let last = playback.time
    for await isWaiting in Observations({ preview.isWaiting }) where isWaiting { break }
    try await Task.sleep(for: .milliseconds(300))
    #expect(playback.time == last && playback.speed == 1 && !WakefulReasons.now().isEmpty)
    playback.toggle()
    while !WakefulReasons.now().isEmpty { try await Task.sleep(for: .milliseconds(1)) }
    playback.toggle()
    #expect(playback.speed == 1 && preview.isWaiting)
    try file.seek(toOffset: UInt64(content.count / 2))
    try file.write(contentsOf: content[(content.count / 2)...])
    try file.close()
    for sleepy in files.withLock({ $0 }) { sleepy.wakeUp() }
    for await time in Observations({ playback.time }) where time > last { break }
    #expect(!preview.isWaiting && playback.speed == 1)
  }

  /// `aClosedWindowStaysSilent()` fails if a video begins to play although its window was closed at
  /// the very moment when its first picture was seen.
  @Test func aClosedWindowStaysSilent() async throws {
    let (stage, playback) = try await stage([120, 100])
    let preview = stage.workspace.preview
    let work = Task.immediate { await preview.show(stage.clips[1]) }
    playback.toggle()
    while preview.next == nil { try await Task.sleep(for: .microseconds(100)) }
    let screen = try #require(preview.next?.screen)
    #expect(screen.state == .preparing && playback.isPlaying)
    withObservationTracking {
      _ = screen.state
    } onChange: {
      MainActor.assumeIsolated { preview.close() }
    }
    await work.value
    #expect(screen.state == .showing && preview.visible == nil && !playback.isPlaying)
  }

  /// `list(_:selecting:)` opens a project with films, as the app does it.
  ///
  /// - Parameters:
  ///   - lengths: `[Int]`. How many pictures each film has.
  ///   - selected: `[Int]`. The films that are selected in the list, counted from zero.
  /// - Returns: `(PreviewStage, ProjectWorkspace)`. The window, and what the tests use. One of the
  ///   films can be seen, and stands still.
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  private func list(
    _ lengths: [Int], selecting selected: [Int] = [0]
  ) async throws -> (PreviewStage, ProjectWorkspace) {
    let stage = try await PreviewStage(lengths, left: 80, isFollowing: true)
    let workspace = stage.workspace
    workspace.selection = Set(selected.map { stage.clips[$0].id })
    let states = Observations { (workspace.shown?.name, workspace.preview.visible?.name) }
    for await (chosen, seen) in states where chosen == seen { break }
    return (stage, workspace)
  }

  /// `theLostPlaceBelongsToOneVideo()` fails if a video starts somewhere in its middle, because the
  /// one before it has lost its disk at that place.
  @Test func theLostPlaceBelongsToOneVideo() async throws {
    let (stage, workspace) = try await list([60, 50])
    let (preview, playback) = (workspace.preview, workspace.playback)
    playback.step(by: 30)
    let file = try FileHandle(forWritingTo: stage.places[0])
    try file.truncate(atOffset: try file.seekToEnd() - 1)
    try file.close()
    workspace.media.check()
    for await isGone in Observations({ preview.visible == nil }) where isGone { break }
    workspace.selection = [stage.clips[1].id]
    for await name in Observations({ preview.visible?.name }) where name == "1" { break }
    #expect(playback.time.nanoseconds == 0)
  }

  /// `theListIsPlayedInItsOrder(selected:played:)` fails if a video stays at its end although
  /// another one follows, if this one is played at another speed, or if the wrong one follows.
  ///
  /// If several videos are selected, only these are played. If it is one, the selection moves on
  /// with the video.
  ///
  /// - Parameters:
  ///   - selected: `[Int]`. The videos that are selected, counted from zero.
  ///   - played: `[Int]`. The videos that are seen, in this order.
  /// - Throws: `any Error`. If this Mac cannot write or play the videos.
  @Test(arguments: [([0], [0, 1, 2]), ([], [0, 1, 2]), ([0, 2], [0, 2]), ([2], [2])])
  func theListIsPlayedInItsOrder(selected: [Int], played: [Int]) async throws {
    let (stage, workspace) = try await list([40, 30, 50], selecting: selected)
    let (preview, playback) = (workspace.preview, workspace.playback)
    playback.playForwards()
    playback.playForwards()
    var seen: [String] = []
    for await (name, speed) in Observations({ (preview.visible?.name, playback.speed) }) {
      if let name, name != seen.last { seen.append(name) }
      if speed == 0 { break }
      #expect(speed == 2)
    }
    #expect(seen == played.map { "\($0)" })
    #expect(playback.time == playback.lastTime)
    let last = selected.count == 1 ? [2] : selected
    #expect(workspace.selection == Set(last.map { stage.clips[$0].id }))
  }

  /// `theButtonStaysTheSameBetweenVideos()` fails if the button shows for a moment that nothing is
  /// played, although the next video follows at once, or if it does not show this after the last
  /// one.
  @Test func theButtonStaysTheSameBetweenVideos() async throws {
    let (stage, playback) = try await stage([30, 40])
    let preview = stage.workspace.preview
    preview.prepare(stage.clips[1])
    playback.toggle()
    for await isOver in Observations({ playback.endSpeed != nil }) where isOver { break }
    #expect(playback.speed == 1)
    preview.prepare(nil)
    #expect(playback.speed == 0)
  }

  /// `nothingFollowsUnlessAVideoIsOver()` fails if another video is seen although the user has only
  /// gone to the end of this one, or has played it backwards to its beginning.
  @Test func nothingFollowsUnlessAVideoIsOver() async throws {
    let (stage, workspace) = try await list([40, 30, 50], selecting: [1])
    let playback = workspace.playback
    playback.toggle()
    playback.goToEnd()
    for direction in [1, -1] {
      while playback.isPlaying { try await Task.sleep(for: .milliseconds(1)) }
      try await Task.sleep(for: .milliseconds(200))
      #expect(workspace.shown?.name == "1" && workspace.preview.visible?.name == "1")
      #expect(!playback.isPlaying && !workspace.preview.isOpening, "\(direction)")
      if direction > 0 { playback.playBackwards() }
    }
    #expect(playback.time.nanoseconds == 0)
    withExtendedLifetime(stage) {}
  }

  /// `theNextVideoIsReady()` fails if the user has to wait between two videos, or if a video is
  /// kept ready although it is not needed soon.
  ///
  /// The first one takes four seconds, but only one if it is played fast.
  @Test func theNextVideoIsReady() async throws {
    let (stage, workspace) = try await list([240, 30, 50])
    let (preview, playback) = (workspace.preview, workspace.playback)
    playback.changeSpeed(to: 4)
    playback.toggle()
    for await isPrepared in Observations({ preview.isPrepared }) where isPrepared { break }
    #expect(playback.time.nanoseconds < 2_000_000_000)
    playback.goToStart()
    playback.changeSpeed(to: 1)
    while preview.isPrepared { try await Task.sleep(for: .milliseconds(1)) }
    while playback.time.nanoseconds < 1_000_000_000 {
      #expect(preview.next == nil)
      try await Task.sleep(for: .milliseconds(5))
    }
    for name in ["1", "2"] {
      while preview.next?.screen.state != .showing { try await Task.sleep(for: .milliseconds(5)) }
      #expect(preview.next?.name == name && preview.visible?.name == "0" && !preview.isOpening)
      if name == "1" { workspace.moveClips(at: RangeSet(1..<2), to: 3) }
      while preview.next?.name == "1" { try await Task.sleep(for: .milliseconds(5)) }
    }
    playback.stop()
    while preview.next != nil { try await Task.sleep(for: .milliseconds(5)) }
    playback.toggle()
    while preview.next?.screen.state != .showing { try await Task.sleep(for: .milliseconds(5)) }
    let next = try #require(preview.next)
    while !next.player.pictures.isMoreComing { try await Task.sleep(for: .milliseconds(1)) }
    #expect(preview.next?.id == next.id)
    for await visible in Observations({ preview.visible }) where visible?.name != "0" {
      #expect(visible?.name == "2" && visible?.id == next.id && playback.isPlaying)
      break
    }
    withExtendedLifetime(stage) {}
  }

  /// `theListStopsAtAProblem(isMissing:)` fails if the window tells nothing when the next video
  /// cannot be played, or if the user hears of this before it is needed.
  ///
  /// The button may only change once, when the video before it has ended.
  ///
  /// - Parameter isMissing: `Bool`. If `true`, the file of this video is gone. If `false`, it is
  ///   stored in a way that nobody knows.
  /// - Throws: `any Error`. If this Mac cannot write the videos, or play the first one.
  @Test(arguments: [false, true]) func theListStopsAtAProblem(isMissing: Bool) async throws {
    let (stage, workspace) = try await list([60])
    let (preview, playback) = (workspace.preview, workspace.playback)
    let folder = try TemporaryFolder()
    let place = folder.place.appending(path: "strange.mov")
    if isMissing {
      let identity = MovieIdentity(size: 1, fingerprint: Data())
      let file = MediaReference(place, bookmark: nil, identity: identity)
      workspace.project.change("Add") { $0.clips.append(ProjectClip(file)) }
    } else {
      var video = TestVideo()
      video.add([[1]], lasting: 1000, as: .pictures(width: 320, height: 180))
      try Data(video.bytes).write(to: place)
      workspace.add([place])
      for await isOpen in Observations({ workspace.media.progress == nil }) where isOpen { break }
    }
    playback.toggle()
    let states = Observations {
      (playback.isPlaying, preview.visible != nil, preview.problem != nil)
    }
    var changes: [Bool] = []
    for await (isPlaying, isVisible, isExplained) in states {
      if isPlaying != changes.last { changes.append(isPlaying) }
      if !isVisible { break }
      #expect(!isExplained)
    }
    #expect(changes == [true, false] && !preview.isOpening && !playback.isPossible)
    #expect(workspace.selection == [stage.clips[1].id] && workspace.shown?.name == "strange")
    #expect((preview.problem == nil) == isMissing)
    while !WakefulReasons.now().isEmpty { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `nothingHappensWithoutAVideo()` fails if a key stops the app, or seems to do something,
  /// although there is nothing to play.
  @Test func nothingHappensWithoutAVideo() async throws {
    let (stage, playback) = try await stage()
    await stage.workspace.preview.show(nil)
    for press in [playback.toggle, playback.playForwards, playback.stop, playback.goToEnd] {
      press()
    }
    playback.step(by: 1)
    playback.interrupt(true)
    playback.interrupt(false)
    #expect(!playback.isPossible && !playback.isPlaying)
    #expect([playback.time, playback.lastTime, playback.end].allSatisfy { $0.nanoseconds == 0 })
  }
}
