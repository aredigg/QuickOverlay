// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Average.h"

/// `LightCurve` tells how much light a number in a video stands for.
///
/// ## Purpose
///
/// The same as `LightCurve` in Swift, which explains the curve. A test compares both.
struct LightCurve {
  /// `power` is the exponent.
  ///
  /// `float`. Larger than 0.
  float power;

  /// `factor` is what the number is multiplied with first.
  ///
  /// `float`. 1 for most curves.
  float factor;

  /// `addend` is what is added then.
  ///
  /// `float`. 0 for most curves.
  float addend;

  /// `slope` is how fast the light grows up to the limit.
  ///
  /// `float`. 0 if there is no light at all.
  float slope;

  /// `limit` is the largest number for which the light grows evenly.
  ///
  /// `float`. 0 if this is only true for numbers that are darker than black.
  float limit;
};

/// `Footage` tells where a video is, and what its numbers mean.
///
/// ## Purpose
///
/// The same as `Footage` in Swift. A test compares both.
struct Footage {
  /// `mixture` turns what is stored into red, green and blue.
  ///
  /// `float4x3`. The columns belong to the brightness, to the tints for blue and red, and to what
  /// is added.
  float4x3 mixture;

  /// `colors` turns light in the colors of the video into light in the colors of sRGB.
  ///
  /// `float3x3`. Changes nothing for HD video.
  float3x3 colors;

  /// `curve` tells how much light a number stands for.
  ///
  /// `LightCurve`. The same for red, green and blue.
  LightCurve curve;

  /// `start` is where the upper left corner of the picture is in the video.
  ///
  /// `float2`. In points of the video, from the upper left corner as it is stored.
  float2 start;

  /// `right` is how far a pixel to the right moves in the video.
  ///
  /// `float2`. In points of the video.
  float2 right;

  /// `down` is how far a pixel down moves in the video.
  ///
  /// `float2`. In points of the video.
  float2 down;

  /// `low` is where the part of the video starts that may be seen.
  ///
  /// `float2`. In points of the video. The smallest place from the left and from above.
  float2 low;

  /// `high` is where that part ends.
  ///
  /// `float2`. In points of the video. The largest place from the left and from above.
  float2 high;

  /// `share` tells how many tints there are for each point.
  ///
  /// `float2`. Next to each other and below each other.
  float2 share;

  /// `shift` tells how far the tints are from where they would be in the middle of their points.
  ///
  /// `float2`. In tints. It is added to a place in the video.
  float2 shift;
};

/// `light(_:_:)` turns the numbers of a video into amounts of light.
///
/// - Parameters:
///   - numbers: `float3`. Red, green and blue. 0 is black and 1 is white, but both can be exceeded.
///   - curve: `constant LightCurve &`. How the numbers are meant.
/// - Returns: `float3`. The light. Below 0 if a number is darker than black, so that nothing is lost
///   before all colors are mixed.
inline float3 light(float3 numbers, constant LightCurve &curve) {
  float3 above = pow(curve.factor * numbers + curve.addend, curve.power);
  return select(above, curve.slope * numbers, numbers <= curve.limit);
}

/// `inside(_:_:_:_:)` moves what a pixel sees away from edges that nobody shall see.
///
/// This only changes pixels at the edge of a video that is shown larger. Between two points, both
/// of them are seen, and one could be behind the edge.
///
/// - Parameters:
///   - middle: `float2`. Where the middle of the pixel is. In points.
///   - scale: `float2`. How many points the pixel sees next to each other and below each other.
///   - low: `float2`. The smallest place that may be seen.
///   - high: `float2`. The largest place that may be seen.
/// - Returns: `float2`. The nearest middle for which nothing behind an edge is seen.
inline float2 inside(float2 middle, float2 scale, float2 low, float2 high) {
  float2 reach = 0.5f * max(scale, 1);
  return min(max(middle, low + reach), high - reach);
}

/// `videoFragment(_:_:_:_:)` calculates the light that a pixel gets from the video.
///
/// - Parameters:
///   - position: `float4`. The middle of the pixel in the picture.
///   - footage: `constant Footage &`. Where the video is, and what its numbers mean.
///   - brightness: `texture2d<float>`. How bright each point of the video is.
///   - tints: `texture2d<float>`. How much blue and red differ from gray, for four points together.
/// - Returns: `half4`. The light. A video is never transparent.
[[fragment]] half4 videoFragment(
  float4 position [[position]], constant Footage &footage [[buffer(2)]],
  texture2d<float> brightness [[texture(0)]], texture2d<float> tints [[texture(1)]]
) {
  float2 middle = footage.start + position.x * footage.right + position.y * footage.down;
  float2 scale = abs(footage.right) + abs(footage.down);
  float2 points = float2(brightness.get_width(), brightness.get_height());
  float2 pairs = float2(tints.get_width(), tints.get_height());
  float2 share = footage.share;
  float2 place = inside(middle, scale, footage.low, footage.high);
  float2 pair = inside(
    middle * share + footage.shift, scale * share, footage.low * share, footage.high * share);
  float bright = average(brightness, 0, points, place, scale).r;
  float2 tint = average(tints, 0, pairs, pair, scale * share).rg;
  float3 numbers = footage.mixture * float4(bright, tint, 1);
  return half4(half3(footage.colors * light(numbers, footage.curve)), 1);
}
