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
    work.change("Add") {
      $0.clips = clips
      $0.clips[0].part = ChosenPart()
      $0.clips[0].part?.begin(at: VideoTime(nanoseconds: 1_000_000_001))
      $0.clips[0].part?.end(at: VideoTime(nanoseconds: 3_600_000_000_002))
    }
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
          ],
          "gridCells" : 12,
          "items" : [
            {
              "height" : 324,
              "id" : "7A1D7E2A-8B4F-4E6D-A1C3-9F0E2B7D6A58",
              "isHidden" : true,
              "isLocked" : false,
              "measure" : "height",
              "mode" : "grid",
              "place" : {
                "horizontal" : "start",
                "vertical" : "end",
                "x" : 216.5,
                "y" : -216
              },
              "row" : 3,
              "settings" : {
                "changesPerSecond" : 10,
                "decimals" : 1,
                "limits" : {
                  "highest" : 500,
                  "lowest" : -20
                },
                "title" : "Top",
                "unit" : "feet"
              },
              "style" : "dial",
              "width" : 300
            }
          ]
        },
        "version" : 2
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
    #expect(project.items.map(\.measure) == [.height] && project.items.map(\.style) == [.dial])
    #expect(project.items.map(\.size) == [[300, 324]] && project.items.map(\.mode) == [.grid])
    #expect(project.gridCells == 12 && project.items.map(\.isHidden) == [true])
    #expect(project.items.map { $0.place.point(in: [1920, 1080]) } == [[216.5, 864]])
  }

  /// `theFirstProjectsHaveASpeedDial()` fails if a project loses its speed dial, because the first
  /// versions of the app have shown it without storing it, or if a project that shall have no items
  /// gets one.
  ///
  /// - Throws: `ProjectFileError` if the text is refused.
  @Test func theFirstProjectsHaveASpeedDial() throws {
    let first = try ProjectFile(package(#"{ "version" : 1, "project" : { "clips" : [] } }"#))
    #expect(first.project.items.map(\.measure) == [.speed])
    #expect(first.project.items == ProjectSnapshot().items)
    var project = first.project
    project.items = []
    #expect(try ProjectFile(ProjectFile(project).package()).project.items.isEmpty)
  }

  /// `strangeItemsAreRefused(_:id:isReadable:)` fails if the app tries to draw an item of an
  /// impossible size or at an impossible place, or if it mixes up two items.
  ///
  /// - Parameters:
  ///   - numbers: `String`. The width and the place.
  ///   - id: `Int`. The last digit of the identifier. The other item has 1.
  ///   - isReadable: `Bool`. Whether the project should open.
  @Test(
    arguments: [
      (#""width" : 300, "x" : 5"#, 2, true), (#""width" : 300, "x" : 5"#, 1, false),
      (#""width" : 0, "x" : 5"#, 2, false), (#""width" : 1e9, "x" : 5"#, 2, false),
      (#""width" : 300, "x" : 1e300"#, 2, false),
    ])
  func strangeItemsAreRefused(_ numbers: String, id: Int, isReadable: Bool) {
    func item(_ numbers: String, _ id: Int) -> String {
      let parts = numbers.split(separator: ", ")
      return """
        { "id" : "00000000-0000-0000-0000-00000000000\(id)", "measure" : "speed", "mode" : "free", "row" : 0,
          "isHidden" : false, "isLocked" : true, "settings" : {},
          "style" : "bar", "height" : 100, \(parts[0]),
          "place" : { "horizontal" : "start", "vertical" : "end", \(parts[1]), "y" : 1 } }
        """
    }
    let items = item(#""width" : 300, "x" : 5"#, 1) + ", " + item(numbers, id)
    let text = """
      { "version" : 2, "project" : { "clips" : [], "items" : [ \(items) ] } }
      """
    #expect(((try? ProjectFile(package(text))) != nil) == isReadable)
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
      (#"{ "version" : 3, "project" : { "clips" : [ { "sound" : 1 } ] } }"#, .newer),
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

  /// `damagedMarksAreRefused(_:isReadable:)` fails if a project opens whose marks make no sense, or
  /// if one with a single mark does not.
  ///
  /// - Parameters:
  ///   - marks: `String`. What the file tells about the part to export.
  ///   - isReadable: `Bool`. Whether the project should open.
  @Test(arguments: [
    ("\"first\" : { \"nanoseconds\" : 5 }", true), ("\"last\" : { \"nanoseconds\" : 5 }", true),
    ("\"first\" : { \"nanoseconds\" : 5 }, \"last\" : { \"nanoseconds\" : 5 }", true),
    ("\"first\" : { \"nanoseconds\" : 6 }, \"last\" : { \"nanoseconds\" : 5 }", false),
    ("\"first\" : { \"nanoseconds\" : -1 }", false),
  ])
  func damagedMarksAreRefused(_ marks: String, isReadable: Bool) {
    let id = "\"id\" : \"00000000-0000-0000-0000-00000000000"
    let text = """
      { "version" : 1, "project" : { "clips" : [ { \(id)1", "part" : { \(marks) }, "files" : [
        { \(id)2", "place" : "file:///videos/1.MP4",
          "identity" : { "fingerprint" : "AQID", "size" : 1 } } ] } ] } }
      """
    let project = try? ProjectFile(package(text)).project
    #expect((project != nil) == isReadable)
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
