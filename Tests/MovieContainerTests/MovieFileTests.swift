// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import System
import TestSupport
import Testing

@testable import MovieContainer

/// `MovieFileTests` guards that every video file can be opened, however large, unusual or damaged
/// it is, and that the user is told what is wrong.
@Suite(.timeLimit(.minutes(1))) struct MovieFileTests {
  /// `type` is the box that most files start with.
  ///
  /// `[UInt8]`. Sixteen bytes.
  private static let type: [UInt8] = .box("ftyp", .number(UInt64(0x6D70_3431_0000_0000)))

  /// `header` tells how the video counts its time, which every index needs.
  ///
  /// `[UInt8]`. The box `mvhd` with 600 parts for each second. It has 28 bytes.
  private static let header: [UInt8] = .table("mvhd", [0, 0, 600, 0])

  /// `uselessFiles` holds files that cannot be opened.
  ///
  /// `[(bytes: [UInt8], error: MovieError)]`. The content of each file, and what is wrong with it.
  private static let uselessFiles: [(bytes: [UInt8], error: MovieError)] = [
    ([], .unreadable(.incomplete)),
    ([0, 0, 0], .notAMovie),
    (Array("<?xml version=\"1.0\"?><gpx></gpx>".utf8), .notAMovie),
    ([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46, 0x49, 0x46], .notAMovie),
    (type + .box("mdat", [1, 2, 3]), .unfinished),
    (type + .header("mdat", length: 0) + [1, 2, 3], .unfinished),
    (type + .header("mdat", length: 99), .unreadable(.incomplete)),
    (type + .header("moov", length: 99), .unreadable(.incomplete)),
    (type + .longHeader("mdat", length: 5) + .box("moov"), .unreadable(.damaged(position: 16))),
    (.header("ftyp", length: 4), .unreadable(.damaged(position: 0))),
    (type + .box("moov", .box("trak")), .unreadable(.damaged(position: 24))),
    (type + .box("moov", .table("mvhd", [0, 0, 0, 9])), .unreadable(.damaged(position: 44))),
    (type + .box("moov", .table("mvhd", [0, 0, 9])), .unreadable(.damaged(position: 48))),
  ]

  /// `everyPartIsFound()` fails if the parts of a file from a camera are not found, if they start
  /// or end in the wrong place, or if a few zeros after the last one are called a fault.
  @Test func everyPartIsFound() async throws {
    let index: [UInt8] = .box("moov", Self.header, TestTrack().box)
    let bytes = Self.type + .box("free") + .box("mdat", [1, 2, 3]) + index + [0, 0, 0, 0]
    let movie = try await MovieFile(MemoryFile(bytes))
    #expect(movie.outerBoxes.map(\.type) == ["ftyp", "free", "mdat", "moov"])
    #expect(movie.outerBoxes.map(\.content) == [8..<16, 24..<24, 32..<35, 43..<35 + index.count])
    #expect(movie.index.map(\.type) == ["mvhd", "trak"])
    #expect(movie.index.map(\.content.position) == [51, 79])
    #expect(movie.tracks.map(\.format) == ["gpmd"])
    #expect(movie.problems == [])
  }

  /// `everyVideoHasItsOwnIdentity()` fails if two recordings can be mistaken for each other, or if
  /// a copy of a video is not recognised.
  ///
  /// One picture of the second recording is one byte larger, and the next one is one byte smaller.
  /// Everything else is the same, also the size of the file.
  @Test func everyVideoHasItsOwnIdentity() async throws {
    let recordings: [[[UInt8]]] = [[[1, 2], [3, 4]], [[1, 2, 3], [4]], [[1, 2], [3, 4, 5]]]
    var identities: [MovieIdentity] = []
    for samples in recordings + recordings.prefix(1) {
      var video = TestVideo()
      video.add(samples, lasting: 1000, as: .pictures(width: 1920, height: 1080))
      identities.append(try await MovieFile(MemoryFile(video.bytes)).identity)
    }
    #expect(Set(identities).count == 3 && identities.first == identities.last)
    #expect(identities[0].size == identities[1].size && identities[2].size > identities[1].size)
  }

  /// `theLongestTrackDecides()` fails if a video seems to end before its last track, or if a file
  /// with nothing to show seems to last.
  @Test func theLongestTrackDecides() async throws {
    var video = TestVideo()
    #expect(try await MovieFile(MemoryFile(video.bytes)).length == .zero)
    video.add([[1], [2]], lasting: 1000, as: TestTrack())
    video.add([[1], [2], [3]], lasting: 1500, as: TestTrack())
    video.add([[1]], lasting: 3000, as: TestTrack())
    #expect(try await MovieFile(MemoryFile(video.bytes)).length == .milliseconds(4500))
  }

  /// `longVideosAreOpenedAtOnce()` fails if places above four gigabytes are wrong, or if more is
  /// read than the headers and the index.
  @Test func longVideosAreOpenedAtOnce() async throws {
    let index: [UInt8] = .box("moov", Self.header)
    let size = 205_000_000_000
    let file = MemoryFile(
      size: size,
      parts: [
        0: Self.type + .longHeader("mdat", length: UInt64(size - index.count - 16)),
        size - index.count: index,
      ])
    let movie = try await MovieFile(file)
    #expect(movie.outerBoxes.map(\.content.lowerBound) == [8, 32, size - index.count + 8])
    #expect(try movie.index.first?.content.number(at: 12, as: UInt32.self) == 600)
    #expect(file.reads.count <= 3 && file.reads.map(\.count).reduce(0, +) < 20_000)
  }

  /// `partsAreFoundAtAnyPlace()` fails if a video cannot be opened because two of our reads meet in
  /// the middle of a length or a type.
  @Test func partsAreFoundAtAnyPlace() async throws {
    let end: [UInt8] = .longHeader("mdat", length: 17) + [1] + .box("moov", Self.header)
    for count in 4040..<4100 {
      let bytes: [UInt8] = Self.type + .box("free", [UInt8](repeating: 0, count: count)) + end
      let movie = try await MovieFile(MemoryFile(bytes))
      #expect(movie.index.map(\.type) == ["mvhd"] && movie.problems == [], "\(count)")
    }
  }

  /// `fragmentsAreFoundAtAnyPlace()` fails if the samples of an interrupted recording are lost, for
  /// example because two of our reads meet in the middle of their description.
  @Test func fragmentsAreFoundAtAnyPlace() async throws {
    let start =
      Self.type
      + .box("moov", Self.header, TestTrack().box, .box("mvex", .table("trex", [1, 1, 0, 0, 0])))
    let run: [UInt8] = .table("trun", flags: 0x301, [1, 84, 1000, 5])
    let fragment: [UInt8] = .box(
      "moof", .table("mfhd", [1]), .box("traf", .table("tfhd", flags: 0x2_0000, [1]), run))
    for place in 3980..<4110 {
      let room: [UInt8] = .box("free", [UInt8](repeating: 0, count: place - start.count - 8))
      let bytes = start + room + fragment + .box("mdat", [1, 2, 3, 4, 5, 6, 7, 8, 9])
      let movie = try await MovieFile(MemoryFile(bytes))
      var problems = movie.problems
      let samples = movie.tracks[0].samples(noting: &problems)
      #expect(samples.map(\.range) == [place + 84..<place + 89] && problems == [], "\(place)")
    }
  }

  /// `memoryIsNotFilledByFragments()` fails if wrong lengths can make the app read a whole disk
  /// into memory, piece by piece.
  @Test func memoryIsNotFilledByFragments() async {
    let start = Self.type + .box("moof", [UInt8](repeating: 0, count: 100))
    let file = MemoryFile(
      size: 3_000_000_000, parts: [0: start + .header("moof", length: 1_000_000_000)])
    await #expect(throws: MovieError.unreadable(.damaged(position: start.count))) {
      try await MovieFile(file)
    }
    #expect(file.reads.map(\.count).reduce(0, +) < 20_000)
  }

  /// `cutOffVideosStayUsable()` fails if a video that was not copied completely cannot be opened,
  /// although its index is there, or if nobody is told.
  @Test func cutOffVideosStayUsable() async throws {
    let bytes: [UInt8] =
      Self.type + .box("moov", Self.header) + .header("mdat", length: 5000)
      + [1, 2, 3]
    let movie = try await MovieFile(MemoryFile(bytes))
    #expect(movie.index.map(\.type) == ["mvhd"])
    #expect(movie.outerBoxes.last == OuterBox(type: "mdat", content: 60..<63))
    #expect(movie.problems == [.incomplete])
  }

  /// `damageBehindTheIndexIsHarmless()` fails if a video cannot be opened because of something
  /// wrong that nobody needs, or if nobody is told.
  @Test func damageBehindTheIndexIsHarmless() async throws {
    let end: [UInt8] = .header("free", length: 3)
    let inside: [UInt8] = .box("moov", Self.header, end)
    let movie = try await MovieFile(MemoryFile(Self.type + inside + end))
    #expect(movie.index.map(\.type) == ["mvhd"])
    #expect(movie.problems == [.damaged(position: 60), .damaged(position: 52)])
  }

  /// `uselessFilesAreExplained(_:as:)` fails if the user is told something wrong about a file that
  /// cannot be opened, or if it crashes the app.
  ///
  /// - Parameters:
  ///   - bytes: `[UInt8]`. The content of the file.
  ///   - error: `MovieError`. What is wrong with it.
  @Test(arguments: uselessFiles)
  func uselessFilesAreExplained(_ bytes: [UInt8], as error: MovieError) async {
    await #expect(throws: error) { try await MovieFile(MemoryFile(bytes)) }
  }

  /// `memoryIsNotFilled()` fails if a wrong length can make the app read a whole disk into memory.
  @Test func memoryIsNotFilled() async {
    let size = 60_000_000_000
    let file = MemoryFile(
      size: size, parts: [0: Self.type + .longHeader("moov", length: UInt64(size - 16))])
    await #expect(throws: MovieError.unreadable(.damaged(position: 32))) {
      try await MovieFile(file)
    }
    #expect(file.reads.map(\.count).reduce(0, +) < 20_000)
  }

  /// `endlessFilesEnd()` fails if a file that consists of nothing but tiny boxes keeps the app busy
  /// for hours.
  @Test func endlessFilesEnd() async {
    let file = MemoryFile(size: 200_000_000_000) { range in
      let box: [UInt8] = .box("free")
      return range.map { box[$0 % 8] }
    }
    await #expect(throws: MovieError.self) { try await MovieFile(file) }
  }

  /// `faultsOfTheDiskAreReported()` fails if a pulled out memory card is taken for a damaged video.
  @Test func faultsOfTheDiskAreReported() async {
    let file = MemoryFile(size: 5000) { (_) throws(FileError) in throw .unreadable(.ioError) }
    await #expect(throws: MovieError.unreadable(.unreadable(.ioError))) {
      try await MovieFile(file)
    }
  }

  /// `cancellingIsNotAFault()` fails if opening goes on after the user has cancelled it, or if it
  /// is shown as a fault.
  @Test func cancellingIsNotAFault() async {
    @Sendable func open() async {
      let file = MemoryFile(Self.type + .box("moov"))
      await #expect(throws: MovieError.unreadable(.cancelled)) { try await MovieFile(file) }
    }
    await withTaskGroup(of: Void.self) { group in
      group.cancelAll()
      group.addTask { await open() }
    }
    #expect(MovieError.unreadable(.cancelled).explanation == nil)
  }

  /// `messagesHelp()` fails if a message about a video lacks a part, or is not in the right
  /// language.
  @Test func messagesHelp() {
    ErrorMessages.check([MovieError.unreadable(.incomplete), .unfinished, .notAMovie])
  }
}
