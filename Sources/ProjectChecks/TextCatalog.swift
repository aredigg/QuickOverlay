// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `TextCatalog` is a file with all texts of a module, in every language.
///
/// ## Purpose
///
/// Reads only the parts of Apple's format that a rule judges.
struct TextCatalog: Decodable {
  /// `Entry` is one text.
  ///
  /// ## Purpose
  ///
  /// Holds what code, translators and users need. Everything can be missing in the file.
  struct Entry: Decodable {
    /// `Translation` is the text in one language.
    ///
    /// ## Purpose
    ///
    /// Keeps texts that are always the same apart from those that depend on a number.
    struct Translation: Decodable {
      /// `Unit` is a text that is always the same.
      ///
      /// ## Purpose
      ///
      /// Follows the structure of the file.
      struct Unit: Decodable {
        /// `value` is what the user reads.
        ///
        /// `String`. Empty if nobody has written it yet.
        let value: String
      }

      /// `stringUnit` is the text.
      ///
      /// `Unit?`. `nil` if there are several, for example one for a single video and one for more.
      let stringUnit: Unit?
    }

    /// `comment` explains the text to translators.
    ///
    /// `String?`. `nil` if there is no explanation.
    let comment: String?

    /// `extractionState` tells where the entry comes from.
    ///
    /// `String?`. Only for `manual`, Xcode gives the text a name that code can use.
    let extractionState: String?

    /// `localizations` holds the languages.
    ///
    /// `[String: Translation]?`. The key is the language, such as `en`.
    let localizations: [String: Translation]?
  }

  /// `strings` holds all texts.
  ///
  /// `[String: Entry]`. The key is the name of the text.
  let strings: [String: Entry]
}
