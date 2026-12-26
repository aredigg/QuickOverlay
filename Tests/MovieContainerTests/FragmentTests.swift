// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `FragmentTests` guards that recordings that were written in fragments are complete, also after a
/// crash.
@Suite struct FragmentTests {
  /// `header` tells how the video counts, and what applies to all samples of two tracks.
  ///
  /// `[UInt8]`. In track 1 a sample has 100 parts of a second and 10 bytes, in track 2 it has 50
  /// parts and 3 bytes.
  private static let header: [UInt8] =
    .table("mvhd", [0, 0, 600, 0])
    + .box("mvex", .table("trex", [1, 1, 100, 10, 0]), .table("trex", [2, 1, 50, 3, 0]))

  /// `empty` holds the tables of a track that has all of its samples in fragments.
  ///
  /// `[UInt8]`. Four boxes without entries.
  private static let empty: [UInt8] =
    .table("stts", [0]) + .table("stsc", [0]) + .table("stsz", [0, 0]) + .table("stco", [0])

  /// `index(_:numbers:tables:edits:fileSize:)` reads a file with two tracks and some fragments.
  ///
  /// - Parameters:
  ///   - fragments: `[(position: Int, tracks: [UInt8])]`. Where each fragment starts, and the boxes
  ///     `traf` in it.
  ///   - numbers: `[UInt32]`. The number that each fragment states.
  ///   - tables: `[UInt8]`. The tables of both tracks in the index.
  ///   - edits: `[UInt8]`. The edit list of both tracks.
  ///   - fileSize: `Int`. The length of the file in bytes.
  /// - Returns: `MovieIndex`. The index with all fragments.
  /// - Throws: `FileError`. If the index is refused.
  private func index(
    _ fragments: [(position: Int, tracks: [UInt8])], numbers: [UInt32] = [1, 2, 3],
    tables: [UInt8] = empty, edits: [UInt8] = [], fileSize: Int = 10_000
  ) throws -> MovieIndex {
    var plans = [TestTrack(), TestTrack()]
    for index in plans.indices {
      plans[index].number = UInt32(index + 1)
      plans[index].tables = tables
      plans[index].edits = edits
    }
    return try MovieIndex(
      ByteView(Self.header + plans.flatMap(\.box)),
      fragments: zip(fragments, numbers).map { fragment, number in
        MovieFragment(
          position: fragment.position,
          content: ByteView(.table("mfhd", [number]) + fragment.tracks))
      },
      fileSize: fileSize)
  }

  /// `samples(of:in:)` writes the samples of a track in a shorter form.
  ///
  /// - Parameters:
  ///   - track: `Int`. The place of the track in the index.
  ///   - index: `MovieIndex`. The index with all fragments.
  /// - Returns: `(samples: [[Int]], problems: [FileError])`. The start, the end and the time of
  ///   each sample, and everything that is wrong.
  private func samples(
    of track: Int, in index: MovieIndex
  ) -> (samples: [[Int]], problems: [FileError]) {
    var problems = index.problems
    let samples = index.tracks[track].samples(noting: &problems).map {
      [$0.range.lowerBound, $0.range.upperBound, Int($0.time.lowerBound.nanoseconds / 1_000_000)]
    }
    return (samples, problems)
  }

