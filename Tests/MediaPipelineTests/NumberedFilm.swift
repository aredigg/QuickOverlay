// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import CoreVideo
import Foundation
import OverlayModel
import OverlayRendering
import TestSupport
import Testing

/// `NumberedFilm` is a film in which every picture shows its own number.
///
/// ## Purpose
///
/// The player tells which picture it hands over. Here, this can be compared with what is really
/// seen in the end. The number is written as bars, from left to right. A bright one counts, and
/// each counts twice as much as the one before.
struct NumberedFilm: CustomTestStringConvertible, Hashable, Sendable {
  /// `testDescription` is how the film is called in the list of tests.
  ///
  /// `String`. What is special about it.
  let testDescription: String

  /// `film` tells when each picture appears, and how it is shown.
  ///
  /// `TestFilm`. Everything except the pictures.
  var film = TestFilm()

  /// `width` is how many pixels a stored picture has next to each other.
  ///
  /// `Int`. More than there are bars.
  var width = 320

  /// `height` is how many pixels a stored picture has below each other.
  ///
  /// `Int`. In a picture that lies on its side, the bars are along this direction.
  var height = 192

  /// `isNoisy` tells if the lower half of each picture is noise.
  ///
  /// `Bool`. As in ``TestFootage/noise(x:y:number:)``. Only for films that are not turned.
  var isNoisy = false

  /// `first` is the number of the first picture.
  ///
  /// `Int`. Not 0 for a later part of a recording.
  var first = 0

  /// `examples` holds films with every rhythm.
  ///
  /// `[NumberedFilm]`. Each one lasts about a second.
  static let examples: [NumberedFilm] = {
    var generator = SeededGenerator(seed: 4)
    var (moment, wild) = (Int64(0), [Int64]())
    while moment < 90_000 {
      wild.append(moment)
      moment += Int64.random(in: 750...6000, using: &generator)
    }
    let even = (0..<60).map { Int64($0) * 1500 }
    return [
      NumberedFilm("60 pictures in a second", starts: even, shown: 0..<90_000),
      NumberedFilm("no rhythm", starts: wild, shown: 0..<90_000),
      NumberedFilm("cut within a picture", starts: even, shown: 10_000..<80_300),
      NumberedFilm("starts with a pause", starts: even.map { $0 + 18_000 }, shown: 0..<108_000),
    ]
  }()

  /// `barCount` is how many bars there are.
  ///
  /// `Int`. Enough for the numbers from 0 to 255.
  private static let barCount = 8

  /// `readingSize` is how large a picture must be drawn to read its number.
  ///
  /// `PictureSize?`. Very small, so that it takes no time. Never `nil`.
  static let readingSize = PictureSize(width: 2 * barCount, height: 2)

  /// `init(_:starts:shown:)` creates a film.
  ///
  /// - Parameters:
  ///   - name: `String`. What is special about it.
  ///   - starts: `[Int64]`. When each picture appears, in parts of a second as in ``TestFilm``.
  ///   - shown: `Range<Int64>`. The part that is seen.
  init(_ name: String, starts: [Int64], shown: Range<Int64>) {
    testDescription = name
    film.starts = starts
    film.shown = shown
  }

  /// `write(to:)` writes the film.
  ///
  /// - Parameter place: `URL`. Where the file is written. It will be a MOV file.
  /// - Throws: `any Error`. If this Mac cannot write it.
  func write(to place: URL) async throws {
    try await FilmStore.shared.content(of: self).write(to: place)
  }

  /// `content()` makes the film, on another thread than that of the player.
  ///
  /// Tests get it from ``FilmStore``.
  ///
  /// - Returns: `Data`. The content of a MOV file.
  /// - Throws: `any Error`. If this Mac cannot make it.
  @concurrent func content() async throws -> Data {
    let pictures = try film.starts.indices.map { try picture(first + $0) }
    let folder = try TemporaryFolder()
    let place = folder.place.appending(path: "film.mov")
    try await film.write(pictures, to: place)
    return try Data(contentsOf: place)
  }

  /// `hiddenCount` is how many pictures are cut off at the start.
  ///
  /// `Int`. The picture that is seen when the film starts does not count.
  var hiddenCount: Int {
    max(0, film.starts.count { $0 <= film.shown.lowerBound } - 1)
  }

  /// `picture(_:)` paints a number.
  ///
  /// - Parameter number: `Int`. From 0 to 255.
  /// - Returns: `CVReadOnlyPixelBuffer`. The picture as it is stored.
  /// - Throws: `any Error`. If there is not enough memory.
  private func picture(_ number: Int) throws -> CVReadOnlyPixelBuffer {
    let bars = (0..<Self.barCount).map { number >> $0 & 1 == 1 ? 0.9 : 0.1 }
    let isUpright = film.turn.isIdentity
    let columns = (0..<width).map { bars[$0 * bars.count / width] }
    let rows = (0..<height).map { bars[(height - 1 - $0) * bars.count / height] }
    return try TestFootage().picture(width: width, height: height) { x, y in
      if isNoisy, y >= height / 2 { return TestFootage.noise(x: x, y: y, number: number) }
      return isUpright ? columns[x] : rows[y]
    }
  }

  /// `number(in:row:)` reads the number of a picture.
  ///
  /// - Parameters:
  ///   - picture: `DrawnPicture`. As it is seen, as wide as `readingSize`.
  ///   - row: `Int`. Where to read, from the top.
  /// - Returns: `Int`. The number.
  static func number(in picture: DrawnPicture, row: Int = 0) -> Int {
    (0..<barCount).reduce(0) { sum, bar in
      sum + (picture.pixel(x: 2 * bar, y: row).y > 0.3 ? 1 << bar : 0)
    }
  }

  /// `bars(for:)` writes a number in the same way as a film, but as something to draw.
  ///
  /// - Parameter number: `Int`. From 0 to 255.
  /// - Returns: `DisplayList`. Covers the lower half of a picture that is four times as wide as it
  ///   is high.
  static func bars(for number: Int) -> DisplayList {
    DisplayList(
      (0..<barCount).map { bar in
        .shape(
          .rectangle(
            center: [540 * Double(bar) + 270, 810], size: [540, 540], cornerRadius: 0),
          number >> bar & 1 == 1 ? .white : .black)
      })
  }
}
