// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreVideo
import Foundation
import OverlayModel
import simd

/// `VideoColors` tells which colors the numbers of a video mean.
///
/// ## Purpose
///
/// Every video states this for itself. If it is ignored, faces get green or red, and everything
/// looks pale or too dark. What a video does not state is taken as in HD video, like macOS does.
struct VideoColors {
  /// `weights` tells how much red and blue count for the brightness.
  ///
  /// `(red: Double, blue: Double)`. The rest is green.
  private let weights: (red: Double, blue: Double)

  /// `primaries` tells which red, green and blue are meant.
  ///
  /// `ColorPrimaries`. HD video has those of sRGB.
  let primaries: ColorPrimaries

  /// `curve` tells how much light a number stands for.
  ///
  /// `LightCurve`. The same for red, green and blue.
  let curve: LightCurve

  /// `location` tells where the tints are.
  ///
  /// `SIMD2<Double>`. From -1, at the first of the points that share a tint, to 1, at the last one.
  /// 0 is the middle. Across and down.
  let location: SIMD2<Double>

  /// `init(of:)` reads what a picture states about itself.
  ///
  /// The result is `nil` if it is meant for screens that are brighter than white.
  ///
  /// - Parameter picture: `CVReadOnlyPixelBuffer`. A picture of the video.
  init?(of picture: CVReadOnlyPixelBuffer) {
    func statement(_ name: CFString) -> CFString? {
      (picture.attachment(name) as? NSString).map { $0 as CFString }
    }
    location =
      switch statement(kCVImageBufferChromaLocationTopFieldKey) {
      case kCVImageBufferChromaLocation_Center: [0, 0]
      case kCVImageBufferChromaLocation_TopLeft: [-1, -1]
      case kCVImageBufferChromaLocation_Top: [0, -1]
      case kCVImageBufferChromaLocation_BottomLeft: [-1, 1]
      case kCVImageBufferChromaLocation_Bottom: [0, 1]
      default: [-1, 0]
      }
    switch statement(kCVImageBufferYCbCrMatrixKey) {
    case kCVImageBufferYCbCrMatrix_ITU_R_601_4: weights = (0.299, 0.114)
    case kCVImageBufferYCbCrMatrix_ITU_R_2020: weights = (0.2627, 0.0593)
    case kCVImageBufferYCbCrMatrix_SMPTE_240M_1995: weights = (0.212, 0.087)
    default: weights = (0.2126, 0.0722)
    }
    primaries =
      switch statement(kCVImageBufferColorPrimariesKey) {
      case kCVImageBufferColorPrimaries_EBU_3213: Self.europe
      case kCVImageBufferColorPrimaries_SMPTE_C: Self.america
      case kCVImageBufferColorPrimaries_P22: Self.oldScreens
      case kCVImageBufferColorPrimaries_DCI_P3: .cinema
      case kCVImageBufferColorPrimaries_P3_D65: .displayP3
      case kCVImageBufferColorPrimaries_ITU_R_2020: .ultraHD
      default: .sRGB
      }
    switch statement(kCVImageBufferTransferFunctionKey) {
    case kCVImageBufferTransferFunction_ITU_R_2100_HLG,
      kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ:
      return nil
    case kCVImageBufferTransferFunction_sRGB: curve = .sRGB
    case kCVImageBufferTransferFunction_Linear: curve = .even
    case kCVImageBufferTransferFunction_SMPTE_ST_428_1: curve = LightCurve(power: 2.6)
    case kCVImageBufferTransferFunction_UseGamma:
      let gamma = (picture.attachment(kCVImageBufferGammaLevelKey) as? NSNumber)?.doubleValue ?? 0
      curve = (1...4).contains(gamma) ? LightCurve(power: gamma) : .hd
    default: curve = .hd
    }
  }

  /// `europe` holds the colors of older European television.
  ///
  /// `ColorPrimaries`. From the standard EBU Tech. 3213.
  private static let europe = ColorPrimaries(
    red: [0.64, 0.33], green: [0.29, 0.6], blue: [0.15, 0.06])

  /// `america` holds the colors of older American television.
  ///
  /// `ColorPrimaries`. From the standard SMPTE C.
  private static let america = ColorPrimaries(
    red: [0.63, 0.34], green: [0.31, 0.595], blue: [0.155, 0.07])

  /// `oldScreens` holds the colors of old picture tubes.
  ///
  /// `ColorPrimaries`. From number 22 in the standard ITU-T H.273.
  private static let oldScreens = ColorPrimaries(
    red: [0.63, 0.34], green: [0.295, 0.605], blue: [0.155, 0.077])

  /// `mixture(from:)` tells how red, green and blue follow from what is stored.
  ///
  /// - Parameter storage: `VideoStorage`. How the picture is stored.
  /// - Returns: `simd_double4x3`. The first three columns belong to the brightness and to the tints
  ///   for blue and red, as Metal reads them. The last one is added.
  func mixture(from storage: VideoStorage) -> simd_double4x3 {
    let (red, blue) = weights
    let green = 1 - red - blue
    let forBlue = SIMD3(0, -2 * blue * (1 - blue) / green, 2 * (1 - blue))
    let forRed = SIMD3(2 * (1 - red), -2 * red * (1 - red) / green, 0)
    let (brightness, tint) = (storage.brightness, storage.tint)
    return simd_double4x3(
      SIMD3(repeating: brightness.factor), tint.factor * forBlue, tint.factor * forRed,
      brightness.addend + tint.addend * (forBlue + forRed))
  }
}
