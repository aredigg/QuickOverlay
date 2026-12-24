// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Token` is one piece of a file with code, such as a word, a sign, a text or a comment.
///
/// ## Purpose
///
/// Lets the rules look at code without being fooled by what stands inside texts and comments.
struct Token: Sendable, Equatable {
  /// `Kind` is the sort of piece that a token is.
  ///
  /// ## Purpose
  ///
  /// Separates code from comments and texts, so that a rule sees only what it should judge.
  enum Kind: Sendable, Equatable {
    /// `word` is a name or a keyword, such as `speed` or `func`.
    case word

    /// `escapedWord` is a name between backticks, which is never a keyword.
    case escapedWord

    /// `directive` is a word that starts with a number sign, such as `#if`.
    case directive

    /// `attribute` is a word that starts with an at sign, such as `@Test` or `@Testing.Test`.
    case attribute

    /// `number` is a number that is written in the code.
    case number

    /// `text` is a string, one part of a string with inserted code, or a regular expression.
    case text

    /// `symbol` is an operator or a punctuation mark.
    case symbol

    /// `documentation` is one comment line that starts with exactly three slashes.
    case documentation

    /// `comment` is any other comment.
    case comment
  }

  /// `kind` tells what sort of piece this is.
  ///
  /// `Kind`. Decides how a rule treats the token.
  let kind: Kind

  /// `text` is the piece itself.
  ///
  /// `String`. As written in the file, but without the backticks of an escaped word.
  let text: String

  /// `position` is where the piece starts.
  ///
  /// `SourcePosition`. The first character of the piece.
  let position: SourcePosition

  /// `isFirstOnLine` tells if no other piece stands before this one on its line.
  ///
  /// `Bool`. `true` for the first piece on a line.
  let isFirstOnLine: Bool

  /// `followsDirectly` tells if the piece touches the one before it.
  ///
  /// `Bool`. `true` when there is no space and no new line between them.
  let followsDirectly: Bool
}
