// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SourceCode` is the content of a file with Swift or Metal code, taken apart.
///
/// ## Purpose
///
/// Gives all rules the same view of a file, so that each file is read only once.
struct SourceCode: Sendable {
  /// `Import` is one line that makes other code available.
  ///
  /// ## Purpose
  ///
  /// Shows which modules, frameworks and other files a file depends on.
  struct Import: Sendable {
    /// `module` is the name of the imported module.
    ///
    /// `String`. Such as `SwiftUI`. In Metal, the name of the included file.
    let module: String

    /// `position` is where that name stands.
    ///
    /// `SourcePosition`. Findings about the import point here.
    let position: SourcePosition
  }

  /// `code` holds the file without its comments.
  ///
  /// `[Token]`. In the order they are written.
  let code: [Token]

  /// `imports` holds the imported modules.
  ///
  /// `[Import]`. In the order they are written.
  let imports: [Import]

  /// `declarations` holds what the file declares outside of other declarations.
  ///
  /// `[Declaration]`. In the order they are written.
  let declarations: [Declaration]

  /// `declaredNames` marks the names in ``code`` that belong to a declaration.
  ///
  /// `Set<Int>`. Places in ``code``. All other names are uses of something.
  let declaredNames: Set<Int>

  /// `looseComments` holds the comments that are not documentation of a declaration.
  ///
  /// `[Token]`. Includes the license notice.
  let looseComments: [Token]

  /// `unknownCode` marks code that the parser does not understand.
  ///
  /// `[SourcePosition]`. Empty if the whole file was understood.
  let unknownCode: [SourcePosition]
}
