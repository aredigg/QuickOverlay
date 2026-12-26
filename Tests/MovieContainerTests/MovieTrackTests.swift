// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `MovieTrackTests` guards that every sample is found in the right place, and at the right time.
@Suite struct MovieTrackTests {
  /// `movie` counts in parts of a second as many videos do.
  ///
  /// `[UInt8]`. The box `mvhd` with 600 parts for each second.
  private static let movie: [UInt8] = .table("mvhd", [0, 0, 600, 0])

  /// `durations` gives five samples three different lengths.
  ///
  /// `[UInt8]`. The box `stts` with 1000, 1000, 1000, 40 and 0 parts of a second. Two lengths are
  /// for no sample at all.
  private static let durations: [UInt8] = .table("stts", [5, 3, 1000, 0, 7, 0, 8, 1, 40, 1, 0])

  /// `rules` divides samples into groups.
  ///
  /// `[UInt8]`. The box `stsc` with two samples in the first group, and one in all others.
  private static let rules: [UInt8] = .table("stsc", [2, 1, 2, 1, 2, 1, 1])

  /// `sizes` gives five samples different sizes.
  ///
  /// `[UInt8]`. The box `stsz` with 7, 5, 0, 9 and 4 bytes.
  private static let sizes: [UInt8] = .table("stsz", [0, 5, 7, 5, 0, 9, 4])

  /// `places` puts five samples in four groups.
  ///
  /// `[UInt8]`. The box `stco`. The third group is before the second one.
  private static let places: [UInt8] = .table("stco", [4, 100, 900, 300, 996])

  /// `track(_:fileSize:)` reads a track.
  ///
  /// - Parameters:
  ///   - plan: `TestTrack`. What the file says about it.
  ///   - fileSize: `Int`. The length of the file in bytes.
  /// - Returns: `MovieTrack`. The track.
  /// - Throws: `FileError`. If the track has no use.
  private func track(_ plan: TestTrack, fileSize: Int = 1000) throws -> MovieTrack {
    let index = try MovieIndex(ByteView(Self.movie + plan.box), fileSize: fileSize)
    #expect(index.problems == [])
    return try #require(index.tracks.first)
  }

  /// `samples(of:fileSize:)` reads the tables of a track.
  ///
  /// - Parameters:
  ///   - tables: `[UInt8]`. The boxes that tell where the samples are.
  ///   - fileSize: `Int`. The length of the file in bytes.
  /// - Returns: `(samples: [MovieSample], problems: [FileError])`. What was found, and what was
  ///   wrong.
  /// - Throws: `FileError`. If the track has no use.
  private func samples(
    of tables: [UInt8], fileSize: Int = 1000
  ) throws -> (samples: [MovieSample], problems: [FileError]) {
    var plan = TestTrack()
    plan.tables = tables
    var problems: [FileError] = []
    let samples = try track(plan, fileSize: fileSize).samples(noting: &problems)
    return (samples, problems)
  }

  /// `times(_:)` writes times in a shorter form.
  ///
  /// - Parameter samples: `[MovieSample]`. Samples from a track with 1000 parts for each second.
  /// - Returns: `[Range<Int>]`. The time of each sample in such parts.
  private func times(_ samples: [MovieSample]) -> [Range<Int>] {
    samples.map {
      Int(
        $0.time.lowerBound.nanoseconds / 1_000_000)..<Int(
          $0.time.upperBound.nanoseconds / 1_000_000)
    }
  }

  /// `tracksTellWhatTheyHold()` fails if telemetry is taken for something else, also in files that
  /// have room for very long times.
  @Test func tracksTellWhatTheyHold() throws {
    var plan = TestTrack()
    plan.number = 4
    let short = try track(plan)
    #expect(short.number == 4 && short.kind == "meta" && short.format == "gpmd")
    let media: [UInt8] = .box(
      "mdia", .table("mdhd", version: 1, [0, 0, 0, 0, 1000, 0, 2500, 0]),
      .table("hdlr", [0, FourCharacterCode("text").number, 0, 0, 0]), .box("minf", .box("stbl")))
    let content: [UInt8] =
      .table("mvhd", version: 1, [0, 0, 0, 0, 600, 0, 0])
      + .box("trak", .table("tkhd", version: 1, [0, 0, 0, 0, 7, 0]), media)
    let long = try #require(try MovieIndex(ByteView(content), fileSize: 0).tracks.first)
    #expect(long.number == 7 && long.kind == "text" && long.format == nil)
    #expect(long.segments.first?.video.upperBound == VideoTime(nanoseconds: 2_500_000_000))
    #expect(long.length == .milliseconds(2500))
  }

