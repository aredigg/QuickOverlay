// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Coverage.h"

/// `LayerPoint` is a corner of a triangle that covers the whole picture.
///
/// ## Purpose
///
/// Carries the number of the element that cuts off and fades the layer.
struct LayerPoint {
  /// `position` is where the corner is.
  ///
  /// `float4`. For the pixels between the corners, it is the middle of the pixel in the picture.
  float4 position [[position]];

  /// `number` is the place of the element in the list.
  ///
  /// `uint`. The same for all three corners.
  uint number [[flat]];
};

/// `LayerPair` is one pixel of two layers.
///
/// ## Purpose
///
/// Both are changed at once, so nothing has to be copied.
struct LayerPair {
  /// `below` is the lower layer.
  ///
  /// `half4`. Light and opacity.
  half4 below [[color(0)]];

  /// `above` is the upper layer.
  ///
  /// `half4`. Light and opacity.
  half4 above [[color(1)]];
};

/// `layerVertex(_:_:)` finds a corner of a triangle that covers the whole picture.
///
/// Only the part of the picture that the layer uses is then changed.
///
/// - Parameters:
///   - corner: `uint`. From 0 to 2.
///   - number: `uint`. The place of the element that cuts off and fades the layer.
/// - Returns: `LayerPoint`. The corner. Two of them are outside of the picture.
[[vertex]] LayerPoint layerVertex(uint corner [[vertex_id]], uint number [[instance_id]]) {
  return {float4(4 * float2(corner & 1, corner >> 1) - 1, 0, 1), number};
}

/// `layerFragment(_:_:_:_:)` puts one pixel of a layer onto the layer below it.
///
/// - Parameters:
///   - point: `LayerPoint`. The pixel and the number of the element.
///   - below: `half4`. The pixel of the lower layer.
///   - above: `half4`. The pixel of the upper layer.
///   - elements: `constant Element *`. All elements.
/// - Returns: `LayerPair`. The lower layer with both, and the upper layer empty for the next group.
[[fragment]] LayerPair layerFragment(
  LayerPoint point [[stage_in]], half4 below [[color(0)]], half4 above [[color(1)]],
  constant Element *elements [[buffer(1)]]
) {
  constant Element &cut = elements[point.number];
  half4 seen = above * half(cut.color.a * coverage(cut, point.position.xy));
  return {seen + below * (1 - seen.a), half4(0)};
}
