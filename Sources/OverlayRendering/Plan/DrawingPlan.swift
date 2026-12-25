// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel

/// `DrawingPlan` is a display list, prepared for the graphics processor.
///
/// ## Purpose
///
/// All decisions are made here, without a graphics processor, so they can be tested quickly: where
/// things are in pixels, what nobody would see, what can be drawn at once, and which groups need a
/// layer. A layer is a picture of its own. It is needed when a whole group is faded or cut off.
struct DrawingPlan {
  /// `Surroundings` is what the groups around an element do to it.
  ///
  /// ## Purpose
  ///
  /// Is handed on from each group to the elements inside, which change it for themselves.
  private struct Surroundings {
    /// `transform` turns places in the group into pixels.
    ///
    /// `DisplayTransform`. All groups around it are included.
    var transform: DisplayTransform

    /// `opacity` is how much is left after all fading that needs no layer.
    ///
    /// `Double`. From 0 to 1.
    var opacity = 1.0

    /// `region` is the part of the picture that can change.
    ///
    /// `PixelRegion`. Everything outside of it is cut off.
    var region: PixelRegion

    /// `level` is the number of layers that are open.
    ///
    /// `Int`. From 0 to ``mostLayers``.
    var level = 0
  }

  /// `mostLayers` is how many layers can be open at the same time.
  ///
  /// `Int`. The graphics processor has eight pictures at hand while it draws. One is the finished
  /// picture, and one is where the lowest elements are drawn.
  static let mostLayers = 6

  /// `elements` holds everything that is drawn.
  ///
  /// `[DrawnElement]`. From back to front.
  private(set) var elements: [DrawnElement] = []

  /// `outlines` names the outlines whose cells must be in memory.
  ///
  /// `[UsedOutline]`. One for each element that is an outline.
  private(set) var outlines: [UsedOutline] = []

  /// `images` names the images that must be in memory.
  ///
  /// `[UsedImage]`. One for each element that is an image.
  private(set) var images: [UsedImage] = []

  /// `steps` says what is done with the elements.
  ///
  /// `[DrawingStep]`. In the order they must be done.
  private(set) var steps: [DrawingStep] = []

  /// `depth` is the largest number of layers that are open at the same time.
  ///
  /// `Int`. From 0 to ``mostLayers``.
  private(set) var depth = 0

  /// `init(_:size:)` prepares a display list.
  ///
  /// - Parameters:
  ///   - list: `DisplayList`. What to draw.
  ///   - size: `PictureSize`. The size of the picture.
  init(_ list: DisplayList, size: PictureSize) {
    _ = add(
      list,
      in: Surroundings(
        transform: DisplayTransform(scale: size.scale), region: PixelRegion(size)))
  }

  /// `add(_:in:)` adds all elements of a list.
  ///
  /// - Parameters:
  ///   - list: `DisplayList`. The elements, from back to front.
  ///   - surroundings: `Surroundings`. What is done to all of them.
  /// - Returns: `PixelRegion`. The part of the picture that they change. Empty if nothing was
  ///   added.
  private mutating func add(
    _ list: DisplayList, in surroundings: Surroundings
  ) -> PixelRegion {
    var changed = PixelRegion.empty
    for element in list.elements {
      switch element {
      case .shape(let shape, let color):
        changed = changed.union(add(shape, color, in: surroundings))
      case .outline(let outline, let place, let color):
        changed = changed.union(add(outline, at: place, color, in: surroundings))
      case .text(let line, let place, let color):
        for letter in line.letters {
          let place = place + letter.position
          changed = changed.union(add(letter.outline, at: place, color, in: surroundings))
        }
        for picture in line.pictures {
          var surroundings = surroundings
          surroundings.opacity *= color.opacity
          let center = place + picture.center
          changed = changed.union(
            add(picture.image, center: center, size: picture.size, in: surroundings))
        }
      case .picture(let image, let center, let size):
        changed = changed.union(add(image, center: center, size: size, in: surroundings))
      case .group(let group):
        changed = changed.union(add(group, in: surroundings))
      }
    }
    return changed
  }

  /// `add(_:_:in:)` adds a shape, unless it is outside of the region.
  ///
  /// - Parameters:
  ///   - shape: `DisplayShape`. The shape.
  ///   - color: `DisplayColor`. Its color.
  ///   - surroundings: `Surroundings`. What is done to it.
  /// - Returns: `PixelRegion`. The part of the picture that it changes. Empty if it was left out.
  private mutating func add(
    _ shape: DisplayShape, _ color: DisplayColor, in surroundings: Surroundings
  ) -> PixelRegion {
    let element = placer(for: color, in: surroundings).element(for: shape)
    let region = element.region.intersection(surroundings.region)
    if !region.isEmpty { append(element, drawnBy: .shapes) }
    return region
  }