  /// `tracksWithTheSameNumberAreKept()` fails if telemetry is lost because a program gave its track
  /// the number of another one. macOS plays such files.
  @Test func tracksWithTheSameNumberAreKept() throws {
    var pictures = TestTrack()
    pictures.format = "hvc1"
    let index = try MovieIndex(
      ByteView(Self.movie + pictures.box + TestTrack().box), fileSize: 0)
    #expect(index.tracks.map(\.format) == ["hvc1", "gpmd"] && index.problems == [])
  }

  /// `unknownLengthsAreHarmless()` fails if a track without a known length is refused, or shown for
  /// many years.
  @Test func unknownLengthsAreHarmless() throws {
    for time in [
      .table("mdhd", [0, 0, 1000, .max]),
      .table("mdhd", version: 1, [0, 0, 0, 0, 1000, .max, .max]),
    ] as [[UInt8]] {
      let header = try TimeHeader(ByteView(Array(time.dropFirst(8))))
      #expect(header.timescale == 1000 && header.duration == .zero)
    }
  }

  /// `damagedTracksDoNotHideOthers(_:)` fails if one damaged track makes the whole video useless,
  /// or if nobody is told.
  ///
  /// - Parameter damaged: `[UInt8]`. A track that has no use.
  /// - Throws: `FileError`. If the whole index is refused.
  @Test(
    arguments: [
      .box("trak"), .box("trak", .table("tkhd", [0, 0, 1])),
      .box(
        "trak", .box("tkhd"), .box("mdia", .box("mdhd"), .box("hdlr"), .box("minf", .box("stbl")))),
    ] as [[UInt8]])
  func damagedTracksDoNotHideOthers(_ damaged: [UInt8]) throws {
    let index = try MovieIndex(ByteView(Self.movie + damaged + TestTrack().box), fileSize: 0)
    #expect(index.tracks.map(\.format) == ["gpmd"])
    #expect(index.problems.count == 1)
  }

  /// `everySampleIsFound()` fails if a sample is read from a wrong place, or if its time is wrong.
  @Test func everySampleIsFound() throws {
    let tables = Self.durations + Self.rules + Self.sizes + Self.places
    let (samples, problems) = try samples(of: tables)
    #expect(problems == [])
    #expect(samples.map(\.range) == [100..<107, 107..<112, 900..<900, 300..<309, 996..<1000])
    #expect(times(samples) == [0..<1000, 1000..<2000, 2000..<3000, 3000..<3040, 3040..<3040])
  }

  /// `everyWayToStoreSizesWorks(_:_:)` fails if the samples of a camera that saves space in its
  /// files are not found.
  ///
  /// - Parameters:
  ///   - table: `[UInt8]`. The sizes of three samples in one group.
  ///   - sizes: `[Int]`. The same sizes.
  /// - Throws: `FileError`. If the track has no use.
  @Test(
    arguments: [
      (.table("stsz", [6, 3]), [6, 6, 6]),
      (.table("stz2", [16, 3]) + [1, 2, 0, 3, 0, 4], [258, 3, 4]),
      (.table("stz2", [8, 3]) + [200, 3, 4], [200, 3, 4]),
      (.table("stz2", [4, 3]) + [0xF3, 0x40], [15, 3, 4]),
    ] as [([UInt8], [Int])])
  func everyWayToStoreSizesWorks(_ table: [UInt8], _ sizes: [Int]) throws {
    let length = UInt32(table.count)
    let box = [UInt8].number(length) + table.dropFirst(4)
    let rules: [UInt8] = .table("stsc", [1, 1, 3, 1])
    let (samples, problems) = try samples(
      of: .table("stts", [1, 3, 10]) + rules + box + .table("stco", [1, 100]))
    #expect(problems == [])
    #expect(samples.map(\.range.count) == sizes)
    #expect(samples.last?.range.upperBound == 100 + sizes.reduce(0, +))
  }

