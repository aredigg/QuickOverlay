// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `PictureTimesTests` guards that the app knows which picture is seen at every moment, also if the
/// pictures of a video do not last equally long.
@Suite struct PictureTimesTests {
  /// `normal` is the speed of most videos.
  ///
  /// `UInt32`. In parts of 65,536.
  private static let normal: UInt32 = 65_536

  /// `track(lengths:delays:edits:)` describes a video.
  ///
  /// Everything is in milliseconds, so that the results can be checked by eye.
  ///
  /// - Parameters:
  ///   - lengths: `[UInt32]`. How long each picture is decoded, in the order of the file.
  ///   - delays: `[UInt32]`. How much later than that each one is shown. None are written if this
  ///     is empty.
  ///   - edits: `[UInt32]?`. The number of parts that are shown. Each part has a length, a start
  ///     and a speed. `nil` for a video without such a list.
  /// - Returns: `MovieTrack`. The track with the pictures.
  /// - Throws: `any Error`. If the description is refused.
  private func track(
    lengths: [UInt32], delays: [UInt32], edits: [UInt32]?
  ) throws -> MovieTrack {
    let count = UInt32(lengths.count)
    var plan = TestTrack()
    plan.length = lengths.reduce(0, +)
    plan.edits = edits.map { .table("elst", $0) } ?? []
    plan.tables = .table("stts", [count] + lengths.flatMap { [1, $0] })
    plan.tables += delays.isEmpty ? [] : .table("ctts", [count] + delays.flatMap { [1, $0] })
    plan.tables +=
      .table("stsc", [1, 1, max(1, count), 1]) + .table("stsz", [1, count])
      + .table("stco", [1, 0])
    let content = ByteView(.table("mvhd", [0, 0, 1000, 0]) + plan.box)
    let index = try MovieIndex(content, fileSize: 1000)
    #expect(index.problems == [])
    return try #require(index.tracks.first)
  }

  /// `times(of:)` finds the pictures of a video that is in one file.
  ///
  /// - Parameter track: `MovieTrack`. The track with the pictures.
  /// - Returns: `PictureTimes?`. `nil` if nothing is shown.
  private func times(of track: MovieTrack) -> PictureTimes? {
    let end = track.segments.last?.video.upperBound ?? VideoTime(nanoseconds: 0)
    return PictureTimes([(track, track.segments)], end: end)
  }

