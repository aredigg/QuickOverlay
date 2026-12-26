// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#include <metal_stdlib>
using namespace metal;

/// `Canvas` tells how large the picture is, and which numbers it holds.
///
/// ## Purpose
///
/// The same as `FrameSlot.Canvas` in Swift. A test compares both.
struct Canvas {
  /// `colors` turns light in the colors of sRGB into light in the colors of the picture.
  ///
  /// `float3x3`. Only used for pictures that are encoded.
  float3x3 colors;

  /// `size` is the width and the height.
  ///
  /// `float2`. In pixels.
  float2 size;

  /// `isStraight` tells if the opacity is left out of the colors.
  ///
  /// `uint`. 0 or 1. Only used for pictures that are encoded.
  uint isStraight;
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

  /// `outline` is any other shape. It is drawn by a program of its own.
  outline = 5,

  /// `image` is a rectangle with its own colors. It is drawn by a program of its own.
  image = 6,
};

/// `Cell` is a small part of the rectangle around an outline.
///
/// ## Purpose
///
/// The same as `OutlineCells.Cell` in Swift. A test compares both.
struct Cell {
  /// `first` is the place of its first piece.
  ///
  /// `uint`. Its pieces end where those of the next cell begin.
  uint first;

  /// `winding` tells if the upper left corner is inside of the shape.
  ///
  /// `int`. 0 means outside.
  int winding;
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

  /// `cells` is where the cells of an outline are in memory.
  ///
  /// `const device Cell *`. Their pieces follow after them. Not used for other elements.
  const device Cell *cells;

  /// `image` is where an image is in memory.
  ///
  /// `texture2d<float>`. Holds light and opacity. Not used for other elements.
  texture2d<float> image;
};

/// `ShapePoint` is a corner of the rectangle around a shape.
///
/// ## Purpose
///
/// Carries the number of the element from the corners to the pixels between them.
struct ShapePoint {
  /// `position` is where the corner is.
  ///
  /// `float4`. For the pixels between the corners, it is the middle of the pixel in the picture.
  float4 position [[position]];

  /// `number` is the place of the element in the list.
  ///
  /// `uint`. The same for all four corners.
  uint number [[flat]];
};

/// `inPicture(_:_:)` turns a way along the directions of an element into one in the picture.
///
/// - Parameters:
///   - way: `float2`. To the element's own right and down.
///   - direction: `float2`. Where its own direction to the right points in the picture.
/// - Returns: `float2`. To the right and down in the picture.
inline float2 inPicture(float2 way, float2 direction) {
  return way.x * direction + way.y * float2(-direction.y, direction.x);
}

/// `placeIn(_:_:)` finds a pixel in an element that can be turned.
///
/// - Parameters:
///   - element: `constant Element &`. The element.
///   - pixel: `float2`. The middle of the pixel in the picture.
/// - Returns: `float2`. The same place from the zero point of the element, along its own
///   directions.
inline float2 placeIn(constant Element &element, float2 pixel) {
  float2 away = pixel - element.origin;
  float2 down = float2(-element.direction.y, element.direction.x);
  return float2(dot(away, element.direction), dot(away, down));
}
