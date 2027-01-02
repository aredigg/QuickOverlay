// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import SwiftUI

/// `ScaleSetting` changes where the scale of a dial or a bar begins and ends.
///
/// ## Purpose
///
/// The app finds a scale for each recording. If several videos shall be compared, the user wants
/// the same one for all of them.
struct ScaleSetting: View {
  /// `items` are the selected items.
  ///
  /// `ItemSelection`. All of them show their values in the same unit.
  private let items: ItemSelection

  /// `unit` is what the scale is in.
  ///
  /// `MeasurementUnit`. The user reads and writes numbers in it.
  private let unit: MeasurementUnit

  /// `init(of:in:)` creates the setting.
  ///
  /// - Parameters:
  ///   - items: `ItemSelection`. The selected items.
  ///   - unit: `MeasurementUnit`. What the scale is in.
  init(of items: ItemSelection, in unit: MeasurementUnit) {
    (self.items, self.unit) = (items, unit)
  }

  /// `body` is a switch, and a field for each end if the user decides.
  ///
  /// `some View`. The fields begin with the scale that the app has chosen.
  var body: some View {
    let isAutomatic = items.items.allSatisfy { $0.settings.limits == nil }
    Toggle(
      .automaticScale,
      isOn: Binding(
        get: { isAutomatic },
        set: { items.set(\.limits, to: $0 ? nil : items.limits, .changeScale) }))
    if !isAutomatic, let ends {
      field(.scaleStart, ends.low) { set($0, ends.high) }
      field(.scaleEnd, ends.high) { set(ends.low, $0) }
    }
  }

  /// `ends` are the ends of the scale.
  ///
  /// `(low: Double, high: Double)?`. In the unit that the user sees. `nil` if nothing is selected.
  private var ends: (low: Double, high: Double)? {
    items.items.first?.settings.limits.map {
      let values = [$0.lowest, $0.highest].map(unit.value(fromStandard:))
      return (min(values[0], values[1]), max(values[0], values[1]))
    }
  }

  /// `field(_:_:_:)` is a field for a number.
  ///
  /// - Parameters:
  ///   - title: `LocalizedStringResource`. Which end it is.
  ///   - value: `Double`. The present number.
  ///   - change: `(Double) -> Void`. Gets the new one when the user is done.
  /// - Returns: `some View`. One line, with the unit behind the title.
  private func field(
    _ title: LocalizedStringResource, _ value: Double, _ change: @escaping (Double) -> Void
  ) -> some View {
    TextField(
      value: Binding(get: { value }, set: change),
      format: .number.precision(.fractionLength(0...2)).grouping(.never)
    ) {
      LabeledContent(title) { Text(verbatim: unit.symbol(for: .current)) }
    }
  }

  /// `set(_:_:)` changes the scale.
  ///
  /// - Parameters:
  ///   - low: `Double`. Where it begins.
  ///   - high: `Double`. Where it ends. If both are the same, nothing happens.
  private func set(_ low: Double, _ high: Double) {
    guard let limits = ItemSettings.Limits(low, high, in: unit) else { return }
    items.set(\.limits, to: limits, .changeScale)
  }
}
