// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include <metal_stdlib>
using namespace metal;

/// `mixing` reads an image between its points.
///
/// `sampler`. Mixes the four points around a place. The closer a point is, the more it counts.
constexpr sampler mixing(filter::linear, mip_filter::nearest);

/// `leastPart` is how much a pixel sees of an image at least.
///
/// `float`. In points of the image. Pixels at its edge can touch even less.
constant float leastPart = 1.0f / 256;

/// `average(_:_:_:_:_:)` calculates what a pixel sees of an image.
///
/// If the image is shown smaller than it is, this is the average of exactly the area that is behind
/// the pixel. If it is shown larger, the area is as large as a point of the image, so that the
/// colors change evenly from one point to the next.
///
/// The graphics processor reads four points at once, and mixes them. An area that is as large as a
/// point never needs more than that. Larger ones need several of these steps, and the place between
/// the points is then chosen so that each of them counts as much as the pixel sees of it.
///
/// - Parameters:
///   - image: `texture2d<float>`. The image.
///   - number: `float`. The number of the level that is read.
///   - size: `float2`. How many points this level has next to each other and below each other.
///   - middle: `float2`. Where the middle of the pixel is in the image. In points, from its upper
///     left corner.
///   - scale: `float2`. How many points the pixel sees next to each other and below each other.
/// - Returns: `float4`. The average of all points, each counted by its part in the area.
inline float4 average(
  texture2d<float> image, float number, float2 size, float2 middle, float2 scale
) {
  if (all(scale <= 1)) { return image.sample(mixing, middle / size, level(number)); }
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
      sum += both.x * both.y * image.sample(mixing, between, level(number));
    }
  }
  float2 area = high - low;
  return sum / (area.x * area.y);
}
