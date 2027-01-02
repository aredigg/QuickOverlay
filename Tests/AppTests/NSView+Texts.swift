// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit

extension NSView {
  /// `texts` is everything that can be read in the view.
  ///
  /// `[String]`. One text for each label, also in the views inside.
  var texts: [String] {
    let own = (self as? NSTextField).map { [$0.stringValue] } ?? []
    return own + subviews.flatMap(\.texts)
  }
}
