// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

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

  /// `longestPayload` is the longest piece of telemetry that is believed.
  ///
  /// `Int`. In bytes. Real ones have less than 30,000. A damaged file could otherwise fill the
  /// memory.
  private static let longestPayload = 4_194_304

  /// `init(_:)` finds the telemetry of a video, on another thread than that of the interface.
  ///
  /// - Parameter movie: `MovieFile`. The open video.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled. Damage is
  ///   no reason to stop.
  @concurrent public init(_ movie: MovieFile) async throws(FileError) {
    let header = GoProHeader(movie.userData)
    (camera, settings, highlights) = (header.camera, header.settings, header.highlights)
    otherSettings = header.otherSettings
    var problems = header.problems
    let samples = movie.tracks.first { $0.format == "gpmd" }?.samples(noting: &problems) ?? []
    let payloads = try await Self.payloads(at: samples.map(\.range), in: movie.file)
    let starts = samples.map { Double($0.time.lowerBound.nanoseconds) / 1e9 }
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
        exposures: sensors[place].map { ($0.piece, $0.part.count.stamp) }, starts: starts)
    }
    let exact = Set(places.keys.filter { $0.key == "GPS9" }.map(\.device))
    streams = sensors.compactMap { parts in
      guard let sensor = parts.first?.part.sensor else { return nil }
      return GoProStream(
        parts, starts: starts, clock: clocks[sensor.device],
        isReplaced: sensor.key == "GPS5" && exact.contains(sensor.device))
    }
    self.problems = problems
  }

  /// `payloads(at:in:)` reads all pieces of telemetry, eight at the same time.
  ///
  /// - Parameters:
  ///   - ranges: `[Range<Int>]`. Where the pieces are.
  ///   - file: `any ReadableFile`. The file that holds them.
  /// - Returns: `[GPMFPayload]`. In the same order as the places.
  /// - Throws: `FileError`. The first fault of the disk.
  private static func payloads(
    at ranges: [Range<Int>], in file: any ReadableFile
  ) async throws(FileError) -> [GPMFPayload] {
    let result = await withTaskGroup(of: (Int, Result<GPMFPayload, FileError>).self) { group in
      var results: [Int: GPMFPayload] = [:]
      results.reserveCapacity(ranges.count)
      var next = 0
      while results.count < ranges.count {
        while next < min(ranges.count, results.count + 8) {
          let index = next
          group.addTask { (index, await Self.payload(at: ranges[index], in: file)) }
          next += 1
        }
        guard let (index, payload) = await group.next() else { break }
        switch payload {
        case .success(let payload): results[index] = payload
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
    guard range.count <= longestPayload else {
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
