// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import MovieContainer
import OverlayFoundation
import System
import Telemetry
import TestSupport

/// `FilmDisk` holds a film of which something can be taken away while it is played.
///
/// ## Purpose
///
/// macOS gets a file that has lost its end, or that is damaged. For its player, this is the same as
/// a disk that does not deliver: the pictures stay away, and nothing is reported. The app reads the
/// file in another way, so a test can choose what it learns.
struct FilmDisk: ~Copyable {
  /// `film(lasting:)` has 180 pictures.
  ///
  /// Every thirtieth one does not depend on others.
  ///
  /// - Parameter length: `Int64`. How long each picture is seen, in parts of a second as in
  ///   ``TestFilm``.
  /// - Returns: `NumberedFilm`. The film.
  private static func film(lasting length: Int64) -> NumberedFilm {
    var film = NumberedFilm(
      "180 pictures", starts: (0..<180).map { $0 * length }, shown: 0..<180 * length)
    film.film.groupLength = 30
    film.isNoisy = true
    return film
  }

  /// `nextFilm` goes on where the first one ends, for half a second.
  ///
  /// `NumberedFilm`. The same recording in another file, which is never damaged. So a test can also
  /// come from behind to what is missing.
  private static let nextFilm = {
    var film = NumberedFilm(
      "half a second", starts: (0..<30).map { $0 * 1500 }, shown: 0..<45_000)
    film.first = 180
    return film
  }()

  /// `files` holds the film, and the one that goes on after it.
  ///
  /// `WrittenFilms`. They are deleted together with this.
  private let files: WrittenFilms

  /// `content` is the whole film.
  ///
  /// `Data`. It is needed to repair the file.
  private let content: Data

  /// `place` is where the film is.
  ///
  /// `URL`. It stays the same file, whatever happens to it.
  private var place: URL { files.places[0] }

  /// `init(isSlow:)` writes the films.
  ///
  /// - Parameter isSlow: `Bool`. `true` if the film has 15 pictures in a second, and lasts for
  ///   twelve seconds. Otherwise, it has 60, and lasts for three.
  /// - Throws: `any Error`. If this Mac cannot write them.
  init(isSlow: Bool = false) async throws {
    let files = try await WrittenFilms([Self.film(lasting: isSlow ? 6000 : 1500), Self.nextFilm])
    content = try Data(contentsOf: files.places[0])
    self.files = files
  }

  /// `open(pace:)` opens the film from a disk that always answers.
  ///
  /// - Parameter pace: `some Clock<Duration>`. Tells the player when to look if the pictures come.
  /// - Returns: `FilmViewer`. The film.
  /// - Throws: `any Error`. If it cannot be played.
  @MainActor func open(pace: some Clock<Duration> = .continuous) async throws -> FilmViewer {
    try await FilmViewer(try await FilmViewer.video(of: [place]), from: [place], pace: pace)
  }

  /// `openSleepy(isLong:pace:)` opens the film from a disk that can fall asleep.
  ///
  /// - Parameters:
  ///   - isLong: `Bool`. `true` if the next film belongs to the same recording.
  ///   - pace: `some Clock<Duration>`. Tells the player when to look if the pictures come.
  /// - Returns: `(viewer: FilmViewer, file: SleepyFile)`. The film, and the file as the app sees
  ///   it.
  /// - Throws: `any Error`. If it cannot be played.
  @MainActor func openSleepy(
    isLong: Bool = false, pace: some Clock<Duration> = .continuous
  ) async throws -> (viewer: FilmViewer, file: SleepyFile) {
    let file = SleepyFile(MemoryFile([UInt8](content)))
    var videos = [try await RecordedVideo(file)]
    if isLong { videos.append(try await RecordedVideo(DiskFile(files.places[1]))) }
    let places = Array(files.places.prefix(videos.count))
    return (try await FilmViewer(JoinedVideo(videos), from: places, pace: pace), file)
  }

  /// `openBroken(_:)` opens the film from a disk with a bad spot.
  ///
  /// - Parameter numbers: `Range<Int>`. The pictures that nobody can read, as in `damage(_:)`.
  /// - Returns: `FilmViewer`. The film.
  /// - Throws: `any Error`. If it cannot be played.
  @MainActor func openBroken(_ numbers: Range<Int>) async throws -> FilmViewer {
    try await damage(numbers)
    let spots = try await pictures()[numbers]
    let content = content
    let file = MemoryFile(size: content.count) { (part) throws(FileError) in
      if spots.contains(where: part.overlaps) { throw .unreadable(.ioError) }
      return [UInt8](content[part])
    }
    let video = JoinedVideo([try await RecordedVideo(file)])
    return try await FilmViewer(video, from: [place])
  }

  /// `pictures()` tells where each picture is stored.
  ///
  /// - Returns: `[Range<Int>]`. The bytes of each one.
  /// - Throws: `any Error`. If the film cannot be read.
  private func pictures() async throws -> [Range<Int>] {
    var problems: [FileError] = []
    let track = try await RecordedVideo(MemoryFile([UInt8](content))).pictures
    return track?.samples(noting: &problems).map(\.range) ?? []
  }

  /// `loseTheEnd(from:)` takes away the last part of the film.
  ///
  /// - Parameter share: `Double`. Where this part begins, as a share of the file.
  /// - Returns: `Int`. How many pictures are left.
  /// - Throws: `any Error`. If the file cannot be changed.
  func loseTheEnd(from share: Double = 1 / 3) async throws -> Int {
    let end = Int(share * Double(content.count))
    let file = try FileHandle(forWritingTo: place)
    try file.truncate(atOffset: UInt64(end))
    try file.close()
    return try await pictures().count { $0.upperBound <= end }
  }

  /// `damage(_:)` makes some pictures unreadable for the decoder.
  ///
  /// The disk still delivers them. Some of the next pictures are lost too, because they depend on
  /// the damaged ones.
  ///
  /// - Parameter numbers: `Range<Int>`. The places of the pictures in the file. They differ a
  ///   little from the order in which they are seen.
  /// - Throws: `any Error`. If the file cannot be changed.
  func damage(_ numbers: Range<Int>) async throws {
    let file = try FileHandle(forWritingTo: place)
    for picture in try await pictures()[numbers] {
      try file.seek(toOffset: UInt64(picture.lowerBound + 5))
      try file.write(contentsOf: Data(repeating: 0xA5, count: picture.count - 5))
    }
    try file.close()
  }

  /// `repair()` makes the film complete again.
  ///
  /// - Throws: `any Error`. If the file cannot be changed.
  func repair() throws {
    let file = try FileHandle(forWritingTo: place)
    try file.write(contentsOf: content)
    try file.close()
  }
}