  /// `placesAboveFourGigabytesWork()` fails if a sample in a long video is read from a wrong place.
  @Test func placesAboveFourGigabytesWork() throws {
    let places: [UInt8] = .table("co64", [1, 0x2F, 0x4240_0000])
    let (samples, problems) = try samples(
      of: .table("stts", [1, 1, 10]) + .table("stsc", [1, 1, 1, 1]) + .table("stsz", [8, 1])
        + places, fileSize: 205_000_000_000)
    #expect(problems == [])
    #expect(samples.map(\.range.lowerBound) == [0x2F_4240_0000])
  }

  /// `picturesCanBeStoredInAnotherOrder()` fails if a picture gets the time of another one.
  ///
  /// The numbers are those of a group of pictures of which the last one is stored second. One time
  /// is moved back, which newer files do.
  @Test func picturesCanBeStoredInAnotherOrder() throws {
    let delays: [UInt8] = .table("ctts", version: 1, [3, 1, 10, 1, 20, 1, UInt32(bitPattern: -10)])
    let (samples, problems) = try samples(
      of: .table("stts", [1, 3, 10]) + delays + .table("stsc", [1, 1, 3, 1])
        + .table("stsz", [1, 3]) + .table("stco", [1, 0]))
    #expect(problems == [])
    #expect(times(samples) == [10..<20, 30..<40, 10..<20])
  }

  /// `cutOffVideosKeepTheirStart()` fails if the samples that are there cannot be used, if others
  /// are invented, or if nobody is told.
  ///
  /// The first file ends directly after a sample, and the second one a byte earlier.
  @Test func cutOffVideosKeepTheirStart() throws {
    let tables = Self.durations + Self.rules + Self.sizes + Self.places
    let whole = try samples(of: tables, fileSize: 309)
    #expect(whole.problems == [.incomplete])
    #expect(whole.samples.map(\.range) == [100..<107, 107..<112, 300..<309])
    #expect(times(whole.samples) == [0..<1000, 1000..<2000, 3000..<3040])
    let cut = try samples(of: tables, fileSize: 308)
    #expect(cut.problems == [.incomplete])
    #expect(cut.samples.map(\.range) == [100..<107, 107..<112])
  }

  /// `tablesThatDoNotFitAreUsedAsFarAsPossible(_:_:)` fails if one wrong number takes away all
  /// samples, crashes the app, fills the memory, or is kept silent.
  ///
  /// - Parameters:
  ///   - tables: `[UInt8]`. Tables with a fault.
  ///   - count: `Int`. How many samples can still be used.
  /// - Throws: `FileError`. If the track has no use.
  @Test(
    arguments: [
      (.table("stts", [1, 4, 10]) + rules + sizes + places, 4),
      (.table("stts", [0]) + rules + sizes + places, 0),
      (.table("stts", [9, 5, 10]) + rules + sizes + places, 0),
      (durations + rules + sizes + .table("stco", [2, 100, 900]), 3),
      (durations + .table("ctts", [1, 2, 0]) + rules + sizes + places, 2),
      (durations + rules + sizes + .table("stco", [.max, 100, 900]), 0),
      (durations + rules + sizes + .table("co64", [1, .max, .max]), 0),
      (durations + rules + .table("stsz", [0, 6, 1, 1, 1, 1, 1]) + places, 0),
      (durations + rules + .table("stsz", [0, .max]) + places, 0),
      (durations + rules + .table("stsz", [1, .max]) + places, 0),
      (durations + rules + .table("stz2", [5, 1, 0]) + places, 0),
      (durations + .table("stsc", [0]) + sizes + places, 0),
      (durations + .table("stsc", [1, 2, 1, 1]) + sizes + places, 0),
      (durations + .table("stsc", [2, 1, 1, 1, 1, 1, 1]) + sizes + places, 0),
      (durations + .table("stsc", [1, 1, 0, 1]) + sizes + places, 0),
      (rules + sizes + places, 0), (durations + sizes + places, 0),
      (durations + rules + places, 0), (durations + rules + sizes, 0),
    ] as [([UInt8], Int)])
  func tablesThatDoNotFitAreUsedAsFarAsPossible(_ tables: [UInt8], _ count: Int) throws {
    let (samples, problems) = try samples(of: tables)
    #expect(samples.count == count)
    #expect(!problems.isEmpty)
  }
}
