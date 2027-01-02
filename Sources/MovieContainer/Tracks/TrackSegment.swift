// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `TrackSegment` is a part of a track, together with the time when it is shown.
///
/// ## Purpose
///
/// A video can leave out the start of a track, show it later, or show its parts in another order.
/// Programs that cut a video without encoding it again work in this way. Telemetry that ignored
/// this would not fit the pictures.
public struct TrackSegment: Equatable, Sendable {
  /// `track` is the part that is shown.
  ///
  /// `Range<TrackTime>`. Empty if the video stands still for a while.
  public let track: Range<TrackTime>

  /// `video` is when it is shown.
  ///
  /// `Range<VideoTime>`. As long as the part, unless it is shown faster or slower.
  public let video: Range<VideoTime>

  /// `videoTime(of:)` tells when a moment of the track is shown.
  ///
  /// - Parameter time: `TrackTime`. A moment in this part. Moments before and after it are
  ///   calculated as if the part were longer, because the value at the first picture can depend on
  ///   a reading before it.
  /// - Returns: `VideoTime`. Negative if it is before the start of the video.
  public func videoTime(of time: TrackTime) -> VideoTime {
    let distance = Int128(time.nanoseconds) - Int128(track.lowerBound.nanoseconds)
    let part = Int128(track.upperBound.nanoseconds) - Int128(track.lowerBound.nanoseconds)
    let shown = Int128(video.upperBound.nanoseconds) - Int128(video.lowerBound.nanoseconds)
    let step = part == shown ? distance : part == 0 ? 0 : distance * shown / part
    return VideoTime(nanoseconds: Int64(clamping: Int128(video.lowerBound.nanoseconds) + step))
  }

  /// `trackTime(of:)` finds what is shown at a moment of the video.
  ///
  /// - Parameter time: `VideoTime`. The moment. It can also lie outside of the segment.
  /// - Returns: `TrackTime`. The time in the track, as if the segment went on in both directions.
  public func trackTime(of time: VideoTime) -> TrackTime {
    let distance = Int128(time.nanoseconds) - Int128(video.lowerBound.nanoseconds)
    let part = Int128(track.upperBound.nanoseconds) - Int128(track.lowerBound.nanoseconds)
    let shown = Int128(video.upperBound.nanoseconds) - Int128(video.lowerBound.nanoseconds)
    let step = part == shown ? distance : shown == 0 ? 0 : distance * part / shown
    return TrackTime(nanoseconds: Int64(clamping: Int128(track.lowerBound.nanoseconds) + step))
  }

  /// `placed(at:lasting:)` describes the same part in a longer video, of which this one is a piece.
  ///
  /// - Parameters:
  ///   - start: `VideoTime`. When this video starts in the longer one.
  ///   - length: `Duration`. How much of this video is shown there.
  /// - Returns: `TrackSegment?`. Shorter if the part lasts longer than the video. `nil` if it only
  ///   starts afterwards.
  public func placed(at start: VideoTime, lasting length: Duration) -> TrackSegment? {
    let zero = VideoTime(nanoseconds: 0)
    let end = min(video.upperBound, zero.advanced(by: length))
    guard video.lowerBound < end else { return nil }
    let shown = Int128(end.nanoseconds) - Int128(video.lowerBound.nanoseconds)
    let whole = Int128(video.upperBound.nanoseconds) - Int128(video.lowerBound.nanoseconds)
    let part = Int128(track.upperBound.nanoseconds) - Int128(track.lowerBound.nanoseconds)
    let last = Int128(track.lowerBound.nanoseconds) + part * shown / whole
    let way = zero.duration(to: start)
    return TrackSegment(
      track: track.lowerBound..<TrackTime(nanoseconds: Int64(clamping: last)),
      video: video.lowerBound.advanced(by: way)..<end.advanced(by: way))
  }
}

extension TrackSegment {
  /// `init(length:)` shows a whole track from the start of the video.
  ///
  /// - Parameter length: `Duration`. How long the track is.
  init(length: Duration) {
    track = TrackTime(nanoseconds: 0)..<TrackTime(nanoseconds: 0).advanced(by: length)
    video = VideoTime(nanoseconds: 0)..<VideoTime(nanoseconds: 0).advanced(by: length)
  }

  /// `init(from:speed:shown:)` shows a part of a track.
  ///
  /// - Parameters:
  ///   - start: `TrackTime`. Where the part starts in the track.
  ///   - speed: `Int32`. How fast it is shown, in parts of 65,536. That number means normal speed,
  ///     and zero means that the video stands still. Never negative.
  ///   - video: `Range<VideoTime>`. When it is shown.
  init(from start: TrackTime, speed: Int32, shown video: Range<VideoTime>) {
    let shown = Int128(video.upperBound.nanoseconds) - Int128(video.lowerBound.nanoseconds)
    let end = Int128(start.nanoseconds) + shown * Int128(speed) / 65_536
    track = start..<TrackTime(nanoseconds: Int64(clamping: end))
    self.video = video
  }

  /// `extended(to:)` shows more of the track.
  ///
  /// - Parameter end: `TrackTime`. Where the longer part ends.
  /// - Returns: `TrackSegment`. The same part if it already ends there or later, or if it is not
  ///   shown at normal speed.
  func extended(to end: TrackTime) -> TrackSegment {
    let length = track.lowerBound.duration(to: track.upperBound)
    let isNormal = length == video.lowerBound.duration(to: video.upperBound)
    guard isNormal, end > track.upperBound else { return self }
    let start = track.lowerBound
    return TrackSegment(
      track: start..<end,
      video: video.lowerBound..<video.lowerBound.advanced(by: start.duration(to: end)))
  }
}
