// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `GoProStream` is everything that one sensor of a camera recorded.
///
/// ## Purpose
///
/// Lists what there is before the values are read. A long recording has many millions of values,
/// and most of them are never shown.
public struct GoProStream: Sendable {
  /// `device` is the name of the camera, or of a sensor that was connected to it.
  ///
  /// `String?`. Such as "HERO9 Black". `nil` if it has none.
  public let device: String?

  /// `key` tells what was recorded.
  ///
  /// `FourCharacterCode`. Such as `ACCL` for acceleration. New cameras add new ones.
  public let key: FourCharacterCode

  /// `name` is what the camera calls the stream.
  ///
  /// `String?`. In English, such as "Accelerometer". `nil` if it has no name.
  public let name: String?

  /// `rate` is how many readings the sensor makes in a second.
  ///
  /// `Double?`. Measured, not what the maker states. `nil` if there are no readings.
  public let rate: Double?

  /// `kinds` tells what the app can show from this stream.
  ///
  /// `[MeasurementKind]`. Empty if the app does not know the stream, or if the camera wrote the
  /// same measurements better in another one. The readings can be used nevertheless.
  public let kinds: [MeasurementKind]

  /// `parts` holds the pieces of the stream.
  ///
  /// `[ByteView]`. In the order of the recording. Never empty.
  private let parts: [ByteView]

  /// `beats` tells when the readings of each piece were made.
  ///
  /// `[GoProRhythm.Beat]`. One for each piece, in the same order.
  private let beats: [GoProRhythm.Beat]

  /// `init(_:schedule:clock:isReplaced:)` joins what a sensor recorded.
  ///
  /// The result is `nil` if there is nothing. If the camera does not count its readings, a missing
  /// piece is believed to have had as many as the one before.
  ///
  /// - Parameters:
  ///   - parts: `[(piece: Int, part: GPMFPayload.Part)]`. All from the same sensor, in order, with
  ///     the number of the piece of telemetry.
  ///   - schedule: `GoProSchedule`. When each piece of telemetry starts.
  ///   - clock: `GoProClock?`. The clock of the device. `nil` if it wrote none.
  ///   - isReplaced: `Bool`. `true` if another stream has the same measurements, but better.
  init?(
    _ parts: [(piece: Int, part: GPMFPayload.Part)], schedule: GoProSchedule,
    clock: GoProClock?, isReplaced: Bool
  ) {
    guard let first = parts.first else { return nil }
    device = first.part.device
    key = first.part.sensor.key
    name = first.part.name
    kinds = isReplaced ? [] : Self.collector(for: first.part.content, from: device)?.kinds ?? []
    self.parts = parts.map(\.part.content)
    var pieces: [GoProRhythm.Piece] = []
    var (total, latest, next) = (0, 0, first.piece)
    for (piece, part) in parts {
      let start = schedule.starts[piece]
      let stamped = part.count.stamp.flatMap { clock?.time(of: $0, in: piece) }
        .flatMap { abs($0 - start) < Self.longestDelay ? $0 : nil }
      let readings = part.count.readings
      let missing = (piece - next) * latest
      let before = part.count.total.map { $0 - readings } ?? total + missing
      pieces.append(
        GoProRhythm.Piece(
          time: (stamped ?? start) - part.count.delay, isExact: stamped != nil, first: before,
          count: readings))
      (total, latest, next) = (before + readings, readings, piece + 1)
    }
    let rhythm = GoProRhythm(pieces, length: schedule.length)
    beats = rhythm.beats
    rate = pieces.contains { $0.count > 0 } ? 1 / rhythm.interval : nil
  }

  /// `longestDelay` is how far the clock of the camera can be from the time of the video.
  ///
  /// `Double`. In seconds. Real cameras stay below 0.2. The clock is damaged beyond this.
  private static let longestDelay = 2.0

  /// `largestCount` is the largest number of values that are read from the stream.
  ///
  /// `Int`. The fastest sensor of all cameras needs seven hours for so many. A damaged file could
  /// otherwise unpack a few bytes to millions of values, again and again.
  var largestCount = 250_000_000

  /// `readings(noting:)` reads all values, with their time and their right size and axis.
  ///
  /// - Parameter problems: `inout [FileError]`. Damaged pieces are added to it.
  /// - Returns: `GoProReadings`. The axes of motion sensors are always up, left and back, as GoPro
  ///   defines them. Damaged pieces are left out, and also those that have another number of
  ///   axes than the first one. The others keep their time.
  public func readings(noting problems: inout [FileError]) -> GoProReadings {
    var readings = GoProReadings(times: [], columns: [])
    visit(noting: &problems) { _, next, _ in readings.append(next) }
    return readings
  }

  /// `measurements(during:noting:)` reads what the app knows how to show.
  ///
  /// - Parameters:
  ///   - period: `Range<SourceTime>?`. Only the pieces that start in this time are read, which is
  ///     much faster. `nil` for everything.
  ///   - problems: `inout [FileError]`. Damaged pieces are added to it.
  /// - Returns: `[MeasurementKind: MeasurementValues]`. In standard units. Only those of `kinds`,
  ///   and only those that were really measured.
  public func measurements(
    during period: Range<SourceTime>? = nil, noting problems: inout [FileError]
  ) -> [MeasurementKind: MeasurementValues] {
    guard !kinds.isEmpty, var collector = Self.collector(for: parts[0], from: device) else {
      return [:]
    }
    visit(during: period, noting: &problems) { stream, next, beat throws(FileError) in
      try collector.add(next, from: stream, at: beat)
    }
    return collector.measurements
  }

  /// `collector(for:from:)` finds the code that understands a stream.
  ///
  /// - Parameters:
  ///   - part: `ByteView`. The first piece of the stream.
  ///   - device: `String?`. The name of the camera or of another device.
  /// - Returns: `(any GoProCollector)?`. Empty. `nil` if the app does not know the stream.
  private static func collector(for part: ByteView, from device: String?) -> (any GoProCollector)? {
    var problems: [FileError] = []
    guard let stream = GPMFStream(part, from: device, noting: &problems) else { return nil }
    return GoProSatellites(stream) ?? GoProPictures(stream) ?? GoProSensor(stream)
  }

  /// `visit(during:noting:_:)` reads one piece after the other.
  ///
  /// - Parameters:
  ///   - period: `Range<SourceTime>?`. Only the pieces that start in this time are read. `nil`
  ///     for everything.
  ///   - problems: `inout [FileError]`. Damaged pieces are added to it.
  ///   - use: `(GPMFStream, GoProReadings, GoProRhythm.Beat) throws(FileError) -> Void`. Gets each
  ///     piece that is not damaged, with its readings and the time of each picture. All of them
  ///     have the same number of columns.
  private func visit(
    during period: Range<SourceTime>? = nil, noting problems: inout [FileError],
    _ use: (GPMFStream, GoProReadings, GoProRhythm.Beat) throws(FileError) -> Void
  ) {
    var width: Int?
    var total = 0
    for (part, beat) in zip(parts, beats) where period?.contains(beat.time(of: 0)) != false {
      do throws(FileError) {
        guard let stream = GPMFStream(part, from: device, noting: &problems) else { continue }
        let columns = try stream.columns()
        let places = stream.count.places
        guard columns.allSatisfy({ $0.values.count == places.count }),
          columns.count == width ?? columns.count
        else { throw part.damage() }
        width = columns.count
        total += columns.count * places.count
        guard total <= largestCount else {
          problems.append(part.damage())
          return
        }
        try use(stream, GoProReadings(times: places.map(beat.time), columns: columns), beat)
      } catch {
        problems.append(error)
      }
    }
  }
}
