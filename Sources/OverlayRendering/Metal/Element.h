// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include <metal_stdlib>
using namespace metal;

/// `Canvas` tells how large the picture is.
///
/// ## Purpose
///
/// The same as `FrameSlot.Canvas` in Swift. A test compares both.
struct Canvas {
  /// `size` is the width and the height.
  ///
  /// `float2`. In pixels.
  float2 size;
};

/// `ElementKind` tells how the covered part of a pixel is calculated.
///
/// ## Purpose
///
/// `DrawnElement.Kind` in Swift has the same numbers.
enum ElementKind : uint {
  /// `everything` covers every pixel.
  everything = 0,

  /// `box` is a rectangle whose corners can be round.
  box = 1,

  /// `flatRing` is a ring, or a part of one that is cut straight at both ends.
  flatRing = 2,

  /// `roundRing` is a part of a ring with round ends.
  roundRing = 3,

  /// `needle` is a line that begins and ends round, with two different widths.
  needle = 4,
};

/// `Element` is one thing to draw.
///
/// ## Purpose
///
/// The same as `DrawnElement` in Swift, which explains the numbers. A test compares both.
struct Element {
  /// `origin` is where the zero point of the element is.
  ///
  /// `float2`. In pixels.
  float2 origin;

  /// `direction` is where the element's own direction to the right points.
  ///
  /// `float2`. Its length is 1.
  float2 direction;

  /// `area` is the smallest rectangle around the element.
  ///
  /// `float4`. Left, top, right and bottom in pixels, from the zero point.
  float4 area;

  /// `color` is the light and the opacity.
  ///
  /// `float4`. The light is already multiplied by the opacity.
  float4 color;

  /// `numbers` describes the shape.
  ///
  /// `float4`. Lengths are in pixels.
  float4 numbers;

  /// `kind` says what the numbers mean.
  ///
  /// `ElementKind`. Stored as a whole number of 32 bits.
  ElementKind kind;
};
