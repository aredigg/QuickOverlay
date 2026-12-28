// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import CoreVideo
import VideoToolbox

/// `TestFootage` makes single pictures of a video, as a decoder would hand them over.
///
/// ## Purpose
///
/// In a real video, nobody knows exactly which numbers are stored for a pixel. Here, every number
/// is chosen by the test.
public struct TestFootage: Sendable {
  /// `Storage` is a way in which the decoders of a Mac store pictures.
  ///
  /// ## Purpose
  ///
  /// Each of them needs other numbers for the same color.
  public enum Storage: CaseIterable, Sendable {
    /// `narrow` has 8 bits for each number. Black is 16 and white is 235.
    case narrow

    /// `full` has 8 bits for each number. Black is 0 and white is 255.
    case full

    /// `narrowDeep` has 10 bits for each number. Black is 64 and white is 940.
    case narrowDeep

    /// `fullDeep` has 10 bits for each number. Black is 0 and white is 1023.
    case fullDeep

    /// `format` is what Core Video calls it.
    ///
    /// `OSType`. The numbers are stored as they are, one after the other.
    var format: OSType {
      switch self {
      case .narrow: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
      case .full: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
      case .narrowDeep: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
      case .fullDeep: kCVPixelFormatType_420YpCbCr10BiPlanarFullRange
      }
    }

    /// `packed` is what Core Video calls the same numbers in the form that decoders prefer.
    ///
    /// `OSType?`. It takes up less memory, and nothing is lost. `nil` if programs for the graphics
    /// processor cannot read it.
    var packed: OSType? {
      switch self {
      case .narrow: kCVPixelFormatType_Lossless_420YpCbCr8BiPlanarVideoRange
      case .full: kCVPixelFormatType_Lossless_420YpCbCr8BiPlanarFullRange
      case .narrowDeep, .fullDeep: nil
      }
    }

    /// `isDeep` tells if there are 10 bits for each number.
    ///
    /// `Bool`. They are stored in the upper part of 16 bits.
    var isDeep: Bool { self == .narrowDeep || self == .fullDeep }

    /// `brightness` tells how a brightness is stored.
    ///
    /// `(zero: Double, one: Double)`. The numbers for black and for white.
    var brightness: (zero: Double, one: Double) {
      switch self {
      case .narrow: (16, 235)
      case .full: (0, 255)
      case .narrowDeep: (64, 940)
      case .fullDeep: (0, 1023)
      }
    }

    /// `tint` tells how a difference from gray is stored.
    ///
    /// `(zero: Double, one: Double)`. The number for gray, and the one for a difference of 1.
    var tint: (zero: Double, one: Double) {
      switch self {
      case .narrow: (128, 352)
      case .full: (128, 383)
      case .narrowDeep: (512, 1408)
      case .fullDeep: (512, 1535)
      }
    }
  }

  /// `storage` is how the numbers are stored.
  ///
  /// `Storage`. As in the videos of most cameras if nothing else is chosen.
  public var storage = Storage.narrow

  /// `isPacked` chooses the form that decoders prefer.
  ///
  /// `Bool`. Not possible for all kinds of storage.
  public var isPacked = false

  /// `matrix` tells how brightness and tints are made from red, green and blue.
  ///
  /// `CVImageYCbCrMatrix`. The one of HD video if nothing else is chosen.
  public var matrix = CVImageYCbCrMatrix.itu_R_709_2

  /// `primaries` tells which red, green and blue are meant.
  ///
  /// `CVImageColorPrimaries`. Those of HD video if nothing else is chosen.
  public var primaries = CVImageColorPrimaries.itu_R_709_2

  /// `curve` tells how much light a number stands for.
  ///
  /// `CVImageTransferFunction?`. The curve of HD video if nothing else is chosen. `nil` if the
  /// picture does not tell.
  public var curve: CVImageTransferFunction? = .itu_R_709_2

  /// `gamma` is the exponent for videos that state one.
  ///
  /// `Double?`. `nil` if the picture does not tell.
  public var gamma: Double?

  /// `location` tells where a tint belongs, because there is only one for four pixels.
  ///
  /// `CVImageChromaField.SampleLocation`. At the left, between two rows, if nothing else is chosen.
  public var location = CVImageChromaField.SampleLocation.left

  /// `init()` describes a picture of an ordinary HD video.
  public init() {}

  /// `noise(x:y:number:)` is a brightness that cannot be guessed from those around it.
  ///
  /// A film with noise cannot be compressed. So its file is as large as that of a real camera, and
  /// macOS does not read all of it at once.
  ///
  /// - Parameters:
  ///   - x: `Int`. The column.
  ///   - y: `Int`. The row.
  ///   - number: `Int`. The number of the picture.
  /// - Returns: `Double`. From 0 to 1. Always the same for the same place in the same picture.
  public static func noise(x: Int, y: Int, number: Int) -> Double {
    var bits = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
    bits ^= UInt32(truncatingIfNeeded: number &* 1_274_126_177)
    bits = (bits ^ bits >> 13) &* 2_654_435_761
    return Double((bits ^ bits >> 16) & 255) / 255
  }

