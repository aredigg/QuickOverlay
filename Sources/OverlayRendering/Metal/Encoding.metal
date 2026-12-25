// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include "Element.h"

/// `numbers(_:)` turns amounts of light into the numbers of design programs.
///
/// - Parameter light: `float3`. Red, green and blue, from 0 to 1.
/// - Returns: `float3`. From 0 to 1. Follows the curve of the sRGB standard, which is also used for
///   Display P3.
inline float3 numbers(float3 light) {
  return select(1.055f * pow(light, 1 / 2.4f) - 0.055f, 12.92f * light, light <= 0.0031308f);
}

/// `encodingFragment(_:_:)` turns one finished pixel into the numbers of a file.
///
/// - Parameters:
///   - pixel: `half4`. Light and opacity. The light is already multiplied.
///   - canvas: `constant Canvas &`. Which numbers are wanted.
/// - Returns: `float4`. Red, green, blue and opacity.
[[fragment]] float4 encodingFragment(
  half4 pixel [[color(1)]], constant Canvas &canvas [[buffer(0)]]
) {
  float opacity = pixel.a;
  if (opacity <= 0) { return 0; }
  float3 color = numbers(saturate(canvas.colors * (float3(pixel.rgb) / opacity)));
  return float4(canvas.isStraight ? color : color * opacity, opacity);
}
