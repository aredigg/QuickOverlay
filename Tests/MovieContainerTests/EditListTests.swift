// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `EditListTests` guards that telemetry fits the pictures in videos that were cut without encoding
/// them again.
///
/// macOS was asked about the same lists in small sound files. All results are the same, except for
/// a list without entries, which makes the player show nothing.
@Suite struct EditListTests {
  /// `normal` is the speed of most videos.
  ///
  /// `UInt32`. In parts of 65,536.
  private static let normal: UInt32 = 65_536

  /// `segments(for:version:)` reads the list of a track that is four seconds long.
  ///
  /// - Parameters:
  ///   - list: `[UInt32]?`. The number of entries, and then each entry. The video has 600 parts for
  ///     each second, and the track has 8000. `nil` for a track without a list.
  ///   - version: `UInt8`. 1 if the times have 64 bits.
  /// - Returns: `[TrackSegment]`. What is shown.
  /// - Throws: `FileError`. If the list is refused.
  private func segments(for list: [UInt32]?, version: UInt8 = 0) throws -> [TrackSegment] {
    var plan = TestTrack()
    plan.timescale = 8000
    plan.length = 32_000
    plan.edits = list.map { .table("elst", version: version, $0) } ?? []
    let content = ByteView(.table("mvhd", [0, 0, 600, 0]) + plan.box)
    let index = try MovieIndex(content, fileSize: 0)
    if let problem = index.problems.first { throw problem }
    return try #require(index.tracks.first).segments
  }

  /// `segment(_:_:)` creates the expected result.
  ///
  /// - Parameters:
  ///   - track: `Range<Int64>`. The part of the track in milliseconds.
  ///   - video: `Range<Int64>`. When it is shown, in milliseconds.
  /// - Returns: `TrackSegment`. The same in our own types.
  private static func segment(_ track: Range<Int64>, _ video: Range<Int64>) -> TrackSegment {
    let bounds = [track.lowerBound, track.upperBound, video.lowerBound, video.upperBound].map {
      $0 * 1_000_000
    }
    return TrackSegment(
      track: TrackTime(nanoseconds: bounds[0])..<TrackTime(nanoseconds: bounds[1]),
      video: VideoTime(nanoseconds: bounds[2])..<VideoTime(nanoseconds: bounds[3]))
  }

  /// `partsAreShownWhenTheyShould(_:_:)` fails if a part of a track is shown at another time than
  /// in Apple's player.
  ///
  /// - Parameters:
  ///   - list: `[UInt32]?`. The number of entries. Each entry has a length, a start and a speed.
  ///   - expected: `[TrackSegment]`. What is shown.
  /// - Throws: `FileError`. If the list is refused.
  @Test(
    arguments: [
      (nil, [segment(0..<4000, 0..<4000)]),
      ([0], [segment(0..<4000, 0..<4000)]),
      ([1, 2400, 0, normal], [segment(0..<4000, 0..<4000)]),
      ([1, 1800, 8000, normal], [segment(1000..<4000, 0..<3000)]),
      ([2, 600, .max, normal, 2400, 0, normal], [segment(0..<4000, 1000..<5000)]),
      (
        [2, 600, 16_000, normal, 1200, 0, normal],
        [segment(2000..<3000, 0..<1000), segment(0..<2000, 1000..<3000)]
      ),
      (
        [3, 600, 0, normal, 600, 8000, 0, 600, 8000, normal],
        [
          segment(0..<1000, 0..<1000), segment(1000..<1000, 1000..<2000),
          segment(1000..<2000, 2000..<3000),
        ]
      ),
      ([1, 1200, 0, 2 * normal], [segment(0..<4000, 0..<2000)]),
      ([1, 1200, 0, normal * 3 / 2], [segment(0..<3000, 0..<2000)]),
      ([1, 4800, 0, normal], [segment(0..<8000, 0..<8000)]),
      ([1, 0, 8000, normal], [segment(1000..<1000, 0..<0)]),
      ([1, 600, .max, normal], []),
      ([1, 600, UInt32(bitPattern: -800), normal], [segment(-100..<900, 0..<1000)]),
      ([2, 600, 0, normal, 600, .max, normal], [segment(0..<1000, 0..<1000)]),
    ] as [([UInt32]?, [TrackSegment])])
  func partsAreShownWhenTheyShould(_ list: [UInt32]?, _ expected: [TrackSegment]) throws {
    #expect(try segments(for: list) == expected)
  }

  /// `longTimesWork()` fails if a list with room for very long times is read wrongly.
  @Test func longTimesWork() throws {
    let list: [UInt32] = [
      2, 0, 600, .max, .max, Self.normal, 0, 1200, 0, 8000, Self.normal,
    ]
    #expect(try segments(for: list, version: 1) == [Self.segment(1000..<3000, 1000..<3000)])
  }

