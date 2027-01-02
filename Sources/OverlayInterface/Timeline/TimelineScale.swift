// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `TimelineScale` tells which part of a recording the timeline shows, and where each moment is.
///
/// ## Purpose
///
/// The timeline can show a whole recording or single pictures. Drawing, scrolling, zooming and the
/// mouse all need the same calculation, and it can be tested without a window.
struct TimelineScale: Equatable {
  /// `widestPicture` is how wide a single picture can become.
  ///
  /// `Double`. In points. Wide enough to see and to hit every picture.
  private static let widestPicture = 24.0

  /// `length` is how long the recording lasts.
  ///
  /// `Double`. In nanoseconds. Always more than 0.
  let length: Double

  /// `picture` is how long a picture is seen.
  ///
  /// `Double`. In nanoseconds. Limits how far the user can zoom in.
  private let picture: Double

  /// `width` is how wide the timeline is.
  ///
  /// `Double`. In points. Always more than 0.
  private(set) var width: Double

  /// `zoom` is how many times wider than the timeline the whole recording is.
  ///
  /// `Double`. 1 if all of it is seen.
  private(set) var zoom = 1.0

  /// `start` is the moment at the left edge.
  ///
  /// `Double`. In nanoseconds.
  private(set) var start = 0.0

  /// `init(length:pictures:width:)` shows a whole recording.
  ///
  /// - Parameters:
  ///   - length: `VideoTime`. When the recording is over.
  ///   - pictures: `Int`. How many pictures it has.
  ///   - width: `Double`. How wide the timeline is, in points.
  init(length: VideoTime, pictures: Int, width: Double) {
    self.length = max(1, Double(length.nanoseconds))
    picture = self.length / Double(max(1, pictures))
    self.width = max(1, width)
  }

  /// `span` is how much time is seen.
  ///
  /// `Double`. In nanoseconds.
  var span: Double { length / zoom }

  /// `point` is how much time a point stands for.
  ///
  /// `Double`. In nanoseconds.
  var point: Double { span / width }

  /// `largestZoom` is how far the user can zoom in.
  ///
  /// `Double`. Single pictures can be seen then. 1 if they can be seen anyway.
  var largestZoom: Double { max(1, length / picture * Self.widestPicture / width) }

  /// `fullWidth` is how wide the whole recording would be.
  ///
  /// `Double`. In points. What can be scrolled.
  var fullWidth: Double { width * zoom }

  /// `offset` is how far the timeline is scrolled.
  ///
  /// `Double`. In points from the start of the recording.
  var offset: Double { start / point }

  /// `place(of:)` tells where a moment is.
  ///
  /// - Parameter time: `VideoTime`. The moment.
  /// - Returns: `Double`. In points from the left edge. Less than 0 or more than the width if it
  ///   cannot be seen.
  func place(of time: VideoTime) -> Double { (Double(time.nanoseconds) - start) / point }

  /// `time(at:)` tells which moment is at a place.
  ///
  /// - Parameter place: `Double`. In points from the left edge.
  /// - Returns: `VideoTime`. Never outside of what can be seen.
  func time(at place: Double) -> VideoTime {
    VideoTime(nanoseconds: Int64(start + min(max(place, 0), width) * point))
  }

  /// `contains(_:)` tells if a moment can be seen.
  ///
  /// - Parameter time: `VideoTime`. The moment.
  /// - Returns: `Bool`. `true` also if it is at an edge.
  func contains(_ time: VideoTime) -> Bool { (0...width).contains(place(of: time)) }

  /// `resize(to:)` uses another width.
  ///
  /// What is at the left edge stays there.
  ///
  /// - Parameter width: `Double`. In points.
  mutating func resize(to width: Double) {
    self.width = max(1, width)
    zoom = min(zoom, largestZoom)
    scroll(to: start)
  }

  /// `zoom(by:around:)` shows more or less time.
  ///
  /// - Parameters:
  ///   - factor: `Double`. More than 1 to see less time. Limited by the whole recording and by
  ///     single pictures.
  ///   - place: `Double`. In points from the left edge. What is there does not move, unless the
  ///     recording begins or ends.
  mutating func zoom(by factor: Double, around place: Double) {
    let fixed = start + place * point
    zoom = min(max(zoom * factor, 1), largestZoom)
    scroll(to: fixed - place * point)
  }

  /// `scroll(to:)` shows another part of the recording.
  ///
  /// - Parameter start: `Double`. The moment at the left edge, in nanoseconds. Limited so that the
  ///   recording fills the timeline.
  mutating func scroll(to start: Double) {
    self.start = min(max(start, 0), length - span)
  }

  /// `reveal(_:)` scrolls to a moment that cannot be seen.
  ///
  /// It appears near the edge that it comes from. So there is room for what follows.
  ///
  /// - Parameter time: `VideoTime`. The moment. Nothing happens if it can be seen.
  mutating func reveal(_ time: VideoTime) {
    guard !contains(time) else { return }
    let share = place(of: time) > 0 ? 0.1 : 0.9
    scroll(to: Double(time.nanoseconds) - share * span)
  }
}
