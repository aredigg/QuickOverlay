// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreVideo
import Foundation
import MovieContainer
import OverlayModel
import OverlayRendering
import TestSupport
import Testing
import simd

/// `VideoPictureTests` guards that a video looks right, and that the overlay lies exactly on it.
@Suite struct VideoPictureTests {
  /// `looks` holds every way in which a video can store or describe its colors.
  ///
  /// `[TestFootage]`. Each way comes once. Colors named P22 are left out, because Core Image does
  /// not know them.
  private static let looks: [TestFootage] = {
    var looks = TestFootage.Storage.allCases.map { storage in
      var footage = TestFootage()
      footage.storage = storage
      return footage
    }
    func add(_ change: (inout TestFootage) -> Void) {
      var footage = TestFootage()
      footage.storage = .narrowDeep
      change(&footage)
      looks.append(footage)
    }
    for matrix in [CVImageYCbCrMatrix.itu_R_601_4, .itu_R_2020, .smpte_240M_1995] {
      add { $0.matrix = matrix }
    }
    for primaries in [CVImageColorPrimaries.ebu_3213, .smpte_C, .dci_P3, .p3_D65, .itu_R_2020] {
      add { $0.primaries = primaries }
    }
    for curve in [CVImageTransferFunction.sRGB, .linear, .smpte_240M_1995, .smpte_ST_428_1] {
      add { $0.curve = curve }
    }
    add { ($0.curve, $0.gamma) = (.useGamma, 2.2) }
    return looks
  }()

  /// `draw(_:over:framing:width:height:encoding:)` draws a list onto a picture of a video.
  ///
  /// - Parameters:
  ///   - elements: `[DisplayElement]`. What to draw, from back to front.
  ///   - picture: `CVReadOnlyPixelBuffer`. The picture of the video.
  ///   - framing: `PictureFraming`. Which part of it is shown, and which way up.
  ///   - width: `Int?`. The width in pixels. `nil` for the width of the video.
  ///   - height: `Int?`. The height in pixels. `nil` for the height of the video.
  ///   - encoding: `PictureEncoding`. What the numbers shall mean.
  /// - Returns: `DrawnPicture`. The finished picture.
  /// - Throws: `any Error`. If this Mac cannot draw.
  private func draw(
    _ elements: [DisplayElement] = [], over picture: CVReadOnlyPixelBuffer,
    framing: PictureFraming = .whole, width: Int? = nil, height: Int? = nil,
    encoding: PictureEncoding = .light
  ) async throws -> DrawnPicture {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(
      PictureSize(width: width ?? picture.size.width, height: height ?? picture.size.height))
    return try await renderer.picture(
      of: DisplayList(elements), over: try VideoPicture(picture, framing: framing), size: size,
      encoding: encoding)
  }

  /// `randomPicture(of:width:height:)` stores another color in every pixel.
  ///
  /// - Parameters:
  ///   - footage: `TestFootage`. How it is stored.
  ///   - width: `Int`. In pixels.
  ///   - height: `Int`. In pixels.
  /// - Returns: `CVReadOnlyPixelBuffer`. The same picture every time.
  /// - Throws: `any Error`. If there is not enough memory.
  private func randomPicture(
    of footage: TestFootage, width: Int = 64, height: Int = 48
  ) throws -> CVReadOnlyPixelBuffer {
    var random = SeededGenerator(seed: 12)
    let numbers = (0..<width * height).map { _ in
      SIMD3<Double>.random(in: -0.3...0.3, using: &random)
    }
    return try footage.picture(width: width, height: height) { x, y in
      numbers[y * width + x].x + 0.5
    } tints: { x, y in
      [numbers[y * width + x].y, numbers[y * width + x].z]
    }
  }

