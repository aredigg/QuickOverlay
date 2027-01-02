// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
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

    /// `pictures` are the pictures of the file, and when they are shown in the recording.
    ///
    /// `(track: MovieTrack, segments: [TrackSegment])?`. `nil` if the file has none.
    var pictures: (track: MovieTrack, segments: [TrackSegment])? {
      video.pictures.map { track in
        (track, track.segments.compactMap { $0.placed(at: start, lasting: video.length) })
      }
    }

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

    /// `measurements(of:in:during:)` understands what was measured in this file.
    ///
    /// - Parameters:
    ///   - kinds: `Set<MeasurementKind>`. What is needed.
    ///   - recording: `GoProRecording`. The telemetry of the file.
    ///   - period: `Range<SourceTime>?`. Only what was measured near this time. `nil` for
    ///     everything.
    /// - Returns: `Measurements`. Not complete if the task was cancelled.
    fileprivate func measurements(
      of kinds: Set<MeasurementKind>, in recording: GoProRecording,
      during period: Range<SourceTime>? = nil
    ) -> Measurements {
      var found: Measurements = ([:], [])
      for stream in recording.streams where !Task.isCancelled {
        let missing = kinds.subtracting(found.values.keys)
        guard !missing.isDisjoint(with: stream.kinds) else { continue }
        let measured = stream.measurements(during: period, noting: &found.problems)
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
    PictureTimes(parts.compactMap(\.pictures), end: VideoTime(nanoseconds: 0).advanced(by: length))
  }

  /// `checkPictures(during:)` finds out if the pictures of a period can be read, on another thread
  /// than that of the interface.
  ///
  /// They are read one after the other, and then forgotten. But macOS keeps them for a while. So a
  /// player that needs them gets them at once afterwards.
  ///
  /// - Parameter period: `Range<VideoTime>`. All pictures that appear in it are read. It can start
  ///   before the recording, and end after it.
  /// - Throws: `FileError`. Tells why the first one that is missing cannot be read.
  @concurrent public func checkPictures(
    during period: Range<VideoTime>
  ) async throws(FileError) {
    for part in parts {
      guard let (track, segments) = part.pictures else { continue }
      let shown = segments.filter { $0.video.overlaps(period) }
      var problems: [FileError] = []
      for sample in track.samples(noting: &problems) {
        let time = sample.time.lowerBound
        let isNeeded = shown.contains {
          time < $0.track.upperBound && period.contains($0.videoTime(of: time))
        }
        if isNeeded { _ = try await part.video.movie.file.bytes(in: sample.range) }
      }
    }
  }

  /// `measurements(of:around:)` reads only what was measured near a moment.
  ///
  /// A long recording has tens of millions of readings. This unpacks a few hundred of them, and
  /// finds the same value for this moment.
  ///
  /// - Parameters:
  ///   - kinds: `Set<MeasurementKind>`. What is needed.
  ///   - moment: `VideoTime`. The moment.
  /// - Returns: `[MeasurementKind: MeasurementValues]`. The readings of about two seconds before
  ///   and after it. Without those kinds that were not measured then.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled. The disk is
  ///   only needed if the telemetry was not read before.
  @concurrent public func measurements(
    of kinds: Set<MeasurementKind>, around moment: VideoTime
  ) async throws(FileError) -> [MeasurementKind: MeasurementValues] {
    let period = moment.advanced(by: .seconds(-2))..<moment.advanced(by: .seconds(2))
    var pieces: [MeasurementKind: [MeasurementValues.Piece]] = [:]
    for part in parts {
      for segment in part.telemetry where segment.video.overlaps(period) {
        let recording = try await part.video.telemetry.recording()
        let ends = [period.lowerBound, period.upperBound].map {
          SourceTime(nanoseconds: segment.trackTime(of: $0).nanoseconds)
        }
        let found = part.measurements(of: kinds, in: recording, during: ends[0]..<ends[1])
        for (kind, values) in found.values {
          pieces[kind, default: []].append((values, segment, part.telemetryLength))
        }
      }
    }
    return pieces.compactMapValues { MeasurementValues(joining: $0) }
  }

  /// `sensors(courtesy:)` tells what the camera has measured in any of the files.
  ///
  /// - Parameter courtesy: `DiskCourtesy`. Lets a player use the disk first.
  /// - Returns: `[FoundSensor]`. Each sensor once, in the order of the camera. Those without any
  ///   readings are left out.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled.
  @concurrent public func sensors(
    courtesy: DiskCourtesy = DiskCourtesy()
  ) async throws(FileError) -> [FoundSensor] {
    var found: [FoundSensor] = []
    for part in parts {
      let streams = try await part.video.telemetry.recording(courtesy: courtesy).streams
      for sensor in streams.compactMap(FoundSensor.init)
      where !found.contains(where: { ($0.name, $0.kinds) == (sensor.name, sensor.kinds) }) {
        found.append(sensor)
      }
    }
    return found
  }

  /// `measurements(of:progress:courtesy:)` reads what was measured in the whole recording, on
  /// another thread than that of the interface.
  ///
  /// The times are those of the pictures: a reading at ten seconds belongs to the picture that is
  /// shown after ten seconds, also if the video was cut, and in whichever file it is.
  ///
  /// The first time, this can take many seconds if the disk is slow. The files are read one after
  /// the other.
  ///
  /// - Parameters:
  ///   - kinds: `Set<MeasurementKind>`. What is needed. Nothing else is calculated.
  ///   - progress: `consuming Subprogress?`. Told how much is read. `nil` if nobody wants to know.
  ///   - courtesy: `DiskCourtesy`. Lets a player use the disk first.
  /// - Returns: `(values: [MeasurementKind: MeasurementValues], problems: [FileError])`. Only what
  ///   was really measured, and what is damaged. If several sensors have measured the same, the
  ///   first one in each file counts.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled.
  @concurrent public func measurements(
    of kinds: Set<MeasurementKind>, progress: consuming Subprogress? = nil,
    courtesy: DiskCourtesy = DiskCourtesy()
  ) async throws(FileError) -> (
    values: [MeasurementKind: MeasurementValues], problems: [FileError]
  ) {
    let total = progress?.start(totalCount: parts.count)
    var recordings: [GoProRecording] = []
    for part in parts {
      recordings.append(
        try await part.video.telemetry.recording(asPartOf: total, courtesy: courtesy))
    }
    let found = await withTaskGroup(of: (Int, Part.Measurements).self) { group in
      for (number, (part, recording)) in zip(parts, recordings).enumerated() {
        group.addTask { (number, part.measurements(of: kinds, in: recording)) }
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
    guard !Task.isCancelled else { throw .cancelled }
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
