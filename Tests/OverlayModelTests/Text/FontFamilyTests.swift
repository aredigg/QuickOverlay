// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayModel
import TestSupport
import Testing

/// `FontFamilyTests` guards that the user can choose every font in the list without getting wrong
/// numbers.
@Suite(.usesFonts) struct FontFamilyTests {
  /// `everyFontShowsAllDigits()` fails if a digit is missing in one of the fonts of the list, or if
  /// a number moves the text beside it when it changes.
  ///
  /// Some fonts join two digits to one shape. A dial would then show 4 instead of 40.
  @Test func everyFontShowsAllDigits() async {
    let typesetter = Typesetter()
    for family in await FontFamily.installed() {
      let style = TextStyle(size: 40, weight: .bold, family: family.name)
      let (one, other) = (
        typesetter.line("1000.11", style: style), typesetter.line("4826.97", style: style)
      )
      #expect(one.letters.count == 7 && other.letters.count == 7, "\(family.name)")
      #expect(one.width == other.width && one.width > 0, "\(family.name)")
    }
  }

  /// `theListHasOnlyUsefulFonts()` fails if a font is missing that every Mac has, if one with
  /// symbols or emoji is offered, or if the list is not in order.
  @Test func theListHasOnlyUsefulFonts() async {
    let names = await FontFamily.installed().map(\.name)
    #expect(Set(["Futura", "Helvetica Neue", "Menlo"]).isSubset(of: names))
    #expect(Set(["Apple Color Emoji", "Webdings", "Zapf Dingbats"]).isDisjoint(with: names))
    #expect(names.firstIndex(of: "Arial") ?? .max < names.firstIndex(of: "Menlo") ?? 0)
  }

  /// `theChosenFontIsUsed()` fails if a text does not have the font or the weight of its style.
  @Test func theChosenFontIsUsed() {
    let typesetter = Typesetter()
    func width(_ family: String?, _ weight: TextStyle.Weight) -> Double {
      typesetter.line("Speed", style: TextStyle(size: 100, weight: weight, family: family)).width
    }
    #expect(width("Futura", .medium) != width(nil, .medium))
    #expect(width("Helvetica Neue", .bold) > width("Helvetica Neue", .regular))
  }

  /// `aMissingFontIsReplaced()` fails if a project from another Mac shows nothing, or any other
  /// font than that of macOS, because the chosen one is not installed here.
  @Test func aMissingFontIsReplaced() {
    let typesetter = Typesetter()
    func letters(_ family: String?) -> [TextLine.Letter] {
      typesetter.line("42 km/h", style: TextStyle(size: 50, weight: .bold, family: family)).letters
    }
    #expect(FontFamily("No Such Font") == nil)
    #expect(letters("No Such Font").map(\.position) == letters(nil).map(\.position))
    #expect(letters(nil).count == 6)
  }
}
