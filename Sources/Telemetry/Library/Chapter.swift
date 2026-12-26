// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
import MovieContainer
import OverlayFoundation

/// `Chapter` is what tells whether a file is a part of a longer recording.
///
/// ## Purpose
///
/// A GoPro starts a new file when the old one reaches a certain size. Nobody wants to put these
/// together by hand. But files that do not belong together must never be joined, so everything that
/// is known about them must fit.
///
/// Only the names and the count of the camera tell the order, because all parts have the same date.
public struct Chapter: Sendable {
  /// `Origin` is what all parts of a recording have in common.
  ///
  /// ## Purpose
  ///
  /// Keeps apart the files of people who have mounted several cameras.
  private struct Origin: Hashable {
    /// `model` is the name of the model.
    ///
    /// `String?`. `nil` if the file does not tell.
    let model: String?

    /// `camera` is different for each camera.
    ///
    /// `[UInt8]?`. A number that GoPro calculates from the serial number. It is only compared, and
    /// never shown or saved. `nil` if the camera does not write it.
    let camera: [UInt8]?

    /// `width` is how wide the pictures are.
    ///
    /// `Int?`. In pixels. `nil` if there are none.
    let width: Int?

    /// `height` is how high the pictures are.
    ///
    /// `Int?`. In pixels. `nil` if there are none.
    let height: Int?
  }

  /// `Sign` is something that a file has in common with the end of the one before it.
  ///
  /// ## Purpose
  ///
  /// Finds the next part among a thousand files, without comparing each one with all others.
  private enum Sign: Hashable {
    /// `name(origin:name:)` is the name that the camera has given to the file.
    ///
    /// - Parameters:
    ///   - origin: `Origin`. The camera.
    ///   - name: `ChapterName`. The name.
    case name(origin: Origin, name: ChapterName)

    /// `count(origin:date:number:)` is the number of its first picture in the whole recording.
    ///
    /// - Parameters:
    ///   - origin: `Origin`. The camera.
    ///   - date: `StatedTime`. When the recording started.
    ///   - number: `Int`. The number of the picture.
    case count(origin: Origin, date: StatedTime, number: Int)
  }

  /// `Link` says that one file may be the next part after another one.
  ///
  /// ## Purpose
  ///
  /// Several files can fit equally well. Then none of them is chosen.
  private struct Link {
    /// `first` is the earlier file.
    ///
    /// `Int`. Its place in the list.
    let first: Int

    /// `second` is the later file.
    ///
    /// `Int`. Its place in the list.
    let second: Int

    /// `confidence` tells how much speaks for it.
    ///
    /// `Int`. Larger if the names fit, and if both files are in the same folder.
    let confidence: Int
  }

  /// `origin` tells which camera it was.
  ///
  /// `Origin`. Can only be compared.
  private let origin: Origin

  /// `date` is when the recording started.
  ///
  /// `StatedTime?`. `nil` if the camera did not write it.
  private let date: StatedTime?

  /// `length` is how long the file is.
  ///
  /// `Duration`. Until the last picture has ended.
  private let length: Duration

  /// `exposures` tells which pictures of the recording are in the file.
  ///
  /// `Range<Int>?`. `nil` if the camera does not count them.
  private let exposures: Range<Int>?

  /// `name` is the name from the camera.
  ///
  /// `ChapterName?`. `nil` if somebody has given the file another one.
  private let name: ChapterName?

  /// `folder` is where the file is.
  ///
  /// `URL`. The parts of a recording are mostly in the same one.
  private let folder: URL

  /// `init(_:at:)` collects what is known about a file.
  ///
  /// - Parameters:
  ///   - video: `RecordedVideo`. The open file.
  ///   - place: `URL`. Where it is. Its name counts too.
  public init(_ video: RecordedVideo, at place: URL) {
    let picture = video.movie.tracks.lazy.compactMap(\.picture).first
    let number = video.movie.userData.first { $0.type == "CAME" }?.content
    origin = Origin(
      model: video.telemetry.camera ?? video.movie.details.camera,
      camera: number.flatMap { try? $0.numbers(at: 0, count: $0.count, as: UInt8.self) },
      width: picture?.width, height: picture?.height)
    date = video.movie.details.date
    length = video.length
    exposures = video.telemetry.exposures
    name = ChapterName(place.lastPathComponent)
    folder = place.deletingLastPathComponent()
  }