  /// `add(_:at:_:in:)` adds an outline, unless it is outside of the region.
  ///
  /// - Parameters:
  ///   - outline: `Outline`. The shape. It must not be empty.
  ///   - place: `SIMD2<Double>`. Where its zero point goes.
  ///   - color: `DisplayColor`. Its color.
  ///   - surroundings: `Surroundings`. What is done to it.
  /// - Returns: `PixelRegion`. The part of the picture that it changes. Empty if it was left out.
  private mutating func add(
    _ outline: Outline, at place: SIMD2<Double>, _ color: DisplayColor,
    in surroundings: Surroundings
  ) -> PixelRegion {
    let grid = OutlineGrid(around: outline, scale: surroundings.transform.scale)
    let element = placer(for: color, in: surroundings).element(for: outline, at: place, in: grid)
    let region = element.region.intersection(surroundings.region)
    if !region.isEmpty {
      outlines.append(UsedOutline(element: elements.count, outline: outline, grid: grid))
      append(element, drawnBy: .outlines)
    }
    return region
  }

  /// `add(_:center:size:in:)` adds an image, unless it is outside of the region.
  ///
  /// - Parameters:
  ///   - image: `CGImage`. The image.
  ///   - center: `SIMD2<Double>`. Where its middle goes.
  ///   - size: `SIMD2<Double>`. The width and height that it fills.
  ///   - surroundings: `Surroundings`. What is done to it.
  /// - Returns: `PixelRegion`. The part of the picture that it changes. Empty if it was left out.
  private mutating func add(
    _ image: CGImage, center: SIMD2<Double>, size: SIMD2<Double>, in surroundings: Surroundings
  ) -> PixelRegion {
    let levels = ImageLevels(of: image)
    let placer = placer(for: .white, in: surroundings)
    let element = placer.element(for: levels, center: center, size: size)
    let region = element.region.intersection(surroundings.region)
    if !region.isEmpty {
      images.append(UsedImage(element: elements.count, image: image, levels: levels))
      append(element, drawnBy: .images)
    }
    return region
  }

  /// `placer(for:in:)` finds out where shapes are, and how strong their color is.
  ///
  /// - Parameters:
  ///   - color: `DisplayColor`. The color of the shapes.
  ///   - surroundings: `Surroundings`. What is done to them.
  /// - Returns: `ShapePlacer`. For all shapes with this color.
  private func placer(for color: DisplayColor, in surroundings: Surroundings) -> ShapePlacer {
    let opacity = color.opacity * surroundings.opacity
    return ShapePlacer(
      transform: surroundings.transform, region: surroundings.region,
      color: SIMD4(color.light * opacity, opacity))
  }

  /// `append(_:drawnBy:)` adds an element, together with the one before it if possible.
  ///
  /// - Parameters:
  ///   - element: `DrawnElement`. The element.
  ///   - program: `DrawingProgram`. The program that draws it.
  private mutating func append(_ element: DrawnElement, drawnBy program: DrawingProgram) {
    let place = elements.count
    elements.append(element)
    if case .draw(program, let before) = steps.last {
      steps[steps.count - 1] = .draw(program, before.lowerBound..<place + 1)
    } else {
      steps.append(.draw(program, place..<place + 1))
    }
  }

  /// `add(_:in:)` adds a group.
  ///
  /// Fading a single element needs no layer, because its color can be changed instead. If more
  /// layers would be open than ``mostLayers``, the group is drawn without one. Elements in it that
  /// cover each other then shine through, and those that are only partly outside of the clip are
  /// not cut off.
  ///
  /// - Parameters:
  ///   - group: `DisplayGroup`. The group.
  ///   - surroundings: `Surroundings`. What is done to it.
  /// - Returns: `PixelRegion`. The part of the picture that it changes. Empty if nothing was added.
  private mutating func add(
    _ group: DisplayGroup, in surroundings: Surroundings
  ) -> PixelRegion {
    var inner = surroundings
    inner.transform = surroundings.transform.placing(group.transform)
    inner.opacity *= group.opacity
    var last = DrawnElement(fading: inner.opacity)
    if let clip = group.clip {
      last = ShapePlacer(
        transform: inner.transform, region: inner.region, color: SIMD4(repeating: inner.opacity)
      ).element(for: clip)
      inner.region = inner.region.intersection(last.region)
    }
    let isFaded = inner.opacity < 1 && group.content.elements.count > 1
    guard group.clip != nil || isFaded, surroundings.level < Self.mostLayers else {
      return add(group.content, in: inner)
    }
    inner.opacity = 1
    inner.level += 1
    let start = steps.count
    steps.append(.open(inner.region))
    let region = add(group.content, in: inner)
    guard !region.isEmpty else {
      steps.removeLast()
      return region
    }
    steps[start] = .open(region)
    steps.append(.close(elements.count))
    elements.append(last)
    depth = max(depth, inner.level)
    return region
  }
}
