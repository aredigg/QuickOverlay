// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Element.h"

/// `Piece` is the part of a curve that a cell sees.
///
/// ## Purpose
///
/// The same as `OutlineCells.Piece` in Swift. Places are fractions of the cell with its margin.
struct Piece {
  /// `start` is where the piece begins.
  ///
  /// `ushort2`. From 0 at the upper left to 65,535 at the lower right.
  ushort2 start;

  /// `control` is the point that the piece bends towards.
  ///
  /// `ushort2`. From 0 at the upper left to 65,535 at the lower right.
  ushort2 control;

  /// `end` is where the piece ends.
  ///
  /// `ushort2`. From 0 at the upper left to 65,535 at the lower right.
  ushort2 end;
};

/// `Curve` is a piece in a form that can be calculated with.
///
/// ## Purpose
///
/// It never turns back, neither sideways nor up and down, so it meets a line only once.
struct Curve {
  /// `start` is where the curve begins.
  ///
  /// `float2`. From 0 at the upper left of the cell to 1 at the lower right.
  float2 start;

  /// `end` is where the curve ends.
  ///
  /// `float2`. From 0 at the upper left of the cell to 1 at the lower right.
  float2 end;

  /// `before` is the way to the point that the curve bends towards.
  ///
  /// `float2`. To the right and down.
  float2 before;

  /// `after` is the way from that point to the end.
  ///
  /// `float2`. To the right and down.
  float2 after;
};

/// `placeOn(_:_:)` finds a place on a curve.
///
/// - Parameters:
///   - curve: `Curve`. The curve.
///   - time: `float`. From 0 at the start to 1 at the end.
/// - Returns: `float2`. The place.
inline float2 placeOn(Curve curve, float time) {
  return curve.start + time * (2 * curve.before + time * (curve.after - curve.before));
}

/// `timesOf(_:_:)` tells when a curve meets the four sides of a box.
///
/// Whether a side is reached at all is decided by comparing places. The division alone would not
/// do, because it can be by zero there, and the result of that is not defined.
///
/// - Parameters:
///   - curve: `Curve`. The curve.
///   - sides: `float4`. Left, top, right and bottom.
/// - Returns: `float4`. From 0 at the start to 1 at the end, in the same order. One of both if the
///   curve does not reach a side.
inline float4 timesOf(Curve curve, float4 sides) {
  float4 before = curve.before.xyxy;
  float4 change = (curve.after - curve.before).xyxy;
  float4 sign = select(float4(-1), float4(1), (curve.end >= curve.start).xyxy);
  float4 away = sides - curve.start.xyxy;
  float4 speed = before + sign * sqrt(max(before * before + change * away, 0.0f));
  float4 time = select(away / speed, float4(1), (sides - curve.end.xyxy) * sign >= 0);
  return saturate(select(time, float4(0), away * sign <= 0));
}

/// `surface(_:_:_:)` measures what is between a curve and the right side of a box.
///
/// Only counts what is inside of the box. The curve can be to the left of the box at first and
/// then enter it, or the other way round. The first part counts with the full width. For the
/// other one, three places are enough, because Simpson's rule is exact for this kind of curve.
///
/// - Parameters:
///   - curve: `Curve`. The curve.
///   - low: `float2`. The upper left corner of the box.
///   - high: `float2`. The lower right corner of the box.
/// - Returns: `float`. Negative if the curve goes up.
inline float surface(Curve curve, float2 low, float2 high) {
  float2 least = min(curve.start, curve.end);
  float2 most = max(curve.start, curve.end);
  if (most.y <= low.y || least.y >= high.y || least.x >= high.x) { return 0; }
  float4 times = timesOf(curve, float4(low, high));
  bool2 isForward = curve.end >= curve.start;
  float2 entry = select(times.zw, times.xy, isForward);
  float2 exit = select(times.xy, times.zw, isForward);
  float2 left = isForward.x ? float2(entry.y, min(entry.x, exit.y)) : float2(max(entry.y, exit.x), exit.y);
  float2 inside = float2(max(entry.x, entry.y), min(exit.x, exit.y));
  float sum = 0;
  if (left.y > left.x) {
    sum = (high.x - low.x) * (placeOn(curve, left.y).y - placeOn(curve, left.x).y);
  }
  if (inside.y > inside.x) {
    float3 moments = float3(inside.x, 0.5f * (inside.x + inside.y), inside.y);
    float3 change = moments * (curve.after.x - curve.before.x);
    float3 width = high.x - curve.start.x - moments * (2 * curve.before.x + change);
    float3 speed = 2 * (curve.before.y + moments * (curve.after.y - curve.before.y));
    sum += (inside.y - inside.x) / 6 * dot(width * speed, float3(1, 4, 1));
  }
  return sum;
}

/// `outlineCoverage(_:_:)` tells how much of a pixel an outline covers.
///
/// Most pixels are in a cell that is completely inside or outside, and nothing has to be calculated
/// for them.
///
/// - Parameters:
///   - element: `constant Element &`. The outline.
///   - place: `float2`. The middle of the pixel, from the zero point of the outline.
/// - Returns: `float`. From 0 to 1.
inline float outlineCoverage(constant Element &element, float2 place) {
  float2 grid = element.numbers.xy;
  float margin = element.numbers.z;
  float2 size = (element.area.zw - element.area.xy) / grid;
  float2 away = place - element.area.xy;
  float2 cell = clamp(floor(away / size), 0, grid - 1);
  const device Cell *found = element.cells + uint(cell.y * grid.x + cell.x);
  if (found[0].first == found[1].first) { return found[0].winding != 0; }
  float2 pixel = 1 / (size + 2 * margin);
  float2 middle = (away - cell * size + margin) * pixel;
  float2 low = saturate(middle - 0.5f * pixel);
  float2 high = saturate(middle + 0.5f * pixel);
  const device Cell *end = element.cells + uint(grid.x * grid.y) + 1;
  const device Piece *pieces = reinterpret_cast<const device Piece *>(end);
  float sum = found[0].winding * (high.x - low.x) * (high.y - low.y);
  for (uint number = found[0].first; number < found[1].first; number++) {
    float2 start = float2(pieces[number].start) / 65535;
    float2 control = float2(pieces[number].control) / 65535;
    float2 finish = float2(pieces[number].end) / 65535;
    sum += surface({start, finish, control - start, finish - control}, low, high);
  }
  return saturate(abs(sum) / max(pixel.x * pixel.y, 1e-30f));
}

/// `outlineFragment(_:_:)` calculates what an outline adds to one pixel.
///
/// - Parameters:
///   - point: `ShapePoint`. The pixel and the number of the element.
///   - elements: `constant Element *`. All elements.
/// - Returns: `half4`. Light and opacity. The light is already multiplied.
[[fragment]] half4 outlineFragment(
  ShapePoint point [[stage_in]], constant Element *elements [[buffer(1)]]
) {
  constant Element &element = elements[point.number];
  float2 place = placeIn(element, point.position.xy);
  return half4(element.color * outlineCoverage(element, place));
}