  /// `fragmentsContinueTheIndex()` fails if the samples after the index are lost, or if their times
  /// do not follow after those in the index.
  @Test func fragmentsContinueTheIndex() throws {
    let tables: [UInt8] =
      .table("stts", [1, 2, 70]) + .table("stsc", [1, 1, 2, 1]) + .table("stsz", [5, 2])
      + .table("stco", [1, 40])
    let index = try index(
      [
        (
          100,
          .box("traf", .table("tfhd", flags: 0x2_0000, [1]), .table("trun", flags: 1, [2, 30]))
        ),
        (
          200,
          .box("traf", .table("tfhd", flags: 0x2_0000, [1]), .table("trun", flags: 1, [1, 30]))
        ),
      ], tables: tables)
    #expect(
      samples(of: 0, in: index) == (
        [[40, 45, 0], [45, 50, 70], [130, 140, 140], [140, 150, 240], [230, 240, 340]], []
      ))
    #expect(samples(of: 1, in: index) == ([[40, 45, 0], [45, 50, 70]], []))
  }

  /// `dataAreFoundInEveryWay(_:start:)` fails if the data of a fragment are read from a wrong
  /// place.
  ///
  /// - Parameters:
  ///   - header: `[UInt8]`. The box `tfhd` of the second track in a fragment at 1000. The data of
  ///     the first track have 18 bytes and start at 1500.
  ///   - start: `Int`. Where the data of the second track start.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      (.table("tfhd", flags: 0x2_0000, [2]), 1007), (.table("tfhd", [2]), 1525),
      (.table("tfhd", flags: 1, [2, 0, 2000]), 2007),
      (.table("tfhd", flags: 0x2_0001, [2, 0, 2000]), 2007),
      (.table("tfhd", flags: 0x3B, [2, 0, 2000, 9, 50, 3, 9]), 2007),
    ] as [([UInt8], Int)])
  func dataAreFoundInEveryWay(_ header: [UInt8], start: Int) throws {
    let first: [UInt8] = .box(
      "traf", .table("tfhd", [1]), .table("trun", flags: 1, [1, 500]),
      .table("trun", flags: 0x200, [1, 8]))
    let second: [UInt8] = .box(
      "traf", header, .table("trun", flags: 1, [2, 7]), .table("trun", [1]),
      .table("trun", flags: 1, [1, 90]))
    let index = try index([(1000, first + second)])
    #expect(samples(of: 0, in: index) == ([[1500, 1510, 0], [1510, 1518, 100]], []))
    let expected = [0, 3, 6, 83].enumerated().map { [start + $1, start + $1 + 3, $0 * 50] }
    #expect(samples(of: 1, in: index) == (expected, []))
  }

  /// `tracksFollowEachOther()` fails if the data of an older file are read from a wrong place,
  /// because it states only where the first track starts.
  @Test func tracksFollowEachOther() throws {
    let index = try index([
      (
        1000,
        .box("traf", .table("tfhd", [1]), .table("trun", flags: 1, [2, 500]))
          + .box("traf", .table("tfhd", [2]), .table("trun", [1]))
          + .box("traf", .table("tfhd", [1]), .table("trun", [1]))
      )
    ])
    let expected = [[1500, 1510, 0], [1510, 1520, 100], [1523, 1533, 200]]
    #expect(samples(of: 0, in: index) == (expected, []))
    #expect(samples(of: 1, in: index) == ([[1520, 1523, 0]], []))
  }

  /// `whatIsStatedForASampleCounts(_:_:)` fails if a sample gets the size or the time of another
  /// one, or what applies to the others.
  ///
  /// - Parameters:
  ///   - run: `[UInt8]`. The box `trun` with two samples.
  ///   - expected: `[[Int]]`. The start, the end and the time of each sample.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      (.table("trun", [2]), [[0, 7, 0], [7, 14, 60]]),
      (.table("trun", flags: 0x4, [2, 99]), [[0, 7, 0], [7, 14, 60]]),
      (.table("trun", flags: 0x100, [2, 20, 30]), [[0, 7, 0], [7, 14, 20]]),
      (.table("trun", flags: 0x200, [2, 1, 2]), [[0, 1, 0], [1, 3, 60]]),
      (.table("trun", flags: 0x400, [2, 99, 99]), [[0, 7, 0], [7, 14, 60]]),
      (.table("trun", flags: 0x800, [2, 5, 6]), [[0, 7, 5], [7, 14, 66]]),
      (
        .table("trun", version: 1, flags: 0xF05, [2, 50, 9, 20, 1, 9, 5, 30, 2, 9, .max - 9]),
        [[50, 51, 5], [51, 53, 10]]
      ),
    ] as [([UInt8], [[Int]])])
  func whatIsStatedForASampleCounts(_ run: [UInt8], _ expected: [[Int]]) throws {
    let track: [UInt8] = .box("traf", .table("tfhd", flags: 0x2_0018, [1, 60, 7]), run)
    #expect(samples(of: 0, in: try index([(0, track)])) == (expected, []))
  }

  /// `picturesFollowEachOther()` fails if telemetry appears beside the wrong pictures, because a
  /// fragment says that it starts at another time.
  ///
  /// Apple's player ignores that. A video that was cut from a stream would start hours too late.
  @Test func picturesFollowEachOther() throws {
    let run: [UInt8] = .table("trun", [1])
    let index = try index([
      (0, .box("traf", .table("tfhd", [1]), .table("tfdt", [5000]), run)),
      (50, .box("traf", .table("tfhd", [1]), .table("tfdt", version: 1, [2, 5]), run)),
    ])
    #expect(samples(of: 0, in: index) == ([[0, 10, 0], [50, 60, 100]], []))
    #expect(index.tracks[0].segments.first?.track.upperBound == TrackTime(nanoseconds: 200_000_000))
  }

  /// `placesAboveFourGigabytesWork()` fails if the samples of a long recording are read from a
  /// wrong place.
  @Test func placesAboveFourGigabytesWork() throws {
    let track: [UInt8] = .box("traf", .table("tfhd", flags: 1, [1, 2, 16]), .table("trun", [1]))
    let index = try index([(0, track)], fileSize: 10_000_000_000)
    #expect(samples(of: 0, in: index) == ([[0x2_0000_0010, 0x2_0000_001A, 0]], []))
  }

  /// `theLastPartGoesOn(_:_:)` fails if only the start of an interrupted recording is shown, or if
  /// nobody can tell that a part of it is not shown.
  ///
  /// The recording has four pictures. The third one is shown last, until 460 milliseconds.
  ///
  /// - Parameters:
  ///   - edits: `[UInt8]`. The list, which was written before the fragments.
  ///   - ends: `[Int64]`. Where each part ends in the track, in milliseconds.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      ([], [460]), (.table("elst", [1, 6, 100, 0x1_0000]), [460]),
      (.table("elst", [2, 6, 0, 0x1_0000, 0, 20, 0x1_0000]), [10, 460]),
      (.table("elst", [1, 600, 0, 0x1_0000]), [1000]),
      (.table("elst", [2, 6, 0, 0x1_0000, 6, .max, 0x1_0000]), [10]),
      (.table("elst", [1, 6, 100, 0x2_0000]), [120]), (.table("elst", [1, 6, 100, 0]), [100]),
    ] as [([UInt8], [Int64])])
  func theLastPartGoesOn(_ edits: [UInt8], _ ends: [Int64]) throws {
    let index = try index(
      [
        (0, .box("traf", .table("tfhd", [1]), .table("trun", flags: 0x100, [2, 90, 140]))),
        (0, .box("traf", .table("tfhd", [1]), .table("trun", flags: 0x800, [2, 130, .max - 9]))),
      ], edits: edits)
    let segments = index.tracks[0].segments
    #expect(segments.map { $0.track.upperBound.nanoseconds / 1_000_000 } == ends)
    #expect(index.tracks[0].length == .milliseconds(460))
    if let last = segments.last, !last.track.isEmpty, ends.last == 460 {
      let length = last.track.lowerBound.duration(to: last.track.upperBound)
      #expect(last.video.lowerBound.duration(to: last.video.upperBound) == length)
    }
  }

  /// `damageEndsTheRecording(_:)` fails if something is shown at a wrong time because a fragment
  /// before it is damaged, if anything before the fault is lost, or if nobody is told.
  ///
  /// - Parameter damaged: `[UInt8]`. The middle of a fragment. Both other parts of it are right.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      .box("traf"), .box("traf", .table("tfhd", flags: 1, [1])),
      .box("traf", .table("tfhd", [3]), .table("trun", [1])),
      .box("traf", .table("tfhd", [1]), .table("trun", flags: 0x100, [2, 5])),
      .box("traf", .table("tfhd", [1]), .table("trun", [10_000_001])),
      .box("traf", .table("tfhd", [1]), .table("trun", [.max])),
      .box("traf", .table("tfhd", [1]), .table("trun", flags: 0xF00, [.max])),
      .box("traf", .table("tfhd", [1]), .box("trun")),
      .box("traf", .table("tfhd", [1]), .header("trun", length: 5)), .header("traf", length: 5),
    ] as [[UInt8]])
  func damageEndsTheRecording(_ damaged: [UInt8]) throws {
    let track: [UInt8] = .box("traf", .table("tfhd", flags: 0x2_0000, [1]), .table("trun", [1]))
    let index = try index([(0, track), (10, track + damaged + track), (20, track)])
    let (samples, problems) = samples(of: 0, in: index)
    #expect(samples == [[0, 10, 0], [10, 20, 100]] && problems.count == 1)
  }

  /// `missingFragmentsEndTheRecording(_:_:)` fails if pictures are shown at a wrong time because
  /// some before them are missing, or if nobody is told.
  ///
  /// - Parameters:
  ///   - numbers: `[UInt32]`. The number that each fragment states.
  ///   - count: `Int`. How many of them follow each other.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      ([7, 8, 9], 3), ([.max, 0, 1], 3), ([1, 3, 4], 1), ([1, 2, 2], 2), ([2, 1, 2], 1),
    ]
      as [([UInt32], Int)])
  func missingFragmentsEndTheRecording(_ numbers: [UInt32], _ count: Int) throws {
    let track: [UInt8] = .box("traf", .table("tfhd", [1]), .table("trun", [1]))
    let index = try index([(0, track), (10, track), (20, track)], numbers: numbers)
    let (samples, problems) = samples(of: 0, in: index)
    #expect(samples.count == count && problems.count == (count == 3 ? 0 : 1))
  }

  /// `placesOutsideTheFileAreHarmless(_:_:)` fails if a wrong place crashes the app, or if bytes
  /// are read that are not in the file.
  ///
  /// - Parameters:
  ///   - header: `[UInt8]`. The box `tfhd`.
  ///   - run: `[UInt8]`. The box `trun` with one sample.
  /// - Throws: `FileError`. If the index is refused.
  @Test(
    arguments: [
      (.table("tfhd", flags: 1, [1, .max, .max]), .table("trun", [1])),
      (
        .table("tfhd", flags: 1, [1, 0x7FFF_FFFF, .max]),
        .table("trun", flags: 1, [1, 0x7FFF_FFFF])
      ),
      (.table("tfhd", flags: 1, [1, 0, 9_991]), .table("trun", [1])),
      (.table("tfhd", [1]), .table("trun", flags: 1, [1, UInt32(bitPattern: -1001)])),
    ] as [([UInt8], [UInt8])])
  func placesOutsideTheFileAreHarmless(_ header: [UInt8], _ run: [UInt8]) throws {
    let index = try index([(1000, .box("traf", header, run))])
    #expect(samples(of: 0, in: index) == ([], [.incomplete]))
  }

  /// `impossibleSizesAreHarmless()` fails if the app crashes because a track promises more data
  /// than any disk can hold, and the place of the next track is counted from there.
  @Test func impossibleSizesAreHarmless() throws {
    let first: [UInt8] = .box(
      "traf", .table("tfhd", flags: 0x11, [2, .max, .max, .max]), .table("trun", [.max]))
    let second: [UInt8] = .box("traf", .table("tfhd", [1]), .table("trun", [1]))
    #expect(samples(of: 0, in: try index([(0, first + second)])) == ([], [.incomplete]))
  }

  /// `theNumberOfSamplesIsLimited()` fails if a damaged file can keep the app busy for hours, with
  /// many rows that each promise millions of samples.
  @Test func theNumberOfSamplesIsLimited() {
    var list = SampleList(timescale: 1000, fileSize: 50, room: 3)
    let areAccepted = [0..<10, 90..<100, 10..<20, 20..<30].map {
      list.add($0, duration: 1, delay: 0)
    }
    #expect(areAccepted == [true, true, true, false])
    #expect(list.room == 0 && list.samples.map(\.range) == [0..<10, 10..<20])
  }

  /// `soundWithoutCompressionOpensAtOnce()` fails if opening an interrupted recording reads every
  /// single value of its sound.
  ///
  /// The row promises four billion values, which is one day of sound. How long it is, and where the
  /// next track starts, is known without looking at them.
  @Test func soundWithoutCompressionOpensAtOnce() throws {
    let sound: [UInt8] = .box("traf", .table("tfhd", [1]), .table("trun", [.max]))
    let pictures: [UInt8] = .box("traf", .table("tfhd", [2]), .table("trun", [1]))
    let index = try index([(0, sound + pictures)], fileSize: 50_000_000_000)
    let end = index.tracks[0].segments.first?.track.upperBound
    #expect(end == TrackTime(nanoseconds: Int64(UInt32.max) * 100_000_000))
    let start = Int(UInt32.max) * 10
    #expect(samples(of: 1, in: index) == ([[start, start + 3, 0]], []))
  }
}
