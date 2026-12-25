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

/// `ProjectMediaTests` guards that every video that the user adds ends up in the project, or that
/// the user learns why it does not.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ProjectMediaTests {
  /// `project` is an empty project.
  ///
  /// `OverlayProject`. Each test has its own.
  private let project = OverlayProject()

  /// `video(hasPictures:)` creates a short video with telemetry.
  ///
  /// - Parameter hasPictures: `Bool`. `false` for a file with nothing but telemetry.
  /// - Returns: `[UInt8]`. The whole file.
  private nonisolated static func video(hasPictures: Bool = true) -> [UInt8] {
    var video = TestVideo()
    if hasPictures {
      video.add([[1], [2], [3]], lasting: 1000, as: .pictures(width: 1920, height: 1080))
    }
    let piece: [UInt8] = .gpmf(
      "DEVC", holding: .gpmf("DVID", "L", [UInt32(1)]),
      .gpmf("STRM", holding: .gpmf("HEAT", "B", [UInt8(1), 2, 3])))
    video.add([piece], lasting: 1000, as: TestTrack())
    return video.bytes
  }

  /// `write(_:to:)` puts videos into a folder.
  ///
  /// - Parameters:
  ///   - names: `[String]`. Their paths inside the folder.
  ///   - folder: `URL`. The folder.
  /// - Throws: Errors from Foundation if a file cannot be written.
  private func write(_ names: [String], to folder: URL) throws {
    for name in names {
      let file = folder.appending(path: name)
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(Self.video()).write(to: file)
    }
  }

  /// `finish(_:)` waits until nothing is being opened any more.
  ///
  /// - Parameter media: `ProjectMedia`. Opens files.
  private func finish(_ media: ProjectMedia) async {
    for await isReady in Observations({ media.progress == nil }) where isReady { return }
  }

  /// `names` are the names of the videos in the project.
  ///
  /// `[String]`. In the order of the project.
  private var names: [String] {
    project.snapshot.clips.flatMap(\.files).map(\.place.lastPathComponent)
  }

  /// `aFolderIsAddedInOneStep()` fails if a video is missing or in the wrong place, if the user
  /// must undo each one by itself, or if redoing brings back a video that is closed.
  @Test func aFolderIsAddedInOneStep() async throws {
    try await TemporaryFolder.use(with: ["notes.txt": ""]) { folder in
      try write(["GX010010.MP4", "GX010009.MP4", "Trip/GX010001.MP4"], to: folder)
      let media = ProjectMedia(of: project)
      media.add([folder])
      await finish(media)
      let expected = ["GX010009.MP4", "GX010010.MP4", "GX010001.MP4"]
      #expect(names == expected && media.rejected.isEmpty)
      #expect(project.undoManager.undoActionName == "Add 3 Videos")
      project.undoManager.undo()
      #expect(names.isEmpty)
      project.undoManager.redo()
      #expect(names == expected)
      for file in project.snapshot.clips.flatMap(\.files) {
        let video = try #require(media.video(for: file))
        #expect(video.movie.tracks.count == 2 && video.telemetry.streams.count == 1)
      }
    }
  }

  /// `aVideoIsAddedOnlyOnce()` fails if dropping a folder again adds its old videos again, or if
  /// nothing at all happens because there is no new one.
  @Test func aVideoIsAddedOnlyOnce() async throws {
    try await TemporaryFolder.use { folder in
      try write(["a.mp4"], to: folder)
      let media = ProjectMedia(of: project)
      media.add([folder.appending(path: "a.mp4")])
      await finish(media)
      try write(["b.mp4"], to: folder)
      media.add([folder])
      await finish(media)
      #expect(names == ["a.mp4", "b.mp4"] && media.rejected.isEmpty)
      media.add([folder.appending(path: "b.mp4")])
      await finish(media)
      #expect(names == ["a.mp4", "b.mp4"])
      #expect(media.rejected.map(\.place.lastPathComponent) == ["b.mp4"])
      #expect(media.rejected.map { $0.error as? MediaError } == [.alreadyAdded])
    }
  }

  /// `rejectedFilesSayWhy()` fails if one bad file keeps the good ones out, or if the user is not
  /// told what is wrong with it.
  @Test func rejectedFilesSayWhy() async throws {
    try await TemporaryFolder.use(with: ["b.mp4": "text", "Closed/c.mp4": ""]) { folder in
      try write(["a.mp4"], to: folder)
      try Data(Self.video(hasPictures: false)).write(to: folder.appending(path: "sound.mp4"))
      let closed = folder.appending(path: "Closed").path(percentEncoded: false)
      try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: closed)
      defer {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed)
      }
      let media = ProjectMedia(of: project)
      media.add([folder])
      await finish(media)
      #expect(names == ["a.mp4"])
      #expect(media.rejected.map(\.place.lastPathComponent) == ["Closed", "b.mp4", "sound.mp4"])
      let problems = media.rejected.map { $0.error.explanation?.problem }
      #expect(
        problems == [
          MediaError.closedFolder.explanation?.problem, MovieError.notAMovie.explanation?.problem,
          MediaError.noPictures.explanation?.problem,
        ])
    }
  }

  /// `anEmptyFolderIsExplained()` fails if the user drops a folder without videos, and nothing
  /// happens.
  @Test func anEmptyFolderIsExplained() async throws {
    try await TemporaryFolder.use(with: ["notes.txt": ""]) { folder in
      let media = ProjectMedia(of: project)
      media.add([folder])
      await finish(media)
      #expect(media.rejected.map(\.place) == [folder])
      #expect(media.rejected.map { $0.error as? MediaError } == [.noVideos])
      #expect(!project.undoManager.canUndo)
    }
  }

  /// `cancellingAddsNothing()` fails if some of the videos stay after the user has cancelled, if
  /// the window still shows that it is working, or if nothing can be added afterwards.
  @Test func cancellingAddsNothing() async {
    let isSlow = Mutex(true)
    let opened = Mutex(0)
    let loader = VideoLoader { (place) async throws(FileError) in
      if place.lastPathComponent == "b.mp4", isSlow.withLock({ $0 }) {
        do { try await Task.sleep(for: .seconds(3600)) } catch { throw .cancelled }
      }
      opened.withLock { $0 += 1 }
      return MemoryFile(Self.video())
    }
    let media = ProjectMedia(of: project, loader: loader)
    let places = ["a.mp4", "b.mp4"].map { URL(filePath: "/videos/\($0)") }
    media.add(places)
    while opened.withLock({ $0 }) == 0 { await Task.yield() }
    #expect(media.progress?.summary(of: \.totalFileCount) == 2)
    media.cancel()
    #expect(media.progress == nil)
    isSlow.withLock { $0 = false }
    media.add([places[1]])
    await finish(media)
    #expect(names == ["b.mp4"] && media.rejected.isEmpty)
  }

  /// `laterFilesWaitForTheirTurn()` fails if files that are dropped while others are being opened
  /// get lost, or come before them.
  @Test func laterFilesWaitForTheirTurn() async {
    let isSlow = Mutex(true)
    let loader = VideoLoader { (place) async throws(FileError) in
      while place.lastPathComponent == "z.mp4", isSlow.withLock({ $0 }) { await Task.yield() }
      return MemoryFile(Self.video())
    }
    let media = ProjectMedia(of: project, loader: loader)
    media.add([URL(filePath: "/videos/z.mp4")])
    media.add([URL(filePath: "/videos/a.mp4")])
    for _ in 0..<1000 { await Task.yield() }
    #expect(names.isEmpty && media.progress != nil)
    isSlow.withLock { $0 = false }
    await finish(media)
    #expect(names == ["z.mp4", "a.mp4"])
  }

  /// `reopen(_:)` does what closing and opening a project do.
  ///
  /// - Parameter project: `OverlayProject`. The project that is saved.
  /// - Returns: `(project: OverlayProject, media: ProjectMedia)`. The same project as somebody sees
  ///   it later. All its videos were tried.
  private func reopen(
    _ project: OverlayProject
  ) async -> (project: OverlayProject, media: ProjectMedia) {
    let saved = OverlayProject()
    saved.restore(project.snapshot)
    let media = ProjectMedia(of: saved)
    media.open()
    await finish(media)
    return (saved, media)
  }

  /// `savedVideosAreOpened()` fails if the videos of a saved project do not come back, although
  /// some were renamed, or if the user does not see which one is missing.
  ///
  /// The last video has got the name of another one, which is gone. Both then lead to the same
  /// file. Finding a file is not a change that the user has made, so there is nothing to undo.
  @Test func savedVideosAreOpened() async throws {
    try await TemporaryFolder.use { folder in
      try write(["a.mp4", "b.mp4", "c.mp4", "d.mp4"], to: folder)
      let media = ProjectMedia(of: project)
      media.add([folder])
      await finish(media)
      try rename("a.mp4", to: "Lunch.mp4", in: folder)
      for name in ["b.mp4", "c.mp4"] {
        try FileManager.default.removeItem(at: folder.appending(path: name))
      }
      try rename("d.mp4", to: "c.mp4", in: folder)
      let saved = await reopen(project)
      let files = saved.project.snapshot.clips.flatMap(\.files)
      #expect(files.map(\.place.lastPathComponent) == ["Lunch.mp4", "b.mp4", "c.mp4", "c.mp4"])
      #expect(files.map(\.id) == project.snapshot.clips.flatMap(\.files).map(\.id))
      #expect(files.map { saved.media.video(for: $0) != nil } == [true, false, true, true])
      #expect(files.map(saved.media.problem) == [nil, .unreadable(.missing), nil, nil])
      #expect(!saved.project.undoManager.canUndo && saved.media.rejected.isEmpty)
    }
  }

  /// `rename(_:to:in:)` renames a file.
  ///
  /// - Parameters:
  ///   - old: `String`. Its name.
  ///   - new: `String`. Its new name.
  ///   - folder: `URL`. Where it is.
  /// - Throws: Errors from Foundation if there is no such file.
  private func rename(_ old: String, to new: String, in folder: URL) throws {
    try FileManager.default.moveItem(
      at: folder.appending(path: old), to: folder.appending(path: new))
  }

  /// `aVideoIsFollowedForever()` fails if a video is found once, but lost with the next move, or if
  /// it can be added a second time under its new name.
  ///
  /// Here it is restored from a backup, which makes another file. Then the project is opened once
  /// while nothing has happened, and the video is renamed later.
  @Test func aVideoIsFollowedForever() async throws {
    try await TemporaryFolder.use { folder in
      try write(["a.mp4"], to: folder)
      let media = ProjectMedia(of: project)
      media.add([folder])
      await finish(media)
      try FileManager.default.removeItem(at: folder.appending(path: "a.mp4"))
      try write(["a.mp4"], to: folder)
      let second = await reopen(await reopen(project).project)
      try rename("a.mp4", to: "Lunch.mp4", in: folder)
      let last = await reopen(second.project)
      let clip = try #require(last.project.snapshot.clips.first)
      #expect(clip.name == "Lunch" && clip.files.allSatisfy { last.media.video(for: $0) != nil })
      last.media.add([folder])
      await finish(last.media)
      #expect(last.project.snapshot.clips == [clip])
    }
  }

  /// `openVideosStayOpen()` fails if going back to an earlier version of a project reads all videos
  /// again.
  @Test func openVideosStayOpen() async {
    let opened = Mutex<[String]>([])
    let loader = VideoLoader { (place) async throws(FileError) in
      opened.withLock { $0.append(place.lastPathComponent) }
      return MemoryFile(Self.video())
    }
    let media = ProjectMedia(of: project, loader: loader)
    media.add([URL(filePath: "/videos/a.mp4")])
    await finish(media)
    let new = MediaReference(URL(filePath: "/videos/b.mp4"), bookmark: nil)
    project.change("Add") { $0.clips.append(ProjectClip(new)) }
    media.open()
    await finish(media)
    #expect(opened.withLock { $0 } == ["a.mp4", "b.mp4"] && media.video(for: new) != nil)
    #expect(project.snapshot.clips.map(\.name) == ["a", "b"])
    media.open()
    #expect(media.progress == nil)
  }

  /// `closingTheWindowStopsTheWork()` fails if the app goes on reading a slow disk for a project
  /// that is closed, or if the project stays in memory because of it.
  @Test func closingTheWindowStopsTheWork() async {
    let events = Mutex<[String]>([])
    let loader = VideoLoader { (_) async throws(FileError) in
      events.withLock { $0.append("start") }
      do {
        try await Task.sleep(for: .seconds(3600))
      } catch {
        events.withLock { $0.append("end") }
      }
      throw .cancelled
    }
    var media: ProjectMedia? = ProjectMedia(of: project, loader: loader)
    media?.add([URL(filePath: "/videos/a.mp4")])
    while events.withLock({ $0 }) != ["start"] { await Task.yield() }
    weak let remaining = media
    media = nil
    #expect(remaining == nil)
    while events.withLock({ $0 }) != ["start", "end"] { await Task.yield() }
  }
}
