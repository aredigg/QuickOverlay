// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing
import simd

@testable import MovieContainer

/// `PictureFormatTests` guards that an overlay gets the size and the frame rate that its video has
/// on the screen, and that nobody sees a video lying on its side.
@Suite struct PictureFormatTests {
  /// `matrix(_:)` writes how the pictures of a track are turned.
  ///
  /// - Parameter numbers: `[Double]`. Three rows of three numbers. The last number of each row has
  ///   more bits behind the point than the others.
  /// - Returns: `[UInt32]`. The numbers as video files write them.
  private static func matrix(_ numbers: [Double]) -> [UInt32] {
    numbers.enumerated().map { place, number in
      UInt32(bitPattern: Int32(number * (place % 3 == 2 ? 0x4000_0000 : 0x1_0000)))
    }
  }

  /// `shape(_:_:)` writes how wide a pixel is shown.
  ///
  /// - Parameters:
  ///   - width: `UInt32`. In any unit.
  ///   - height: `UInt32`. In the same unit.
  /// - Returns: `[UInt8]`. The box `pasp`.
  private static func shape(_ width: UInt32, _ height: UInt32) -> [UInt8] {
    .box("pasp", .number(width), .number(height))
  }

  /// `part(_:_:right:down:)` writes which part of the pictures is meant to be seen.
  ///
  /// - Parameters:
  ///   - width: `Int32`. In points.
  ///   - height: `Int32`. In points.
  ///   - right: `Int32`. How far the middle of the part is to the right of the middle of the
  ///     picture.
  ///   - down: `Int32`. How far it is below it.
  /// - Returns: `[UInt8]`. The box `clap`. Each number is a fraction with the divisor 1.
  private static func part(
    _ width: Int32, _ height: Int32, right: Int32 = 0, down: Int32 = 0
  ) -> [UInt8] {
    .box("clap", [width, height, right, down].flatMap { .number($0) + .number(Int32(1)) })
  }

  /// `picture(_:fragments:)` reads what the only track of a file says about its pictures.
  ///
  /// - Parameters:
  ///   - plan: `TestTrack`. The track. It gets 600 parts for each second.
  ///   - fragments: `[UInt8]`. The boxes `traf` with samples that follow after the index.
  /// - Returns: `PictureFormat?`. What was found.
  /// - Throws: `FileError`. If the track is refused.
  private func picture(_ plan: TestTrack, fragments: [UInt8] = []) throws -> PictureFormat? {
    var plan = plan
    plan.timescale = 600
    let header: [UInt8] =
      .table("mvhd", [0, 0, 600, 0]) + .box("mvex", .table("trex", [1, 1, 20, 7, 0]))
    let index = try MovieIndex(
      ByteView(header + plan.box),
      fragments: [
        MovieFragment(position: 0, content: ByteView(.table("mfhd", [1]) + fragments))
      ], fileSize: 0)
    #expect(index.problems == [])
    return try #require(index.tracks.first).picture
  }

  /// `video(_:turn:boxes:)` describes a track with stored pictures of 640 times 384 points.
  ///
  /// Two other places in the file state wrong sizes on purpose, because Apple's player does not use
  /// them.
  ///
  /// - Parameters:
  ///   - lengths: `[UInt32]`. The table `stts`: the number of entries, then for each one a number
  ///     of pictures and how long they last.
  ///   - turn: `[Double]`. How the pictures are turned, in three rows of three numbers.
  ///   - boxes: `[UInt8]`. What else is said about the pictures.
  /// - Returns: `TestTrack`. The track.
  private func video(
    _ lengths: [UInt32] = [0], turn: [Double] = [1, 0, 0, 0, 1, 0, 0, 0, 1], boxes: [UInt8] = []
  ) -> TestTrack {
    var plan = TestTrack.pictures(width: 640, height: 384)
    plan.shape = Self.matrix(turn) + [0x9_0000, 0x9_0000]
    plan.extras = .box("tapt", .table("clef", [0x8_0000, 0x8_0000]))
    plan.entry += boxes
    plan.tables = .table("stts", lengths)
    return plan
  }

