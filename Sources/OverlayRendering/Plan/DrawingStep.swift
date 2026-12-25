// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DrawingStep` is one thing that the graphics processor is told to do.
///
/// ## Purpose
///
/// Steps can be read and tested without a graphics processor. Fewer steps take less time.
enum DrawingStep: Equatable {
  /// `draw(_:_:)` draws several elements at once.
  ///
  /// - Parameters:
  ///   - program: `DrawingProgram`. The program for this kind of element.
  ///   - elements: `Range<Int>`. The places in ``DrawingPlan/elements``.
  case draw(_ program: DrawingProgram, _ elements: Range<Int>)

  /// `open(_:)` starts an empty layer above the others.
  ///
  /// `PixelRegion`. The part of the picture that can change until the layer is closed.
  case open(PixelRegion)

  /// `close(_:)` puts the topmost layer onto the one below it.
  ///
  /// `Int`. The place in ``DrawingPlan/elements`` of the element that cuts off and fades the layer.
  case close(Int)
}
