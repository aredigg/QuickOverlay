// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import Telemetry
import TestSupport
import Testing

/// `ChapterTests` guards that the files of a long recording are recognized, and that other files
/// are never joined only because they look alike.
@Suite struct ChapterTests {
  /// `followers(in:)` opens files, and looks for those that belong together.
  ///
  /// - Parameter files: `[(path: String, content: [UInt8])]`. The path of each file in a folder,
  ///   and what is in it.
  /// - Returns: `[String: String]`. The path of the next part of a recording, by the one before it.
  /// - Throws: `any Error`. If an invented video is damaged.
  private func followers(
    in files: [(path: String, content: [UInt8])]
  ) async throws -> [String: String] {
    var chapters: [Chapter] = []
    for (path, content) in files {
      let video = try await RecordedVideo(MemoryFile(content))
      chapters.append(Chapter(video, at: URL(filePath: "/videos/\(path)")))
    }
    let pairs = Chapter.followers(in: chapters).map { (files[$0].path, files[$1].path) }
    return Dictionary(uniqueKeysWithValues: pairs)
  }

  /// `later(_:by:)` invents what the same camera records afterwards.
  ///
  /// - Parameters:
  ///   - recording: `TestRecording`. The first recording.
  ///   - seconds: `Int`. How much later the other one starts.
  /// - Returns: `TestRecording`. Has other pictures.
  private func later(_ recording: TestRecording, by seconds: Int) -> TestRecording {
    var next = recording
    next.date = recording.date?.advanced(by: .seconds(seconds))
    next.scene += 1
    return next
  }

