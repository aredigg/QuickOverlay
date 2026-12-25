// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Element.h"

/// `pixelReach` is how far a pixel reaches from its middle.
///
/// `float`. Half of its diagonal, a little rounded up. An edge that is further away does not touch
/// the pixel at any angle.
constant float pixelReach = 0.7072f;

/// `edgeCoverage(_:_:)` tells how much of a pixel is on the inner side of a straight edge.
///
/// Exact at every angle. An edge along the pixels covers them evenly while it moves. A slanted one
/// begins and ends with a corner of the pixel, so it covers them slowly at first.
///
/// - Parameters:
///   - distance: `float`. From the edge to the middle of the pixel, positive inside.
///   - direction: `float2`. Along the edge in the picture, or across it, which makes no difference
///     for a pixel. Its length is 1.
/// - Returns: `float`. From 0 to 1.
inline float edgeCoverage(float distance, float2 direction) {
  float2 parts = abs(direction);
  float wide = max(parts.x, parts.y);
  float narrow = max(min(parts.x, parts.y), 1e-6f);
  float away = abs(distance);
  float rest = max(0.5f * (wide + narrow) - away, 0.0f);
  bool isEven = away <= 0.5f * (wide - narrow);
  float beyond = isEven ? away / wide : 0.5f - rest * rest / (2 * wide * narrow);
  return 0.5f + copysign(beyond, distance);
}

/// `bandCoverage(_:_:_:)` tells how much of a pixel a straight band covers.
///
/// Exact at every angle, also if the band is thinner than a pixel.
///
/// - Parameters:
///   - distance: `float`. From the middle of the band to the middle of the pixel.
///   - halfWidth: `float`. Half of the width of the band.
///   - direction: `float2`. Along the band in the picture, or across it. Its length is 1.
/// - Returns: `float`. From 0 to 1.
inline float bandCoverage(float distance, float halfWidth, float2 direction) {
  float depth = halfWidth - abs(distance);
  if (abs(depth) > pixelReach) { return step(0.0f, depth); }
  float left = edgeCoverage(halfWidth + distance, direction);
  float right = edgeCoverage(halfWidth - distance, direction);
  return max(left + right - 1, 0.0f);
}

/// `cornerCoverage(_:_:_:)` tells how much of a pixel at a round corner a rectangle covers.
///
/// Cuts the pixel into four strips that cross the edge, and calculates for the middle of each strip
/// how far the rectangle reaches. The edge is almost straight along such a short way, so the result
/// is wrong by a hundredth at most if the rectangle is not turned.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the rectangle.
///   - reach: `float2`. Half of the width and half of the height of the rectangle.
///   - radius: `float`. The radius of its corners.
/// - Returns: `float`. From 0 to 1.
inline float cornerCoverage(float2 place, float2 reach, float radius) {
  float2 corner = abs(place) - reach;
  bool isSteep = corner.x > corner.y;
  float2 middle = isSteep ? place.yx : place;
  float2 side = isSteep ? reach.yx : reach;
  float4 columns = abs(middle.x + float4(-3, -1, 1, 3) / 8);
  float4 beyond = max(columns - side.x + radius, 0);
  float4 height = side.y - radius + sqrt(max(radius * radius - beyond * beyond, 0));
  float4 covered = saturate(min(height, middle.y + 0.5f) - max(-height, middle.y - 0.5f));
  return dot(covered, saturate(4 * (side.x - columns) + 0.5f)) / 4;
}

/// `circleCoverage(_:_:)` tells how much of a pixel a circle covers.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the circle.
///   - radius: `float`. The radius of the circle.
/// - Returns: `float`. From 0 to 1.
inline float circleCoverage(float2 place, float radius) {
  float depth = radius - length(place);
  if (abs(depth) > pixelReach) { return step(0.0f, depth); }
  return cornerCoverage(place, radius, radius);
}

