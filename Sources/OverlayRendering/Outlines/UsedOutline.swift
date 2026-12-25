// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel

/// `UsedOutline` is an outline that an element of a frame needs.
///
/// ## Purpose
///
/// The plan of a frame is made without a graphics processor. What must be in its memory is written
/// down here, and looked up later.
struct UsedOutline {
  /// `element` is what needs the outline.
  ///
  /// `Int`. The place in ``DrawingPlan/elements``.
  let element: Int

  /// `outline` is the shape.
  ///
  /// `Outline`. Never empty.
  let outline: Outline

  /// `grid` is how the shape is divided.
  ///
  /// `OutlineGrid`. Fits the size of the element.
  let grid: OutlineGrid
}
