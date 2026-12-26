// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `MovieFile` is an open MP4 or MOV file.
///
/// ## Purpose
///
/// Apple's frameworks play such files, but do not show the telemetry of a GoPro. This type finds
/// everything in the file, and reads only what is needed.
public struct MovieFile: Sendable {
  /// `file` gives the bytes.
  ///
  /// `any ReadableFile`. Stays open as long as this value exists.
  public let file: any ReadableFile

  /// `outerBoxes` tells what the file consists of.
  ///
  /// `[OuterBox]`. In the order of the file.
  public let outerBoxes: [OuterBox]

  /// `index` tells what is in the file, and where.
  ///
  /// `[Box]`. The content of the box `moov`, mostly one box for each track.
  public let index: [Box]

  /// `userData` is what the maker of the camera wrote beside the tracks.
  ///
  /// `[Box]`. Every maker has other ones. Empty if there are none.
  public var userData: [Box] { index["udta"]?.boxes() ?? [] }

  /// `tracks` tells what is shown, and when.
  ///
  /// `[MovieTrack]`. Pictures, sound, timecode and telemetry, in the order of the file.
  public let tracks: [MovieTrack]

  /// `length` is how long the video is.
  ///
  /// `Duration`. Until all tracks have ended. Zero if there is nothing to show.
  public var length: Duration {
    let start = VideoTime(nanoseconds: 0)
    return start.duration(to: tracks.flatMap(\.segments).map(\.video.upperBound).max() ?? start)
  }

  /// `details` tells when, where and with which camera the video was recorded.
  ///
  /// `MovieDetails`. As far as the file tells.
  public let details: MovieDetails

  /// `identity` tells this video from all others.
  ///
  /// `MovieIdentity`. A copy of the file has the same one.
  public let identity: MovieIdentity

  /// `problems` holds what was wrong, although the file can be used.
  ///
  /// `[FileError]`. Empty for a file without faults.
  public let problems: [FileError]

  /// `init(_:)` opens a file, on another thread than that of the interface.
  ///
  /// - Parameter file: `any ReadableFile`. The file to open.
  /// - Throws: `MovieError`. If the file is not a video, is not finished, or cannot be read.
  @concurrent public init(_ file: any ReadableFile) async throws(MovieError) {
    let outline: FileOutline
    let index: MovieIndex?
    do {
      outline = try await FileOutline(of: file)
      index = try await outline.index(of: file)
    } catch {
      throw .unreadable(error)
    }
    guard outline.isMovie else { throw .notAMovie }
    guard let index else { throw outline.problem.map { .unreadable($0) } ?? .unfinished }
    self.file = file
    self.index = index.boxes
    tracks = index.tracks
    details = MovieDetails(index.boxes)
    identity = index.identity
    problems = [outline.problem].compactMap(\.self) + index.problems
    outerBoxes = outline.boxes
  }
}
