// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing
import UniformTypeIdentifiers

/// `FileSearchTests` guards that a dropped folder gives exactly the files that the user expects.
@Suite(.timeLimit(.minutes(1))) struct FileSearchTests {
  /// `search` looks for the videos that cameras write.
  ///
  /// `FileSearch`. The same kinds as in the app.
  private let search = FileSearch([.mpeg4Movie, .quickTimeMovie])

  /// `paths(_:in:)` makes it easy to compare what was found.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. What was found.
  ///   - root: `URL`. The folder that holds everything.
  /// - Returns: `[String]`. The path of each one inside the folder.
  /// - Throws: `ExpectationFailedError`, if the folder is gone.
  private func paths(_ places: [URL], in root: URL) throws -> [String] {
    let start = try #require(try root.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath)
    return places.map { $0.path(percentEncoded: false).replacing(start + "/", with: "") }
  }

  /// `aFolderShowsItsVideos()` fails if a video is overlooked, if something else is taken for one,
  /// or if the order differs from the one in the Finder.
  ///
  /// The low-resolution copies and small pictures of a GoPro lie beside its videos, and a memory
  /// card for the Mac holds a hidden file for each one. Projects and apps are folders too. A link
  /// leads to a video that is somewhere else, perhaps where the app may not read.
  @Test func aFolderShowsItsVideos() async throws {
    let files = [
      "Trip 10/a.mp4", "Trip 2/GX010002.MP4", "Trip 2/GX010001.MP4", "Trip 2/GL010001.LRV",
      "Trip 2/GX010001.THM", "Trip 2/._GX010001.MP4", "Trip 2/.old/b.mp4", "Trip 2/Extra/c.m4v",
      "Clip 9.mov", "clip 10.mov", "notes.txt", "video", "Ride.quickoverlay/d.mp4",
      "Viewer.app/Contents/e.mp4", "Folder.mp4/notes.txt",
    ]
    try await TemporaryFolder.use(with: Dictionary(files.map { ($0, "") }) { $1 }) { root in
      try FileManager.default.createSymbolicLink(
        at: root.appending(path: "Link.mov"),
        withDestinationURL: root.appending(path: "Clip 9.mov"))
      let findings = await search.files(in: [root])
      #expect(findings.problems.isEmpty)
      let found = try paths(findings.files, in: root)
      #expect(
        found == [
          "Clip 9.mov", "clip 10.mov", "Trip 2/Extra/c.m4v", "Trip 2/GX010001.MP4",
          "Trip 2/GX010002.MP4", "Trip 10/a.mp4",
        ])
    }
  }

  /// `chosenFilesAreNeverLeftOut()` fails if the app ignores a file that the user has pointed to,
  /// because of its name, or because it is gone.
  ///
  /// The user would never learn why nothing happens. An app or a project is a file for the user, so
  /// nothing is taken out of it.
  @Test func chosenFilesAreNeverLeftOut() async throws {
    let files = ["b.LRV": "", "a.txt": "", "Folder/x.txt": "", "Viewer.app/Contents/e.mp4": ""]
    try await TemporaryFolder.use(with: files) { root in
      let places = ["b.LRV", "missing.mp4", "a.txt", "Folder", "Viewer.app"]
        .map { root.appending(path: $0) }
      let web = try #require(URL(string: "https://example.com/video.mp4"))
      let findings = await search.files(in: places + [web])
      #expect(findings.problems.isEmpty)
      #expect(
        Set(findings.files.map(\.lastPathComponent)) == [
          "Viewer.app", "a.txt", "b.LRV", "missing.mp4", "video.mp4",
        ])
      #expect(findings.files.contains(web))
    }
  }

  /// `everythingIsFoundOnce()` fails if a video appears twice, because the user has chosen it
  /// together with its folder, by another way, or with other capital letters.
  @Test func everythingIsFoundOnce() async throws {
    let files = ["Card/a.mp4": "", "Card/Inside/b.mp4": "", "c.mp4": ""]
    try await TemporaryFolder.use(with: files) { root in
      let card = root.appending(path: "Card")
      let link = root.appending(path: "Link")
      try FileManager.default.createSymbolicLink(at: link, withDestinationURL: card)
      let places = [
        card.appending(path: "Inside/b.mp4"), card.appending(path: "a.mp4"), card,
        card.appending(path: "Inside"), link, link.appending(path: "a.mp4"),
        root.appending(path: "card/A.MP4"), root.appending(path: "Card/../c.mp4"),
        root.appending(path: "c.mp4"),
      ]
      let findings = await search.files(in: places)
      #expect(
        try paths(findings.files, in: root) == ["c.mp4", "Card/a.mp4", "Card/Inside/b.mp4"])
    }
  }

  /// `chosenOrderDoesNotMatter()` fails if the same videos end up in another order when the user
  /// selects them in another way.
  @Test func chosenOrderDoesNotMatter() async throws {
    let names = ["GX010002.MP4", "GX010010.MP4", "GX010009.MP4", "Trip/GX010001.MP4"]
    try await TemporaryFolder.use(with: Dictionary(names.map { ($0, "") }) { $1 }) { root in
      let places = names.map { root.appending(path: $0) }
      let first = await search.files(in: places).files
      let second = await search.files(in: places.reversed()).files
      #expect(first == second)
      let found = try paths(first, in: root)
      #expect(found == names.sorted(using: .localizedStandard))
    }
  }

  /// `videosCanBeFoundByTheirSize()` fails if the app must open every video on a disk to find one
  /// that has another name now, or if a file is ignored that the user has pointed to.
  @Test func videosCanBeFoundByTheirSize() async throws {
    let files = ["a.mp4": "1", "b.mp4": "12", "Trip/c.mp4": "123", "Trip/d.txt": "12", "e.mp4": ""]
    try await TemporaryFolder.use(with: files) { root in
      let findings = await search.files(in: [root], ofSizes: [2, 3])
      let found = try paths(findings.files, in: root)
      #expect(found == ["b.mp4", "Trip/c.mp4"] && findings.chosen.isEmpty)
      let places = ["a.mp4", "Trip"].map { root.appending(path: $0) }
      let mixed = await search.files(in: places, ofSizes: [3])
      #expect(try paths(mixed.files, in: root) == ["a.mp4", "Trip/c.mp4"])
      #expect(try paths(Array(mixed.chosen), in: root) == ["a.mp4"])
    }
  }

  /// `closedFoldersAreReported()` fails if a folder that cannot be read hides the others, or if
  /// nobody learns about it.
  @Test func closedFoldersAreReported() async throws {
    let files = ["Card/Closed/a.mp4": "", "Card/b.mp4": ""]
    try await TemporaryFolder.use(with: files) { root in
      let closed = root.appending(path: "Card/Closed").path(percentEncoded: false)
      try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: closed)
      defer {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: closed)
      }
      let findings = await search.files(in: [root])
      #expect(try paths(findings.files, in: root) == ["Card/b.mp4"])
      #expect(try paths(Array(findings.problems.keys), in: root) == ["Card/Closed"])
      #expect(Array(findings.problems.values) == [.forbidden])
    }
  }

  /// `aCancelledSearchEnds()` fails if the app goes on reading a whole disk after the user has
  /// closed the window.
  @Test func aCancelledSearchEnds() async throws {
    let files = Dictionary(uniqueKeysWithValues: (0..<50).map { ("\($0)/a.mp4", "") })
    try await TemporaryFolder.use(with: files) { root in
      let task = Task {
        unsafe withUnsafeCurrentTask { unsafe $0?.cancel() }
        return await search.files(in: [root]).files.count
      }
      #expect(await task.value == 0)
    }
  }
}
