// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MediaPipeline
import MovieContainer
import OverlayFoundation
import OverlayModel
import SwiftUI
import Telemetry

/// `RecordingTimelineView` shows the whole recording below the video.
///
/// ## Purpose
///
/// The slider tells how far the video is. Here the user also sees what happens when, and can look
/// at any part closely.
struct RecordingTimelineView: View {
  /// `Wish` is what the curve depends on.
  ///
  /// ## Purpose
  ///
  /// The curve is only prepared again if one of these changes.
  private struct Wish: Equatable {
    /// `reading` stands for the telemetry.
    ///
    /// `ObjectIdentifier?`. `nil` if there is none.
    let reading: ObjectIdentifier?

    /// `measure` is what the curve shows.
    ///
    /// `ItemMeasure?`. `nil` if nothing was measured, or if it is not known yet.
    let measure: ItemMeasure?
  }

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The view follows it.
  private let workspace: ProjectWorkspace

  /// `curve` is what was measured.
  ///
  /// `TimelineCurve?`. `nil` until it is ready.
  @State private var curve: TimelineCurve?

  /// `width` is how wide the timeline is.
  ///
  /// `Double`. In points. 0 until it is seen for the first time.
  @State private var width = 0.0

  /// `magnification` is how far the user has moved two fingers apart so far.
  ///
  /// `Double`. 1 at first.
  @State private var magnification = 1.0

  /// `init(_:)` creates the view.
  ///
  /// - Parameter workspace: `ProjectWorkspace`. Holds the project.
  init(_ workspace: ProjectWorkspace) {
    self.workspace = workspace
  }

  /// `measures` is what the camera has measured.
  ///
  /// `[ItemMeasure]`. In the order of the library. Empty until it is known.
  private var measures: [ItemMeasure] {
    let measured = workspace.shownTelemetry?.measured ?? [:]
    return ItemMeasure.allCases.filter { $0.isMeasured(in: measured) }
  }

  /// `body` is the names of the rows with the timeline beside them.
  ///
  /// `some View`. Always has the same height.
  var body: some View {
    let (timeline, playback, measures) = (workspace.timeline, workspace.playback, measures)
    let measure = timeline.suggestion(among: measures)
    HStack(spacing: 8) {
      TimelineHeader(timeline, measures: measures, chosen: measure)
      ZStack(alignment: .topLeading) {
        if let scale = timeline.scale {
          TimelinePicture(scale: scale, parts: parts, curve: curve, isLong: playback.isLong)
          TimelineScroller(timeline, playing: playback)
          if let times = playback.visibleTimes { PartMarks(on: scale, of: playback, at: times) }
          Playhead(on: timeline, playing: playback)
        }
      }
      .frame(maxWidth: .infinity)
      .clipped()
      .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
      .simultaneousGesture(
        MagnifyGesture()
          .onChanged { pinch in
            timeline.zoom(
              by: pinch.magnification / magnification, around: pinch.startAnchor.x * width)
            magnification = pinch.magnification
          }
          .onEnded { _ in magnification = 1 })
    }
    .frame(height: TimelinePicture.height)
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
    .onChange(of: whole, initial: true) { _, new in timeline.adapt(to: new) }
    .task(id: Wish(reading: workspace.shownTelemetry.map(ObjectIdentifier.init), measure: measure))
    {
      let measured = workspace.shownTelemetry?.measured ?? [:]
      let curve =
        if let measure { await TimelineCurve.make(of: measure, in: measured) } else {
          nil as TimelineCurve?
        }
      if !Task.isCancelled { self.curve = curve }
    }
  }

  /// `whole` would show the whole recording.
  ///
  /// `TimelineScale?`. `nil` if there is none.
  private var whole: TimelineScale? {
    guard width > 0, let times = workspace.preview.visible?.player.times else { return nil }
    return TimelineScale(length: times.end, pictures: times.starts.count, width: width)
  }

  /// `parts` are the files of the recording that is seen.
  ///
  /// `[TimelinePicture.Part]`. Empty while another one is being opened.
  private var parts: [TimelinePicture.Part] {
    guard let recording = workspace.shownTelemetry?.recording, let clip = workspace.shown else {
      return []
    }
    return zip(clip.files, recording.parts).map {
      TimelinePicture.Part(name: $0.place.lastPathComponent, start: $1.start)
    }
  }
}
