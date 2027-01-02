// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import Observation
import OverlayModel
import Telemetry

/// `ShownItems` keeps the items on the screens as they are in the project.
///
/// ## Purpose
///
/// The items can change at any time, and the telemetry is ready some time after the video. Both are
/// followed here, and the work is done beside the main thread. If something changes again
/// meanwhile, only the newest state is drawn, so moving an item never falls behind the mouse.
@MainActor final class ShownItems {
  /// `State` is what the overlay depends on.
  ///
  /// ## Purpose
  ///
  /// Both parts are observed together, so that no change of one is drawn with an old state of the
  /// other.
  private struct State: Sendable {
    /// `items` are those of the project.
    ///
    /// `[OverlayItem]`. From back to front.
    let items: [OverlayItem]

    /// `layout` is where they are.
    ///
    /// `ItemLayout`. On the pictures of the recording.
    let layout: ItemLayout

    /// `measured` is what can be shown.
    ///
    /// `[MeasurementKind: MeasurementValues]`. Empty before it is read.
    let measured: [MeasurementKind: MeasurementValues]

    /// `isFinished` tells if the telemetry was read.
    ///
    /// `Bool`. What was prepared before that is useless afterwards.
    let isFinished: Bool
  }

  /// `work` follows the project.
  ///
  /// `Task<Void, Never>`. Ends with this object.
  private let work: Task<Void, Never>

  /// `init(of:with:on:space:)` shows the items, and goes on following them.
  ///
  /// They are there at once and show 0, even if the telemetry was read already. Looking through a
  /// long recording would hold up the interface.
  ///
  /// - Parameters:
  ///   - project: `OverlayProject`. Has the items.
  ///   - telemetry: `TelemetryReading`. Has the values.
  ///   - screens: `ClipScreens`. Show the recording.
  ///   - space: `SIMD2<Double>`. The width and height of the pictures, in units of the overlay.
  init(
    of project: OverlayProject, with telemetry: TelemetryReading, on screens: ClipScreens,
    space: SIMD2<Double>
  ) {
    let first = ItemOverlay(
      project.items, in: [:], layout: project.layout(in: space), locale: .current)
    screens.show(first)
    let states = Observations {
      State(
        items: project.items, layout: project.layout(in: space), measured: telemetry.measured,
        isFinished: telemetry.isFinished)
    }
    work = Task { [weak screens] in
      var (shown, wasFinished) = (first, false)
      for await state in states {
        let isSame = state.isFinished == wasFinished
        shown = await Self.overlay(state, reusing: isSame ? shown : nil)
        wasFinished = state.isFinished
        guard !Task.isCancelled else { return }
        screens?.show(shown)
      }
    }
  }

  /// `deinit` stops following the project.
  deinit { work.cancel() }

  /// `overlay(_:reusing:)` prepares the items, on another thread than that of the interface.
  ///
  /// - Parameters:
  ///   - state: `State`. The items and their values.
  ///   - earlier: `ItemOverlay?`. What was prepared with the same values.
  /// - Returns: `ItemOverlay`. Ready to be drawn.
  @concurrent private static func overlay(
    _ state: State, reusing earlier: ItemOverlay?
  ) async -> ItemOverlay {
    ItemOverlay(
      state.items, in: state.measured, layout: state.layout, locale: .current, reusing: earlier)
  }
}
