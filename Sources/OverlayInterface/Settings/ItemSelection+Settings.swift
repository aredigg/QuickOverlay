// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel

extension ItemSelection {
  /// `shared(_:)` is a setting that all of the items have in common.
  ///
  /// The type parameter `Value` is what the setting consists of.
  ///
  /// - Parameter value: `(OverlayItem) -> Value`. Reads the setting of one item.
  /// - Returns: `Value?`. `nil` if the items differ, or if there are none.
  func shared<Value: Equatable>(_ value: (OverlayItem) -> Value) -> Value? {
    guard let first = items.first.map(value) else { return nil }
    return items.allSatisfy { value($0) == first } ? first : nil
  }

  /// `set(_:to:_:)` changes a setting of all items.
  ///
  /// The type parameter `Value` is what the setting consists of.
  ///
  /// - Parameters:
  ///   - setting: `WritableKeyPath<ItemSettings, Value>`. The setting.
  ///   - value: `Value`. What it will be.
  ///   - name: `LocalizedStringResource`. What the user reads after "Undo".
  func set<Value>(
    _ setting: WritableKeyPath<ItemSettings, Value>, to value: Value,
    _ name: LocalizedStringResource
  ) {
    change(items, name) { $0.settings[keyPath: setting] = value }
  }

  /// `units` are the units that can be chosen.
  ///
  /// `[MeasurementUnit]`. Only those that suit all items. Empty if there is no choice.
  var units: [MeasurementUnit] {
    let all = items.map(\.measure.units)
    let common = (all.first ?? []).filter { unit in all.allSatisfy { $0.contains(unit) } }
    return common.count > 1 ? common : []
  }

  /// `unit` is what the values are shown in.
  ///
  /// `MeasurementUnit?`. `nil` if the items differ.
  var unit: MeasurementUnit? { shared { $0.measure.unit(for: $0.settings, in: .current) } }

  /// `hasScale` tells if the settings for a scale matter.
  ///
  /// `Bool`. `false` also if the items have different units, because the same number would mean
  /// something else on each of them.
  var hasScale: Bool { unit != nil && items.allSatisfy(\.style.hasScale) }

  /// `limits` are the ends of the scale.
  ///
  /// `ItemSettings.Limits?`. Those that are seen on the first item.
  var limits: ItemSettings.Limits? {
    items.first.flatMap {
      $0.measure.limits(
        in: workspace.shownTelemetry?.measured ?? [:], settings: $0.settings, locale: .current)
    }
  }

  /// `isFixed` tells if the size is protected.
  ///
  /// `Bool`. `true` if one of the items is locked.
  var isFixed: Bool { items.contains(where: \.isLocked) }

  /// `show(as:)` chooses another style for all items.
  ///
  /// - Parameter style: `GaugeStyle`. How they show their values.
  func show(as style: GaugeStyle) {
    change(items, .changeStyle) { $0 = $0.styled(as: style, in: layout) }
  }

  /// `resize(to:)` shows the items in another size, without changing the project yet.
  ///
  /// Each step begins with the size in the project. Otherwise, an item that was large for a moment
  /// would not come back to its place.
  ///
  /// - Parameter zoom: `Double`. 1 is as large as in the library.
  func resize(to zoom: Double) {
    guard !isFixed else { return }
    let all = workspace.project.snapshot.items
    let layout = layout.with(all)
    workspace.project.draft = all.map { item in
      ids.contains(item.id) ? item.resized(to: item.style.size * zoom, in: layout) : item
    }
  }

  /// `endResizing()` changes the project, which can then be undone.
  func endResizing() {
    guard let all = workspace.project.draft else { return }
    workspace.project.draft = nil
    workspace.project.change(.changeSize) { $0.items = all }
  }
}
