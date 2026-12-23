// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `Finding` is one place where the project breaks one of its rules.
///
/// ## Purpose
///
/// Tells the developer where to look and what to do.
struct Finding: Sendable, Equatable, CustomStringConvertible {
  /// `path` is the file with the fault.
  ///
  /// `String`. Relative to the folder of the project.
  let path: String

  /// `position` is the place in the file.
  ///
  /// `SourcePosition`. Line 1, column 1 if the fault concerns the whole file.
  let position: SourcePosition

  /// `message` explains the fault and what can be done.
  ///
  /// `String`. One or more complete sentences.
  let message: String

  /// `description` is the finding as one line of text.
  ///
  /// `String`. Has the same form as an error from the compiler, so that Xcode can open the place.
  var description: String {
    "\(path):\(position.line):\(position.column): error: \(message)"
  }
}
