// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SourcePosition` is a place in a text file.
///
/// ## Purpose
///
/// Lets every finding point to an exact place, in the form that Xcode can open.
struct SourcePosition: Sendable, Equatable {
  /// `line` is the number of the line.
  ///
  /// `Int`. Counted from 1.
  let line: Int

  /// `column` is the place on the line.
  ///
  /// `Int`. Counted from 1.
  let column: Int
}
