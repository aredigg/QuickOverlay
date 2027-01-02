// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `TimelineMarks` are the lines with times at the upper edge of the timeline.
///
/// ## Purpose
///
/// People can only count with steps such as 5 or 15 seconds. This finds the finest steps for which
/// there is enough room.
struct TimelineMarks: Equatable {
  /// `steps` are all distances between two times, with the number of parts in between.
  ///
  /// `[(length: Int64, parts: Int64)]`. In nanoseconds, from fine to coarse.
  private static let steps: [(length: Int64, parts: Int64)] = [
    (20_000_000, 2), (50_000_000, 5), (100_000_000, 5), (200_000_000, 4), (500_000_000, 5),
    (1_000_000_000, 5), (2_000_000_000, 4), (5_000_000_000, 5), (10_000_000_000, 5),
    (15_000_000_000, 3), (30_000_000_000, 3), (60_000_000_000, 6), (120_000_000_000, 4),
    (300_000_000_000, 5), (600_000_000_000, 5), (900_000_000_000, 3), (1_800_000_000_000, 3),
    (3_600_000_000_000, 4), (7_200_000_000_000, 4), (18_000_000_000_000, 5),
    (36_000_000_000_000, 5),
  ]

  /// `times` are the moments that are written.
  ///
  /// `[VideoTime]`. From left to right. The first one can be before the left edge, because a part
  /// of its text can still be seen.
  let times: [VideoTime]

  /// `between` are shorter lines without a text.
  ///
  /// `[VideoTime]`. From left to right.
  let between: [VideoTime]

  /// `isExact` tells if the times need parts of a second.
  ///
  /// `Bool`. Otherwise two of them would look the same.
  let isExact: Bool

  /// `init(for:room:)` finds the marks for a part of a recording.
  ///
  /// - Parameters:
  ///   - scale: `TimelineScale`. What is seen.
  ///   - room: `Double`. How much space a time needs, in points.
  init(for scale: TimelineScale, room: Double) {
    let step =
      Self.steps.first { Double($0.length) / scale.point >= room }
      ?? Self.steps[
        Self.steps.count - 1]
    let part = step.length / step.parts
    let first = Int64(scale.start) / step.length * step.length
    let all = stride(
      from: first, through: Int64(min(scale.start + scale.span, scale.length)), by: Int(part))
    times = all.filter { $0 % step.length == 0 }.map(VideoTime.init(nanoseconds:))
    between = all.filter { $0 % step.length != 0 }.map(VideoTime.init(nanoseconds:))
    isExact = step.length < 1_000_000_000
  }
}
