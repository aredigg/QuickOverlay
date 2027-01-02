// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayFoundation
import OverlayModel
import SwiftUI
import Telemetry

/// `ItemPicture` shows what an item of the library would show on the video that is seen.
///
/// ## Purpose
///
/// The user can see how an item looks, and if there is anything for it in the recording, before it
/// is on the video. It follows the video. An item that is scrolled away does no work.
struct ItemPicture: View {
  /// `Source` is where the values come from.
  ///
  /// ## Purpose
  ///
  /// The scale of an item is only calculated again when one of these changes.
  private struct Source: Equatable {
    /// `recording` is what was read.
    ///
    /// `ObjectIdentifier?`. `nil` if no recording is seen.
    let recording: ObjectIdentifier?

    /// `isFinished` tells if everything was read.
    ///
    /// `Bool`. The item shows 0 before.
    let isFinished: Bool
  }

  /// `Wish` is what shall be drawn.
  ///
  /// ## Purpose
  ///
  /// A new picture is only drawn when one of these changes.
  private struct Wish: Equatable {
    /// `source` is where the values come from.
    ///
    /// `Source`. That of the recording that is seen.
    let source: Source

    /// `moment` is the time of the picture of the video.
    ///
    /// `VideoTime`. While a video is played, only four times in a second.
    let moment: VideoTime

    /// `scale` is how many pixels a unit of the overlay has.
    ///
    /// `Double`. Depends on the display.
    let scale: Double
  }

  /// `shrinking` is how many points a unit of the overlay has.
  ///
  /// `Double`. So small that an item fits beside its name.
  private static let shrinking = 0.3

  /// `template` is the item.
  ///
  /// `ItemTemplate`. One of the library.
  private let template: ItemTemplate

  /// `workspace` holds the project.
  ///
  /// `ProjectWorkspace`. The picture follows its video.
  private let workspace: ProjectWorkspace

  /// `displayScale` is how many pixels a point has.
  ///
  /// `CGFloat`. Of the display that the window is on.
  @Environment(\.displayScale) private var displayScale

  /// `prepared` is the item with the values of a recording.
  ///
  /// `(source: Source, overlay: GaugeOverlay)?`. `nil` before the first picture.
  @State private var prepared: (source: Source, overlay: GaugeOverlay)?

  /// `picture` is what is seen.
  ///
  /// `CGImage?`. `nil` before the first one is ready. The row needs it too, while the item is
  /// dragged.
  @Binding private var picture: CGImage?

  /// `init(of:in:picture:)` creates the picture.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. The item.
  ///   - workspace: `ProjectWorkspace`. Holds the project.
  ///   - picture: `Binding<CGImage?>`. Gets what is drawn.
  init(
    of template: ItemTemplate, in workspace: ProjectWorkspace, picture: Binding<CGImage?>
  ) {
    _picture = picture
    self.template = template
    self.workspace = workspace
  }

  /// `body` is the picture.
  ///
  /// `some View`. Always has the size of the item, also before it is drawn.
  var body: some View {
    let size = template.style.size * Self.shrinking
    Color.clear
      .overlay {
        if let picture {
          Image(decorative: picture, scale: displayScale).resizable()
        }
      }
      .frame(width: size.x, height: size.y)
      .task(id: wish) { await draw() }
  }

  /// `wish` is what shall be drawn now.
  ///
  /// `Wish`. Changes with the video.
  private var wish: Wish {
    let telemetry = workspace.shownTelemetry
    return Wish(
      source: Source(
        recording: telemetry.map(ObjectIdentifier.init), isFinished: telemetry?.isFinished == true),
      moment: workspace.playback.readableTime, scale: Self.shrinking * displayScale)
  }

  /// `draw()` draws the item.
  ///
  /// The old picture stays until the new one is ready.
  private func draw() async {
    let wish = wish
    if prepared?.source != wish.source {
      let measured = workspace.shownTelemetry?.measured ?? [:]
      let overlay = await Self.overlay(of: template, in: measured)
      guard !Task.isCancelled else { return }
      prepared = (wish.source, overlay)
    }
    guard let overlay = prepared?.overlay else { return }
    let picture = await workspace.painter.picture(
      of: overlay, at: wish.moment, size: template.style.size, scale: wish.scale)
    if !Task.isCancelled { self.picture = picture }
  }

  /// `overlay(of:in:)` prepares the item for a recording.
  ///
  /// This is done beside the main thread, because every value is looked at for the scale.
  ///
  /// - Parameters:
  ///   - template: `ItemTemplate`. The item.
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured.
  /// - Returns: `GaugeOverlay`. In a space that is as large as the item.
  @concurrent private static func overlay(
    of template: ItemTemplate, in measured: [MeasurementKind: MeasurementValues]
  ) async -> GaugeOverlay {
    let size = template.style.size
    return GaugeOverlay(of: template, in: measured, size: size, at: size / 2, locale: .current)
  }
}
