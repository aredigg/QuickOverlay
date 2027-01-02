// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import MovieContainer
public import OverlayFoundation

/// `RecordedVideo` is an open video, together with what the camera measured while it recorded.
///
/// ## Purpose
///
/// Every part of the app that shows a video also needs its telemetry. Both come from one file, so
/// they are opened together. The telemetry itself is only read when somebody needs it.
public struct RecordedVideo: Sendable {
  /// `movie` tells what is in the file: pictures, sound and other data.
  ///
  /// `MovieFile`. The open file.
  public let movie: MovieFile

  /// `telemetry` reads what the camera has measured.
  ///
  /// `RecordedTelemetry`. It knows the camera already.
  public let telemetry: RecordedTelemetry

  /// `pictures` is the track that is seen.
  ///
  /// `MovieTrack?`. The first one, as in every player. `nil` if the file has only sound or data.
  public var pictures: MovieTrack? { movie.tracks.first { $0.picture != nil } }

  /// `length` is how long the video is shown.
  ///
  /// `Duration`. Until the last picture has ended. Sound and telemetry are often a little longer,
  /// or shorter. Until everything has ended if there are no pictures.
  public var length: Duration {
    let start = VideoTime(nanoseconds: 0)
    return pictures?.segments.map(\.video.upperBound).max().map(start.duration) ?? movie.length
  }

  /// `init(_:)` opens a video, on another thread than that of the interface.
  ///
  /// - Parameter file: `any ReadableFile`. The file.
  /// - Throws: `MovieError`. If the file is not a video, is not finished, or cannot be read.
  @concurrent public init(_ file: any ReadableFile) async throws(MovieError) {
    movie = try await MovieFile(file)
    do throws(FileError) {
      telemetry = try await RecordedTelemetry(of: movie)
    } catch {
      throw .unreadable(error)
    }
  }
}
