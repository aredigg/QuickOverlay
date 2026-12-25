// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import MovieContainer
public import OverlayFoundation

/// `RecordedVideo` is an open video, together with what the camera measured while it recorded.
///
/// ## Purpose
///
/// Every part of the app that shows a video also needs its telemetry. Both come from one file, so
/// they are opened together, and the file is read only once.
public struct RecordedVideo: Sendable {
  /// `movie` tells what is in the file: pictures, sound and other data.
  ///
  /// `MovieFile`. The open file.
  public let movie: MovieFile

  /// `telemetry` holds the readings of the camera.
  ///
  /// `GoProRecording`. Without streams if the video has none that the app understands.
  public let telemetry: GoProRecording

  /// `init(_:progress:)` opens a video, on another thread than that of the interface.
  ///
  /// - Parameters:
  ///   - file: `any ReadableFile`. The file.
  ///   - progress: `consuming Subprogress?`. Told how much is done. `nil` if nobody wants to know.
  /// - Throws: `MovieError`. If the file is not a video, is not finished, or cannot be read.
  @concurrent public init(
    _ file: any ReadableFile, progress: consuming Subprogress? = nil
  ) async throws(MovieError) {
    movie = try await MovieFile(file)
    do throws(FileError) {
      telemetry = try await GoProRecording(movie, progress: progress.take())
    } catch {
      throw .unreadable(error)
    }
  }
}
