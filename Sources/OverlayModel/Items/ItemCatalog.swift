// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ItemCatalog` is everything that can be put on a video.
///
/// ## Purpose
///
/// Fills the library. Any measurement can get any style later, so this only offers those that are
/// most useful. Classes whose items are not built yet are empty.
public struct ItemCatalog: Sendable {
  /// `standard` holds all items that come with the app.
  ///
  /// `ItemCatalog`. The only one until users can make their own.
  public static let standard = ItemCatalog()

  /// `templates` are all items.
  ///
  /// `[ItemTemplate]`. The most useful ones of each class first.
  private let templates: [ItemTemplate]

  /// `init()` collects the items.
  private init() {
    templates = ItemMeasure.allCases.flatMap { measure in
      Self.styles(for: measure).map { ItemTemplate(measure, as: $0) }
    }
  }

  /// `styles(for:)` tells which styles suit a measurement best.
  ///
  /// - Parameter measure: `ItemMeasure`. What is shown.
  /// - Returns: `[GaugeStyle]`. At least one.
  private static func styles(for measure: ItemMeasure) -> [GaugeStyle] {
    switch measure {
    case .speed: [.dial, .digits, .bar]
    case .speedInSpace, .totalAcceleration, .rotation: [.dial, .digits]
    case .height, .forwardAcceleration, .sideAcceleration, .upAcceleration, .brightness,
      .soundLevel:
      [.bar, .digits]
    case .dilution, .sensitivity, .exposureTime, .colorTemperature, .cameraTemperature: [.digits]
    }
  }

  /// `templates(in:)` finds the items of a class.
  ///
  /// - Parameter itemClass: `ItemClass`. The topic.
  /// - Returns: `[ItemTemplate]`. Empty if nothing is built for this class yet.
  public func templates(in itemClass: ItemClass) -> [ItemTemplate] {
    templates.filter { $0.measure.itemClass == itemClass }
  }
}
