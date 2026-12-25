// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Coverage.h"

/// `mixing` reads an image between its points.
///
/// `sampler`. Mixes the four points around a place. The closer a point is, the more it counts.
constexpr sampler mixing(filter::linear, mip_filter::nearest);

/// `leastPart` is how much a pixel sees of an image at least.
///
/// `float`. In points of the image. Pixels at its edge can touch even less.
constant float leastPart = 1.0f / 256;

/// `average(_:_:)` calculates the color that a pixel sees of an image.
///
/// If the image is shown smaller than it is, this is the average of exactly the area that is behind
/// the pixel. If it is shown larger, the area is as large as a point of the image, so that the
/// colors change evenly from one point to the next.
///
/// Four points are read at once. The place between them is chosen so that each of them counts as
/// much as the pixel sees of it.
///
/// - Parameters:
///   - element: `constant Element &`. The image.
///   - place: `float2`. The middle of the pixel, from the middle of the image.
/// - Returns: `float4`. Light and opacity. The light is already multiplied.
inline float4 average(constant Element &element, float2 place) {
  float2 size = element.numbers.xy;
  float2 scale = size / (element.area.zw - element.area.xy);
  float2 middle = (place - element.area.xy) * scale;
  float2 reach = 0.5f * max(scale, 1);
  float2 low = clamp(middle - reach, 0, size - leastPart);
  float2 high = clamp(middle + reach, low + leastPart, size);
  float2 start = floor(low);
  float4 sum = 0;
  for (float y = start.y; y < high.y; y += 2) {
    for (float x = start.x; x < high.x; x += 2) {
      float2 first = float2(x, y);
      float2 seen = min(first + 1, high) - max(first, low);
      float2 next = max(min(first + 2, high) - first - 1, 0);
      float2 both = seen + next;
      float2 between = (first + 0.5f + next / both) / size;
      half4 color = element.image.sample(mixing, between, level(element.numbers.z));
      sum += both.x * both.y * float4(color);
    }
  }
  float2 area = high - low;
  return sum / (area.x * area.y);
}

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
  return covered > 0 ? half4(element.color * covered * average(element, place)) : 0;
}
