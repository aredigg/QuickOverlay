// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreText
import Foundation

/// `FontFamily` is an installed font with all its weights.
///
/// ## Purpose
///
/// The user can choose every font for an item that can show numbers. A project only stores the
/// name, so the font can be missing on another Mac.
public struct FontFamily: Hashable, Identifiable, Sendable {
  /// `name` is what the font is called.
  ///
  /// `String`. Such as "Helvetica Neue".
  public let name: String

  /// `id` tells it from all others.
  ///
  /// `String`. The name.
  public var id: String { name }

  /// `init(_:)` finds an installed font.
  ///
  /// The result is `nil` if it is not installed.
  ///
  /// - Parameter name: `String`. What it is called.
  public init?(_ name: String) {
    self.name = name
    guard font(weight: .regular, size: 12) != nil else { return nil }
  }

  /// `font(weight:size:)` is the font in the nearest weight that it has.
  ///
  /// - Parameters:
  ///   - weight: `TextStyle.Weight`. How bold it shall be.
  ///   - size: `Double`. The size.
  /// - Returns: `CTFont?`. `nil` if the font is not installed. Core Text would take another one.
  func font(weight: TextStyle.Weight, size: Double) -> CTFont? {
    let wanted: [CFString: Any] = [
      kCTFontFamilyNameAttribute: name,
      kCTFontTraitsAttribute: [kCTFontWeightTrait: weight.strength],
    ]
    return CTFontDescriptorCreateMatchingFontDescriptor(
      CTFontDescriptorCreateWithAttributes(wanted as CFDictionary),
      [kCTFontFamilyNameAttribute] as NSSet
    ).map { CTFontCreateWithFontDescriptor($0, size, nil) }
  }

  /// `hasDigits` tells if the font can show numbers.
  ///
  /// `Bool`. `false` for fonts with symbols or emoji.
  private var hasDigits: Bool {
    guard let font = font(weight: .regular, size: 12) else { return false }
    let letters = CTFontCopyCharacterSet(font) as CharacterSet
    return letters.isSuperset(of: CharacterSet(charactersIn: "0"..."9"))
      && !CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs)
  }

  /// `installed()` lists all fonts that can show numbers.
  ///
  /// Takes about 0.05 s, so it is done beside the main thread.
  ///
  /// - Returns: `[FontFamily]`. In the order of the alphabet.
  @concurrent public static func installed() async -> [FontFamily] {
    let names = CTFontManagerCopyAvailableFontFamilyNames() as? [String] ?? []
    return names.compactMap(FontFamily.init).filter(\.hasDigits)
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}
