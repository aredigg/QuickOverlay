// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import OverlayFoundation
import OverlayModel
import Synchronization
import Telemetry
import TestSupport
import Testing

@testable import OverlayInterface

/// This extension guards what happens if the disk of a video rests, is gone, or is ejected.
extension PlaybackTests {
  /// `Moment` is what the window does when the user ejects the disk.
  ///
  /// ## Purpose
  ///
  /// Each time, somebody else holds on to the video.
  enum Moment: CaseIterable {
    /// `playing` means that the video is played.
    case playing

    /// `hidden` means that the video is played, but nobody can see the window any more.
    case hidden

    /// `unseen` means that nobody could see the window since it was opened. So the video waits for
    /// its first picture to be seen.
    case unseen

    /// `opening` means that the video is just being opened.
    case opening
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

  /// `aDiskCanBeEjected(while:)` fails if the user cannot eject a disk because one of its videos is
  /// open, or if the video does not come back to its place together with the disk.
  ///
  /// It also fails if the video is closed although another disk is ejected.
  ///
  /// - Parameter moment: `Moment`. What the window does meanwhile.
  /// - Throws: `any Error`. If this Mac cannot make a disk, or if it cannot write the films.
  @Test(arguments: Moment.allCases) func aDiskCanBeEjected(while moment: Moment) async throws {
    let card = try await TestDisk()
    let stage = try await PreviewStage([120, 60], left: 80, in: card.place)
    let (workspace, preview) = (stage.workspace, stage.workspace.preview)
    let playback = workspace.playback
    if moment == .unseen { stage.hide() }
    let work = Task.immediate { await preview.show(stage.clips[0]) }
    switch moment {
    case .opening: #expect(preview.isOpening && preview.next == nil)
    case .unseen: for await isOpen in Observations({ preview.next != nil }) where isOpen { break }
    case .playing, .hidden:
      await work.value
      preview.prepare(stage.clips[1])
      playback.step(by: 30)
      playback.toggle()
      for await time in Observations({ playback.time.nanoseconds }) where time > 600_000_000 {
        break
      }
      workspace.letGo(of: try #require(Disk(of: URL(filePath: "/dev/null"))))
      #expect(preview.visible != nil && playback.isPlaying)
      if moment == .hidden { stage.hide() }
    }
    let watcher = EjectionWatcher { workspace.letGo(of: $0) }
    #expect(try await card.eject())
    #expect(watcher != nil && Disk(of: card.place) == nil && preview.visible == nil)
    #expect(workspace.media.missingFiles.count == 2 && !playback.isPlaying)
    work.cancel()
    guard moment == .playing else { return }
    try await card.connect()
    workspace.media.retry()
    for await isOpen in Observations({ workspace.media.missingFiles.isEmpty }) where isOpen {
      break
    }
    await preview.show(stage.clips[0])
    #expect(preview.visible?.name == "0" && playback.time.nanoseconds > 600_000_000)
    #expect(!playback.isPlaying && preview.problem == nil)
  }
}
