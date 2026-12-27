// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import MovieContainer
public import OverlayFoundation

/// `JoinedVideo` is a whole recording, in however many files it is.
///
/// ## Purpose
///
/// Everything that shows or analyzes a recording works with one timeline. Here the files are put
/// one after the other, and the telemetry of each one is moved to the time of its pictures.
public struct JoinedVideo: Sendable {
  /// `Part` is one file of the recording.
  ///
  /// ## Purpose
  ///
  /// A player and an export must know which file to read at which time.
  public struct Part: Sendable {
    /// `video` is the open file.
    ///
    /// `RecordedVideo`. Its own times start at zero.
    public let video: RecordedVideo

    /// `start` is when the file starts in the recording.
    ///
    /// `VideoTime`. As soon as the last picture of the file before it has ended.
    public let start: VideoTime

    /// `telemetry` tells when the telemetry of the file is shown in the recording.
    ///
    /// `[TrackSegment]`. Not longer than the pictures. Empty if there is no telemetry.
    fileprivate let telemetry: [TrackSegment]

    /// `telemetryLength` is how long the telemetry of the file is.
    ///
    /// `Duration`. More than what is shown, if the video was cut.
    fileprivate let telemetryLength: Duration

    /// `Measurements` is what was measured in one file.
    ///
    /// `(values: [MeasurementKind: MeasurementValues], problems: [FileError])`. With the time of
    /// the file. The second part tells what is damaged.
    fileprivate typealias Measurements = (
      values: [MeasurementKind: MeasurementValues], problems: [FileError]
    )

    /// `init(_:at:)` places a file in the recording.
    ///
    /// - Parameters:
    ///   - video: `RecordedVideo`. The open file.
    ///   - start: `VideoTime`. When it starts.
    fileprivate init(_ video: RecordedVideo, at start: VideoTime) {
      self.video = video
      self.start = start
      let track = GoProRecording.track(in: video.movie)
      telemetryLength = track?.length ?? .zero
      telemetry = (track?.segments ?? []).compactMap { segment in
        segment.placed(at: start, lasting: video.length)
      }
    }

    /// `measurements(of:)` reads what was measured in this file.
    ///
    /// - Parameter kinds: `Set<MeasurementKind>`. What is needed.
    /// - Returns: `Measurements`. Not complete if the task was cancelled.
    fileprivate func measurements(of kinds: Set<MeasurementKind>) -> Measurements {
      var found: Measurements = ([:], [])
      for stream in video.telemetry.streams where !Task.isCancelled {
        let missing = kinds.subtracting(found.values.keys)
        guard !missing.isDisjoint(with: stream.kinds) else { continue }
        let measured = stream.measurements(noting: &found.problems)
        for kind in missing { found.values[kind] = measured[kind] }
      }
      return found
    }
  }

  /// `parts` are the files.
  ///
  /// `[Part]`. In the order in which they are shown.
  public let parts: [Part]

  /// `length` is how long the whole recording is.
  ///
  /// `Duration`. Until the last picture has ended.
  public let length: Duration

  /// `init(_:)` puts files one after the other.
  ///
  /// - Parameter videos: `[RecordedVideo]`. In the order of the recording. The recording is empty
  ///   without them.
  public init(_ videos: [RecordedVideo]) {
    let start = VideoTime(nanoseconds: 0)
    var end = start
    parts = videos.map { video in
      defer { end = end.advanced(by: video.length) }
      return Part(video, at: end)
    }
    length = start.duration(to: end)
  }

  /// `pictureTimes()` finds out when each picture of the whole recording is seen, on another thread
  /// than that of the interface.
  ///
  /// - Returns: `PictureTimes?`. With the time of the recording. `nil` if it has no pictures.
  @concurrent public func pictureTimes() async -> PictureTimes? {
    let files = parts.compactMap { part in
      part.video.pictures.map { track in
        (
          track,
          track.segments.compactMap { $0.placed(at: part.start, lasting: part.video.length) }
        )
      }
    }
    return PictureTimes(files, end: VideoTime(nanoseconds: 0).advanced(by: length))
  }

  /// `measurements(of:)` reads what was measured in the whole recording, on another thread than
  /// that of the interface.
  ///
  /// The times are those of the pictures: a reading at ten seconds belongs to the picture that is
  /// shown after ten seconds, also if the video was cut, and in whichever file it is.
  ///
  /// - Parameter kinds: `Set<MeasurementKind>`. What is needed. Everything else is not read.
  /// - Returns: `(values: [MeasurementKind: MeasurementValues], problems: [FileError])`. Only what
  ///   was really measured, and what is damaged. If several sensors have measured the same, the
  ///   first one in each file counts.
  /// - Throws: `CancellationError`. If the task was cancelled.
  @concurrent public func measurements(
    of kinds: Set<MeasurementKind>
  ) async throws(CancellationError) -> (
    values: [MeasurementKind: MeasurementValues], problems: [FileError]
  ) {
    let found = await withTaskGroup(of: (Int, Part.Measurements).self) { group in
      for (number, part) in parts.enumerated() {
        group.addTask { (number, part.measurements(of: kinds)) }
      }
      return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
    }
    let files = parts.indices.compactMap { found[$0] }
    let values = await withTaskGroup(of: (MeasurementKind, MeasurementValues?).self) { group in
      for kind in kinds {
        let pieces = zip(parts, files).flatMap { part, file in
          file.values[kind].map { values in
            part.telemetry.map { (values, $0, part.telemetryLength) }
          } ?? []
        }
        group.addTask { (kind, MeasurementValues(joining: pieces)) }
      }
      return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
    }
    guard !Task.isCancelled else { throw CancellationError() }
    return (values, files.flatMap(\.problems))
  }
}

extension SourceTime {
  /// `init(_:)` tells which moment of the measurements belongs to a picture.
  ///
  /// It is the same moment, because ``JoinedVideo`` has moved everything that was measured to its
  /// pictures. Telemetry from anywhere else has a time of its own.
  ///
  /// - Parameter moment: `VideoTime`. When the picture appears in the whole recording.
  public init(_ moment: VideoTime) {
    self.init(nanoseconds: moment.nanoseconds)
  }
}