  /// `picturesAreFramedRight(turn:boxes:size:corners:)` fails if a video lies on its side, is
  /// mirrored or squeezed, or shows edges that nobody shall see.
  ///
  /// `PlayerComparisonTests` proves for the same turns, shapes and edges that Apple's player does
  /// this too.
  ///
  /// - Parameters:
  ///   - turn: `[Double]`. Where the pictures go: two numbers for the direction along their rows,
  ///     and two for the one along their columns.
  ///   - boxes: `[UInt8]`. The shape of a pixel, and the part that is shown.
  ///   - size: `SIMD2<Int>`. The size on the screen.
  ///   - corners: `[SIMD2<Double>]`. Which points of the stored picture are at the upper left, at
  ///     the upper right and at the lower left of the screen.
  /// - Throws: `FileError`. If the track is refused.
  @Test(
    arguments: [
      ([1, 0, 0, 1], [], [640, 384], [[0, 0], [640, 0], [0, 384]]),
      ([0, 1, -1, 0], [], [384, 640], [[0, 384], [0, 0], [640, 384]]),
      ([-1, 0, 0, -1], [], [640, 384], [[640, 384], [0, 384], [640, 0]]),
      ([0, -1, 1, 0], [], [384, 640], [[640, 0], [640, 384], [0, 0]]),
      ([-1, 0, 0, 1], [], [640, 384], [[640, 0], [0, 0], [640, 384]]),
      ([1, 0, 0, -1], [], [640, 384], [[0, 384], [640, 384], [0, 0]]),
      ([0, 1, 1, 0], [], [384, 640], [[0, 0], [0, 384], [640, 0]]),
      ([0, -1, -1, 0], [], [384, 640], [[640, 384], [640, 0], [0, 384]]),
      ([0, 0.5, -3, 0], [], [384, 640], [[0, 384], [0, 0], [640, 384]]),
      ([1, 0, 0, 1], shape(4, 3), [853, 384], [[0, 0], [640, 0], [0, 384]]),
      ([1, 0, 0, 1], shape(3, 4), [480, 384], [[0, 0], [640, 0], [0, 384]]),
      ([1, 0, 0, 1], shape(0, 3), [640, 384], [[0, 0], [640, 0], [0, 384]]),
      (
        [1, 0, 0, 1], part(560, 320, right: 16, down: -8), [560, 320],
        [[56, 24], [616, 24], [56, 344]]
      ),
      (
        [0, 1, -1, 0], shape(4, 3) + part(560, 320, right: 16, down: -8), [320, 747],
        [[56, 344], [56, 24], [616, 344]]
      ),
      ([1, 0, 0, 1], part(700, 400), [640, 384], [[0, 0], [640, 0], [0, 384]]),
    ] as [([Double], [UInt8], SIMD2<Int>, [SIMD2<Double>])])
  func picturesAreFramedRight(
    turn: [Double], boxes: [UInt8], size: SIMD2<Int>, corners: [SIMD2<Double>]
  ) throws {
    let matrix = [turn[0], turn[1], 0, turn[2], turn[3], 0, 0, 0, 1]
    let picture = try #require(try picture(video(turn: matrix, boxes: boxes)))
    #expect(picture.width == size.x && picture.height == size.y)
    let framing = picture.framing
    let found = [framing.start, framing.start + framing.right, framing.start + framing.down]
    for (found, corner) in zip(found, corners) {
      #expect(simd_distance(found * [640, 384], corner) < 1e-6)
    }
  }

  /// `otherTurnsAreIgnored(matrix:)` fails if a video is shown in another way than in Apple's
  /// player, which only knows quarter turns and mirrors, and only if they are exact.
  ///
  /// - Parameter matrix: `[Double]`. How the pictures shall be turned, in three rows of three
  ///   numbers.
  /// - Throws: `FileError`. If the track is refused.
  @Test(arguments: [
    [0.00002, 1, 0, -1, 0, 0, 0, 0, 1], [1, 0, 0, 0.3, 1, 0, 0, 0, 1],
    [0.8, 0.6, 0, -0.6, 0.8, 0, 0, 0, 1], [0, 1, 0, 0, 0, 0, 0, 0, 1],
    [-1, 0, 0, 0, 0, 0, 0, 0, 1], [0, 0, 0, 0, 0, 0, 0, 0, 1], [0, 1, 0, -1, 0, 0, 0, 0, 0.5],
    [0, 1, 0.1, -1, 0, 0, 0, 0, 1], [0, 1, 0, -1, 0, 0.1, 0, 0, 1],
  ])
  func otherTurnsAreIgnored(matrix: [Double]) throws {
    let picture = try #require(try picture(video(turn: matrix)))
    #expect(picture.framing == .whole && picture.width == 640 && picture.height == 384)
  }

