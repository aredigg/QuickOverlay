// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Average.h"
#include "Coverage.h"

/// `imageFragment(_:_:)` calculates what an image adds to one pixel.
///
/// - Parameters:
///   - point: `ShapePoint`. The pixel and the number of the element.
///   - elements: `constant Element *`. All elements.
/// - Returns: `half4`. Light and opacity. The light is already multiplied.
[[fragment]] half4 imageFragment(
  ShapePoint point [[stage_in]], constant Element *elements [[buffer(1)]]
) {
  constant Element &element = elements[point.number];
  float2 place = placeIn(element, point.position.xy);
  float covered = boxCoverage(place, float4(element.area.zw, 0, 0), element.direction);
  if (covered <= 0) { return 0; }
  float2 size = element.numbers.xy;
  float2 scale = size / (element.area.zw - element.area.xy);
  float2 middle = (place - element.area.xy) * scale;
  float4 color = average(element.image, element.numbers.z, size, middle, scale);
  return half4(element.color * covered * color);
}