  /// `impossibleListsAreRefused(version:_:)` fails if a damaged list crashes the app, or makes it
  /// show telemetry at a wrong time.
  ///
  /// - Parameters:
  ///   - version: `UInt8`. 1 if the times have 64 bits.
  ///   - list: `[UInt32]`. A list that ends too early, with a negative speed, or with times that
  ///     are too large.
  @Test(
    arguments: [
      (0, [2, 600, 0, normal]), (0, [.max, 600, 0, normal]), (0, [1, 600, 0]),
      (0, [1, 600, 0, UInt32(bitPattern: -65_536)]),
      (1, [1, .max, .max, 0, 0, normal]), (1, [1, 0x7FFF_FFFF, .max, 0, 0, normal]),
      (1, [2, 0x7FFF_FFFF, .max, .max, .max, normal, 0, 1, 0, 0, normal]),
      (1, [1, 0, 600, 0x7FFF_FFFF, .max, normal]),
    ] as [(UInt8, [UInt32])])
  func impossibleListsAreRefused(version: UInt8, _ list: [UInt32]) {
    #expect(throws: FileError.self) { try segments(for: list, version: version) }
  }

  /// `sumsCannotBecomeTooLarge()` fails if two very long parts together crash the app.
  ///
  /// With so many parts for each second, the first one alone is still a possible time.
  @Test func sumsCannotBecomeTooLarge() {
    var plan = TestTrack()
    let long: [UInt32] = [0x7FFF_FFFF, .max, 0, 0, Self.normal]
    plan.edits = .table("elst", version: 1, [2] + long + long)
    let content = ByteView(.table("mvhd", [0, 0, .max, 0]) + plan.box)
    #expect(throws: Never.self) {
      let index = try MovieIndex(content, fileSize: 0)
      #expect(index.tracks.isEmpty && index.problems.count == 1)
    }
  }

  /// `momentsAreShownWhenTheyShould(_:_:in:)` fails if a reading is shown too early or too late.
  ///
  /// - Parameters:
  ///   - moment: `Int64`. A moment in the track, in milliseconds.
  ///   - expected: `Int64`. When it is shown, in milliseconds.
  ///   - segment: `TrackSegment`. The part that it belongs to.
  @Test(arguments: [
    (1020, 20, segment(1000..<4000, 0..<3000)), (980, -20, segment(1000..<4000, 0..<3000)),
    (5000, 4000, segment(1000..<4000, 0..<3000)), (1500, 6250, segment(1000..<3000, 6000..<7000)),
    (1500, 2000, segment(1500..<1500, 2000..<3000)), (0, 1000, segment(0..<4000, 1000..<5000)),
  ])
  func momentsAreShownWhenTheyShould(
    _ moment: Int64, _ expected: Int64, in segment: TrackSegment
  ) {
    let time = segment.videoTime(of: TrackTime(nanoseconds: moment * 1_000_000))
    #expect(time == VideoTime(nanoseconds: expected * 1_000_000))
  }

  /// `partsFindTheirPlaceInALongerVideo(_:lasting:_:)` fails if the telemetry of a later file is
  /// shown at a wrong time, or if it is still shown after the pictures of its file have ended.
  ///
  /// The file starts ten seconds after the start of the longer video.
  ///
  /// - Parameters:
  ///   - segment: `TrackSegment`. The part in its own file.
  ///   - length: `Int64`. How long the file is shown, in milliseconds.
  ///   - expected: `TrackSegment?`. The part in the longer video. `nil` if it is not shown at all.
  @Test(
    arguments: [
      (segment(0..<4000, 0..<4000), 4000, segment(0..<4000, 10_000..<14_000)),
      (segment(0..<4000, 0..<4000), 3500, segment(0..<3500, 10_000..<13_500)),
      (segment(500..<1500, 1000..<2000), 9000, segment(500..<1500, 11_000..<12_000)),
      (segment(500..<4500, 1000..<3000), 1500, segment(500..<1500, 11_000..<11_500)),
      (segment(700..<700, 1000..<3000), 2000, segment(700..<700, 11_000..<12_000)),
      (segment(0..<1000, 2000..<3000), 2000, nil), (segment(0..<0, 0..<0), 2000, nil),
    ] as [(TrackSegment, Int64, TrackSegment?)])
  func partsFindTheirPlaceInALongerVideo(
    _ segment: TrackSegment, lasting length: Int64, _ expected: TrackSegment?
  ) {
    let start = VideoTime(nanoseconds: 10_000_000_000)
    #expect(segment.placed(at: start, lasting: .milliseconds(length)) == expected)
  }

  /// `extremeMomentsAreHarmless()` fails if a time from a damaged file crashes the app.
  @Test func extremeMomentsAreHarmless() {
    let shown = VideoTime(nanoseconds: .max - 1)..<VideoTime(nanoseconds: .max)
    let fast = TrackSegment(from: TrackTime(nanoseconds: .min), speed: .max, shown: shown)
    #expect(fast.videoTime(of: TrackTime(nanoseconds: .max)) >= shown.lowerBound)
    let slow = TrackSegment(from: TrackTime(nanoseconds: 0), speed: 1, shown: shown)
    #expect(slow.videoTime(of: TrackTime(nanoseconds: .min)) <= shown.lowerBound)
    let always = VideoTime(nanoseconds: 0)..<VideoTime(nanoseconds: .max)
    let endless = TrackSegment(from: TrackTime(nanoseconds: 0), speed: .max, shown: always)
    #expect(endless.track.upperBound == TrackTime(nanoseconds: .max))
    let last = endless.placed(at: VideoTime(nanoseconds: .max), lasting: .seconds(1))
    #expect(last?.video.lowerBound == VideoTime(nanoseconds: .max))
  }
}
