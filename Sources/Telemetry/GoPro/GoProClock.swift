// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GoProClock` turns the clock of a camera into the time of its video.
///
/// ## Purpose
///
/// The camera starts its clock a little before the first picture, and does not write when. But the
/// exposure time is measured for every picture. Its first reading in each piece of telemetry was
/// therefore made when that piece starts.
struct GoProClock: Sendable {
  /// `shifts` tells what the clock shows at the start of the video, as seen from each piece.
  ///
  /// `[Double]`. In seconds, one for each piece. They differ if recordings were joined.
  private let shifts: [Double]

  /// `init(exposures:starts:)` compares the clock with the video.
  ///
  /// The result is `nil` if the camera wrote no clock.
  ///
  /// - Parameters:
  ///   - exposures: `[(piece: Int, stamp: Double?)]`. When the first exposure time of a piece was
  ///     measured, and the number of the piece. In order.
  ///   - starts: `[Double]`. When each piece starts in the video. In seconds.
  init?(exposures: [(piece: Int, stamp: Double?)], starts: [Double]) {
    let seen = exposures.compactMap { piece, stamp in
      stamp.map { (piece: piece, shift: $0 - starts[piece]) }
    }
    guard !seen.isEmpty else { return nil }
    var shifts: [Double] = []
    for run in seen.runs(where: { abs($0.shift - $1.shift) < 0.5 }) {
      let middle = run.map(\.shift).sorted()[run.count / 2]
      let isLast = run.endIndex == seen.endIndex
      let end = isLast ? starts.count : seen[run.endIndex].piece
      shifts += [Double](repeating: middle, count: end - shifts.count)
    }
    self.shifts = shifts
  }

  /// `time(of:in:)` tells when something happened in the video.
  ///
  /// - Parameters:
  ///   - stamp: `Double`. What the clock showed. In seconds.
  ///   - piece: `Int`. The number of the piece in which it was written.
  /// - Returns: `Double`. In seconds from the start of the video.
  func time(of stamp: Double, in piece: Int) -> Double {
    stamp - shifts[piece]
  }
}

extension Array {
  /// `runs(where:)` divides a list between neighbors that do not belong together.
  ///
  /// - Parameter belongTogether: `(Element, Element) -> Bool`. Compares an element with the next
  ///   one.
  /// - Returns: `[ArraySlice<Element>]`. In order, and none is empty.
  func runs(where belongTogether: (Element, Element) -> Bool) -> [ArraySlice<Element>] {
    var runs: [ArraySlice<Element>] = []
    var start = 0
    for index in indices where index + 1 == count || !belongTogether(self[index], self[index + 1]) {
      runs.append(self[start...index])
      start = index + 1
    }
    return runs
  }
}
