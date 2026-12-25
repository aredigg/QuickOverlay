// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Element.h"

/// `ramp(_:)` tells how much of a pixel is on one side of an edge.
///
/// - Parameter distance: `float2`. From the edge to the middle of the pixel, positive inside.
///   Calculated for two edges at once.
/// - Returns: `float2`. From 0 to 1.
inline float2 ramp(float2 distance) {
  return saturate(distance + 0.5f);
}

/// `boxCoverage(_:_:_:)` tells how much of a pixel a rectangle covers.
///
/// Exact for edges along the pixels, also if the rectangle is thinner than a pixel.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the rectangle.
///   - halfSize: `float2`. Half of its width and half of its height.
///   - radius: `float`. The radius of its corners.
/// - Returns: `float`. From 0 to 1.
inline float boxCoverage(float2 place, float2 halfSize, float radius) {
  float2 sides = ramp(halfSize + place) + ramp(halfSize - place) - 1;
  float2 corner = abs(place) - halfSize + radius;
  float distance = length(max(corner, 0)) + min(max(corner.x, corner.y), 0.0f) - radius;
  return min(sides.x * sides.y, saturate(0.5f - distance));
}

/// `coverage(_:_:)` tells how much of a pixel an element covers.
///
/// - Parameters:
///   - element: `constant Element &`. The element.
///   - pixel: `float2`. The middle of the pixel in the picture.
/// - Returns: `float`. From 0 to 1.
inline float coverage(constant Element &element, float2 pixel) {
  if (element.kind == everything) {
    return 1;
  }
  float2 away = pixel - element.origin;
  float2 down = float2(-element.direction.y, element.direction.x);
  float2 place = float2(dot(away, element.direction), dot(away, down));
  return boxCoverage(place, element.numbers.xy, element.numbers.z);
}
