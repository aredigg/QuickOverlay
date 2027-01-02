// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation
public import Telemetry

/// `ItemOverlay` is everything that a project shows on a video.
///
/// ## Purpose
///
/// Joins the items of the project with what was measured in one recording. What takes time is only
/// done again for items that are new or have another size. So an item can be moved with the mouse,
/// and the others do not notice it.
public struct ItemOverlay: Overlay {
  /// `Shape` is everything about an item that its drawing depends on.
  ///
  /// ## Purpose
  ///
  /// Two items that are the same except for their place can share their gauge.
  private struct Shape: Hashable {
    /// `template` is what is shown, and how.
    ///
    /// `ItemTemplate`. One of the library.
    let template: ItemTemplate

    /// `size` is how wide and high it is.
    ///
    /// `SIMD2<Double>`. In units of the overlay.
    let size: SIMD2<Double>

    /// `settings` is what the user has decided.
    ///
    /// `ItemSettings`. Not about the place.
    let settings: ItemSettings
  }

  /// `gauges` are the items without their places.
  ///
  /// `[Shape: GaugeOverlay]`. One for each shape.
  private let gauges: [Shape: GaugeOverlay]

  /// `placed` is what is drawn.
  ///
  /// `[GaugeOverlay]`. From back to front.
  private let placed: [GaugeOverlay]

  /// `init(_:in:layout:locale:reusing:)` prepares the items for a recording.
  ///
  /// - Parameters:
  ///   - items: `[OverlayItem]`. From back to front. Hidden ones are left out.
  ///   - measured: `[MeasurementKind: MeasurementValues]`. What was measured in the recording.
  ///   - layout: `ItemLayout`. Where the items are on the picture.
  ///   - locale: `Locale`. Decides about units, and how numbers are written.
  ///   - earlier: `ItemOverlay?`. What was shown before for the same recording, with the same
  ///     values and the same locale. `nil` if something of this has changed.
  public init(
    _ items: [OverlayItem], in measured: [MeasurementKind: MeasurementValues],
    layout: ItemLayout, locale: Locale, reusing earlier: ItemOverlay? = nil
  ) {
    var gauges: [Shape: GaugeOverlay] = [:]
    placed = items.filter { !$0.isHidden }.map { item in
      let frame = layout.frame(of: item)
      let shape = Shape(
        template: item.template, size: frame.size, settings: item.settings)
      let gauge =
        gauges[shape] ?? earlier?.gauges[shape]
        ?? GaugeOverlay(
          of: shape.template, in: measured, settings: shape.settings, size: shape.size, at: .zero,
          locale: locale)
      gauges[shape] = gauge
      return gauge.moved(to: frame.middle)
    }
    self.gauges = gauges
  }

  /// `list(at:with:)` returns all items with the values of a moment.
  ///
  /// - Parameters:
  ///   - moment: `VideoTime`. When the picture of the video appears.
  ///   - typesetter: `Typesetter`. Arranges the numbers.
  /// - Returns: `DisplayList`. From back to front.
  public func list(at moment: VideoTime, with typesetter: Typesetter) -> DisplayList {
    DisplayList(placed.flatMap { $0.list(at: moment, with: typesetter).elements })
  }
}
