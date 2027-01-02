// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import SwiftUI

/// `TimelineHeader` names the rows of the timeline.
///
/// ## Purpose
///
/// The user can choose here what the curve shows, and how much time is seen.
struct TimelineHeader: View {
  /// `timeline` is what the buttons change.
  ///
  /// `Timeline`. The view follows it.
  private let timeline: Timeline

  /// `measures` can be chosen.
  ///
  /// `[ItemMeasure]`. What the camera has measured.
  private let measures: [ItemMeasure]

  /// `chosen` is what the curve shows now.
  ///
  /// `ItemMeasure?`. `nil` if there is none.
  private let chosen: ItemMeasure?

  /// `init(_:measures:chosen:)` creates the view.
  ///
  /// - Parameters:
  ///   - timeline: `Timeline`. What the buttons change.
  ///   - measures: `[ItemMeasure]`. What can be chosen.
  ///   - chosen: `ItemMeasure?`. What the curve shows now.
  init(_ timeline: Timeline, measures: [ItemMeasure], chosen: ItemMeasure?) {
    self.timeline = timeline
    self.measures = measures
    self.chosen = chosen
  }

  /// `body` has a part for each row.
  ///
  /// `some View`. As high as the rows beside it.
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Button(.zoomOut, systemImage: "minus.magnifyingglass", action: timeline.zoomOut)
          .disabled(!timeline.canZoomOut)
          .help(.zoomOut)
        Button(.zoomIn, systemImage: "plus.magnifyingglass", action: timeline.zoomIn)
          .disabled(!timeline.canZoomIn)
          .help(.zoomIn)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .frame(height: TimelinePicture.rulerHeight)
      Text(.video).frame(height: TimelinePicture.partHeight)
      VStack(alignment: .leading, spacing: 2) {
        Text(.camera)
        if let chosen { menu(for: chosen) }
      }
      .frame(height: TimelinePicture.curveHeight)
      .padding(.top, 4)
    }
    .font(.caption)
    .lineLimit(1)
    .frame(width: 112, alignment: .leading)
  }

  /// `menu(for:)` lets the user choose another curve.
  ///
  /// - Parameter chosen: `ItemMeasure`. The present one.
  /// - Returns: `some View`. Its name.
  private func menu(for chosen: ItemMeasure) -> some View {
    Menu {
      Picker(.curve, selection: Binding(get: { chosen }, set: { timeline.measure = $0 })) {
        ForEach(measures, id: \.self) { Text($0.name) }
      }
      .pickerStyle(.inline)
    } label: {
      Text(chosen.name)
    }
    .menuStyle(.button)
    .buttonStyle(.borderless)
    .controlSize(.small)
    .accessibilityLabel(Text(.curve))
  }
}
