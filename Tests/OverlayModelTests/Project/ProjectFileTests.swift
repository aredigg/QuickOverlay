// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import OverlayModel
import TestSupport
import Testing

/// `ProjectFileTests` guards the user's work: what is saved must be there again later.
@Suite struct ProjectFileTests {
  /// `package(_:)` creates a project that somebody else has written.
  ///
  /// - Parameter text: `String`. The content of the only file inside.
  /// - Returns: `FileWrapper`. A folder that looks like one file to the user.
  private func package(_ text: String) -> FileWrapper {
    let content = FileWrapper(regularFileWithContents: Data(text.utf8))
    return FileWrapper(directoryWithFileWrappers: ["Project.json": content])
  }

  /// `aProjectComesBackAsItWas()` fails if something is lost or mixed up between saving and
  /// opening.
  ///
  /// The places in the videos belong to it too.
  @Test @MainActor func aProjectComesBackAsItWas() async throws {
    let folder = try TemporaryFolder(with: ["a.mp4": "", "b.mp4": ""])
    let bookmark = try #require(await FileBookmark(folder.place.appending(path: "a.mp4")))
    let identity = MovieIdentity(size: 7, fingerprint: Data([1, 2, 3]))
    let work = OverlayProject()
    let clips = [("a.mp4", bookmark), ("Øvre Årdal 100%.mp4", nil)].map { name, bookmark in
      ProjectClip(
        MediaReference(folder.place.appending(path: name), bookmark: bookmark, identity: identity))
    }
    work.change("Add") { $0.clips = clips }
    for (number, clip) in clips.enumerated() {
      work.note(clip.id, at: VideoTime(nanoseconds: 3_600_000_000_001 + Int64(number)))
    }
    let project = work.snapshot
    let place = folder.place.appending(path: "Trip.quickoverlay")
    try ProjectFile(project).package().write(to: place, originalContentsURL: nil)
    let saved = try ProjectFile(FileWrapper(url: place, options: .immediate))
    #expect(saved.project == project && saved.project.seen == clips[1].id)
  }

  /// `earlierProjectsStayReadable()` fails if a project from an earlier version of the app cannot
  /// be opened any more, or if it looks different after it is saved again.
  ///
  /// If this fails, the format has changed. Do not change the text here. Increase the version, and
  /// teach the app to read both.
  @Test func earlierProjectsStayReadable() throws {
    let text = """
      {
        "project" : {
          "clips" : [
            {
              "files" : [
                {
                  "id" : "0B0A5C0E-3F39-4A57-9D0A-6B8C3A1D2E4F",
                  "identity" : {
                    "fingerprint" : "AQID",
                    "size" : 4003187712
                  },
                  "place" : "file:///videos/GX010001.MP4"
                }
              ],
              "id" : "5C1D7E2A-8B4F-4E6D-A1C3-9F0E2B7D6A58"
            }
          ]
        },
        "version" : 1
      }
      """
    let project = try ProjectFile(package(text)).project
    let saved = try ProjectFile(project).package().fileWrappers?["Project.json"]
    #expect(saved?.regularFileContents.map { String(decoding: $0, as: UTF8.self) } == text)
    let clips = project.clips
    #expect(clips.map(\.id.uuidString) == ["5C1D7E2A-8B4F-4E6D-A1C3-9F0E2B7D6A58"])
    let files = clips.flatMap(\.files)
    #expect(files.map(\.id.uuidString) == ["0B0A5C0E-3F39-4A57-9D0A-6B8C3A1D2E4F"])
    #expect(files.map(\.place) == [URL(filePath: "/videos/GX010001.MP4")])
  }

  /// `unreadableProjectsSayWhy(_:_:)` fails if the user is told that a project is damaged although
  /// only the app is too old, or if a damaged project opens as an empty one.
  ///
  /// The empty one would be saved over the damaged one, which somebody could perhaps still repair.
  ///
  /// - Parameters:
  ///   - text: `String`. What is in the file.
  ///   - reason: `ProjectFileError`. What the user should read.
  @Test(
    arguments: [
      (#"{ "version" : 2, "project" : { "clips" : [ { "sound" : 1 } ] } }"#, .newer),
      (#"{ "version" : 1, "project" : { "clips" : [ { "sound" : 1 } ] } }"#, .damaged),
      (#"{ "version" : 1 }"#, .damaged), (#"{ "project" : { "clips" : [] } }"#, .damaged),
      ("", .damaged),
    ] as [(String, ProjectFileError)])
  func unreadableProjectsSayWhy(_ text: String, _ reason: ProjectFileError) {
    #expect(throws: reason) { try ProjectFile(package(text)) }
  }

  /// `partsAreNeverMixedUp(_:_:)` fails if the app trusts a project in which two parts have the
  /// same identifier, or in which a recording has no file.
  ///
  /// The app never saves such a project, but somebody may have copied a part of the text by hand.
  ///
  /// - Parameters:
  ///   - clips: `[(Int, [Int])]`. A number for each recording, and one for each of its files.
  ///   - isReadable: `Bool`. Whether the project should open.
  @Test(
    arguments: [
      ([(1, [2, 3]), (4, [5])], true), ([(1, [2]), (1, [3])], false),
      ([(1, [2]), (3, [2])], false), ([(1, [2, 2])], false), ([(1, [2]), (3, [])], false),
    ] as [([(Int, [Int])], Bool)])
  func partsAreNeverMixedUp(_ clips: [(Int, [Int])], _ isReadable: Bool) {
    let id = { (number: Int) in "\"id\" : \"00000000-0000-0000-0000-00000000000\(number)\"" }
    let recordings = clips.map { clip, files in
      let files = files.map { file in
        """
        { \(id(file)), "place" : "file:///videos/\(file).MP4",
          "identity" : { "fingerprint" : "AQID", "size" : 1 } }
        """
      }
      return "{ \(id(clip)), \"files\" : [ \(files.joined(separator: ", ")) ] }"
    }
    let text = """
      { "version" : 1, "project" : { "clips" : [ \(recordings.joined(separator: ", ")) ] } }
      """
    let project = try? ProjectFile(package(text)).project
    #expect(project?.clips.count == (isReadable ? clips.count : nil))
  }

  /// `otherFilesAreNoProjects()` fails if the app crashes because a file only has the right ending.
  @Test func otherFilesAreNoProjects() {
    let empty = FileWrapper(directoryWithFileWrappers: [:])
    let folder = FileWrapper(directoryWithFileWrappers: ["Project.json": empty])
    for wrapper in [FileWrapper(regularFileWithContents: Data()), empty, folder] {
      #expect(throws: ProjectFileError.damaged) { try ProjectFile(wrapper) }
    }
  }

  /// `everyMessageHelps()` fails if a message lacks a part, or if two faults have the same message.
  @Test func everyMessageHelps() {
    ErrorMessages.check([
      ProjectFileError.newer, ProjectFileError.damaged, ProjectFileError.unsavable,
    ])
  }
}
