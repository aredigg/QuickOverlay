// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreVideo
import Dispatch
import Foundation
import IOSurface
import Metal
import MovieContainer
import OverlayModel
import Synchronization
import TestSupport
import Testing

@testable import OverlayRendering

/// This extension lets a test decide in which order a renderer works.
extension FrameRenderer {
  /// `keepBusy(until:_:)` holds up everything that the renderer is asked for meanwhile.
  ///
  /// - Parameters:
  ///   - end: `DispatchSemaphore`. Signaled by the test. The renderer goes on after ten seconds
  ///     even if it is not.
  ///   - begin: `() -> Void`. Called as soon as the renderer is busy.
  fileprivate func keepBusy(until end: DispatchSemaphore, _ begin: () -> Void) {
    begin()
    _ = end.wait(timeout: .now() + 10)
  }
}

/// `FrameRendererTests` guards the way from a display list to pixels.
@Suite struct FrameRendererTests {
  /// `draw(_:width:height:)` draws a list and hands over the picture.
  ///
  /// - Parameters:
  ///   - elements: `[DisplayElement]`. What to draw, from back to front.
  ///   - width: `Int`. The width in pixels.
  ///   - height: `Int`. The height in pixels.
  /// - Returns: `DrawnPicture`. The finished picture.
  /// - Throws: `any Error`. If this Mac cannot draw.
  private func draw(
    _ elements: [DisplayElement], width: Int = 192, height: Int = 108
  ) async throws -> DrawnPicture {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: width, height: height))
    return try await renderer.picture(of: DisplayList(elements), size: size)
  }

  /// `box(_:_:_:_:color:)` describes a rectangle by its edges.
  ///
  /// - Parameters:
  ///   - left: `Double`. The left edge.
  ///   - top: `Double`. The upper edge.
  ///   - right: `Double`. The right edge.
  ///   - bottom: `Double`. The lower edge.
  ///   - color: `DisplayColor`. The color.
  /// - Returns: `DisplayElement`. A rectangle with sharp corners.
  private func box(
    _ left: Double, _ top: Double, _ right: Double, _ bottom: Double,
    color: DisplayColor = .white
  ) -> DisplayElement {
    .shape(
      .rectangle(
        center: [(left + right) / 2, (top + bottom) / 2], size: [right - left, bottom - top],
        cornerRadius: 0),
      color)
  }

  /// `expect(_:at:_:in:sourceLocation:)` compares one pixel.
  ///
  /// - Parameters:
  ///   - expected: `SIMD4<Float>`. Red, green, blue and opacity.
  ///   - x: `Int`. The column.
  ///   - y: `Int`. The row.
  ///   - picture: `DrawnPicture`. The picture to look at.
  ///   - sourceLocation: `SourceLocation`. Where a fault is shown.
  private func expect(
    _ expected: SIMD4<Float>, at x: Int, _ y: Int, in picture: DrawnPicture,
    sourceLocation: SourceLocation = #_sourceLocation
  ) {
    let found = SIMD4<Float>(picture.pixel(x: x, y: y))
    let difference = found - expected
    #expect(
      max(difference.max(), -difference.min()) < 0.002, "\(x), \(y): \(found)",
      sourceLocation: sourceLocation)
  }

  /// `shapesLandOnTheRightPixels()` fails if a picture is mirrored, moved by half a pixel or
  /// stretched, or if edges between two pixels are not shared by both.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func shapesLandOnTheRightPixels() async throws {
    let picture = try await draw([box(200, 100, 500, 305)])
    for y in 0..<108 {
      for x in 0..<192 {
        let inside = (20..<50).contains(x) && (10...30).contains(y)
        let expected: Float = inside ? (y == 30 ? 0.5 : 1) : 0
        expect(SIMD4(repeating: expected), at: x, y, in: picture)
      }
    }
  }

  /// `thinShapesAreFaint()` fails if a line that is thinner than a pixel gets too strong, or if it
  /// disappears.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func thinShapesAreFaint() async throws {
    let picture = try await draw([
      box(500, 100, 503, 900), box(903, 100, 906, 900), box(700, 500, 705, 505),
    ])
    for x in 45..<95 {
      let expected: Float = x == 50 || x == 90 ? 0.3 : x == 70 ? 0.25 : 0
      expect(SIMD4(repeating: expected), at: x, 50, in: picture)
    }
  }

  /// `turnedShapesCoverTheRightPixels(turn:)` fails if a shape in a turned group is somewhere else,
  /// turned the other way, stretched, or cut off.
  ///
  /// - Parameter turn: `Double`. The angle of the group in radians.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [0.3, 1.9, -2.5, 4.4]) func turnedShapesCoverTheRightPixels(
    turn: Double
  ) async throws {
    let transform = DisplayTransform(offset: [900, 500], turn: turn, scale: 1.2)
    let group = DisplayGroup(DisplayList([box(100, -60, 400, 90)]), transform: transform)
    let picture = try await draw([.group(group)])
    for y in 0..<108 {
      for x in 0..<192 {
        let (right, down) = (Double(x) * 10 + 5 - 900, Double(y) * 10 + 5 - 500)
        let ownX = (right * cos(turn) + down * sin(turn)) / 1.2
        let ownY = (down * cos(turn) - right * sin(turn)) / 1.2
        let inside = min(ownX - 100, 400 - ownX, ownY + 60, 90 - ownY) * 0.12
        if abs(inside) > 0.75 {
          expect(SIMD4(repeating: inside > 0 ? 1 : 0), at: x, y, in: picture)
        }
      }
    }
  }

  /// `hugeShapesAreDrawn()` fails if a shape that is much larger than the picture disappears, or if
  /// its edges get rough.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func hugeShapesAreDrawn() async throws {
    let shapes: [DisplayShape] = [
      .rectangle(center: [-1e299, 1e200], size: [1e300, 1e300], cornerRadius: -1e300),
      .rectangle(center: [500, 500], size: [1e300, 1e300], cornerRadius: 1e300),
      .circle(center: [500, 500], radius: 1e300),
    ]
    for shape in shapes {
      let picture = try await draw([.shape(shape, .white)])
      #expect(picture.pixels.allSatisfy { $0 == [1, 1, 1, 1] })
    }
    let turned = DisplayTransform(offset: [300, 200], turn: 0.4)
    let lines = [3000.0, 1e9].map { length in
      DisplayGroup(DisplayList([box(-1000, -20, length, 23)]), transform: turned)
    }
    let (short, long) = (
      try await draw([.group(lines[0])]), try await draw([.group(lines[1])])
    )
    let differences = zip(short.pixels, long.pixels).map { abs(Float($0.w) - Float($1.w)) }
    #expect(differences.allSatisfy { $0 < 0.002 })
  }

  /// `layoutIsTheSameInEverySize(width:height:)` fails if an overlay is larger or smaller in 4K
  /// than in 1080p, or if vertical video is measured by the wrong side.
  ///
  /// - Parameters:
  ///   - width: `Int`. The width of the picture in pixels.
  ///   - height: `Int`. The height of the picture in pixels.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [(1920, 1080), (3840, 2160), (1080, 1920), (608, 1080), (540, 540)])
  func layoutIsTheSameInEverySize(width: Int, height: Int) async throws {
    let picture = try await draw([box(270, 540, 540, 810)], width: width, height: height)
    let side = min(width, height)
    let inside = [(side / 4 + 1, side / 2 + 1), (side / 2 - 2, side * 3 / 4 - 2)]
    let outside = [(side / 4 - 2, side / 2 + 1), (side / 2 + 1, side / 2 + 1)]
    for (x, y) in inside { expect([1, 1, 1, 1], at: x, y, in: picture) }
    for (x, y) in outside { expect([0, 0, 0, 0], at: x, y, in: picture) }
  }

  /// `colorsAreMixedAsLight()` fails if a half-transparent color covers too much or too little, or
  /// if the front and the back are exchanged.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func colorsAreMixedAsLight() async throws {
    let red = DisplayColor(red: 1, green: 0, blue: 0, opacity: 0.25)
    let picture = try await draw([box(0, 0, 100, 100), box(50, 0, 200, 100, color: red)])
    expect([1, 1, 1, 1], at: 2, 5, in: picture)
    expect([1, 0.75, 0.75, 1], at: 7, 5, in: picture)
    expect([0.25, 0, 0, 0.25], at: 15, 5, in: picture)
  }

  /// `groupsAreFadedAsAWhole()` fails if a panel shines through its own text when an item is half
  /// transparent, also when another group is between them.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func groupsAreFadedAsAWhole() async throws {
    let content = DisplayList([box(0, 0, 200, 200, color: .black), box(50, 50, 100, 100)])
    let group = DisplayGroup(DisplayList([.group(DisplayGroup(content))]), opacity: 0.5)
    let blue = DisplayColor(red: 0, green: 0, blue: 1)
    let picture = try await draw([box(0, 0, 80, 200, color: blue), .group(group)])
    expect([0, 0, 0.5, 1], at: 2, 2, in: picture)
    expect([0.5, 0.5, 1, 1], at: 6, 7, in: picture)
    expect([0.5, 0.5, 0.5, 0.5], at: 9, 7, in: picture)
    expect([0, 0, 0, 0.5], at: 15, 15, in: picture)
    expect([0, 0, 0, 0], at: 21, 5, in: picture)
  }

  /// `cornersCanBeRound()` fails if a corner stays sharp, or if a radius that is too large or below
  /// zero gives another shape than the closest possible one.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func cornersCanBeRound() async throws {
    var pictures: [Double: DrawnPicture] = [:]
    for radius in [-50.0, 0, 20, 50, 1000] {
      let shape = DisplayShape.rectangle(
        center: [90, 90], size: [100, 100], cornerRadius: radius)
      pictures[radius] = try await draw([.shape(shape, .white)])
    }
    #expect(pictures[1000] == pictures[50] && pictures[-50] == pictures[0])
    let corners = [0, 20, 50].compactMap { pictures[$0]?.pixel(x: 4, y: 4).w }
    #expect(corners[0] == 1 && (0.3..<0.8).contains(corners[1]) && corners[2] == 0)
  }

  /// `layersShowTheSame()` fails if a layer is too small for what is in it, for any place, angle
  /// or size.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func layersShowTheSame() async throws {
    var random = SeededGenerator(seed: 1)
    var (plain, layered) = (DisplayList(), DisplayList())
    for number in 0..<60 {
      let places = (0..<3).map { _ in SIMD4<Double>.random(in: -90...90, using: &random) }
      let color = DisplayColor(red: Double(number % 4) / 3, green: 0.5, blue: 1)
      let content = DisplayList(
        places.map { box($0.x, $0.y, $0.x + abs($0.z), $0.y + abs($0.w), color: color) })
      let transform = DisplayTransform(
        offset: .random(in: 0...1500, using: &random), turn: .random(in: -4...4, using: &random),
        scale: .random(in: 0.05...3, using: &random))
      let everything = DisplayShape.rectangle(center: .zero, size: [1e6, 1e6], cornerRadius: 0)
      plain.add(.group(DisplayGroup(content, transform: transform)))
      layered.add(.group(DisplayGroup(content, transform: transform, clip: everything)))
    }
    let (one, other) = (try await draw(plain.elements), try await draw(layered.elements))
    let differences = zip(one.pixels, other.pixels).map { SIMD4<Float>($0) - SIMD4<Float>($1) }
    #expect(one.pixels.contains { $0.w > 0.99 })
    #expect(differences.allSatisfy { max($0.max(), -$0.min()) < 0.005 })
  }

  /// `clipsCutTheWholeGroup()` fails if something is seen outside of the clip, if the clip does
  /// not move with its group, or if the elements behind shine through along the cut.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func clipsCutTheWholeGroup() async throws {
    let content = DisplayList([box(-500, -500, 500, 500, color: .black), box(-400, -400, 400, 400)])
    let clip = DisplayShape.rectangle(center: .zero, size: [90, 80], cornerRadius: 0)
    let transform = DisplayTransform(offset: [300, 200], turn: .pi / 2)
    let group = DisplayGroup(content, transform: transform, clip: clip)
    let picture = try await draw([.group(group), box(600, 0, 700, 50)])
    expect([1, 1, 1, 1], at: 30, 20, in: picture)
    expect([1, 1, 1, 1], at: 26, 16, in: picture)
    expect([0.5, 0.5, 0.5, 0.5], at: 30, 15, in: picture)
    expect([0.5, 0.5, 0.5, 0.5], at: 30, 24, in: picture)
    expect([0, 0, 0, 0], at: 25, 20, in: picture)
    expect([0, 0, 0, 0], at: 34, 20, in: picture)
    expect([1, 1, 1, 1], at: 65, 2, in: picture)
  }

  /// `groupsWorkInsideGroups()` fails if a group inside another one ends up elsewhere, or if the
  /// layer of an earlier group is not empty when the next one begins.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func groupsWorkInsideGroups() async throws {
    let square = DisplayList([box(-20, -20, 20, 20), box(-10, -10, 10, 10, color: .black)])
    let inner = DisplayGroup(
      square, transform: DisplayTransform(offset: [50, 0]),
      clip: .rectangle(center: [-20, 0], size: [40, 40], cornerRadius: 0), opacity: 0.5)
    let middle = DisplayList([.group(inner), box(20, 60, 60, 100), .group(inner)])
    let outer = DisplayGroup(
      middle, transform: DisplayTransform(offset: [100, 100], scale: 2), opacity: 0.5)
    let picture = try await draw([.group(outer), .group(DisplayGroup(middle, opacity: 0.25))])
    expect([0.375, 0.375, 0.375, 0.375], at: 16, 10, in: picture)
    expect([0, 0, 0, 0.375], at: 19, 10, in: picture)
    expect([0, 0, 0, 0], at: 21, 10, in: picture)
    expect([0.5, 0.5, 0.5, 0.5], at: 15, 25, in: picture)
    expect([0.1875, 0.1875, 0.1875, 0.1875], at: 3, 0, in: picture)
    expect([0.25, 0.25, 0.25, 0.25], at: 3, 7, in: picture)
  }

  /// `deepGroupsAreStillDrawn(count:)` fails if more layers than the graphics processor has stop
  /// the app, hide something, or fade it too much or too little.
  ///
  /// - Parameter count: `Int`. How many groups are inside of each other. Up to six are drawn
  ///   exactly.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [6, 20]) func deepGroupsAreStillDrawn(count: Int) async throws {
    var list = DisplayList([box(0, 0, 100, 100), box(0, 0, 50, 100)])
    for number in 0..<count {
      let mark = box(500, Double(number) * 20, 600, Double(number) * 20 + 10)
      list = DisplayList([.group(DisplayGroup(list, opacity: 0.9)), mark])
    }
    let picture = try await draw(list.elements)
    let deepest = pow(Float(0.9), Float(count))
    expect(SIMD4(repeating: deepest), at: 8, 5, in: picture)
    let double = SIMD4<Float>(picture.pixel(x: 2, y: 5)).w
    #expect(count == 6 ? abs(double - deepest) < 0.002 : double > deepest)
    for number in 0..<count {
      let faded = pow(Float(0.9), Float(count - 1 - number))
      expect(SIMD4(repeating: faded), at: 55, 2 * number, in: picture)
    }
  }

  /// `largeListsAreDrawnCompletely()` fails if the memory for a frame does not grow with the list,
  /// also when a small list was drawn before.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func largeListsAreDrawnCompletely() async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 192, height: 108))
    for spacing in [54, 6, 1, 27] {
      var elements: [DisplayElement] = []
      for y in stride(from: 0, to: 108, by: spacing) {
        for x in stride(from: 0, to: 192, by: spacing) {
          let (left, top) = (Double(x) * 10, Double(y) * 10)
          elements.append(box(left, top, left + 10, top + 10))
        }
      }
      let picture = try await renderer.picture(of: DisplayList(elements), size: size)
      let filled = picture.pixels.count { $0 == [1, 1, 1, 1] }
      #expect(filled == elements.count)
    }
  }

  /// `picturesDoNotMix()` fails if two frames that are drawn at the same time share memory.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func picturesDoNotMix() async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    @Sendable func check(_ number: Int) async throws {
      let size = try #require(PictureSize(width: 100 + number % 3, height: 60))
      let list = DisplayList([box(0, 0, Double(number) * 18, 1080)])
      let picture = try await renderer.picture(of: list, size: size)
      #expect(picture.size == size)
      #expect(picture.pixels.count { $0 == [1, 1, 1, 1] } == number * 60)
    }
    try await withThrowingTaskGroup { group in
      for number in 0..<40 { group.addTask { try await check(number) } }
      try await group.waitForAll()
    }
  }

  /// `picturesStartInOrder()` fails if a picture has to wait for those that were asked for later.
  ///
  /// The graphics processor may finish a later picture first, but never by much.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @MainActor @Test func picturesStartInOrder() async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 100, height: 100))
    var finished: [Int] = []
    let tasks = (0..<60).map { number in
      Task {
        _ = try await renderer.picture(of: DisplayList(), size: size)
        finished.append(number)
      }
    }
    for task in tasks { try await task.value }
    #expect(finished.enumerated().allSatisfy { abs($0.offset - $0.element) < 15 })
  }

  /// `finishedPicturesAreForgotten()` fails if a video that is closed still takes up memory.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func finishedPicturesAreForgotten() async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 64, height: 36))
    weak var memory: CVPixelBuffer?
    weak var surface: IOSurface?
    do {
      let picture = try TestFootage().picture(width: size.width, height: size.height) { _, _ in 1 }
      picture.withUnsafeBuffer { memory = $0 }
      picture.withUnsafeBackingIOSurfaceIfPresent { surface = $0 }
      let video = try VideoPicture(picture, framing: .whole)
      _ = try await renderer.picture(of: DisplayList(), over: video, size: size)
    }
    #expect(memory == nil)
    #expect(surface == nil)
  }

  /// `memoryIsKeptForTheNextPicture()` fails if an export prepares the memory of its video again
  /// for every picture.
  ///
  /// The renderer is busy until the first picture is drawn and the second one is in line. A gate
  /// then holds up the second one until the memory was looked at. It must not be closed earlier,
  /// because Metal would not tell that the first one is finished. If it is closed for some seconds,
  /// macOS opens it, and this proves nothing.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func memoryIsKeptForTheNextPicture() async throws {
    let processor = try await GraphicsProcessor()
    let renderer = try FrameRenderer(on: processor)
    let size = try #require(PictureSize(width: 64, height: 36))
    let gate = try #require(processor.device.makeSharedEvent())
    let end = DispatchSemaphore(value: 0)
    let isOver = Atomic<Bool>(false)
    weak var surface: IOSurface?
    func drawVideo() throws -> Task<Void, any Error> {
      let picture = try TestFootage().picture(width: size.width, height: size.height) { _, _ in 1 }
      picture.withUnsafeBackingIOSurfaceIfPresent { surface = $0 }
      let video = try VideoPicture(picture, framing: .whole)
      return Task.immediate {
        _ = try await renderer.picture(of: DisplayList(), over: video, size: size)
      }
    }
    processor.queue.waitForEvent(gate, value: 1)
    let first = try drawVideo()
    await withCheckedContinuation { isBusy in
      Task { await renderer.keepBusy(until: end) { isBusy.resume() } }
    }
    let second = Task.immediate {
      _ = try await renderer.picture(of: DisplayList(), size: size)
      isOver.store(true, ordering: .releasing)
    }
    gate.signaledValue = 1
    _ = try await FrameRenderer(on: processor).picture(of: DisplayList(), size: size)
    processor.queue.waitForEvent(gate, value: 2)
    end.signal()
    try await first.value
    let isKept = surface != nil
    #expect(isKept || isOver.load(ordering: .acquiring))
    gate.signaledValue = 2
    try await second.value
    #expect(surface == nil)
  }

  /// `sizesHaveLimits()` fails if a size that no picture can have stops the app.
  @Test func sizesHaveLimits() {
    #expect(PictureSize(width: 0, height: 100) == nil)
    #expect(PictureSize(width: 100, height: -1) == nil)
    #expect(PictureSize(width: 16_385, height: 100) == nil)
    #expect(PictureSize(width: 16_384, height: 1) != nil)
  }

  /// `errorsHelpTheUser()` fails if a message lacks a part or could be about something else.
  @Test func errorsHelpTheUser() {
    ErrorMessages.check([
      RenderingError.noGraphicsProcessor, .outOfMemory, .interrupted, .missingPrograms,
      .unknownVideo,
    ])
  }
}