  /// `namesTellTheNextPart(_:_:isNext:)` fails if the names of any GoPro are misunderstood, or if
  /// other names are taken for them.
  ///
  /// These cameras have no telemetry, so only the names can tell.
  ///
  /// - Parameters:
  ///   - first: `String`. The name of a file.
  ///   - second: `String`. The name of another file from the same camera and time.
  ///   - isNext: `Bool`. Whether it is the next part of the same recording.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      ("GX010141.MP4", "GX020141.MP4", true), ("GH090007.MP4", "GH100007.MP4", true),
      ("GOPR0150.MP4", "GP010150.MP4", true), ("GP010150.MP4", "GP020150.MP4", true),
      ("gx010141.mp4", "GX020141.MP4", true), ("Bus GX010141 a.mp4", "Bus GX020141 a.mp4", true),
      ("2024 GX010141.MP4", "2024 GX020141.MP4", true),
      ("GX010141.MP4", "GX030141.MP4", false), ("GX010141.MP4", "GX010141 a.MP4", false),
      ("GX010141.MP4", "GX020142.MP4", false), ("GX010141.MP4", "GH020141.MP4", false),
      ("GOPR0150.MP4", "GP020150.MP4", false), ("GOPR0150.MP4", "GP010151.MP4", false),
      ("Bus GX010141.mp4", "Car GX020141.mp4", false), ("GX010141.mp4", "GX020141 a.mp4", false),
      ("GX0101417.mp4", "GX0201417.mp4", false), ("DJI_0001.MP4", "DJI_0002.MP4", false),
      ("CAM010141.MP4", "CAM020141.MP4", false), ("IMG_010141.MP4", "IMG_020141.MP4", false),
    ] as [(String, String, Bool)])
  func namesTellTheNextPart(_ first: String, _ second: String, isNext: Bool) async throws {
    var recording = TestRecording()
    recording.sensors = nil
    let found = try await followers(
      in: [(first, recording.file(0..<3)), (second, recording.file(3..<5))])
    #expect(found == (isNext ? [first: second] : [:]))
  }

  /// `renamedFilesAreRecognized()` fails if the parts of a recording are not found after the user
  /// has given them other names, or if the result depends on the order in which they are dropped.
  @Test func renamedFilesAreRecognized() async throws {
    let ride = TestRecording()
    let lunch = later(ride, by: 3600)
    var files = [
      ("Start.mp4", ride.file(0..<3)), ("Hill.mp4", ride.file(3..<6)),
      ("GX030141.MP4", ride.file(6..<7)), ("Soup.mp4", lunch.file(0..<3)),
      ("Cake.mp4", lunch.file(3..<4)),
    ]
    let expected = [
      "Start.mp4": "Hill.mp4", "Hill.mp4": "GX030141.MP4", "Soup.mp4": "Cake.mp4",
    ]
    var generator = SeededGenerator(seed: 1)
    for _ in 0..<10 {
      files.shuffle(using: &generator)
      #expect(try await followers(in: files) == expected)
    }
  }

  /// `otherRecordingsStayApart(_:_:)` fails if a file is added to the wrong recording, because its
  /// name or its place in the recording fits by chance.
  ///
  /// - Parameters:
  ///   - first: `String`. The name of a file.
  ///   - second: `String`. The name of a file from another recording.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(arguments: [("GX010141.MP4", "GX020141.MP4"), ("a.mp4", "b.mp4")])
  func otherRecordingsStayApart(_ first: String, _ second: String) async throws {
    let recording = TestRecording()
    let changes: [(name: String, change: (inout TestRecording) -> Void)] = [
      ("later", { $0.date = $0.date?.advanced(by: .seconds(6)) }),
      ("earlier", { $0.date = $0.date?.advanced(by: .seconds(-1)) }),
      ("without a date", { $0.date = nil }), ("another model", { $0.model = "HERO8 Black" }),
      ("another camera", { $0.camera = 2 }), ("an unknown camera", { $0.camera = nil }),
      ("another size", { $0.height = 1080 }),
    ]
    for (name, change) in changes {
      var other = recording
      change(&other)
      let files = [(first, recording.file(0..<3)), (second, other.file(3..<5))]
      #expect(try await followers(in: files).isEmpty, "\(name)")
    }
  }

  /// `aMissingPartIsNotSkipped()` fails if two parts are joined although the one between them is
  /// missing, so that a minute is lost without a word.
  @Test func aMissingPartIsNotSkipped() async throws {
    let recording = TestRecording()
    let files = [("a.mp4", recording.file(0..<3)), ("c.mp4", recording.file(6..<8))]
    #expect(try await followers(in: files).isEmpty)
  }

  /// `withoutADateOnlyNeighborsCount(_:_:isNext:)` fails if files of a camera without a clock are
  /// never joined, or if they are joined although nothing but a name speaks for it.
  ///
  /// - Parameters:
  ///   - first: `String`. The path of a file.
  ///   - second: `String`. The path of the file that goes on where the first one ends.
  ///   - isNext: `Bool`. Whether the app can be sure.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(
    arguments: [
      ("Card/GX010141.MP4", "Card/GX020141.MP4", true),
      ("Card/GX010141.MP4", "Disk/GX020141.MP4", false), ("a.mp4", "b.mp4", false),
    ] as [(String, String, Bool)])
  func withoutADateOnlyNeighborsCount(
    _ first: String, _ second: String, isNext: Bool
  ) async throws {
    var recording = TestRecording()
    recording.date = nil
    let found = try await followers(
      in: [(first, recording.file(0..<3)), (second, recording.file(3..<5))])
    #expect(found == (isNext ? [first: second] : [:]))
  }

  /// `eachPartCanHaveItsOwnDate()` fails if parts are kept apart because their camera writes when
  /// each of them started.
  ///
  /// No camera can record two videos at the same time.
  @Test func eachPartCanHaveItsOwnDate() async throws {
    let recording = TestRecording()
    var next = recording
    next.date = recording.date?.advanced(by: .seconds(4))
    let files = [("GX010141.MP4", recording.file(0..<3)), ("GX020141.MP4", next.file(3..<5))]
    #expect(try await followers(in: files) == ["GX010141.MP4": "GX020141.MP4"])
  }

  /// `equalDatesAreNoProof()` fails if parts of two recordings are mixed up, because the clock of
  /// the camera started again with the same date after its battery was empty.
  ///
  /// Their names tell which is which. Without these, nobody can know.
  @Test func equalDatesAreNoProof() async throws {
    let morning = TestRecording()
    let evening = later(morning, by: 0)
    let contents = [
      morning.file(0..<3), morning.file(3..<5), evening.file(0..<3), evening.file(3..<4),
    ]
    let names = ["GX010141.MP4", "GX020141.MP4", "GX010142.MP4", "GX020142.MP4"]
    let named = try await followers(in: Array(zip(names, contents)))
    #expect(named == [names[0]: names[1], names[2]: names[3]])
    let renamed = try await followers(in: Array(zip(["a", "b", "c", "d"], contents)))
    #expect(renamed.isEmpty)
  }

  /// `theNameDecidesBetweenCopies(_:)` fails if a recording falls apart because an edited copy of
  /// one part lies beside it, or if both copies are taken for the same part.
  ///
  /// - Parameter copied: `Range<Int>`. The seconds of the recording that are in the copy.
  /// - Throws: `any Error`. If an invented video is damaged.
  @Test(arguments: [0..<3, 3..<5]) func theNameDecidesBetweenCopies(
    _ copied: Range<Int>
  ) async throws {
    let original = TestRecording()
    let edited = later(original, by: 0)
    let files = [
      ("Card/GX010141.MP4", original.file(0..<3)), ("Card/Best.mp4", edited.file(copied)),
      ("Disk/GX020141.MP4", original.file(3..<5)),
    ]
    #expect(try await followers(in: files) == ["Card/GX010141.MP4": "Disk/GX020141.MP4"])
  }

  /// `copiesStayInTheirFolders()` fails if the parts of a recording are mixed with those of an
  /// edited copy in another folder.
  @Test func copiesStayInTheirFolders() async throws {
    let original = TestRecording()
    let edited = later(original, by: 0)
    let files = [original, edited].enumerated().flatMap { folder, recording in
      [("\(folder)/a.mp4", recording.file(0..<3)), ("\(folder)/b.mp4", recording.file(3..<5))]
    }
    #expect(try await followers(in: files) == ["0/a.mp4": "0/b.mp4", "1/a.mp4": "1/b.mp4"])
  }
}
