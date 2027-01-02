// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import OverlayModel
import SwiftUI

/// `ItemField` has the settings of the selected items.
///
/// ## Purpose
///
/// Only settings that change something are shown. With several items, they are changed together.
struct ItemField: View {
  /// `items` are the selected items.
  ///
  /// `ItemSelection`. The field is only shown if there are some.
  private let items: ItemSelection

  /// `isOpen` tells if the field is open.
  ///
  /// `Bool`. Stored in the settings of the app.
  @AppStorage("isItemFieldOpen") private var isOpen = true

  /// `init(of:)` creates the field.
  ///
  /// - Parameter items: `ItemSelection`. The selected items.
  init(of items: ItemSelection) {
    self.items = items
  }

  /// `body` is one line for each setting.
  ///
  /// `some View`. The most used ones come first.
  var body: some View {
    DisclosureGroup(isExpanded: $isOpen) {
      SharedPicker(
        title: .style, value: items.shared(\.style),
        choices: GaugeStyle.allCases.map { ($0, String(localized: $0.name)) },
        choose: items.show
      )
      .disabled(items.isFixed)
      SizeSetting(of: items)
      if !items.units.isEmpty { units }
      TitleSetting(of: items)
      FontSetting(of: items)
      if items.hasScale, let unit = items.unit { ScaleSetting(of: items, in: unit) }
      decimals
      pace
    } label: {
      if let first = items.items.first, items.items.count == 1 {
        Text(first.template.name)
      } else {
        Text(.itemCount(count: items.items.count))
      }
    }
  }

  /// `units` chooses the unit.
  ///
  /// `some View`. Begins with the one that is usual in the region.
  private var units: some View {
    let usual = items.shared { $0.measure.unit(for: ItemSettings(), in: .current) }
    let name = usual.map { String(localized: .automaticChoice(choice: symbol(of: $0))) }
    let automatic = (MeasurementUnit?.none, name ?? String(localized: .automatic))
    return SharedPicker(
      title: .unit, value: items.shared(\.settings.unit),
      choices: [automatic] + items.units.map { ($0, symbol(of: $0)) },
      choose: { items.set(\.unit, to: $0, .changeUnit) })
  }

  /// `symbol(of:)` is the short name of a unit.
  ///
  /// - Parameter unit: `MeasurementUnit`. The unit.
  /// - Returns: `String`. Such as "km/h".
  private func symbol(of unit: MeasurementUnit) -> String { unit.symbol(for: .current) }

  /// `decimals` chooses how exact the number is.
  ///
  /// `some View`. Up to three places.
  private var decimals: some View {
    SharedPicker(
      title: .decimals, value: items.shared(\.settings.decimals),
      choices: [(nil, String(localized: .automatic))] + (0...3).map { ($0, $0.formatted()) },
      choose: { items.set(\.decimals, to: $0, .changeDecimals) })
  }

  /// `pace` chooses how often the number changes.
  ///
  /// `some View`. Nobody can read a number that changes more than 25 times a second.
  private var pace: some View {
    let usual = items.shared(\.measure.changesPerSecond)
    let name = usual.map { String(localized: .automaticChoice(choice: $0.formatted())) }
    let automatic = (Int?.none, name ?? String(localized: .automatic))
    return SharedPicker(
      title: .pace, value: items.shared(\.settings.changesPerSecond),
      choices: [automatic] + [1, 2, 4, 10, 25].map { ($0, $0.formatted()) },
      choose: { items.set(\.changesPerSecond, to: $0, .changePace) })
  }
}
