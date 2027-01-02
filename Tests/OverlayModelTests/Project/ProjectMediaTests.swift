// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import Observation
import OverlayFoundation
import OverlayModel
import Synchronization
import System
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

  /// `video(_:hasPictures:)` creates a short video with telemetry.
  ///
  /// - Parameters:
  ///   - title: `String`. Written into the file. Videos with other titles are other recordings, but
  ///     they are equally large if the titles are equally long.
  ///   - hasPictures: `Bool`. `false` for a file with nothing but telemetry.
  /// - Returns: `[UInt8]`. The whole file.
  private nonisolated static func video(_ title: String, hasPictures: Bool = true) -> [UInt8] {
    var video = TestVideo()
    video.details = .box("udta", .box("name", Array(title.utf8)))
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
  ///   - paths: `[String]`. Their paths inside the folder. Each video has its name as its title.
  ///   - folder: `URL`. The folder.
  /// - Throws: Errors from Foundation if a file cannot be written.
  private func write(_ paths: [String], to folder: URL) throws {
    try write(
      Dictionary(uniqueKeysWithValues: paths.map { ($0, URL(filePath: $0).lastPathComponent) }),
      to: folder)
  }

  /// `write(_:to:)` puts videos into a folder that may have wrong names.
  ///
  /// - Parameters:
  ///   - titles: `[String: String]`. The title of each video, by its path inside the folder.
  ///   - folder: `URL`. The folder.
  /// - Throws: Errors from Foundation if a file cannot be written.
  private func write(_ titles: [String: String], to folder: URL) throws {
    for (path, title) in titles {
      let file = folder.appending(path: path)
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data(Self.video(title)).write(to: file)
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
    let folder = try TemporaryFolder(with: ["notes.txt": ""])
    try write(["GX010010.MP4", "GX010009.MP4", "Trip/GX010001.MP4"], to: folder.place)
    let media = ProjectMedia(of: project)
    media.add([folder.place])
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
      let telemetry = try await video.telemetry.recording()
      #expect(video.movie.tracks.count == 2 && telemetry.streams.count == 1)
    }
  }

  /// `partsBecomeOneRecording()` fails if the user must put together by hand what the camera has
  /// divided, or if a part that is copied later does not find its recording.
  ///
  /// The names of the files are in another order than the recordings. Everything that is added
  /// together is one step for the user.
  @Test func partsBecomeOneRecording() async throws {
    let folder = try TemporaryFolder()
    let ride = TestRecording()
    var lunch = TestRecording()
    lunch.date = ride.date?.advanced(by: .seconds(3600))
    let files = [
      "GX010009.MP4": ride.file(0..<3), "GX020009.MP4": ride.file(3..<6),
      "GX010010.MP4": lunch.file(0..<3), "GX020010.MP4": lunch.file(3..<4),
      "GX030009.MP4": ride.file(6..<7),
    ]
    for (name, content) in files {
      try Data(content).write(to: folder.place.appending(path: name))
    }
    let media = ProjectMedia(of: project)
    media.add([folder.place.appending(path: "GX020009.MP4")])
    await finish(media)
    let first = try #require(project.snapshot.clips.first)
    media.add([folder.place])
    await finish(media)
    let clips = project.snapshot.clips
    #expect(
      clips.map { $0.files.map(\.place.lastPathComponent) } == [
        ["GX010009.MP4", "GX020009.MP4", "GX030009.MP4"], ["GX010010.MP4", "GX020010.MP4"],
      ])
    #expect(clips[0].id == first.id && media.rejected.isEmpty)
    #expect(project.undoManager.undoActionName == "Add 4 Videos")
    project.undoManager.undo()
    #expect(project.snapshot.clips == [first])
  }

  /// `aVideoIsAddedOnlyOnce()` fails if dropping a folder again adds its old videos again, if a
  /// copy of a video is added, or if nothing at all happens because there is no new one.
  @Test func aVideoIsAddedOnlyOnce() async throws {
    let folder = try TemporaryFolder()
    try write(["a.mp4"], to: folder.place)
    let media = ProjectMedia(of: project)
    media.add([folder.place.appending(path: "a.mp4")])
    await finish(media)
    try write(["b.mp4": "b.mp4", "b copy.mp4": "b.mp4", "a copy.mp4": "a.mp4"], to: folder.place)
    media.add([folder.place])
    await finish(media)
    #expect(names == ["a.mp4", "b copy.mp4"] && media.rejected.isEmpty)
    media.add(["a.mp4", "b.mp4"].map { folder.place.appending(path: $0) })
    await finish(media)
    #expect(names == ["a.mp4", "b copy.mp4"])
    #expect(media.rejected.map(\.place.lastPathComponent) == ["a.mp4", "b.mp4"])
    #expect(media.rejected.map { $0.error as? MediaError } == [.alreadyAdded, .alreadyAdded])
  }

  /// `rejectedFilesSayWhy()` fails if one bad file keeps the good ones out, or if the user is not
  /// told what is wrong with it.
  @Test func rejectedFilesSayWhy() async throws {
    let folder = try TemporaryFolder(with: ["b.mp4": "text", "Closed/c.mp4": ""])
    try write(["a.mp4"], to: folder.place)
    try Data(Self.video("", hasPictures: false)).write(
      to: folder.place.appending(path: "sound.mp4"))
    let closed = folder.place.appending(path: "Closed").path(percentEncoded: false)
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: closed)
    defer {
      try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed)
    }
    let media = ProjectMedia(of: project)
    media.add([folder.place])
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

  /// `anEmptyFolderIsExplained()` fails if the user drops a folder without videos, and nothing
  /// happens.
  @Test func anEmptyFolderIsExplained() async throws {
    let folder = try TemporaryFolder(with: ["notes.txt": ""])
    let media = ProjectMedia(of: project)
    media.add([folder.place])
    await finish(media)
    #expect(media.rejected.map(\.place) == [folder.place])
    #expect(media.rejected.map { $0.error as? MediaError } == [.noVideos])
    #expect(!project.undoManager.canUndo)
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
      return MemoryFile(Self.video(place.lastPathComponent))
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
      return MemoryFile(Self.video(place.lastPathComponent))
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
  /// - Returns: `(project: OverlayProject, media: ProjectMedia, isRelocated: Bool)`. The same
  ///   project as somebody sees it later. All its videos were tried. The last part tells whether
  ///   the project should be saved again, because it knows new places.
  private func reopen(
    _ project: OverlayProject
  ) async -> (project: OverlayProject, media: ProjectMedia, isRelocated: Bool) {
    let saved = OverlayProject()
    saved.restore(project.snapshot)
    var isRelocated = false
    saved.noteRelocation = { isRelocated = true }
    let media = ProjectMedia(of: saved)
    media.open()
    await finish(media)
    return (saved, media, isRelocated)
  }

  /// `savedVideosAreOpened()` fails if the videos of a saved project do not come back, although
  /// some were renamed, if the user does not see what is wrong with the others, or if a wrong video
  /// is shown.
  ///
  /// The last video has got the name of another one, which is gone. Finding a file is not a change
  /// that the user has made, so there is nothing to undo.
  @Test func savedVideosAreOpened() async throws {
    let folder = try TemporaryFolder()
    try write(["a.mp4", "b.mp4", "c.mp4", "d.mp4"], to: folder.place)
    let media = ProjectMedia(of: project)
    media.add([folder.place])
    await finish(media)
    try rename("a.mp4", to: "Lunch.mp4", in: folder.place)
    for name in ["b.mp4", "c.mp4"] {
      try FileManager.default.removeItem(at: folder.place.appending(path: name))
    }
    try rename("d.mp4", to: "c.mp4", in: folder.place)
    let saved = await reopen(project)
    let files = saved.project.snapshot.clips.flatMap(\.files)
    #expect(files.map(\.place.lastPathComponent) == ["Lunch.mp4", "b.mp4", "c.mp4", "c.mp4"])
    #expect(files.map(\.id) == project.snapshot.clips.flatMap(\.files).map(\.id))
    #expect(files.map { saved.media.video(for: $0) != nil } == [true, false, false, true])
    let problems = files.map { saved.media.problem(with: $0)?.explanation }
    let expected = [FileError.missing.explanation, MediaError.otherVideo.explanation]
    #expect(problems == [nil] + expected + [nil])
    #expect(!saved.project.undoManager.canUndo && saved.media.rejected.isEmpty)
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

  /// `aVideoIsFollowedForever()` fails if a video is found once, but lost with the next move, if it
  /// can be added a second time under its new name, or if a project is saved every time that it is
  /// opened.
  ///
  /// Here the video is restored from a backup, which makes another file. Then the project is opened
  /// once while nothing has happened, and the video is renamed later.
  @Test func aVideoIsFollowedForever() async throws {
    let folder = try TemporaryFolder()
    try write(["a.mp4"], to: folder.place)
    let media = ProjectMedia(of: project)
    media.add([folder.place])
    await finish(media)
    try FileManager.default.removeItem(at: folder.place.appending(path: "a.mp4"))
    try write(["a.mp4"], to: folder.place)
    let first = await reopen(project)
    let second = await reopen(first.project)
    try rename("a.mp4", to: "Lunch.mp4", in: folder.place)
    let last = await reopen(second.project)
    #expect([first, second, last].map(\.isRelocated) == [true, false, true])
    let clip = try #require(last.project.snapshot.clips.first)
    #expect(clip.name == "Lunch" && clip.files.allSatisfy { last.media.video(for: $0) != nil })
    last.media.add([folder.place])
    await finish(last.media)
    #expect(last.project.snapshot.clips == [clip])
  }

  /// `loseVideos(_:in:)` makes a project whose videos are gone, as if their disk was erased.
  ///
  /// - Parameters:
  ///   - names: `[String]`. The names of the videos, in the order of the alphabet.
  ///   - folder: `URL`. Where they were for a moment, in the folder "Card".
  /// - Returns: `(project: OverlayProject, media: ProjectMedia)`. The project after it was opened
  ///   again.
  /// - Throws: Errors from Foundation if a file cannot be written or removed.
  private func loseVideos(
    _ names: [String], in folder: URL
  ) async throws -> (project: OverlayProject, media: ProjectMedia) {
    let card = folder.appending(path: "Card")
    try write(names, to: card)
    let media = ProjectMedia(of: project)
    media.add([card])
    await finish(media)
    try FileManager.default.removeItem(at: card)
    let lost = await reopen(project)
    #expect(lost.media.missingFiles.count == names.count && !lost.isRelocated)
    return (lost.project, lost.media)
  }

  /// `oneFolderBringsBackEverything()` fails if the user must show the place of every missing
  /// video, if one is not recognised by its new name, or if a wrong one is taken.
  ///
  /// The new places stay, also when the user undoes something from before, and later they are found
  /// again without help.
  @Test func oneFolderBringsBackEverything() async throws {
    let folder = try TemporaryFolder()
    let lost = try await loseVideos(["a.mp4", "b long.mp4", "c.mp4"], in: folder.place)
    let titles = [
      "a.mp4": "a.mp4", "Trip/Lunch.mp4": "b long.mp4", "c.mp4": "x.mp4", "new.mp4": "new.mp4",
    ]
    try write(titles, to: folder.place.appending(path: "Disk"))
    let files = lost.project.snapshot.clips.flatMap(\.files)
    lost.project.change("Reverse") { $0.clips.reverse() }
    lost.media.locate(files[2], at: folder.place.appending(path: "Disk"))
    await finish(lost.media)
    lost.project.undoManager.undo()
    #expect(lost.project.snapshot.clips.map(\.name) == ["a", "Lunch", "c"])
    #expect(lost.media.closedFiles.map(\.id) == [files[2].id])
    #expect(lost.media.rejected.isEmpty && !lost.project.undoManager.canUndo)
    try rename("Disk", to: "Archive", in: folder.place)
    let later = await reopen(lost.project)
    #expect(later.media.closedFiles.map(\.id) == [files[2].id])
  }

  /// `earlierVersionsKnowTheNewPlaces()` fails if the user must look for the same videos again
  /// after going back to an earlier version of the project.
  @Test func earlierVersionsKnowTheNewPlaces() async throws {
    let folder = try TemporaryFolder()
    let lost = try await loseVideos(["a.mp4", "b.mp4"], in: folder.place)
    let earlier = lost.project.snapshot
    try write(["a.mp4", "b.mp4"], to: folder.place.appending(path: "Disk"))
    lost.media.locate(earlier.clips[1].files[0], at: folder.place.appending(path: "Disk"))
    await finish(lost.media)
    let present = lost.project.snapshot
    #expect(present != earlier)
    var count = 0
    lost.project.noteRelocation = { count += 1 }
    lost.project.restore(earlier)
    lost.media.open()
    #expect(lost.project.snapshot == present && count == 1 && lost.media.progress == nil)
  }

  /// `droppedVideosComeBack()` fails if missing videos that are dropped on the window are added a
  /// second time, or if undoing that loses them again.
  @Test func droppedVideosComeBack() async throws {
    let folder = try TemporaryFolder()
    let lost = try await loseVideos(["a.mp4", "b.mp4"], in: folder.place)
    try write(["Trip/a.mp4", "b.mp4", "c.mp4"], to: folder.place.appending(path: "Disk"))
    lost.media.add([folder.place.appending(path: "Disk")])
    await finish(lost.media)
    #expect(lost.project.snapshot.clips.map(\.name) == ["a", "b", "c"])
    #expect(lost.project.undoManager.undoActionName == "Add Video")
    lost.project.undoManager.undo()
    #expect(lost.project.snapshot.clips.map(\.name) == ["a", "b"])
    #expect(lost.media.closedFiles.isEmpty && lost.media.rejected.isEmpty)
  }

  /// `anotherVideoCanTakeThePlace()` fails if the user cannot use an edited version instead of a
  /// missing video, or cannot go back.
  @Test func anotherVideoCanTakeThePlace() async throws {
    let folder = try TemporaryFolder()
    let lost = try await loseVideos(["a.mp4", "b.mp4"], in: folder.place)
    try write(["Edited.mp4"], to: folder.place)
    let clips = lost.project.snapshot.clips
    lost.media.locate(clips[1].files[0], at: folder.place.appending(path: "Edited.mp4"))
    await finish(lost.media)
    #expect(lost.project.snapshot.clips.map(\.name) == ["a", "Edited"])
    #expect(lost.project.snapshot.clips.map(\.id) == clips.map(\.id))
    #expect(lost.media.closedFiles == clips[0].files && lost.media.rejected.isEmpty)
    #expect(lost.project.undoManager.undoActionName == "Replace Video")
    lost.project.undoManager.undo()
    #expect(lost.project.snapshot.clips == clips && lost.media.closedFiles.count == 2)
  }

  /// `aSearchWithoutResultSaysWhy()` fails if the user looks for a missing video in the wrong
  /// place, and nothing happens, or if a video is used that only happens to be equally large.
  ///
  /// The user is not told about other files in a folder, because they do not matter.
  @Test func aSearchWithoutResultSaysWhy() async throws {
    let damaged = ["damaged.mp4": "text", "Disk/other.mp4": "text"]
    let folder = try TemporaryFolder(with: damaged)
    let lost = try await loseVideos(["a.mp4"], in: folder.place)
    try write(["Disk/x.mp4", "open.mp4"], to: folder.place)
    lost.media.add([folder.place.appending(path: "open.mp4")])
    await finish(lost.media)
    let clips = lost.project.snapshot.clips
    for name in ["Disk", "open.mp4", "damaged.mp4"] {
      lost.media.locate(clips[0].files[0], at: folder.place.appending(path: name))
      await finish(lost.media)
    }
    #expect(lost.project.snapshot.clips == clips)
    let names = lost.media.rejected.map(\.place.lastPathComponent)
    #expect(names == ["Disk", "open.mp4", "damaged.mp4"])
    let expected = [
      MediaError.noMissingVideos.explanation, MediaError.alreadyAdded.explanation,
      MovieError.notAMovie.explanation,
    ]
    #expect(lost.media.rejected.map(\.error.explanation) == expected)
  }

  /// `connectedDisksBringVideosBack()` fails if a missing video stays closed although its file is
  /// there again.
  @Test func connectedDisksBringVideosBack() async throws {
    let folder = try TemporaryFolder()
    let lost = try await loseVideos(["a.mp4", "b.mp4"], in: folder.place)
    try write(["Card/a.mp4"], to: folder.place)
    lost.media.retry()
    await finish(lost.media)
    #expect(lost.media.closedFiles.map(\.place.lastPathComponent) == ["b.mp4"])
  }

  /// `aRemovedDiskIsNoticed()` fails if a video still seems to be open although its disk is gone,
  /// if another one is closed because of that, or if it does not come back together with the disk.
  ///
  /// One more disk does not answer at all, and nobody must wait for it, although its video comes
  /// first. macOS can tell about several disks at once. Each video must be opened only once
  /// nevertheless. A player has to learn that this has happened, because it still uses the old
  /// file.
  @Test func aRemovedDiskIsNoticed() async throws {
    let removed = Mutex(false)
    let opened = Mutex<[String]>([])
    let sleepy = SleepyFile(MemoryFile(Self.video("a.mp4")))
    let loader = VideoLoader { (place) async throws(FileError) in
      let name = place.lastPathComponent
      opened.withLock { $0.append(name) }
      if name == "a.mp4" { return sleepy }
      if name == "b.mp4", removed.withLock({ $0 }) { throw .missing }
      let content = Self.video(name)
      return MemoryFile(size: content.count) { (part) throws(FileError) in
        if name == "b.mp4", removed.withLock({ $0 }) { throw .unreadable(.ioError) }
        return Array(content[part])
      }
    }
    let media = ProjectMedia(of: project, loader: loader)
    media.add(["a.mp4", "b.mp4", "c.mp4"].map { URL(filePath: "/videos/\($0)") })
    await finish(media)
    let files = project.snapshot.clips.flatMap(\.files)
    let openings = files.map(media.opening)
    #expect(Set(openings).count == 3 && !openings.contains(nil))
    media.check()
    for _ in 0..<1000 { await Task.yield() }
    #expect(files.map(media.opening) == openings && media.progress == nil)

    removed.withLock { $0 = true }
    sleepy.fallAsleep()
    for _ in 0..<2 { media.check() }
    for await count in Observations({ media.missingFiles.count }) where count > 0 { break }
    #expect(media.closedFiles == [files[1]])
    #expect(
      media.problem(with: files[1])?.explanation == MovieError.unreadable(.missing).explanation)
    removed.withLock { $0 = false }
    while sleepy.waitingCount < 2 { await Task.yield() }
    sleepy.wakeUp()
    media.retry()
    await finish(media)
    let later = files.map(media.opening)
    #expect([later[0], later[2]] == [openings[0], openings[2]])
    #expect(later[1] != nil && later[1] != openings[1])
    #expect(opened.withLock { $0.count { $0 == "b.mp4" } } == 3)
  }

  /// `anEjectedDiskIsLetGo()` fails if a disk cannot be ejected because the app still has a file
  /// there, if videos on other disks are closed too, or if one of them does not come back.
  ///
  /// The user has removed one of the videos from the project. It is still open, because this can be
  /// undone.
  @Test func anEjectedDiskIsLetGo() async throws {
    let card = try #require(Disk(of: URL(filePath: "/dev/null")))
    let loader = VideoLoader { (place) async throws(FileError) in
      let name = place.lastPathComponent
      return MemoryFile(Self.video(name), on: name == "b.mp4" ? nil : card)
    }
    let media = ProjectMedia(of: project, loader: loader)
    media.add(["a.mp4", "b.mp4", "c.mp4"].map { URL(filePath: "/videos/\($0)") })
    await finish(media)
    let files = project.snapshot.clips.flatMap(\.files)
    let other = media.opening(of: files[1])
    weak let removed = media.video(for: files[2])?.movie.file as? MemoryFile
    #expect(removed != nil)
    project.change("Remove") { $0.clips.removeLast() }
    media.letGo(of: card)
    #expect(files.map { media.video(for: $0) != nil } == [false, true, false] && removed == nil)
    #expect(media.missingFiles == [files[0]] && media.progress == nil)
    #expect(media.problem(with: files[0]) as? MediaError == .ejected)
    project.undoManager.undo()
    media.retry()
    await finish(media)
    #expect(media.closedFiles.isEmpty && media.opening(of: files[1]) == other)
  }

  /// `aCancelledVideoCanBeOpenedLater()` fails if the user cannot see that a video is closed after
  /// cancelling, if the app opens it anyway, or if it stays closed forever.
  ///
  /// Of another video, the user must still learn that it is missing.
  @Test func aCancelledVideoCanBeOpenedLater() async throws {
    let isSlow = Mutex(true)
    let loader = VideoLoader { (place) async throws(FileError) in
      let name = place.lastPathComponent
      if name == "missing.mp4" { throw .missing }
      if name == "slow.mp4", isSlow.withLock({ $0 }) {
        do { try await Task.sleep(for: .seconds(3600)) } catch { throw .cancelled }
      }
      return MemoryFile(Self.video(name))
    }
    let files = [try await reference("slow.mp4"), try await reference("missing.mp4")]
    project.change("Add") { $0.clips = files.map(ProjectClip.init) }
    let media = ProjectMedia(of: project, loader: loader)
    media.open()
    while media.missingFiles.isEmpty { await Task.yield() }
    #expect(media.problem(with: files[0]) == nil && media.progress != nil)
    media.cancel()
    #expect(media.problem(with: files[0]) as? MediaError == .notOpened)
    #expect(media.missingFiles == [files[1]])
    isSlow.withLock { $0 = false }
    media.retry()
    await finish(media)
    #expect(media.closedFiles == files)
    media.open()
    await finish(media)
    #expect(media.closedFiles == [files[1]] && media.problem(with: files[0]) == nil)
  }

  /// `reference(_:)` describes a video that is not on a disk.
  ///
  /// - Parameter name: `String`. The name of its file, which is also its title.
  /// - Returns: `MediaReference`. Without a bookmark.
  /// - Throws: `MovieError` if the invented video is damaged.
  private func reference(_ name: String) async throws -> MediaReference {
    let identity = try await MovieFile(MemoryFile(Self.video(name))).identity
    return MediaReference(URL(filePath: "/videos/\(name)"), bookmark: nil, identity: identity)
  }

  /// `openVideosStayOpen()` fails if going back to an earlier version of a project reads all videos
  /// again, or if adding a folder does.
  @Test func openVideosStayOpen() async throws {
    let opened = Mutex<[String]>([])
    let loader = VideoLoader { (place) async throws(FileError) in
      opened.withLock { $0.append(place.lastPathComponent) }
      return MemoryFile(Self.video(place.lastPathComponent))
    }
    let media = ProjectMedia(of: project, loader: loader)
    for _ in 0..<2 {
      media.add([URL(filePath: "/videos/a.mp4")])
      await finish(media)
    }
    let new = try await reference("b.mp4")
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