  /// `followers(in:)` finds the files that go on where another one ends.
  ///
  /// - Parameter chapters: `[Chapter]`. All files, in any order.
  /// - Returns: `[Int: Int]`. The place of the next part in the list, by the place of the one
  ///   before it. Each file is there at most once as the next one. Files for which this is not
  ///   certain are left out.
  public static func followers(in chapters: [Chapter]) -> [Int: Int] {
    var starts: [Sign: [Int]] = [:]
    for (place, chapter) in chapters.enumerated() {
      for sign in chapter.start { starts[sign, default: []].append(place) }
    }
    let links = chapters.enumerated().flatMap { place, chapter in
      Set(chapter.end.flatMap { starts[$0] ?? [] }).compactMap { next in
        chapter.confidence(in: chapters[next]).map {
          Link(first: place, second: next, confidence: $0)
        }
      }
    }
    let next = best(of: links, for: \.first)
    let previous = best(of: links, for: \.second)
    return next.filter { previous[$1.second]?.first == $0 }.mapValues(\.second)
  }

  /// `best(of:for:)` finds the only good choice for each file.
  ///
  /// - Parameters:
  ///   - links: `[Link]`. All that are possible.
  ///   - file: `KeyPath<Link, Int>`. Whether the earlier or the later file has the choice.
  /// - Returns: `[Int: Link]`. The link with the most confidence, by the place of the file. Without
  ///   the files for which two are equally good.
  private static func best(of links: [Link], for file: KeyPath<Link, Int>) -> [Int: Link] {
    Dictionary(grouping: links) { $0[keyPath: file] }.compactMapValues { links in
      let highest = links.map(\.confidence).max()
      let best = links.filter { $0.confidence == highest }
      return best.count == 1 ? best[0] : nil
    }
  }

  /// `start` is how this file can be recognized as the next part of another one.
  ///
  /// `[Sign]`. Empty if nothing is known.
  private var start: [Sign] {
    [name.map { .name(origin: origin, name: $0) }, count(exposures?.lowerBound)]
      .compactMap(\.self)
  }

  /// `end` is how the next part of the recording can be recognized.
  ///
  /// `[Sign]`. Empty if nothing is known.
  private var end: [Sign] {
    [name.map { .name(origin: origin, name: $0.next) }, count(exposures?.upperBound)]
      .compactMap(\.self)
  }

  /// `count(_:)` describes a picture of the recording.
  ///
  /// - Parameter number: `Int?`. Its number.
  /// - Returns: `Sign?`. `nil` without a number or a date.
  private func count(_ number: Int?) -> Sign? {
    guard let number, let date else { return nil }
    return .count(origin: origin, date: date, number: number)
  }

  /// `confidence(in:)` tells how sure it is that another file goes on where this one ends.
  ///
  /// If both files have names from the camera, only these count, because the camera has never
  /// numbered two recordings in the same way at the same time. Without a date, only the names can
  /// have fitted. That is not enough for files in different folders.
  ///
  /// - Parameter next: `Chapter`. The other file, which has a sign that fits.
  /// - Returns: `Int?`. From 0 to 3. `nil` if it is another recording.
  private func confidence(in next: Chapter) -> Int? {
    let isNear = folder == next.folder
    let isNamed = name != nil && next.name != nil
    guard !isNamed || name?.next == next.name else { return nil }
    switch (date?.time, next.date?.time) {
    case (let date?, let nextDate?):
      let isSameTime = (.zero...length + Self.precision).contains(date.duration(to: nextDate))
      guard isSameTime else { return nil }
    case (nil, nil): guard isNear else { return nil }
    default: return nil
    }
    return (isNamed ? 2 : 0) + (isNear ? 1 : 0)
  }

  /// `precision` is how exact the dates in the files are.
  ///
  /// `Duration`. Cameras write whole seconds, some rounded up and some rounded down. Some may write
  /// when each part started. That is never later than the end of the part before it, because a
  /// camera cannot record two videos at the same time.
  private static let precision = Duration.seconds(2)
}
