// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import TestSupport
import Testing

@testable import MovieContainer

/// `PictureFormatTests` guards that an overlay gets the size and the frame rate that its video has
/// on the screen.
@Suite struct PictureFormatTests {
  /// `one` is the number 1 as video files write it, with 16 bits behind the point.
  ///
  /// `UInt32`. Used for sizes and turns.
  private static let one: UInt32 = 0x1_0000

  /// `minusOne` is the number -1 in the same form.
  ///
  /// `UInt32`. Used for turns.
  private static let minusOne: UInt32 = 0xFFFF_0000

  /// `shape(_:_:turn:)` writes what the header of a track says about its pictures.
  ///
  /// - Parameters:
  ///   - width: `UInt32`. In pixels.
  ///   - height: `UInt32`. In pixels.
  ///   - turn: `[UInt32]`. The four numbers that turn and stretch the pictures.
  /// - Returns: `[UInt32]`. Nine numbers for the turn, then width and height.
  private static func shape(
    _ width: UInt32, _ height: UInt32, turn: [UInt32] = [one, 0, 0, one]
  ) -> [UInt32] {
    [turn[0], turn[1], 0, turn[2], turn[3], 0, 0, 0, 0x4000_0000, width * one, height * one]
  }

  /// `aperture(_:_:)` writes the size as Apple's programs do.
  ///
  /// - Parameters:
  ///   - width: `UInt32`. In pixels.
  ///   - height: `UInt32`. In pixels.
  /// - Returns: `[UInt8]`. The box `tapt`. The size after cropping is the one that counts.
  private static func aperture(_ width: UInt32, _ height: UInt32) -> [UInt8] {
    .box("tapt", .table("prof", [9 * one, 9 * one]), .table("clef", [width * one, height * one]))
  }

  /// `entry(_:_:)` writes the size of the stored pictures.
  ///
  /// - Parameters:
  ///   - width: `UInt16`. In pixels.
  ///   - height: `UInt16`. In pixels.
  /// - Returns: `[UInt8]`. The start of the format.
  private static func entry(_ width: UInt16, _ height: UInt16) -> [UInt8] {
    [UInt8](repeating: 1, count: 24) + .number(width) + .number(height)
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

  /// `video(_:)` describes a track with pictures of 64 times 48 pixels.
  ///
  /// - Parameter lengths: `[UInt32]`. The table `stts`: the number of entries, then for each one a
  ///   number of pictures and how long they last.
  /// - Returns: `TestTrack`. The track.
  private func video(_ lengths: [UInt32] = [0]) -> TestTrack {
    var plan = TestTrack()
    plan.kind = "vide"
    plan.shape = Self.shape(64, 48)
    plan.tables = .table("stts", lengths)
    return plan
  }

  /// `turnedPicturesHaveTheSizeOnTheScreen(_:width:height:)` fails if an overlay lies on its side,
  /// because the phone was held upright.
  ///
  /// - Parameters:
  ///   - turn: `[UInt32]`. How pictures with 3840 times 2160 pixels are turned and stretched.
  ///   - width: `Int`. The width on the screen.
  ///   - height: `Int`. The height on the screen.
  /// - Throws: `FileError`. If the track is refused.
  @Test(
    arguments: [
      ([one, 0, 0, one], 3840, 2160), ([0, one, minusOne, 0], 2160, 3840),
      ([minusOne, 0, 0, minusOne], 3840, 2160), ([0, minusOne, one, 0], 2160, 3840),
      ([minusOne, 0, 0, one], 3840, 2160), ([one / 2, 0, 0, one / 3], 1920, 720),
      ([0, one / 2, one * 2, 0], 4320, 1920), ([0, 0, 0, 0], 3840, 2160),
    ] as [([UInt32], Int, Int)])
  func turnedPicturesHaveTheSizeOnTheScreen(_ turn: [UInt32], width: Int, height: Int) throws {
    var plan = video()
    plan.shape = Self.shape(3840, 2160, turn: turn)
    let picture = try #require(try picture(plan))
    #expect(picture.width == width && picture.height == height)
  }

  /// `everyPlaceForTheSizeIsRead(_:_:_:width:)` fails if an overlay has another size than Apple's
  /// player uses, or none at all although the file states one.
  ///
  /// - Parameters:
  ///   - extras: `[UInt8]`. Other boxes of the track.
  ///   - shape: `[UInt32]`. The size in the header of the track.
  ///   - entry: `[UInt8]`. The size of the stored pictures.
  ///   - width: `Int?`. Three times this is four times the height. `nil` if there is no size.
  /// - Throws: `FileError`. If the track is refused.
  @Test(
    arguments: [
      (aperture(1440, 1080), shape(720, 540), entry(64, 48), 1440),
      ([], shape(720, 540), entry(64, 48), 720), ([], shape(0, 0), entry(64, 48), 64),
      ([], shape(720, 0), entry(64, 48), 64), ([], [], entry(64, 48), 64),
      (aperture(0, 0), shape(720, 540), [], 720), (.box("tapt"), shape(720, 540), [], 720),
      ([], shape(0, 0), entry(0, 0), nil), ([], [], [], nil), ([], [one], [0], nil),
    ] as [([UInt8], [UInt32], [UInt8], Int?)])
  func everyPlaceForTheSizeIsRead(
    _ extras: [UInt8], _ shape: [UInt32], _ entry: [UInt8], width: Int?
  ) throws {
    var plan = video()
    (plan.extras, plan.shape, plan.entry) = (extras, shape, entry)
    let picture = try picture(plan)
    #expect(picture?.width == width && picture?.height == width.map { $0 * 3 / 4 })
  }

  /// `sizesAreRounded()` fails if an overlay is one pixel too large or too small, because the size
  /// of pictures that are stretched is no whole number.
  @Test func sizesAreRounded() throws {
    var plan = video()
    plan.shape = Self.shape(0, 0).dropLast(2) + [853 * Self.one + 0x5555, 479 * Self.one + 0xAAAA]
    let picture = try #require(try picture(plan))
    #expect(picture.width == 853 && picture.height == 480)
  }

  /// `longHeadersHaveSizesToo()` fails if the size is read from a wrong place in files that have
  /// room for very long times.
  @Test func longHeadersHaveSizesToo() throws {
    let numbers = [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0] + Self.shape(1280, 720)
    let track = ByteView(.table("tkhd", version: 1, numbers)).boxes()
    let picture = try #require(PictureFormat(track, entry: nil, rate: nil))
    #expect(picture.width == 1280 && picture.height == 720)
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