/// `boxCoverage(_:_:_:)` tells how much of a pixel a rectangle covers.
///
/// Most pixels of a large rectangle are completely inside, so they are finished first.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the rectangle.
///   - numbers: `float4`. Half of its width, half of its height, and the radius of its corners.
///   - direction: `float2`. Where its own direction to the right points in the picture.
/// - Returns: `float`. From 0 to 1.
inline float boxCoverage(float2 place, float4 numbers, float2 direction) {
  float radius = numbers.z;
  float2 corner = abs(place) - numbers.xy + radius;
  float nearest = min(corner.x, corner.y);
  float depth = radius - max(corner.x, corner.y);
  if (depth > pixelReach && nearest < -0.5f) { return 1; }
  if (nearest > -0.5f) {
    bool isInside = length(corner) < radius - pixelReach;
    return isInside ? 1 : cornerCoverage(place, numbers.xy, radius);
  }
  float across = bandCoverage(place.x, numbers.x, direction);
  return across * bandCoverage(place.y, numbers.y, direction);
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

/// `sectorCoverage(_:_:_:)` tells how much of a pixel is between both ends of a ring.
///
/// Each end is a straight edge from the middle of the ring. More than half a ring is everything but
/// the gap between them.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the ring.
///   - end: `float2`. The direction of one end. The other one is the same upside down.
///   - direction: `float2`. Where the ring's own direction to the right points in the picture.
/// - Returns: `float`. From 0 to 1.
inline float sectorCoverage(float2 place, float2 end, float2 direction) {
  bool isGap = end.x < 0;
  float2 inside = place.x * end.y + place.y * float2(-end.x, end.x);
  if (min(abs(inside.x), abs(inside.y)) > pixelReach) {
    return isGap ? any(inside > 0) : all(inside > 0);
  }
  float2 sides = float2(
    edgeCoverage(inside.x, inPicture(end, direction)),
    edgeCoverage(inside.y, inPicture(float2(end.x, -end.y), direction)));
  float between = wedge(isGap ? 1 - sides : sides, end.x * end.x);
  return isGap ? 1 - between : between;
}

/// `ringCoverage(_:_:_:)` tells how much of a pixel a closed ring covers.
///
/// Both circles are treated as straight edges, because they are almost straight within a pixel. A
/// circle that is smaller than a pixel covers its own area at most.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the ring.
///   - radii: `float2`. The radius of the hole and the radius of the ring.
///   - direction: `float2`. Where the ring's own direction to the right points in the picture.
/// - Returns: `float`. From 0 to 1.
inline float ringCoverage(float2 place, float2 radii, float2 direction) {
  float distance = length(place);
  float depth = min(distance - radii.x, radii.y - distance);
  if (abs(depth) > pixelReach) { return step(0.0f, depth); }
  float2 away = distance > 0 ? inPicture(place / distance, direction) : direction;
  float2 circles = float2(
    edgeCoverage(radii.x - distance, away), edgeCoverage(radii.y - distance, away));
  float2 covered = min(circles, M_PI_F * radii * radii);
  return covered.y - covered.x;
}

/// `flatRingCoverage(_:_:_:)` tells how much of a pixel a ring with straight ends covers.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the ring.
///   - numbers: `float4`. The inner radius, the outer radius, and the direction of one end.
///   - direction: `float2`. Where the ring's own direction to the right points in the picture.
/// - Returns: `float`. From 0 to 1.
inline float flatRingCoverage(float2 place, float4 numbers, float2 direction) {
  float ring = ringCoverage(place, numbers.xy, direction);
  return ring > 0 ? ring * sectorCoverage(place, numbers.zw, direction) : 0;
}

/// `roundRingCoverage(_:_:_:)` tells how much of a pixel a part of a ring with round ends covers.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from the middle of the ring.
///   - numbers: `float4`. The radius, half of the thickness, and the direction of one end.
///   - direction: `float2`. Where the ring's own direction to the right points in the picture.
/// - Returns: `float`. From 0 to 1.
inline float roundRingCoverage(float2 place, float4 numbers, float2 direction) {
  if (place.x * numbers.w < abs(place.y) * numbers.z) {
    float2 end = numbers.x * float2(numbers.z, copysign(numbers.w, place.y));
    return circleCoverage(inPicture(place - end, direction), numbers.y);
  }
  float2 radii = float2(max(numbers.x - numbers.y, 0.0f), numbers.x + numbers.y);
  return ringCoverage(place, radii, direction);
}

/// `needleCoverage(_:_:_:)` tells how much of a pixel a needle covers.
///
/// Finds the place on the middle line that is closest to the pixel, and compares the distance with
/// the width there. A sharp tip therefore gets fainter, as it does in reality.
///
/// - Parameters:
///   - place: `float2`. The middle of the pixel, from where the needle begins.
///   - numbers: `float4`. Half of both widths, the length, and how much the sides lean.
///   - direction: `float2`. Where the needle points in the picture.
/// - Returns: `float`. From 0 to 1.
inline float needleCoverage(float2 place, float4 numbers, float2 direction) {
  float part = saturate((place.x - abs(place.y) * numbers.w) / numbers.z);
  float2 way = inPicture(place - float2(part * numbers.z, 0), direction);
  float halfWidth = mix(numbers.x, numbers.y, part);
  if (part <= 0 || part >= 1) { return circleCoverage(way, halfWidth); }
  float distance = length(way);
  return bandCoverage(distance, halfWidth, distance > 0 ? way / distance : direction);
}

/// `coverage(_:_:)` tells how much of a pixel a simple shape covers.
///
/// - Parameters:
///   - element: `constant Element &`. The shape. Outlines and images cover nothing here.
///   - pixel: `float2`. The middle of the pixel in the picture.
/// - Returns: `float`. From 0 to 1.
inline float coverage(constant Element &element, float2 pixel) {
  float2 place = placeIn(element, pixel);
  switch (element.kind) {
    case everything:
      return 1;
    case box:
      return boxCoverage(place, element.numbers, element.direction);
    case flatRing:
      return flatRingCoverage(place, element.numbers, element.direction);
    case roundRing:
      return roundRingCoverage(place, element.numbers, element.direction);
    case needle:
      return needleCoverage(place, element.numbers, element.direction);
    case outline:
    case image:
      return 0;
  }
}
