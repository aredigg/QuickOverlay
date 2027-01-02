// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

@testable import OverlayInterface

/// `TimelineScaleTests` guards that the timeline shows each moment at its place.
@Suite struct TimelineScaleTests {
  /// `hour` is an hour with 50 pictures in a second, on a timeline of 1000 points.
  ///
  /// `TimelineScale`. All of it is seen.
  private let hour = TimelineScale(
    length: VideoTime(nanoseconds: 3_600_000_000_000), pictures: 180_000, width: 1000)

  /// `seconds(_:)` is a moment.
  ///
  /// - Parameter number: `Double`. In seconds.
  /// - Returns: `VideoTime`. The same moment.
  private func seconds(_ number: Double) -> VideoTime {
    VideoTime(nanoseconds: Int64(number * 1e9))
  }

  /// `zoomingKeepsWhatIsUnderTheMouse()` fails if the picture under the mouse moves away while the
  /// user zooms.
  @Test func zoomingKeepsWhatIsUnderTheMouse() {
    var scale = hour
    for factor in [3, 8, 0.5, 20, 0.1] as [Double] {
      let before = scale.time(at: 400)
      scale.zoom(by: factor, around: 400)
      #expect(abs(scale.place(of: before) - 400) < 1e-3)
    }
  }

  /// `theUserSeesTheWholeRecordingOrSinglePictures()` fails if the user can leave the recording, or
  /// if single pictures cannot be told apart in the end.
  @Test func theUserSeesTheWholeRecordingOrSinglePictures() {
    var scale = hour
    scale.zoom(by: 1e9, around: 1000)
    #expect(abs(scale.place(of: seconds(0.02)) - scale.place(of: seconds(0)) - 24) < 1e-3)
    #expect(scale.time(at: 1000) == seconds(3600) && scale.time(at: 5000) == seconds(3600))
    scale.scroll(to: -5)
    #expect(scale.time(at: 0) == seconds(0) && scale.time(at: -9) == seconds(0))
    scale.zoom(by: 1e-9, around: 300)
    #expect(scale == hour)
    let short = TimelineScale(length: seconds(0.1), pictures: 5, width: 1000)
    #expect(short.largestZoom == 1)
  }

  /// `aNarrowerWindowKeepsThePlace()` fails if the timeline jumps when the window gets another
  /// size, or if it shows more than the recording afterwards.
  @Test func aNarrowerWindowKeepsThePlace() {
    var scale = hour
    scale.zoom(by: 10, around: 500)
    let left = scale.time(at: 0)
    scale.resize(to: 600)
    #expect(scale.time(at: 0) == left && scale.width == 600 && scale.zoom == 10)
    scale.zoom(by: 1e9, around: 600)
    scale.resize(to: 3000)
    #expect(abs(scale.place(of: seconds(0.02)) - scale.place(of: seconds(0)) - 24) < 1e-3)
  }

  /// `theVideoStaysInSight(from:share:)` fails if the present picture leaves the timeline while it
  /// is played, or if the timeline moves although nobody needs it.
  ///
  /// The timeline shows the time from 1000 to 1100 seconds.
  ///
  /// - Parameters:
  ///   - time: `Double`. Where the video goes, in seconds.
  ///   - share: `Double`. Where this must be seen then, as a share of the width.
  @Test(arguments: [(1050, 0.5), (1100, 1), (1101, 0.1), (999, 0.9), (0, 0), (3600, 1)])
  func theVideoStaysInSight(from time: Double, share: Double) {
    var scale = hour
    scale.zoom(by: 36, around: 0)
    scale.scroll(to: 1000e9)
    scale.reveal(seconds(time))
    #expect(abs(scale.place(of: seconds(time)) - share * 1000) < 1e-3)
  }

  /// `marksCanBeReadAndCounted(zoom:step:parts:isExact:)` fails if times lie on top of each other,
  /// if they are far apart without need, or if two of them look the same.
  ///
  /// - Parameters:
  ///   - zoom: `Double`. How far the user has zoomed in.
  ///   - step: `Double`. The time between two texts, in seconds.
  ///   - parts: `Int`. How many parts the shorter lines make of it.
  ///   - isExact: `Bool`. Whether parts of a second must be written.
  @Test(
    arguments: [
      (1, 300, 5, false), (10, 30, 3, false), (360, 1, 5, false), (3000, 0.1, 5, true),
    ] as [(Double, Double, Int, Bool)])
  func marksCanBeReadAndCounted(zoom: Double, step: Double, parts: Int, isExact: Bool) {
    var scale = hour
    scale.zoom(by: zoom, around: 300)
    let marks = TimelineMarks(for: scale, room: 70)
    #expect(marks.isExact == isExact && marks.times.count > 1)
    for (one, next) in zip(marks.times, marks.times.dropFirst()) {
      #expect(one.nanoseconds.distance(to: next.nanoseconds) == Int(step * 1e9))
      #expect(scale.place(of: next) - scale.place(of: one) >= 70)
    }
    #expect(marks.times[0].nanoseconds % Int64(step * 1e9) == 0)
    #expect(scale.place(of: marks.times[0]) <= 0 && scale.place(of: marks.times[1]) > 0)
    #expect(marks.between.count { $0 > marks.times[0] && $0 < marks.times[1] } == parts - 1)
    #expect((marks.times + marks.between).allSatisfy { scale.place(of: $0) <= 1000 })
  }
}
