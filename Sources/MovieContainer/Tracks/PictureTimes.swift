// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `PictureTimes` tells when each picture of a recording is seen.
///
/// ## Purpose
///
/// The pictures of a phone do not last equally long, a busy camera leaves some out, and a cut can
/// go through the middle of one. One picture that lasts longer moves all others after it. So nobody
/// can calculate which picture is seen at a moment. Values that shall fit the picture, and single
/// steps from one to the next, need this list.
///
/// A picture stays until the next one appears, also if the video shows nothing for a while. The
/// first one is seen from the start. Apple's player does the same.
public struct PictureTimes: Sendable {
  /// `starts` tells when each picture appears.
  ///
  /// `[VideoTime]`. In order. Never empty.
  public let starts: [VideoTime]

  /// `end` is when the last picture disappears.
  ///
  /// `VideoTime`. The end of the recording. Never before the last picture appears.
  public let end: VideoTime

  /// `init(_:end:)` finds the pictures of a recording.
  ///
  /// This takes some milliseconds for a long recording, so do it outside of the main actor.
  ///
  /// - Parameters:
  ///   - files: `[(track: MovieTrack, segments: [TrackSegment])]`. The pictures of each file, and
  ///     when they are shown in the recording. The result is `nil` if nothing is shown.
  ///   - end: `VideoTime`. The end of the recording.
  public init?(_ files: [(track: MovieTrack, segments: [TrackSegment])], end: VideoTime) {
    var starts: [VideoTime] = []
    for (track, segments) in files {
      let moments = track.moments()
      starts.reserveCapacity(starts.count + moments.count)
      var seen: TrackTime?
      for segment in segments where !segment.video.isEmpty {
        let (first, last) = (segment.track.lowerBound, segment.track.upperBound)
        let hidden = max(0, moments.count(through: first) - 1)
        for moment in moments[hidden...].prefix(while: { $0 <= first || $0 < last }) {
          if moment != seen {
            starts.append(max(segment.videoTime(of: moment), segment.video.lowerBound))
          }
          seen = moment
        }
      }
    }
    guard let last = starts.last else { return nil }
    self.starts = starts
    self.end = max(end, last)
  }

  /// `index(at:)` finds the picture that is seen at a moment.
  ///
  /// - Parameter moment: `VideoTime`. The moment to look for.
  /// - Returns: `Int`. The place of the picture in `starts`. The first or the last one if the
  ///   moment is outside of the recording.
  public func index(at moment: VideoTime) -> Int {
    max(0, starts.count(through: moment) - 1)
  }

  /// `subscript(_:)` tells how long a picture is seen.
  ///
  /// - Parameter index: `Int`. The place of the picture in `starts`.
  /// - Returns: `Range<VideoTime>`. Until the next picture appears.
  public subscript(index: Int) -> Range<VideoTime> {
    starts[index]..<(index + 1 < starts.count ? starts[index + 1] : end)
  }
}

extension Array where Element: Comparable {
  /// `count(through:)` counts the elements up to a limit.
  ///
  /// The array must be sorted. Each step halves the number of elements that are left.
  ///
  /// - Parameter limit: `Element`. The largest element that is counted.
  /// - Returns: `Int`. Also the place of the first larger element.
  fileprivate func count(through limit: Element) -> Int {
    var (known, possible) = (0, count)
    while known < possible {
      let middle = (known + possible) / 2
      if self[middle] <= limit { known = middle + 1 } else { possible = middle }
    }
    return known
  }
}
