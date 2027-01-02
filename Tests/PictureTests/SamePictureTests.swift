// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import OverlayRendering
import TestSupport
import Testing

/// `SamePictureTests` guards that the same input always gives the same picture.
///
/// Preview and export draw the same moments in another order. They can only look the same if each
/// picture depends on its own list, and on nothing else.
@Suite(.usesFonts) struct SamePictureTests {
  /// `Task` is a picture to draw.
  ///
  /// ## Purpose
  ///
  /// Remembers how the picture looks if nothing else is drawn.
  private struct Task {
    /// `moment` decides what the picture shows.
    ///
    /// `Int`. From 0.
    let moment: Int

    /// `alone` is the picture by a new renderer that has not drawn anything else.
    ///
    /// `DrawnPicture`. The others must be exactly the same.
    let alone: DrawnPicture
  }

  /// `overlay(at:photo:with:)` creates an overlay with everything that can be drawn.
  ///
  /// - Parameters:
  ///   - moment: `Int`. Decides which gauges there are, and changes a number.
  ///   - photo: `CGImage`. A picture to show.
  ///   - typesetter: `Typesetter`. Arranges the texts.
  /// - Returns: `DisplayList`. Gauges and free shapes, with emoji, a photo and a part of a ring
  ///   that are turned, cut off and faded.
  /// - Throws: `any Error`. If a scale is refused.
  private func overlay(
    at moment: Int, photo: CGImage, with typesetter: Typesetter
  ) throws -> DisplayList {
    var list = try GaugeSheet.allCases[moment % 3].list(with: typesetter)
    let line = typesetter.line("🚴🏽‍♀️ \(moment * 37)", style: TextStyle(size: 90))
    let content = DisplayList([
      .picture(photo, center: .zero, size: [480, 270]), .text(line, at: [-200, 30], .white),
      .shape(
        .ring(
          center: .zero, radius: 190, thickness: 24, start: 0, sweep: Double(moment), ends: .round),
        .white),
    ])
    let place = DisplayTransform(offset: [950, 900], turn: 0.1 * Double(moment))
    let clip = DisplayShape.circle(center: .zero, radius: 230)
    list.add(.group(DisplayGroup(content, transform: place, clip: clip, opacity: 0.7)))
    return list
  }

  /// `onlyTheListMatters()` fails if something is left of an earlier picture, or if letters and
  /// photos are used that were prepared for another size or style.
  ///
  /// Every number of every pixel is compared. The tests of the drawing engine guard that pictures
  /// do not mix if they are drawn at the same time.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func onlyTheListMatters() async throws {
    let processor = try await GraphicsProcessor()
    let photo = try #require(try SavedPicture(named: "dials")).image
    var tasks: [Task] = []
    for (width, height) in [(960, 540), (480, 270), (540, 960)] {
      let size = try #require(PictureSize(width: width, height: height))
      for moment in 0..<6 {
        let list = try overlay(at: moment, photo: photo, with: Typesetter())
        let encoding = moment < 3 ? PictureEncoding.light : .encoded(.displayP3, .straight)
        let picture = try await FrameRenderer(on: processor).picture(
          of: list, size: size, encoding: encoding)
        tasks.append(Task(moment: moment, alone: picture))
      }
    }
    let renderer = try FrameRenderer(on: processor)
    let typesetter = Typesetter()
    var generator = SeededGenerator(seed: 314)
    @Sendable func check(_ task: Task, _ list: DisplayList) async throws {
      let picture = try await renderer.picture(
        of: list, size: task.alone.size, encoding: task.alone.encoding)
      let isSame = picture == task.alone
      #expect(isSame, "moment \(task.moment) in \(task.alone.size)")
    }
    try await withThrowingTaskGroup { group in
      for task in (tasks + tasks).shuffled(using: &generator) {
        let list = try overlay(at: task.moment, photo: photo, with: typesetter)
        group.addTask { try await check(task, list) }
      }
      try await group.waitForAll()
    }
  }
}
