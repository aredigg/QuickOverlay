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

/// `band(_:_:)` tells how much of a pixel a straight band covers.
///
/// Exact for bands along the pixels, also if the band is thinner than a pixel.
///
/// - Parameters:
///   - distance: `float`. From the middle of the band to the middle of the pixel.
///   - halfWidth: `float`. Half of the width of the band.
/// - Returns: `float`. From 0 to 1.
inline float band(float distance, float halfWidth) {
  float2 sides = ramp(halfWidth + float2(distance, -distance));
  return max(sides.x + sides.y - 1, 0.0f);
}

/// `boxCoverage(_:_:)` tells how much of a pixel a rectangle covers.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the rectangle.
///   - numbers: `float4`. Half of its width, half of its height, and the radius of its corners.
/// - Returns: `float`. From 0 to 1.
inline float boxCoverage(float2 place, float4 numbers) {
  float sharp = band(place.x, numbers.x) * band(place.y, numbers.y);
  float2 corner = abs(place) - numbers.xy + numbers.z;
  float distance = length(max(corner, 0)) + min(max(corner.x, corner.y), 0.0f) - numbers.z;
  return min(sharp, saturate(0.5f - distance));
}

/// `wedge(_:_:)` tells how much of a pixel is between two edges that begin at the same point.
///
/// The angle matters only where both edges cut the same pixel. Edges that lie almost on each other
/// leave a thin band there. Edges that almost form a straight line are like a single one. Every
/// other angle is a mixture.
///
/// - Parameters:
///   - sides: `float2`. How much of the pixel is on the inner side of each edge.
///   - closeness: `float`. From 0 for a straight line to 1 for edges that lie on each other.
/// - Returns: `float`. From 0 to 1.
inline float wedge(float2 sides, float closeness) {
  float line = min(sides.x, sides.y);
  float thin = max(sides.x + sides.y - 1, 0.0f);
  return mix(line, thin, closeness);
}

/// `flatRingCoverage(_:_:)` tells how much of a pixel a ring with straight ends covers.
///
/// Each end is a straight edge from the middle of the ring. More than half a ring is everything but
/// the gap between them. A hole that is smaller than a pixel takes away its own area at most.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the ring.
///   - numbers: `float4`. The inner radius, the outer radius, and the direction of one end.
/// - Returns: `float`. From 0 to 1.
inline float flatRingCoverage(float2 place, float4 numbers) {
  float2 end = numbers.zw;
  float2 sides = ramp(place.x * end.y + place.y * float2(-end.x, end.x));
  bool isGap = end.x < 0;
  float between = wedge(isGap ? 1 - sides : sides, end.x * end.x);
  float2 circles = ramp(numbers.xy - length(place));
  float hole = min(circles.x, M_PI_F * numbers.x * numbers.x);
  return (isGap ? 1 - between : between) * (circles.y - hole);
}

/// `roundRingCoverage(_:_:)` tells how much of a pixel a part of a ring with round ends covers.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the ring.
///   - numbers: `float4`. The radius, half of the thickness, and the direction of one end.
/// - Returns: `float`. From 0 to 1.
inline float roundRingCoverage(float2 place, float4 numbers) {
  float2 end = numbers.zw;
  float2 folded = float2(place.x, abs(place.y));
  bool isBeyond = folded.x * end.y < folded.y * end.x;
  float distance = isBeyond ? length(folded - numbers.x * end) : length(place) - numbers.x;
  return band(distance, numbers.y);
}

/// `needleCoverage(_:_:)` tells how much of a pixel a needle covers.
///
/// Finds the place on the middle line that is closest to the pixel, and compares the distance with
/// the width there. A sharp tip therefore gets fainter, as it does in reality.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from where the needle begins.
///   - numbers: `float4`. Half of both widths, the length, and how much the sides lean.
/// - Returns: `float`. From 0 to 1.
inline float needleCoverage(float2 place, float4 numbers) {
  float part = saturate((place.x - abs(place.y) * numbers.w) / numbers.z);
  float distance = length(float2(place.x - part * numbers.z, place.y));
  return band(distance, mix(numbers.x, numbers.y, part));
}

/// `coverage(_:_:)` tells how much of a pixel an element covers.
///
/// - Parameters:
///   - element: `constant Element &`. The element.
///   - pixel: `float2`. The middle of the pixel in the picture.
/// - Returns: `float`. From 0 to 1.
inline float coverage(constant Element &element, float2 pixel) {
  float2 away = pixel - element.origin;
  float2 down = float2(-element.direction.y, element.direction.x);
  float2 place = float2(dot(away, element.direction), dot(away, down));
  switch (element.kind) {
    case everything:
      return 1;
    case box:
      return boxCoverage(place, element.numbers);
    case flatRing:
      return flatRingCoverage(place, element.numbers);
    case roundRing:
      return roundRingCoverage(place, element.numbers);
    case needle:
      return needleCoverage(place, element.numbers);
  }
}
