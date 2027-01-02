// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include <metal_stdlib>
using namespace metal;

/// `checksFragment(_:)` paints gray squares.
///
/// They are neither bright nor dark, so that white letters and dark panels can both be seen. Their
/// size does not depend on that of the picture.
///
/// - Parameter position: `float4`. Where the pixel is.
/// - Returns: `half4`. The color in light. Never transparent.
[[fragment]] half4 checksFragment(float4 position [[position]]) {
  uint2 square = uint2(position.xy) / 16;
  bool isBright = (square.x + square.y) % 2 == 0;
  return half4(half3(isBright ? 0.35h : 0.22h), 1);
}
