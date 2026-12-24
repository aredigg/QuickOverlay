// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `GoProRhythm` calculates when each reading of a sensor was made.
///
/// ## Purpose
///
/// No sensor works exactly at its stated rate, and the rate changes with the temperature. So it is
/// measured all the time. Newer cameras write exactly when they read a sensor. For the others, a
/// line through about half a minute replaces the rough time of each piece.
struct GoProRhythm: Sendable {
  /// `Piece` is what is known about the readings in one piece of telemetry.
  ///
  /// ## Purpose
  ///
  /// Joins what the camera counted with the time of the video.
  struct Piece: Sendable {
    /// `time` is when the first reading was made.
    ///
    /// `Double`. In seconds from the start of the video.
    var time: Double

    /// `isExact` tells if the time comes from the clock of the camera.
    ///
    /// `Bool`. `false` if it is only the start of the piece, up to one reading too early.
    var isExact: Bool

    /// `first` is the number of the first reading, counted from the start of the recording.
    ///
    /// `Int`. Starts again if recordings were joined.
    var first: Int

    /// `count` is how many readings there are.
    ///
    /// `Int`. Can be zero.
    var count: Int
  }

  /// `Beat` tells when the readings of one piece were made.
  ///
  /// ## Purpose
  ///
  /// Two numbers are enough for thousands of readings.
  struct Beat: Equatable, Sendable {
    /// `start` is when the first reading was made.
    ///
    /// `Double`. In seconds from the start of the video.
    var start: Double

    /// `interval` is the time between two readings.
    ///
    /// `Double`. In seconds. Greater than zero.
    var interval: Double

    /// `time(of:)` tells when a reading was made.
    ///
    /// - Parameter reading: `Int`. Its number in this piece, counted from zero.
    /// - Returns: `SourceTime`. Counted from the start of the telemetry in the video.
    func time(of reading: Int) -> SourceTime {
      let nanoseconds = ((start + Double(reading) * interval) * 1e9).rounded()
      return SourceTime(
        nanoseconds: Int64(exactly: nanoseconds) ?? (nanoseconds < 0 ? .min : .max))
    }
  }

  /// `reach` is how many pieces before and after one are looked at together.
  ///
  /// `Int`. Each lasts about one second.
  private static let reach = 15

  /// `beats` holds the result.
  ///
  /// `[Beat]`. One for each piece, in the same order. No reading is later than one of a later
  /// piece.
  let beats: [Beat]

  /// `interval` is the usual time between two readings.
  ///
  /// `Double`. In seconds. Greater than zero.
  let interval: Double

  /// `init(_:length:)` measures the rate.
  ///
  /// - Parameters:
  ///   - pieces: `[Piece]`. In the order of the recording.
  ///   - length: `Double`. How long a piece lasts, in seconds. Tells the rate if there is only one.
  init(_ pieces: [Piece], length: Double) {
    let filled = pieces.indices.filter { pieces[$0].count > 0 }
    let steps = zip(filled, filled.dropFirst())
      .map { (pieces[$1].time - pieces[$0].time) / Double(pieces[$0].count) }
      .filter { $0 > 0 }.sorted()
    let count = Double(filled.first.map { pieces[$0].count } ?? 1)
    let interval = steps.isEmpty ? (length > 0 ? length : 1) / count : steps[steps.count / 2]
    var beats = pieces.map { Beat(start: $0.time, interval: interval) }
    for run in filled.runs(where: { pieces[$0].isFollowed(by: pieces[$1], interval: interval) }) {
      for place in run.indices where !pieces[run[place]].isExact {
        let near = run[
          max(run.startIndex, place - Self.reach)..<min(run.endIndex, place + Self.reach + 1)]
        beats[run[place]].start = Self.smoothTime(
          of: pieces[run[place]], among: near.map { pieces[$0] }, interval: interval)
      }
    }
    Self.connect(&beats, of: pieces, at: filled, interval: interval)
    self.beats = beats
    let intervals = filled.map { beats[$0].interval }.sorted()
    self.interval = intervals.isEmpty ? interval : intervals[intervals.count / 2]
  }

  /// `connect(_:of:at:interval:)` lets each piece last until the next one starts.
  ///
  /// The interval stays the usual one before an interruption, or shorter if the next piece starts
  /// too soon. A piece that seems to start before the previous one is moved behind it.
  ///
  /// - Parameters:
  ///   - beats: `inout [Beat]`. The time of each piece. Gets the right intervals.
  ///   - pieces: `[Piece]`. The pieces, in the same order.
  ///   - filled: `[Int]`. The places of those with readings.
  ///   - interval: `Double`. The usual time between two readings.
  private static func connect(
    _ beats: inout [Beat], of pieces: [Piece], at filled: [Int], interval: Double
  ) {
    var latest = interval
    for (index, next) in zip(filled, filled.dropFirst()) {
      let count = Double(pieces[index].count)
      let limit = (beats[next].start - beats[index].start) / count
      if limit < 1e-8 {
        beats[index].interval = latest
        beats[next].start = beats[index].start + count * latest
      } else if pieces[index].isFollowed(by: pieces[next], interval: interval) {
        beats[index].interval = limit
        latest = limit
      } else {
        beats[index].interval = min(latest, limit)
        latest = interval
      }
    }
    if let last = filled.last { beats[last].interval = latest }
  }

  /// `smoothTime(of:among:interval:)` finds the time of a piece from its neighbors.
  ///
  /// This is the line with the smallest squared distance to all of their times. If it is far from
  /// the time of the piece, the sensor does not work evenly, and the line is not used.
  ///
  /// - Parameters:
  ///   - own: `Piece`. The piece.
  ///   - near: `[Piece]`. The piece and its neighbors, without an interruption.
  ///   - interval: `Double`. The usual time between two readings, for a piece without neighbors.
  /// - Returns: `Double`. In seconds.
  private static func smoothTime(of own: Piece, among near: [Piece], interval: Double) -> Double {
    let number = Double(near.count)
    let middle = near.reduce(0) { $0 + Double($1.first - own.first) } / number
    let time = near.reduce(0) { $0 + ($1.time - own.time) } / number
    var (common, spread) = (0.0, 0.0)
    for piece in near {
      let distance = Double(piece.first - own.first) - middle
      common += distance * (piece.time - own.time - time)
      spread += distance * distance
    }
    let shift = time - middle * (spread > 0 ? common / spread : interval)
    return abs(shift) < 2 * interval + 0.1 ? own.time + shift : own.time
  }
}

extension GoProRhythm.Piece {
  /// `isFollowed(by:interval:)` tells if nothing is missing between two pieces.
  ///
  /// - Parameters:
  ///   - next: `Self`. The next piece with readings.
  ///   - interval: `Double`. The usual time between two readings.
  /// - Returns: `Bool`. `false` if the count has a gap or starts again, or if the sensor paused.
  fileprivate func isFollowed(by next: Self, interval: Double) -> Bool {
    let length = next.time - time
    return next.first == first + count
      && (length < 1.5 || length < 3 * interval * Double(count))
  }
}
