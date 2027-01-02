// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `CrediblePeak` is the highest speed that a satellite receiver has probably really reached.
///
/// ## Purpose
///
/// A receiver without a good view of the sky makes mistakes. It can claim more than 1,000 km/h for
/// a moment. A scale that reached so far would be useless for the rest of the recording.
///
/// The readings themselves stay as they are.
public struct CrediblePeak: Hashable, Sendable {
  /// `largestDilution` is the limit for a good view of the sky.
  ///
  /// `Double`. Above it, a place is usually called moderate or worse.
  private static let largestDilution = 5.0

  /// `holdingTime` is for how long a real speed is normally almost held.
  ///
  /// `Duration`. Mistakes are shorter.
  private static let holdingTime = Duration.seconds(10)

  /// `reserve` is how much higher a short peak can be than what was held.
  ///
  /// `Double`. A factor.
  private static let reserve = 1.5

  /// `value` is how far a scale has to reach.
  ///
  /// `Double`. In the same unit as the readings. It can lie between two of them.
  public let value: Double

  /// `highest` is the highest speed that was measured and can be true.
  ///
  /// `Double`. One of the readings. 0 if there is none.
  public let highest: Double

  /// `init(of:dilution:)` looks at all readings of a recording.
  ///
  /// - Parameters:
  ///   - speeds: `SampleSeries<Double>`. What was measured.
  ///   - dilution: `SampleSeries<Double>?`. How badly the satellites were placed at each moment. 1
  ///     is perfect. `nil` if nobody knows. If it is missing for a part of the recording, this part
  ///     does not count, unless there is no other one.
  public init(of speeds: SampleSeries<Double>, dilution: SampleSeries<Double>?) {
    let trusted = zip(speeds.times.moments, speeds.values).filter { moment, _ in
      guard let dilution else { return true }
      guard let last = dilution.reading(at: moment), dilution.value(at: moment) != nil else {
        return false
      }
      return last <= Self.largestDilution
    }
    let values = trusted.isEmpty ? speeds.values : trusted.map(\.1)
    let top = values.max() ?? 0
    let value = min(top, Self.held(in: speeds).map { $0 * Self.reserve } ?? top)
    self.value = value
    highest = values.filter { $0 <= value }.max() ?? 0
  }

  /// `held(in:)` finds the highest speed that was not left for the whole ``holdingTime``.
  ///
  /// Nobody knows what happened while nothing was measured. So each gap is a new beginning. Before
  /// and after it, the receiver has often lost its satellites, and is wrong.
  ///
  /// - Parameter speeds: `SampleSeries<Double>`. What was measured.
  /// - Returns: `Double?`. `nil` if nothing was measured for so long without a gap.
  private static func held(in speeds: SampleSeries<Double>) -> Double? {
    let (times, values) = (speeds.times, speeds.values)
    let moments = times.moments
    var (rising, first, start) = ([Int](), 0, 0)
    var held: Double?
    for end in values.indices {
      if end > 0, times.isGap(after: end - 1) { (rising, first, start) = ([], 0, end) }
      while rising.count > first, values[rising[rising.count - 1]] >= values[end] {
        rising.removeLast()
      }
      rising.append(end)
      while start < end, moments[start + 1].duration(to: moments[end]) >= holdingTime {
        start += 1
      }
      guard moments[start].duration(to: moments[end]) >= holdingTime else { continue }
      while rising[first] < start { first += 1 }
      held = max(held ?? 0, values[rising[first]])
    }
    return held
  }
}