  /// `longHeadersAreReadToo()` fails if videos lie on their side when their file has room for very
  /// long times.
  @Test func longHeadersAreReadToo() throws {
    let times: [UInt32] = [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]
    let track = ByteView(
      .table("tkhd", version: 1, times + Self.matrix([0, 1, 0, -1, 0, 0, 0, 0, 1]) + [0, 0]))
    let header = try #require(track.boxes()["tkhd"])
    let formats = ByteView(.box("hvc1", TestTrack.pictures(width: 640, height: 384).entry))
    let picture = try #require(PictureFormat(formats, header: header, rate: nil))
    #expect(picture.width == 384 && picture.height == 640)
  }

  /// `picturesNeedASize(entry:)` fails if the app divides by zero or stops because of a damaged
  /// file.
  ///
  /// - Parameter entry: `[UInt8]`. The description of the pictures.
  /// - Throws: `FileError`. If the track is refused.
  @Test(
    arguments: [
      [], [1, 2, 3], TestTrack.pictures(width: 0, height: 0).entry,
      Array(TestTrack.pictures(width: 640, height: 384).entry.dropLast()),
      TestTrack.pictures(width: 640, height: 384).entry + shape(1, 2000),
    ] as [[UInt8]])
  func picturesNeedASize(entry: [UInt8]) throws {
    var plan = video()
    plan.entry = entry
    #expect(try picture(plan) == nil)
  }

  /// `rateIsThatOfMostPictures(_:pictures:seconds:)` fails if telemetry is drawn at another rate
  /// than the pictures have, for example because the last one lasts longer.
  ///
  /// - Parameters:
  ///   - lengths: `[UInt32]`. The table `stts`, with 600 parts for each second.
  ///   - pictures: `Int64`. How many pictures there are in `seconds`.
  ///   - seconds: `Int64`. A number of seconds. Zero if there is no rate.
  /// - Throws: `FileError`. If the track is refused.
  @Test(
    arguments: [
      ([1, 300, 20], 30, 1), ([2, 299, 20, 1, 3000], 30, 1), ([1, 1, 20], 30, 1),
      ([1, 9, 1001], 600, 1001), ([3, 4, 20, 1, 40, 5, 20], 30, 1),
      ([4, 1, 40, 4, 20, 1, 41, 14, 20], 30, 1), ([3, 4, 20, 2, 40, 4, 20], 25, 1),
      ([2, 5, 10, 5, 30], 30, 1), ([4, 1, 10, 1, 20, 1, 30, 1, 40], 24, 1), ([0], 0, 0),
      ([1, 300, 0], 0, 0), ([1, 0, 20], 0, 0), ([1, .max, .max], 40, 286_331_153),
      ([2, .max, 1, .max, 2], 600, 1), ([9, 300, 20], 0, 0),
    ] as [([UInt32], Int64, Int64)])
  func rateIsThatOfMostPictures(_ lengths: [UInt32], pictures: Int64, seconds: Int64) throws {
    let picture = try #require(try picture(video(lengths)))
    #expect(picture.rate == FrameRate(pictures: pictures, seconds: seconds))
  }

  /// `slowStartDoesNotCount()` fails if some pictures at the start decide about the rate, because
  /// the many others are interrupted again and again.
  @Test func slowStartDoesNotCount() throws {
    let rows: [UInt32] = [12, 40] + repeatElement([12, 20, 1, 41], count: 40).joined()
    let rate = try picture(video([UInt32(rows.count / 2)] + rows))?.rate
    #expect(rate == FrameRate(pictures: 30, seconds: 1))
  }

  /// `picturesInFragmentsCount()` fails if the rate of a recording from a phone is wrong, because
  /// most of its pictures are described after the index.
  @Test func picturesInFragmentsCount() throws {
    let fragment: [UInt8] = .box(
      "traf", .table("tfhd", [1]), .table("trun", [5]),
      .table("trun", flags: 0x301, [4, 0, 20, 7, 20, 8, 20, 9, 20, 6]))
    let rate = try picture(video([1, 1, 90]), fragments: fragment)?.rate
    #expect(rate == FrameRate(pictures: 30, seconds: 1))
  }

  /// `onlyPicturesHaveASize()` fails if the interface shows a size or a frame rate for sound.
  @Test func onlyPicturesHaveASize() throws {
    var plan = video([1, 300, 20])
    plan.kind = "soun"
    #expect(try picture(plan) == nil)
  }
}
