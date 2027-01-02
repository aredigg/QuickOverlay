// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import MovieContainer
public import OverlayFoundation

/// `GoProRecording` is the telemetry inside of a video from a GoPro.
///
/// ## Purpose
///
/// Finds every sensor of every device that recorded something. A drone or a heart rate belt can be
/// recorded together with the camera.
public struct GoProRecording: Sendable {
  /// `streams` holds one stream for each sensor.
  ///
  /// `[GoProStream]`. In the order in which they first appear. Empty if the video has no telemetry
  /// from a GoPro.
  public let streams: [GoProStream]

  /// `camera` is the name of the model.
  ///
  /// `String?`. Such as "HERO9 Black". `nil` if the camera did not write it.
  public let camera: String?

  /// `settings` tells how the camera was set.
  ///
  /// `[SettingKind: SettingValue]`. Only those that the camera wrote.
  public let settings: [SettingKind: SettingValue]

  /// `otherSettings` holds the settings that this app does not understand.
  ///
  /// `[FourCharacterCode: String]`. By the names of the maker. Known identifiers of the camera and
  /// the recording are left out.
  public let otherSettings: [FourCharacterCode: String]

  /// `highlights` are the moments that were marked while recording.
  ///
  /// `[Highlight]`. In the order of time. Empty if there are none.
  public let highlights: [Highlight]

  /// `problems` tells what is damaged, although the rest can be used.
  ///
  /// `[FileError]`. Empty for a recording without faults.
  public let problems: [FileError]

  /// `init(_:progress:courtesy:)` finds the telemetry of a video, on another thread than that of
  /// the interface.
  ///
  /// Pieces that are together longer than the file must overlap. Those are not read, because a
  /// small damaged file could otherwise fill the memory.
  ///
  /// - Parameters:
  ///   - movie: `MovieFile`. The open video.
  ///   - progress: `consuming Subprogress?`. Told how much is done. `nil` if nobody wants to know.
  ///   - courtesy: `DiskCourtesy`. Tells how many pieces may be read at the same time.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled. Damage is
  ///   no reason to stop.
  @concurrent public init(
    _ movie: MovieFile, progress: consuming Subprogress? = nil,
    courtesy: DiskCourtesy = DiskCourtesy()
  ) async throws(FileError) {
    var problems: [FileError] = []
    let samples = Self.samples(in: movie, noting: &problems)
    let manager = progress.take()?.start(totalCount: samples.count)
    let pieces = try await Self.payloads(
      at: samples.map(\.range), in: movie.file, progress: manager, courtesy: courtesy)
    self.init(
      pieces, schedule: GoProSchedule(samples), header: GoProHeader(movie.userData),
      problems: problems)
  }

  /// `init(from:progress:)` opens a video, or telemetry that another program copied out of
  /// one.
  ///
  /// Without the video, the times come from the camera's clock or, for older models, from the
  /// number of pictures. The first piece then starts at zero.
  ///
  /// - Parameters:
  ///   - file: `any ReadableFile`. The file.
  ///   - progress: `consuming Subprogress?`. Told how much is done. `nil` if nobody wants to know.
  /// - Throws: `MovieError`. If the file is neither of them, or cannot be read.
  @concurrent public init(
    from file: any ReadableFile, progress: consuming Subprogress? = nil
  ) async throws(MovieError) {
    do throws(FileError) {
      if try await GPMFFile.isTelemetry(file) {
        let content = try await GPMFFile(file, progress: progress.take())
        self.init(
          content.pieces, schedule: GoProSchedule(content.pieces),
          header: GoProHeader(content.header), problems: [content.problem].compactMap(\.self))
        return
      }
    } catch {
      throw .unreadable(error)
    }
    let movie = try await MovieFile(file)
    do throws(FileError) {
      try await self.init(movie, progress: progress.take())
    } catch {
      throw .unreadable(error)
    }
  }

  /// `init(_:schedule:header:problems:)` sorts the pieces by sensors.
  ///
  /// - Parameters:
  ///   - payloads: `[GPMFPayload]`. All pieces of telemetry, in order.
  ///   - schedule: `GoProSchedule`. When each of them starts.
  ///   - header: `GoProHeader`. What the camera wrote about the whole recording.
  ///   - faults: `[FileError]`. What was damaged so far.
  private init(
    _ payloads: [GPMFPayload], schedule: GoProSchedule, header: GoProHeader,
    problems faults: [FileError]
  ) {
    (camera, settings, highlights) = (header.camera, header.settings, header.highlights)
    otherSettings = header.otherSettings
    var problems = header.problems + faults
    var places: [GPMFPayload.Sensor: Int] = [:]
    var sensors: [[(piece: Int, part: GPMFPayload.Part)]] = []
    for (piece, payload) in payloads.enumerated() {
      problems += payload.problems
      for part in payload.parts {
        if let place = places[part.sensor] {
          sensors[place].append((piece, part))
        } else {
          places[part.sensor] = sensors.count
          sensors.append([(piece, part)])
        }
      }
    }
    var clocks: [UInt32: GoProClock] = [:]
    for (sensor, place) in places where sensor.key == "SHUT" && sensor.number == 0 {
      clocks[sensor.device] = GoProClock(
        exposures: sensors[place].map { ($0.piece, $0.part.count.stamp) },
        starts: schedule.starts)
    }
    let exact = Set(places.keys.filter { $0.key == "GPS9" }.map(\.device))
    streams = sensors.compactMap { parts in
      guard let sensor = parts.first?.part.sensor else { return nil }
      return GoProStream(
        parts, schedule: schedule, clock: clocks[sensor.device],
        isReplaced: sensor.key == "GPS5" && exact.contains(sensor.device))
    }
    self.problems = problems
  }