  /// `colorsLookLikeInApplesPrograms(footage:)` fails if a video is too bright, too pale or tinted
  /// compared with QuickTime Player.
  ///
  /// If black is 0, the standard ITU-T H.273 divides the tints by 255, and Core Image by 254.
  /// Nobody can see this, but the test has to allow it.
  ///
  /// - Parameter footage: `TestFootage`. How the video stores its colors.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: looks) func colorsLookLikeInApplesPrograms(footage: TestFootage) async throws {
    let isFull = footage.storage == .full || footage.storage == .fullDeep
    let part: Float = isFull ? 0.008 : 0.002
    let (columns, rows) = (24, 16)
    var random = SeededGenerator(seed: 3)
    let colors = (0..<columns * rows).map { _ in
      SIMD3<Double>.random(in: -0.5...0.5, using: &random) + [0.5, 0, 0]
    }
    let picture = try footage.picture(width: columns * 16, height: rows * 16) { x, y in
      colors[y / 16 * columns + x / 16].x
    } tints: { x, y in
      let color = colors[y / 8 * columns + x / 8]
      return [color.y, color.z]
    }
    let (drawn, apple) = (try await draw(over: picture), try AppleLight(of: picture))
    for number in colors.indices {
      let (x, y) = (number % columns * 16 + 8, number / columns * 16 + 8)
      let (found, expected) = (SIMD4<Float>(drawn.pixel(x: x, y: y)), apple.pixel(x: x, y: y))
      let difference = abs(found - expected).max()
      #expect(difference < 0.001 + part * abs(expected).max(), "\(found), \(expected)")
    }
  }

  /// `missingDetailsMeanHDVideo()` fails if a video looks strange because it does not tell how its
  /// numbers are meant, or because it tells nonsense.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func missingDetailsMeanHDVideo() async throws {
    let expected = try await draw(over: try randomPicture(of: TestFootage()))
    for (curve, gamma) in [
      (nil, nil), (CVImageTransferFunction.useGamma, nil), (.useGamma, 0), (.useGamma, .nan),
    ] {
      var footage = TestFootage()
      (footage.curve, footage.gamma) = (curve, gamma)
      #expect(try await draw(over: try randomPicture(of: footage)) == expected)
    }
  }

  /// `everyPointIsAtItsPlace()` fails if a video is mirrored, moved by half a pixel or blurred,
  /// although it is shown in its own size.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func everyPointIsAtItsPlace() async throws {
    var random = SeededGenerator(seed: 5)
    let numbers = (0..<64 * 48).map { _ in Double.random(in: 0...1, using: &random) }
    let picture = try TestFootage().picture(width: 64, height: 48) { x, y in numbers[y * 64 + x] }
    let (drawn, apple) = (try await draw(over: picture), try AppleLight(of: picture))
    for y in 0..<48 {
      for x in 0..<64 {
        let (found, expected) = (SIMD4<Float>(drawn.pixel(x: x, y: y)), apple.pixel(x: x, y: y))
        #expect(abs(found - expected).max() < 0.001, "\(x), \(y)")
      }
    }
  }

  /// `tintsAreAtTheirPlace(location:left:top:)` fails if colors are moved against the brightness,
  /// which gives every edge a colored border.
  ///
  /// The tints change evenly from one side to the other, so the right value is known everywhere.
  ///
  /// - Parameters:
  ///   - location: `CVImageChromaField.SampleLocation`. Where the file says that the tints are.
  ///   - left: `Double`. How far a tint is from the left edge of its four pixels.
  ///   - top: `Double`. How far it is from their upper edge.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [
    (CVImageChromaField.SampleLocation.left, 0.5, 1.0), (.center, 1, 1), (.topLeft, 0.5, 0.5),
    (.top, 1, 0.5), (.bottomLeft, 0.5, 1.5), (.bottom, 1, 1.5),
  ])
  func tintsAreAtTheirPlace(
    location: CVImageChromaField.SampleLocation, left: Double, top: Double
  ) async throws {
    var footage = TestFootage()
    (footage.storage, footage.curve, footage.location) = (.narrowDeep, .linear, location)
    func tint(_ place: SIMD2<Double>) -> SIMD2<Double> { (place - 16) / 40 }
    let picture = try footage.picture(width: 32, height: 32) { _, _ in
      0.5
    } tints: { x, y in
      tint([Double(2 * x) + left, Double(2 * y) + top])
    }
    let drawn = try await draw(over: picture)
    for y in 2..<30 {
      for x in 2..<30 {
        let (found, expected) = (drawn.pixel(x: x, y: y), tint([Double(x), Double(y)] + 0.5))
        #expect(abs(Double(found.z) - 0.5 - 1.8556 * expected.x) < 0.004, "\(x), \(y)")
        #expect(abs(Double(found.x) - 0.5 - 1.5748 * expected.y) < 0.004, "\(x), \(y)")
      }
    }
  }

  /// `otherSizesShowTheAverage(width:height:)` fails if fine patterns flicker when a video is shown
  /// smaller, or if it gets steps when it is shown larger.
  ///
  /// Every pixel must be the average of exactly the area behind it, which is counted here point by
  /// point.
  ///
  /// - Parameters:
  ///   - width: `Int`. The width of the picture in pixels. The video has 64.
  ///   - height: `Int`. The height of the picture in pixels. The video has 48.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [(64, 48), (32, 24), (50, 37), (19, 11), (3, 2), (128, 96), (163, 101)])
  func otherSizesShowTheAverage(width: Int, height: Int) async throws {
    var footage = TestFootage()
    (footage.storage, footage.curve) = (.narrowDeep, .linear)
    let picture = try randomPicture(of: footage)
    let (drawn, points) = (
      try await draw(over: picture, width: width, height: height), try await draw(over: picture)
    )
    let scale = SIMD2(64 / Double(width), 48 / Double(height))
    for y in 0..<height {
      for x in 0..<width {
        let middle = (SIMD2(Double(x), Double(y)) + 0.5) * scale
        let half = simd_max(scale, [1, 1]) / 2
        let low = simd_max(middle - half, .zero)
        let high = simd_min(middle + half, [64, 48])
        var sum = 0.0
        for row in Int(low.y)..<Int(high.y.rounded(.up)) {
          for column in Int(low.x)..<Int(high.x.rounded(.up)) {
            let first = SIMD2(Double(column), Double(row))
            let part = simd_min(first + 1, high) - simd_max(first, low)
            sum += part.x * part.y * brightness(of: points.pixel(x: column, y: row))
          }
        }
        let expected = sum / (high - low).x / (high - low).y
        #expect(abs(brightness(of: drawn.pixel(x: x, y: y)) - expected) < 0.004, "\(x), \(y)")
      }
    }
  }

  /// `turnedPicturesShowTheRightPoints(right:down:)` fails if a video that is turned, mirrored and
  /// cropped is moved by a point, or if its colors are turned in another way than its brightness.
  ///
  /// Points at the edge are left out. If the whole video is shown, their tints are mixed with those
  /// behind the edge.
  ///
  /// - Parameters:
  ///   - right: `SIMD2<Double>`. Where one pixel to the right leads in the stored picture.
  ///   - down: `SIMD2<Double>`. Where one pixel down leads.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(
    arguments: [
      ([1, 0], [0, 1]), ([0, -1], [1, 0]), ([-1, 0], [0, -1]), ([0, 1], [-1, 0]),
      ([-1, 0], [0, 1]), ([1, 0], [0, -1]), ([0, 1], [1, 0]), ([0, -1], [-1, 0]),
    ] as [(SIMD2<Double>, SIMD2<Double>)])
  func turnedPicturesShowTheRightPoints(
    right: SIMD2<Double>, down: SIMD2<Double>
  ) async throws {
    let picture = try randomPicture(of: TestFootage())
    let (low, high) = (SIMD2(10.0, 6.0), SIMD2(50.0, 38.0))
    let start = low.replacing(with: high, where: right + down .< 0)
    let (across, along) = (right * (high - low), down * (high - low))
    let framing = PictureFraming(
      start: start / [64, 48], right: across / [64, 48], down: along / [64, 48])
    let (width, height) = (Int(simd_length(across)), Int(simd_length(along)))
    let (drawn, stored) = (
      try await draw(over: picture, framing: framing, width: width, height: height),
      try await draw(over: picture)
    )
    for y in 2..<height - 2 {
      for x in 2..<width - 2 {
        let place = start + (Double(x) + 0.5) * right + (Double(y) + 0.5) * down
        let expected = SIMD4<Float>(stored.pixel(x: Int(place.x), y: Int(place.y)))
        let found = SIMD4<Float>(drawn.pixel(x: x, y: y))
        #expect(abs(found - expected).max() < 0.001, "\(x), \(y)")
      }
    }
  }

  /// `hiddenEdgesStayHidden(_:location:)` fails if a dark or colored line is seen along
  /// the edge of a video, because something shines through that nobody shall see.
  ///
  /// The part that is shown has 32 times 24 points and starts in the middle of a tint. It is white,
  /// and everything around it is black and has strong tints.
  ///
  /// - Parameters:
  ///   - size: `(width: Int, height: Int)`. The size of the finished picture in pixels.
  ///   - location: `CVImageChromaField.SampleLocation`. Where the tints are.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(
    arguments: [(32, 24), (20, 15), (96, 72), (47, 31)],
    [CVImageChromaField.SampleLocation.center, .topLeft, .bottom])
  func hiddenEdgesStayHidden(
    _ size: (width: Int, height: Int), location: CVImageChromaField.SampleLocation
  ) async throws {
    var footage = TestFootage()
    footage.location = location
    let picture = try footage.picture(width: 64, height: 48) { x, y in
      (13..<45).contains(x) && (7..<31).contains(y) ? 1 : 0
    } tints: { x, y in
      (6..<23).contains(x) && (3..<16).contains(y) ? .zero : [0.4, -0.4]
    }
    let framing = PictureFraming(start: [13.0 / 64, 7.0 / 48], right: [0.5, 0], down: [0, 0.5])
    let drawn = try await draw(
      over: picture, framing: framing, width: size.width, height: size.height)
    #expect(drawn.pixels.allSatisfy { abs(SIMD4<Float>($0) - 1).max() < 0.001 })
  }

  /// `brightness(of:)` tells how bright a pixel is, whatever its tint is.
  ///
  /// - Parameter pixel: `SIMD4<Float16>`. Red, green, blue and opacity.
  /// - Returns: `Double`. What an HD video stores for it.
  private func brightness(of pixel: SIMD4<Float16>) -> Double {
    simd_dot(
      SIMD3<Double>(SIMD4<Double>(pixel).lowHalf, Double(pixel.z)), [0.2126, 0.7152, 0.0722])
  }

  /// `overlayLiesOnTheVideo()` fails if the video covers the overlay, shines through where it must
  /// not, or changes where no overlay is.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func overlayLiesOnTheVideo() async throws {
    let picture = try randomPicture(of: TestFootage(), width: 192, height: 108)
    func box(_ left: Double, _ width: Double, _ color: DisplayColor) -> DisplayElement {
      .shape(
        .rectangle(center: [left + width / 2, 540], size: [width, 1080], cornerRadius: 0), color)
    }
    let glass = DisplayColor(red: 1, green: 1, blue: 1, opacity: 0.25)
    let panel = DisplayList([box(1000, 300, .black), box(1100, 100, .white)])
    let video = try await draw(over: picture)
    let mixed = try await draw(
      [
        box(100, 200, .white), box(500, 300, glass), .group(DisplayGroup(panel, opacity: 0.5)),
      ], over: picture)
    for y in 0..<108 {
      for x in 0..<192 {
        let behind = SIMD4<Float>(video.pixel(x: x, y: y))
        let expected: SIMD4<Float> =
          switch x {
          case 10..<30: [1, 1, 1, 1]
          case 50..<80: [0.25, 0.25, 0.25, 0.25] + 0.75 * behind
          case 110..<120: [0.5, 0.5, 0.5, 0.5] + 0.5 * behind
          case 100..<130: [0, 0, 0, 0.5] + 0.5 * behind
          default: behind
          }
        let found = SIMD4<Float>(mixed.pixel(x: x, y: y))
        #expect(abs(found - expected).max() < 0.001, "\(x), \(y)")
      }
    }
  }

  /// `filesShowTheVideoToo()` fails if the numbers for a file leave out the video, or if they make
  /// it partly transparent.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func filesShowTheVideoToo() async throws {
    let picture = try randomPicture(of: TestFootage())
    let light = try await draw(over: picture)
    let numbers = try await draw(over: picture, encoding: .encoded(.sRGB, .straight))
    for (light, number) in zip(light.pixels, numbers.pixels) {
      for channel in 0..<3 {
        let light = min(max(Double(light[channel]), 0), 1)
        let expected = light <= 0.0031308 ? 12.92 * light : 1.055 * pow(light, 1 / 2.4) - 0.055
        #expect(abs(Double(number[channel]) - expected) < 0.001)
      }
      #expect(number.w == 1)
    }
  }

  /// `packedPicturesLookTheSame(storage:)` fails if the form that decoders prefer is read in
  /// another way than plain numbers.
  ///
  /// - Parameter storage: `TestFootage.Storage`. How the numbers are stored.
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test(arguments: [TestFootage.Storage.narrow, .full])
  func packedPicturesLookTheSame(storage: TestFootage.Storage) async throws {
    var footage = TestFootage()
    footage.storage = storage
    let plain = try randomPicture(of: footage, width: 640, height: 360)
    footage.isPacked = true
    let packed = try randomPicture(of: footage, width: 640, height: 360)
    #expect(packed.pixelFormatType != plain.pixelFormatType)
    #expect(try await draw(over: packed) == draw(over: plain))
  }

  /// `picturesOfAVideoDoNotMix()` fails if two frames that are drawn at the same time show the same
  /// picture of the video, or if its memory is given away too early.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func picturesOfAVideoDoNotMix() async throws {
    let renderer = try FrameRenderer(on: try await GraphicsProcessor())
    let size = try #require(PictureSize(width: 320, height: 180))
    var footage = TestFootage()
    (footage.storage, footage.curve) = (.full, .linear)
    @Sendable func check(_ video: VideoPicture, _ expected: Double) async throws {
      let picture = try await renderer.picture(of: DisplayList(), over: video, size: size)
      #expect(picture.pixels.allSatisfy { abs(Double($0.y) - expected) < 0.001 })
    }
    try await withThrowingTaskGroup { group in
      for number in 0..<60 {
        let brightness = Double(number) / 60
        let video = try VideoPicture(
          footage.picture(width: 320, height: 180) { _, _ in brightness }, framing: .whole)
        let expected = footage.rounded(brightness: brightness)
        group.addTask { try await check(video, expected) }
      }
      try await group.waitForAll()
    }
  }

  /// `unknownPicturesAreRefused()` fails if a video with other numbers is shown in wrong colors,
  /// instead of telling the user that it cannot be shown.
  ///
  /// - Throws: `any Error`. If there is not enough memory.
  @Test func unknownPicturesAreRefused() throws {
    let size = CVImageSize(width: 64, height: 48)
    let mixed = CVPixelBufferCreationAttributes(
      pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA), size: size)
    var hidden = CVPixelBufferCreationAttributes(
      pixelFormatType: CVPixelFormatType(
        rawValue: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange), size: size)
    hidden.backing = .memory
    var pictures = try [mixed, hidden].map { attributes in
      CVReadOnlyPixelBuffer(try CVMutablePixelBuffer(attributes))
    }
    for curve in [CVImageTransferFunction.itu_R_2100_HLG, .smpte_ST_2084_PQ] {
      var footage = TestFootage()
      footage.curve = curve
      pictures.append(try footage.picture(width: 64, height: 48) { _, _ in 0.5 })
    }
    for picture in pictures {
      #expect(throws: RenderingError.unknownVideo) {
        try VideoPicture(picture, framing: .whole)
      }
    }
  }
}