  /// `picture(width:height:brightness:tints:)` stores a picture.
  ///
  /// - Parameters:
  ///   - width: `Int`. In pixels. An even number.
  ///   - height: `Int`. In pixels. An even number.
  ///   - brightness: `(Int, Int) -> Double`. The brightness in a column and a row. 0 is black and 1
  ///     is white.
  ///   - tints: `(Int, Int) -> SIMD2<Double>`. How much blue and red differ from gray, from -0.5 to
  ///     0.5. There are half as many columns and rows.
  /// - Returns: `CVReadOnlyPixelBuffer`. The picture. All numbers are rounded to what can be
  ///   stored.
  /// - Throws: `any Error`. If there is not enough memory.
  public func picture(
    width: Int, height: Int, brightness: (Int, Int) -> Double,
    tints: (Int, Int) -> SIMD2<Double> = { _, _ in .zero }
  ) throws -> CVReadOnlyPixelBuffer {
    var attributes = CVPixelBufferCreationAttributes(
      pixelFormatType: CVPixelFormatType(rawValue: storage.format),
      size: CVImageSize(width: width, height: height), compatibility: .metalTexture)
    attributes.backing = .ioSurface
    var buffer = try CVMutablePixelBuffer(attributes)
    unsafe buffer.accessUnsafeMutableRawPlaneBytes { planes in
      for unsafe (number, (properties, bytes)) in unsafe planes.enumerated() {
        for y in 0..<properties.size.height {
          let row = unsafe UnsafeMutableRawBufferPointer(
            rebasing: bytes.dropFirst(y * properties.bytesPerRow))
          for x in 0..<properties.size.width {
            if number == 0 {
              unsafe store(brightness(x, y), as: storage.brightness, at: x, in: row)
            } else {
              let tint = tints(x, y)
              unsafe store(tint.x, as: storage.tint, at: 2 * x, in: row)
              unsafe store(tint.y, as: storage.tint, at: 2 * x + 1, in: row)
            }
          }
        }
      }
    }
    if isPacked { buffer = try packed(buffer, attributes) }
    buffer.attachments.yCbCrMatrix = matrix
    buffer.attachments.colorPrimaries = primaries
    buffer.attachments.transferFunction = curve
    buffer.attachments.gammaLevel = gamma
    buffer.attachments.chromaField = CVImageChromaField(
      fieldLocation: .progressive(location), subsampling: .`4:2:0`)
    return CVReadOnlyPixelBuffer(buffer)
  }

  /// `rounded(brightness:)` tells which brightness is stored in place of another one.
  ///
  /// - Parameter brightness: `Double`. 0 is black and 1 is white.
  /// - Returns: `Double`. The nearest one that can be stored.
  public func rounded(brightness: Double) -> Double {
    let (zero, one) = storage.brightness
    return ((zero + brightness * (one - zero)).rounded() - zero) / (one - zero)
  }

  /// `rounded(tint:)` tells which tint is stored in place of another one.
  ///
  /// - Parameter tint: `Double`. The difference from gray, from -0.5 to 0.5.
  /// - Returns: `Double`. The nearest one that can be stored.
  public func rounded(tint: Double) -> Double {
    let (zero, one) = storage.tint
    return ((zero + tint * (one - zero)).rounded() - zero) / (one - zero)
  }

  /// `store(_:as:at:in:)` writes one number.
  ///
  /// - Parameters:
  ///   - number: `Double`. The number.
  ///   - range: `(zero: Double, one: Double)`. What is stored for 0 and for 1.
  ///   - place: `Int`. How many numbers are before it.
  ///   - row: `UnsafeMutableRawBufferPointer`. The memory of its row.
  private func store(
    _ number: Double, as range: (zero: Double, one: Double), at place: Int,
    in row: UnsafeMutableRawBufferPointer
  ) {
    let largest = storage.isDeep ? 1023.0 : 255
    let stored = (range.zero + number * (range.one - range.zero)).rounded()
    let code = UInt16(min(max(stored, 0), largest))
    if storage.isDeep {
      unsafe row.storeBytes(of: code << 6, toByteOffset: 2 * place, as: UInt16.self)
    } else {
      unsafe row.storeBytes(of: UInt8(code), toByteOffset: place, as: UInt8.self)
    }
  }

  /// `packed(_:_:)` stores a picture in the form that decoders prefer.
  ///
  /// - Parameters:
  ///   - plain: `borrowing CVMutablePixelBuffer`. The picture.
  ///   - attributes: `CVPixelBufferCreationAttributes`. How it was created.
  /// - Returns: `CVMutablePixelBuffer`. The same numbers.
  /// - Throws: `any Error`. If this Mac cannot do that.
  private func packed(
    _ plain: borrowing CVMutablePixelBuffer, _ attributes: CVPixelBufferCreationAttributes
  ) throws -> CVMutablePixelBuffer {
    guard let format = storage.packed else { throw CVError.invalidPixelFormat }
    var attributes = attributes
    attributes.pixelFormatType = CVPixelFormatType(rawValue: format)
    let packed = try CVMutablePixelBuffer(attributes)
    var session: VTPixelTransferSession?
    try CVError.check(
      unsafe VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session))
    guard let session else { throw CVError.allocationFailed }
    let status = plain.withUnsafeBuffer { source in
      packed.withUnsafeBuffer { target in
        VTPixelTransferSessionTransferImage(session, from: source, to: target)
      }
    }
    try CVError.check(status)
    return packed
  }
}
