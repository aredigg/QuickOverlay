// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import TestSupport
import Testing
import simd

@testable import OverlayRendering

/// `DrawingPlanTests` guards the work that is left out because nobody would see it.
@Suite(.usesFonts) struct DrawingPlanTests {
  /// `circle(at:_:)` describes a small circle.
  ///
  /// - Parameters:
  ///   - x: `Double`. The place to the right.
  ///   - y: `Double`. The place down.
  /// - Returns: `DisplayElement`. A white circle.
  private func circle(at x: Double, _ y: Double) -> DisplayElement {
    .shape(.circle(center: [x, y], radius: 10), .white)
  }

  /// `shapesAreDrawnTogether()` fails if every mark of a scale needs a command of its own.
  ///
  /// - Throws: `any Error`. If the size is refused.
  @Test func shapesAreDrawnTogether() throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let marks = (0..<50).map { circle(at: Double($0) * 20, 50) }
    let moved = DisplayGroup(DisplayList(marks), transform: DisplayTransform(offset: [5, 90]))
    let plan = DrawingPlan(DisplayList(marks + [.group(moved)] + marks), size: size)
    #expect(plan.steps == [.draw(.shapes, 0..<150)])
    #expect(plan.depth == 0)
  }

  /// `orderIsKept()` fails if an emoji hides something that is in front of it, or if every letter
  /// or emoji of a text needs a command of its own.
  ///
  /// - Throws: `any Error`. If the size is refused.
  @Test func orderIsKept() throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let text = Typesetter().line("A🚴B🏔", style: TextStyle(size: 50))
    let list = DisplayList([circle(at: 50, 50), .text(text, at: [50, 50], .white)])
    let plan = DrawingPlan(DisplayList(list.elements + [circle(at: 60, 50)]), size: size)
    #expect(
      plan.steps == [
        .draw(.shapes, 0..<1), .draw(.outlines, 1..<3), .draw(.images, 3..<5),
        .draw(.shapes, 5..<6),
      ])
    #expect(plan.images.map(\.element) == [3, 4])
    #expect(plan.images.map(\.image) == text.pictures.map(\.image))
  }

  /// `hiddenElementsAreLeftOut()` fails if the graphics processor works on something outside of
  /// the picture or of a clip.
  ///
  /// - Throws: `any Error`. If the size is refused.
  @Test func hiddenElementsAreLeftOut() throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let list = DisplayList([circle(at: -10, 50), circle(at: 1930, 50), circle(at: 50, 1090)])
    #expect(DrawingPlan(list, size: size).steps.isEmpty)
    let faded = DisplayGroup(list, opacity: 0.5)
    #expect(DrawingPlan(DisplayList([.group(faded)]), size: size).steps.isEmpty)
    let row = DisplayList((0..<50).map { circle(at: Double($0) * 30, 50) })
    let clip = DisplayShape.rectangle(center: [300, 50], size: [100, 100], cornerRadius: 0)
    let plan = DrawingPlan(DisplayList([.group(DisplayGroup(row, clip: clip))]), size: size)
    #expect(plan.elements.count == 3 + 1)
    let away = DisplayShape.rectangle(center: [-300, 50], size: [100, 100], cornerRadius: 0)
    let nothing = DrawingPlan(DisplayList([.group(DisplayGroup(row, clip: away))]), size: size)
    #expect(nothing.steps.isEmpty)
    let square = Outline(corners: [[[-10, -10], [10, -10], [10, 10], [-10, 10]]])
    let squares = DisplayList([-20, 50, 1950].map { .outline(square, at: [$0, 50], .white) })
    let only = DrawingPlan(squares, size: size)
    #expect(only.elements.count == 1 && only.outlines.map(\.element) == [0])
    let emoji = Typesetter().line("🚴", style: TextStyle(size: 20))
    let texts = DisplayList([-30, 50, 1950].map { .text(emoji, at: [$0, 50], .white) })
    #expect(DrawingPlan(texts, size: size).images.map(\.element) == [0])
  }

  /// `layersAreSmall()` fails if a small group that is half transparent costs as much as the whole
  /// picture.
  ///
  /// - Throws: `any Error`. If the size is refused.
  @Test func layersAreSmall() throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let marks = DisplayList([circle(at: 100, 50), circle(at: 130, 60), circle(at: -500, 300)])
    let plan = DrawingPlan(DisplayList([.group(DisplayGroup(marks, opacity: 0.5))]), size: size)
    guard case .open(let region) = plan.steps.first else {
      Issue.record("The group has no layer.")
      return
    }
    #expect((region.left, region.top) == (90, 40))
    #expect((region.right, region.bottom) == (140, 70))
    #expect(plan.depth == 1)
  }

  /// `singleElementsNeedNoLayer()` fails if fading one shape costs more than changing its color.
  ///
  /// - Throws: `any Error`. If the size is refused.
  @Test func singleElementsNeedNoLayer() throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let group = DisplayGroup(DisplayList([circle(at: 100, 50)]), opacity: 0.5)
    let plan = DrawingPlan(DisplayList([.group(group)]), size: size)
    #expect(plan.steps == [.draw(.shapes, 0..<1)])
    #expect(plan.elements.first?.color == [0.5, 0.5, 0.5, 0.5])
  }

  /// `extremeNumbersAreHarmless(offset:scale:small:huge:)` fails if numbers that no picture can
  /// hold stop the app, reach the graphics processor, or cover the picture with something far away.
  ///
  /// - Parameters:
  ///   - offset: `Double`. How far away each of two groups is.
  ///   - scale: `Double`. How large each of them is.
  ///   - small: `Bool`. If a small circle next to the zero point can be seen.
  ///   - huge: `Bool`. If a huge rectangle around the zero point can be seen.
  /// - Throws: `any Error`. If the size is refused.
  @Test(
    arguments: [
      (1e300, 1, false, false), (-1e300, 1, false, false), (0, 1e300, false, false),
      (1e300, 1e300, false, false), (1e200, 1e200, false, false), (0, 1e-320, false, false),
      (0, 1, true, true), (1e20, 1, false, true), (1, 1e20, false, true), (0, 1e150, false, true),
    ] as [(Double, Double, Bool, Bool)])
  func extremeNumbersAreHarmless(
    offset: Double, scale: Double, small: Bool, huge: Bool
  ) throws {
    let size = try #require(PictureSize(width: 1920, height: 1080))
    let inside = DisplayTransform(offset: [offset, -offset], scale: scale)
    let outside = DisplayTransform(offset: [offset, offset], turn: 0.5, scale: scale)
    let all = DisplayShape.rectangle(center: .zero, size: [1e300, 1e300], cornerRadius: 1e300)
    for (content, isSeen) in [(circle(at: 50, 50), small), (.shape(all, .white), huge)] {
      let group = DisplayGroup(DisplayList([content]), transform: inside, clip: all)
      let list = DisplayList([
        .group(DisplayGroup(DisplayList([.group(group)]), transform: outside))
      ])
      let plan = DrawingPlan(list, size: size)
      #expect(plan.steps.isEmpty != isSeen)
      for element in plan.elements {
        let numbers = element.area.sum() + element.origin.sum() + element.numbers.sum()
        #expect(numbers.isFinite && abs(simd_length(element.direction) - 1) < 1e-6)
      }
    }
  }

  /// `regionsHoldAnyNumber()` fails if a place that is missing, or too far away for a whole number,
  /// stops the app.
  @Test func regionsHoldAnyNumber() {
    #expect(PixelRegion(from: [.nan, 0], to: [.nan, 10]).isEmpty)
    #expect(PixelRegion(from: [1e300, 0], to: [.infinity, 10]).isEmpty)
    #expect(!PixelRegion(from: [-.infinity, 0], to: [1e300, 10]).isEmpty)
  }
}