  /// `everyPictureStartsInTime(lengths:delays:edits:_:)` fails if a picture is expected at another
  /// moment than in Apple's player, if one is forgotten, or if one is counted that nobody sees.
  ///
  /// macOS 27.3 was asked with about thirty videos whose pictures have numbers.
  ///
  /// - Parameters:
  ///   - lengths: `[UInt32]`. How long each picture is decoded.
  ///   - delays: `[UInt32]`. How much later each one is shown.
  ///   - edits: `[UInt32]?`. Which parts are shown, and when.
  ///   - expected: `[Int64]`. When each picture appears, in milliseconds.
  /// - Throws: `any Error`. If the description is refused.
  @Test(
    arguments: [
      ([40, 40, 40], [], nil, [0, 40, 80]),
      ([20, 35, 10, 500, 20], [], nil, [0, 20, 55, 65, 565]),
      ([40, 40, 40, 40], [40, 120, 0, 0], nil, [40, 80, 120]),
      ([40, 40, 40, 40], [40, 120, 0, 0], [1, 160, 40, normal], [0, 40, 80, 120]),
      ([30, 10, 50, 20], [0, 80, 0, 0], nil, [0, 40, 90]),
      ([40, 0, 40], [], nil, [0, 40]),
      ([40, 40, 40], [], [1, 70, 50, normal], [0, 30]),
      ([40, 40, 40], [], [1, 80, 0, normal], [0, 40]),
      ([40, 40], [], [2, 300, .max, normal, 80, 0, normal], [300, 340]),
      (
        [40, 40, 40], [], [3, 80, 0, normal, 100, .max, normal, 40, 80, normal], [0, 40, 180]
      ),
      (
        [40, 40, 40], [], [3, 60, 0, normal, 100, .max, normal, 60, 60, normal], [0, 40, 180]
      ),
      ([40, 40, 40], [], [2, 80, 0, normal, 120, 0, normal], [0, 40, 80, 120, 160]),
      (
        [40, 40, 40, 40], [], [2, 160, 0, normal / 2, 40, 80, normal * 2], [0, 80, 160, 180]
      ),
      ([40, 40, 40], [], [3, 60, 0, normal, 500, 60, 0, 60, 60, normal], [0, 40, 580]),
      ([40, 40], [], [2, 0, 40, normal, 80, 0, normal], [0, 40]),
    ] as [([UInt32], [UInt32], [UInt32]?, [Int64])])
  func everyPictureStartsInTime(
    lengths: [UInt32], delays: [UInt32], edits: [UInt32]?, _ expected: [Int64]
  ) throws {
    let times = try #require(
      times(of: try track(lengths: lengths, delays: delays, edits: edits)))
    #expect(times.starts == expected.map { VideoTime(nanoseconds: $0 * 1_000_000) })
  }

  /// `nothingIsInvented(lengths:edits:)` fails if the app waits for pictures in a video that has or
  /// shows none.
  ///
  /// - Parameters:
  ///   - lengths: `[UInt32]`. How long each picture is decoded.
  ///   - edits: `[UInt32]?`. Which parts are shown, and when.
  /// - Throws: `any Error`. If the description is refused.
  @Test(arguments: [([], nil), ([40, 40], [1, 80, .max, normal])] as [([UInt32], [UInt32]?)])
  func nothingIsInvented(lengths: [UInt32], edits: [UInt32]?) throws {
    #expect(times(of: try track(lengths: lengths, delays: [], edits: edits)) == nil)
  }

  /// `everyMomentHasItsPicture()` fails if any combination of lengths, order and parts shows a
  /// wrong picture.
  ///
  /// Two thousand invented videos are looked at millisecond by millisecond. This is slow, but so
  /// simple that it can hardly be wrong.
  @Test func everyMomentHasItsPicture() throws {
    var dice = SeededGenerator(seed: 48)
    for _ in 0..<2000 {
      let count = Int.random(in: 1...8, using: &dice)
      let lengths = (0..<count).map { _ in UInt32.random(in: 0...4, using: &dice) * 10 }
      let delays = (0..<count).map { _ in UInt32.random(in: 0...6, using: &dice) * 10 }
      let parts = (0..<Int.random(in: 1...4, using: &dice)).map { _ in
        (
          length: UInt32.random(in: 0...6, using: &dice) * 20,
          start: Bool.random(using: &dice) ? UInt32.random(in: 0...12, using: &dice) * 10 : .max,
          halves: UInt32.random(in: 0...4, using: &dice)
        )
      }
      let edits =
        [UInt32(parts.count)] + parts.flatMap { [$0.length, $0.start, $0.halves * 32_768] }
      let track = try track(lengths: lengths, delays: delays, edits: edits)

      var decoded: UInt32 = 0
      let pictures = zip(lengths, delays).map { length, delay in
        defer { decoded += length }
        return decoded + delay
      }
      var (clock, seen, expected): (Int64, UInt32?, [Int64]) = (0, nil, [])
      for part in parts {
        for step in 0..<part.length {
          let moment = part.start == .max ? nil : part.start * 2 + step * part.halves
          let picture = moment.flatMap { moment in pictures.filter { $0 * 2 <= moment }.max() }
          if let picture, picture != seen {
            seen = picture
            expected.append(clock)
          }
          clock += 1
        }
      }
      let found = times(of: track)?.starts.map { ($0.nanoseconds + 999_999) / 1_000_000 } ?? []
      #expect(found == expected, "\(lengths) \(delays) \(parts)")
    }
  }

  /// `theRightPictureIsFound()` fails if a value belongs to the picture before or after the one
  /// that is seen, or if a moment outside of the video crashes the app.
  @Test func theRightPictureIsFound() throws {
    let edits: [UInt32] = [2, 300, .max, Self.normal, 95, 0, Self.normal]
    let track = try track(lengths: [40, 15, 40], delays: [], edits: edits)
    let times = try #require(times(of: track))
    let limits = [300, 340, 355, 395].map { VideoTime(nanoseconds: $0 * 1_000_000) }
    let step = Duration.nanoseconds(1)
    for (number, limit) in limits.enumerated() {
      #expect(times.index(at: limit) == min(number, 2))
      #expect(times.index(at: limit.advanced(by: .zero - step)) == max(number - 1, 0))
    }
    #expect(times.index(at: VideoTime(nanoseconds: .min)) == 0)
    #expect(times.index(at: VideoTime(nanoseconds: .max)) == 2)
    #expect(
      times.starts.indices.map { times[$0] } == zip(limits, limits.dropFirst()).map { $0..<$1 })
    let short = try #require(PictureTimes([(track, track.segments)], end: limits[0]))
    #expect(short[2] == limits[2]..<limits[2])
  }

  /// `filesFollowEachOther()` fails if the pictures of a later file are expected at a wrong time,
  /// or if a file without pictures disturbs the others.
  @Test func filesFollowEachOther() throws {
    let first = try track(lengths: [40, 40], delays: [], edits: nil)
    let blind = try track(lengths: [], delays: [], edits: nil)
    let last = try track(lengths: [10, 30], delays: [], edits: [1, 35, 5, Self.normal])
    var start = VideoTime(nanoseconds: 0)
    let files = [first, blind, last].map { track in
      let segments = track.segments.compactMap { $0.placed(at: start, lasting: .seconds(1)) }
      start = start.advanced(by: .milliseconds(100))
      return (track, segments)
    }
    let times = try #require(PictureTimes(files, end: start))
    #expect(times.starts.map { $0.nanoseconds / 1_000_000 } == [0, 40, 200, 205])
    #expect(times[3].upperBound == start)
  }
}
