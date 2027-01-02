// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import SwiftUI

/// `TimelinePicture` draws everything on the timeline that stands still while a video is played.
///
/// ## Purpose
///
/// Only what can be seen is drawn. So a recording of many hours takes no longer than a short one,
/// also if the user looks at single pictures.
struct TimelinePicture: View {
  /// `Part` is a file of the recording.
  ///
  /// ## Purpose
  ///
  /// Cameras divide long recordings. The user sees where.
  struct Part: Equatable {
    /// `name` is the name of the file.
    ///
    /// `String`. With its ending.
    let name: String

    /// `start` is when its first picture appears.
    ///
    /// `VideoTime`. In the whole recording.
    let start: VideoTime
  }

  /// `rulerHeight` is how high the part with the times is.
  ///
  /// `Double`. In points.
  static let rulerHeight = 22.0

  /// `partHeight` is how high the row with the files is.
  ///
  /// `Double`. In points.
  static let partHeight = 24.0

  /// `curveHeight` is how high the row with the curve is.
  ///
  /// `Double`. In points.
  static let curveHeight = 44.0

  /// `height` is how high everything is.
  ///
  /// `Double`. In points. With a gap below each row.
  static let height = rulerHeight + partHeight + curveHeight + 8

  /// `scale` tells where each moment is.
  ///
  /// `TimelineScale`. The picture is drawn again if it changes.
  let scale: TimelineScale

  /// `parts` are the files of the recording.
  ///
  /// `[Part]`. In their order.
  let parts: [Part]

  /// `curve` is what was measured.
  ///
  /// `TimelineCurve?`. `nil` if there is nothing to show.
  let curve: TimelineCurve?

  /// `isLong` tells whether times need hours.
  ///
  /// `Bool`. As beside the video.
  let isLong: Bool

  /// `body` is the picture.
  ///
  /// `some View`. VoiceOver has the slider below the video instead.
  var body: some View {
    Canvas { context, _ in
      drawRuler(in: context)
      drawParts(in: context)
      drawCurve(in: context)
    }
    .accessibilityHidden(true)
  }

  /// `drawRuler(in:)` draws lines with times.
  ///
  /// - Parameter context: `GraphicsContext`. What is drawn on.
  private func drawRuler(in context: GraphicsContext) {
    let marks = TimelineMarks(for: scale, room: isLong ? 84 : 68)
    var lines = Path()
    for (times, top) in [(marks.times, 6.0), (marks.between, 16)] {
      for time in times {
        let place = scale.place(of: time)
        lines.move(to: CGPoint(x: place, y: top))
        lines.addLine(to: CGPoint(x: place, y: Self.rulerHeight - 2))
      }
    }
    context.stroke(lines, with: .style(.tertiary))
    for time in marks.times {
      let text = time.clockText(withHours: isLong, isExact: marks.isExact)
      context.draw(
        Text(verbatim: text).font(.caption).monospacedDigit().foregroundStyle(.secondary),
        at: CGPoint(x: scale.place(of: time) + 4, y: 3), anchor: .topLeading)
    }
  }

  /// `drawParts(in:)` draws a bar for each file.
  ///
  /// The name stays at the left edge if the file begins before it.
  ///
  /// - Parameter context: `GraphicsContext`. What is drawn on.
  private func drawParts(in context: GraphicsContext) {
    let ends =
      parts.dropFirst().map { scale.place(of: $0.start) } + [scale.fullWidth - scale.offset]
    for (part, end) in zip(parts, ends) {
      let start = max(scale.place(of: part.start), -10)
      let bar = CGRect(
        x: start, y: Self.rulerHeight, width: min(end, scale.width + 10) - start - 1,
        height: Self.partHeight)
      guard bar.width > 0 else { continue }
      context.fill(
        Path(roundedRect: bar, cornerRadius: min(5, bar.width / 2)), with: .style(.quaternary))
      var inside = context
      inside.clip(to: Path(bar.insetBy(dx: min(6, bar.width / 2), dy: 0)))
      inside.draw(
        Text(verbatim: part.name).font(.caption),
        at: CGPoint(x: max(start, 0) + 7, y: bar.midY), anchor: .leading)
    }
  }

  /// `drawCurve(in:)` draws what was measured.
  ///
  /// The line is at least one point thick, and the space below it has a little color.
  ///
  /// - Parameter context: `GraphicsContext`. What is drawn on.
  private func drawCurve(in context: GraphicsContext) {
    guard let curve else { return }
    let foot = Self.rulerHeight + Self.partHeight + 4 + Self.curveHeight
    var (line, area) = (Path(), Path())
    for (column, limits) in curve.columns(for: scale).enumerated() {
      guard let limits else { continue }
      let top = foot - 1 - limits.upperBound * (Self.curveHeight - 2)
      let height = max(1, (limits.upperBound - limits.lowerBound) * (Self.curveHeight - 2))
      line.addRect(CGRect(x: Double(column), y: top, width: 1, height: height))
      area.addRect(CGRect(x: Double(column), y: top, width: 1, height: foot - top))
    }
    context.fill(area, with: .style(.tint.opacity(0.2)))
    context.fill(line, with: .style(.tint))
  }
}
