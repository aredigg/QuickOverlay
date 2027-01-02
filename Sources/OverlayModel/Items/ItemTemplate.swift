// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation

/// `ItemTemplate` is an item in the library, before it is on a video.
///
/// ## Purpose
///
/// Tells what is shown and how. Where it stands, and everything that the user changes, belongs to
/// the item on the video.
public struct ItemTemplate: Codable, Hashable, Sendable {
  /// `measure` is what is shown.
  ///
  /// `ItemMeasure`. Such as the speed.
  public let measure: ItemMeasure

  /// `style` is how it is shown.
  ///
  /// `GaugeStyle`. Such as a dial.
  public let style: GaugeStyle

  /// `name` is what an item like this is called.
  ///
  /// `LocalizedStringResource`. Such as "Speed Dial".
  public var name: LocalizedStringResource {
    .itemName(measure: String(localized: measure.name), style: String(localized: style.name))
  }

  /// `init(_:as:)` creates an item for the library.
  ///
  /// - Parameters:
  ///   - measure: `ItemMeasure`. What is shown.
  ///   - style: `GaugeStyle`. How it is shown.
  public init(_ measure: ItemMeasure, as style: GaugeStyle) {
    self.measure = measure
    self.style = style
  }
}