  /// `track(in:)` finds the telemetry of a GoPro.
  ///
  /// - Parameter movie: `MovieFile`. The open video.
  /// - Returns: `MovieTrack?`. `nil` if the video has none.
  static func track(in movie: MovieFile) -> MovieTrack? {
    movie.tracks.first { $0.format == "gpmd" }
  }

  /// `samples(in:noting:)` finds the pieces of telemetry.
  ///
  /// - Parameters:
  ///   - movie: `MovieFile`. The open video.
  ///   - problems: `inout [FileError]`. Gets what is damaged.
  /// - Returns: `[MovieSample]`. In the order of time. Together not longer than the file.
  private static func samples(
    in movie: MovieFile, noting problems: inout [FileError]
  ) -> [MovieSample] {
    var samples = track(in: movie)?.samples(noting: &problems) ?? []
    var length = 0
    let end = samples.firstIndex { sample in
      length += sample.range.count
      return length > movie.file.size
    }
    if let end {
      problems.append(.damaged(position: samples[end].range.lowerBound))
      samples.removeSubrange(end...)
    }
    return samples
  }

  /// `exposures(in:)` finds out which part of a long recording a video is.
  ///
  /// The camera measures how long each picture is exposed, and counts these readings from the start
  /// of the recording. It does not start again when it starts a new file. Only the first and the
  /// last piece are read. Both can be shorter than the others.
  ///
  /// - Parameter movie: `MovieFile`. The open video.
  /// - Returns: `Range<Int>?`. The numbers of the readings. `nil` if the camera does not count, or
  ///   if the video holds more or fewer readings than it has counted, because several recordings
  ///   were joined.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled.
  static func exposures(in movie: MovieFile) async throws(FileError) -> Range<Int>? {
    var problems: [FileError] = []
    let samples = samples(in: movie, noting: &problems)
    guard let ends = samples.first.flatMap({ first in samples.last.map { [first, $0] } }) else {
      return nil
    }
    let pieces = try await payloads(
      at: ends.map(\.range), in: movie.file, progress: nil,
      courtesy: DiskCourtesy())
    let counts = pieces.compactMap { $0.parts.first { $0.sensor.key == "SHUT" }?.count }
    guard counts.count == 2, let start = counts[0].total.map({ $0 - counts[0].readings }),
      let end = counts[1].total, start < end
    else { return nil }
    let (first, last) = (counts[0].readings, counts[1].readings)
    let expected = Double(max(0, samples.count - 2) * max(first, last) + first + last)
    let isOne = samples.count == 1 || abs(Double(end - start) / expected - 1) < 0.25
    return isOne ? start..<end : nil
  }

  /// `payloads(at:in:progress:courtesy:)` reads pieces of telemetry, several at the same time.
  ///
  /// - Parameters:
  ///   - ranges: `[Range<Int>]`. Where the pieces are.
  ///   - file: `any ReadableFile`. The file that holds them.
  ///   - progress: `ProgressManager?`. Counts the pieces that are finished.
  ///   - courtesy: `DiskCourtesy`. Tells how many may be read at the same time.
  /// - Returns: `[GPMFPayload]`. In the same order as the places.
  /// - Throws: `FileError`. The first fault of the disk.
  private static func payloads(
    at ranges: [Range<Int>], in file: any ReadableFile, progress: ProgressManager?,
    courtesy: DiskCourtesy
  ) async throws(FileError) -> [GPMFPayload] {
    let result = await withTaskGroup(of: (Int, Result<GPMFPayload, FileError>).self) { group in
      var results: [Int: GPMFPayload] = [:]
      results.reserveCapacity(ranges.count)
      var next = 0
      while results.count < ranges.count {
        while next < min(ranges.count, results.count + courtesy.count) {
          let index = next
          group.addTask { (index, await Self.payload(at: ranges[index], in: file)) }
          next += 1
        }
        guard let (index, payload) = await group.next() else { break }
        switch payload {
        case .success(let payload):
          results[index] = payload
          progress?.complete(count: 1)
        case .failure(let error):
          group.cancelAll()
          return Result<[Int: GPMFPayload], FileError>.failure(error)
        }
      }
      return .success(results)
    }
    let payloads = try result.get()
    return ranges.indices.compactMap { payloads[$0] }
  }

  /// `payload(at:in:)` reads one piece of telemetry.
  ///
  /// - Parameters:
  ///   - range: `Range<Int>`. Where it is.
  ///   - file: `any ReadableFile`. The file that holds it.
  /// - Returns: `Result<GPMFPayload, FileError>`. The piece, or the fault of the disk. A piece that
  ///   is too long is not read, and says that it is damaged.
  private static func payload(
    at range: Range<Int>, in file: any ReadableFile
  ) async -> Result<GPMFPayload, FileError> {
    guard range.count <= GPMFPayload.longest else {
      return .success(GPMFPayload(damagedAt: range.lowerBound))
    }
    do throws(FileError) {
      let bytes = try await file.bytes(in: range)
      return .success(GPMFPayload(ByteView(bytes, position: range.lowerBound)))
    } catch {
      return .failure(error)
    }
  }
}
