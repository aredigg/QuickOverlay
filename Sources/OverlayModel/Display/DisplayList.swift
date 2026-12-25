// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DisplayList` is everything that an item, or the whole overlay, shows at one moment.
///
/// ## Purpose
///
/// Items do not draw. They return a list such as "a ring here, a needle there, the text 47 below",
/// and tests can read it. Preview and export draw from the same list, so they look the same.
///
/// Only what can be seen gets into the list. Values that are missing in a recording become numbers
/// that are not finite, and a graphics processor can hang or paint over everything because of one.
public struct DisplayList: Sendable, Equatable {
  /// `elements` holds what is drawn.
  ///
  /// `[DisplayElement]`. From back to front.
  public private(set) var elements: [DisplayElement]

  /// `init(_:)` creates a list.
  ///
  /// - Parameter elements: `[DisplayElement]`. From back to front. Those that cannot be seen are
  ///   left out.
  public init(_ elements: [DisplayElement] = []) {
    self.elements = elements.filter(\.isVisible)
  }

  /// `add(_:)` puts an element in front of the others.
  ///
  /// - Parameter element: `DisplayElement`. It is left out if it cannot be seen.
  public mutating func add(_ element: DisplayElement) {
    if element.isVisible { elements.append(element) }
  }
}
