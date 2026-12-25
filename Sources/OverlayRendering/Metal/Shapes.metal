// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Coverage.h"

/// `shapeVertex(_:_:_:_:)` finds a corner of the rectangle around a shape.
///
/// The rectangle is larger by as much as a pixel reaches in its directions. It then contains the
/// middle of every pixel that the shape touches.
///
/// - Parameters:
///   - corner: `uint`. From 0 to 3.
///   - number: `uint`. The place of the element in the list.
///   - canvas: `constant Canvas &`. The size of the picture.
///   - elements: `constant Element *`. All elements.
/// - Returns: `ShapePoint`. The corner as a part of the picture.
[[vertex]] ShapePoint shapeVertex(
  uint corner [[vertex_id]], uint number [[instance_id]], constant Canvas &canvas [[buffer(0)]],
  constant Element *elements [[buffer(1)]]
) {
  constant Element &element = elements[number];
  float2 side = float2(corner & 1, corner >> 1);
  float margin = 0.5f * (abs(element.direction.x) + abs(element.direction.y)) + 0.01f;
  float2 place = mix(element.area.xy - margin, element.area.zw + margin, side);
  float2 part = (element.origin + inPicture(place, element.direction)) / canvas.size;
  return {float4(2 * part.x - 1, 1 - 2 * part.y, 0, 1), number};
}

/// `shapeFragment(_:_:)` calculates what a shape adds to one pixel.
///
/// The place is taken from the pixel itself. Values between the corners would be less precise.
///
/// - Parameters:
///   - point: `ShapePoint`. The pixel and the number of the element.
///   - elements: `constant Element *`. All elements.
/// - Returns: `half4`. Light and opacity. The light is already multiplied.
[[fragment]] half4 shapeFragment(
  ShapePoint point [[stage_in]], constant Element *elements [[buffer(1)]]
) {
  constant Element &element = elements[point.number];
  return half4(element.color * coverage(element, point.position.xy));
}
