// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// `RememberedWidth` keeps the width that the user gave a part of the window.
///
/// ## Purpose
///
/// macOS restores the widths of a window that was open when the app was quit, but a new window
/// starts with the widths that the app asks for. This asks for the last one that the user chose.
struct RememberedWidth: ViewModifier {
  /// `Part` is a part of the window with a width of its own.
  ///
  /// ## Purpose
  ///
  /// Holds together what differs between the list at the left and the panel at the right.
  enum Part: String {
    /// `list` is the list of recordings at the left.
    case list = "listWidth"

    /// `information` is the panel at the right.
    case information = "informationWidth"

    /// `range` is how narrow and how wide the part can be.
    ///
    /// `ClosedRange<Double>`. In points.
    var range: ClosedRange<Double> {
      switch self {
      case .list: 240...400
      case .information: 220...480
      }
    }

    /// `width` is how wide the user made the part the last time.
    ///
    /// `Double`. In points. What the app suggests if the user has never changed it.
    var width: Double {
      let stored = UserDefaults.standard.double(forKey: rawValue)
      let suggested: Double = self == .list ? 300 : 280
      return range.contains(stored) ? stored : suggested
    }

    /// `remember(_:)` keeps a width for new windows.
    ///
    /// - Parameter width: `Double`. In points. Ignored if the part cannot be that wide, as while
    ///   it slides in or out.
    func remember(_ width: Double) {
      if range.contains(width) { UserDefaults.standard.set(width, forKey: rawValue) }
    }
  }

  /// `part` is the part of the window.
  ///
  /// `Part`. Stays the same.
  private let part: Part

  /// `first` is the width with which the part appears.
  ///
  /// `Double`. In points. Stays the same while the user drags the edge.
  @State private var first: Double

  /// `init(_:)` prepares the width of a part.
  ///
  /// - Parameter part: `Part`. The part of the window.
  init(_ part: Part) {
    self.part = part
    first = part.width
  }

  /// `body(content:)` gives the part its width, and follows the user.
  ///
  /// - Parameter content: `Content`. What the part shows.
  /// - Returns: `some View`. The same with a width.
  func body(content: Content) -> some View {
    let (least, most) = (part.range.lowerBound, part.range.upperBound)
    let followed = content.onGeometryChange(for: CGFloat.self, of: \.size.width) {
      part.remember($0)
    }
    switch part {
    case .list: followed.navigationSplitViewColumnWidth(min: least, ideal: first, max: most)
    case .information: followed.inspectorColumnWidth(min: least, ideal: first, max: most)
    }
  }
}
