// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation

/// `GoProSchedule` tells when each piece of telemetry starts.
///
/// ## Purpose
///
/// A video states it. A file that holds only the telemetry does not, so the camera's own clock or
/// the number of its readings must tell.
struct GoProSchedule: Sendable {
  /// `starts` holds the start of each piece.
  ///
  /// `[Double]`. In seconds from the start of the telemetry, in order.
  let starts: [Double]

  /// `length` is how long a piece usually lasts.
  ///
  /// `Double`. In seconds. Can be zero in a damaged video.
  let length: Double

  /// `usualLength` is the length of a piece if nothing tells it.
  ///
  /// `Double`. In seconds. Thirty pictures of a video with 29.97 pictures in a second.
  private static let usualLength = 1.001

  /// `motionRate` is how often the acceleration is measured.
  ///
  /// `Double`. In a second. Cameras without a clock have between 198 and 204.
  private static let motionRate = 200.5

  /// `init(_:)` takes the times of a video.
  ///
  /// - Parameter samples: `[MovieSample]`. The pieces of telemetry.
  init(_ samples: [MovieSample]) {
    func seconds(_ time: TrackTime) -> Double { Double(time.nanoseconds) / 1e9 }
    starts = samples.map { seconds($0.time.lowerBound) }
    length =
      if let first = samples.first, let last = samples.last {
        samples.count > 1
          ? (seconds(last.time.lowerBound) - seconds(first.time.lowerBound))
            / Double(samples.count - 1)
          : seconds(first.time.upperBound) - seconds(first.time.lowerBound)
      } else {
        Self.usualLength
      }
  }

  /// `init(_:)` finds the times without a video.
  ///
  /// The clock of the camera is used if there is one. Where it jumps, recordings were joined, and
  /// the next one is believed to follow at once.
  ///
  /// - Parameter pieces: `[GPMFPayload]`. All pieces, in order.
  init(_ pieces: [GPMFPayload]) {
    let stamps = pieces.map { $0.count(of: "SHUT")?.stamp }
    let steps = zip(stamps, stamps.dropFirst()).map { stamp, next in
      stamp.flatMap { stamp in next.map { $0 - stamp } }
    }
    let known = steps.compactMap(\.self).filter { (0.1...10).contains($0) }.sorted()
    let length = known.isEmpty ? Self.countedLength(of: pieces) : known[known.count / 2]
    var starts = pieces.isEmpty ? [] : [0.0]
    for step in steps {
      let isUsual = step.map { abs($0 / length - 1) < 0.5 } ?? false
      starts.append(starts[starts.count - 1] + (isUsual ? step ?? length : length))
    }
    (self.starts, self.length) = (starts, length)
  }

  /// `countedLength(of:)` finds how long a piece lasts in a recording without a clock.
  ///
  /// There is one exposure time for each picture, and only a few picture rates exist. The right one
  /// is that with which the motion sensor works at its known speed.
  ///
  /// - Parameter pieces: `[GPMFPayload]`. All pieces.
  /// - Returns: `Double`. In seconds. The usual length if nothing was counted.
  private static func countedLength(of pieces: [GPMFPayload]) -> Double {
    let counts = pieces.compactMap { piece -> (pictures: Double, motions: Double)? in
      guard let pictures = piece.count(of: "SHUT")?.readings,
        let motions = piece.count(of: "ACCL")?.readings, pictures > 0, motions > 0
      else { return nil }
      return (Double(pictures), Double(motions))
    }
    guard !counts.isEmpty else { return usualLength }
    let pictures = counts.map(\.pictures).sorted()[(counts.count - 1) / 2]
    let motions = counts.reduce(0) { $0 + $1.motions } / counts.reduce(0) { $0 + $1.pictures }
    let rates = [1, 2, 4, 8].flatMap { [24 / 1.001 * $0, 25 * $0, 30 / 1.001 * $0] }
    let rate = rates.min { abs($0 * motions - motionRate) < abs($1 * motions - motionRate) }
    return rate.map { pictures / $0 } ?? usualLength
  }
}
