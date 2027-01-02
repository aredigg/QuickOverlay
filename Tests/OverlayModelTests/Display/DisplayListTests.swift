// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import OverlayModel
import TestSupport
import Testing

/// `DisplayListTests` guards what may reach the graphics processor.
@Suite(.usesFonts) struct DisplayListTests {
  /// `picture()` creates a small picture.
  ///
  /// - Returns: `CGImage`. Two by two pixels.
  /// - Throws: `any Error`. If Core Graphics cannot create it.
  private static func picture() throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = unsafe CGContext(
      data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    return try #require(context?.makeImage())
  }

  /// `visibleElementsKeepTheirOrder()` fails if something disappears, or if a needle ends up
  /// behind its dial.
  ///
  /// - Throws: `any Error`. If the picture cannot be created.
  @Test func visibleElementsKeepTheirOrder() throws {
    let line = Typesetter().line("47", style: TextStyle(size: 40))
    let elements: [DisplayElement] = [
      .shape(.rectangle(center: .zero, size: [10, 4], cornerRadius: 0), .black),
      .shape(.circle(center: [-5, 0], radius: 3), .white),
      .shape(
        .ring(center: .zero, radius: 5, thickness: 1, start: 0, sweep: -2, ends: .flat), .white),
      .shape(
        .ring(center: .zero, radius: 5, thickness: 1, start: 0, sweep: 0, ends: .round), .white),
      .shape(.line(from: [1, 1], to: [1, 1], thickness: 2, ends: .round), .white),
      .shape(.needle(from: .zero, to: [0, -9], width: 2, tip: 0), .white),
      .outline(try #require(line.letters.first?.outline), at: .zero, .white),
      .text(line, at: [3, 4], .white),
      .text(Typesetter().line("🚴", style: TextStyle(size: 40)), at: .zero, .white),
      .picture(try Self.picture(), center: .zero, size: [2, 2]),
      .group(
        DisplayGroup(
          DisplayList([.shape(.circle(center: .zero, radius: 1), .white)]),
          transform: DisplayTransform(turn: 1), clip: .circle(center: .zero, radius: 2),
          opacity: 0.5)),
    ]
    #expect(DisplayList(elements).elements == elements)
    var list = DisplayList()
    for element in elements { list.add(element) }
    #expect(list.elements == elements)
  }

  /// `invisibleShapesAreLeftOut(shape:)` fails if a bar at zero is still seen as a thin line, or
  /// if a missing value reaches the graphics processor and paints over the whole picture.
  ///
  /// - Parameter shape: `DisplayShape`. A shape without size, or with a number that is missing.
  @Test(
    arguments: [
      .rectangle(center: .zero, size: [0, 4], cornerRadius: 1),
      .rectangle(center: .zero, size: [4, -1], cornerRadius: 1),
      .rectangle(center: [.nan, 0], size: [4, 4], cornerRadius: 1),
      .rectangle(center: .zero, size: [4, .infinity], cornerRadius: 1),
      .rectangle(center: .zero, size: [4, 4], cornerRadius: .nan),
      .circle(center: .zero, radius: 0), .circle(center: [0, .infinity], radius: 1),
      .circle(center: .zero, radius: .nan),
      .ring(center: .zero, radius: 5, thickness: 1, start: 1, sweep: 0, ends: .flat),
      .ring(center: .zero, radius: 5, thickness: 0, start: 1, sweep: 1, ends: .round),
      .ring(center: .zero, radius: 0, thickness: 1, start: 1, sweep: 1, ends: .round),
      .ring(center: .zero, radius: 5, thickness: 1, start: .nan, sweep: 1, ends: .round),
      .ring(center: .zero, radius: 5, thickness: 1, start: 1, sweep: .infinity, ends: .round),
      .ring(center: [.nan, 0], radius: 5, thickness: 1, start: 1, sweep: 1, ends: .round),
      .line(from: .zero, to: .zero, thickness: 1, ends: .flat),
      .line(from: .zero, to: [1, 0], thickness: 0, ends: .round),
      .line(from: .zero, to: [.nan, 0], thickness: 1, ends: .round),
      .needle(from: .zero, to: .zero, width: 2, tip: 1),
      .needle(from: .zero, to: [0, 5], width: 0, tip: 0),
      .needle(from: .zero, to: [0, 5], width: 2, tip: -1),
      .needle(from: .zero, to: [0, .infinity], width: 2, tip: 1),
    ] as [DisplayShape])
  func invisibleShapesAreLeftOut(shape: DisplayShape) {
    #expect(DisplayList([.shape(shape, .white)]).elements.isEmpty)
    let inside = DisplayList([.shape(.circle(center: .zero, radius: 1), .white)])
    #expect(DisplayList([.group(DisplayGroup(inside, clip: shape))]).elements.isEmpty)
  }

  /// `everythingElseWithoutSizeIsLeftOut()` fails if something that nobody can see is still sent
  /// to the graphics processor, or if a missing value is.
  ///
  /// - Throws: `any Error`. If the picture cannot be created.
  @Test func everythingElseWithoutSizeIsLeftOut() throws {
    let circle = DisplayShape.circle(center: .zero, radius: 1)
    let full = DisplayList([.shape(circle, .white)])
    let typesetter = Typesetter()
    let line = typesetter.line("47", style: TextStyle(size: 40))
    let letter = try #require(line.letters.first?.outline)
    let invisible: [DisplayElement] = [
      .shape(circle, DisplayColor(red: 1, green: 1, blue: 1, opacity: 0)),
      .shape(circle, DisplayColor(red: .nan, green: 1, blue: 1)),
      .shape(circle, DisplayColor(red: 1, green: 1, blue: 1, opacity: .nan)),
      .outline(Outline(CGMutablePath()), at: .zero, .white),
      .outline(letter, at: [.nan, 0], .white),
      .outline(letter, at: .zero, DisplayColor(red: 1, green: 1, blue: 1, opacity: 0)),
      .text(typesetter.line("  ", style: TextStyle(size: 40)), at: .zero, .white),
      .text(line, at: [0, .infinity], .white),
      .text(line, at: .zero, DisplayColor(red: 1, green: 1, blue: 1, opacity: 0)),
      .picture(try Self.picture(), center: .zero, size: [2, 0]),
      .picture(try Self.picture(), center: .zero, size: [2, .nan]),
      .picture(try Self.picture(), center: [.nan, 0], size: [2, 2]),
      .group(DisplayGroup(DisplayList([]))),
      .group(DisplayGroup(full, transform: DisplayTransform(scale: 0))),
      .group(DisplayGroup(full, transform: DisplayTransform(turn: .nan))),
      .group(DisplayGroup(full, transform: DisplayTransform(turn: 1, scale: .infinity))),
      .group(DisplayGroup(full, transform: DisplayTransform(offset: [.infinity, 0]))),
      .group(DisplayGroup(full, opacity: 0)),
      .group(DisplayGroup(full, opacity: .nan)),
    ]
    #expect(DisplayList(invisible).elements.isEmpty)
    var list = full
    for element in invisible { list.add(element) }
    #expect(list == full)
  }

  /// `opacityStaysWithinItsLimits()` fails if a fade that runs a little too far makes an item
  /// brighter than its own colors.
  @Test func opacityStaysWithinItsLimits() {
    #expect(DisplayGroup(DisplayList([]), opacity: 1.0001).opacity == 1)
    #expect(DisplayColor(red: 1, green: 1, blue: 1, opacity: 7).opacity == 1)
  }
}
