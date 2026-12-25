// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import OverlayFoundation

/// `RejectedFile` is a file or folder that could not be added to a project.
///
/// ## Purpose
///
/// When many files are added at once, the user must learn which of them are missing, and why.
public struct RejectedFile: Sendable {
  /// `place` is where the file or folder is.
  ///
  /// `URL`. Its name is shown.
  public let place: URL

  /// `error` is the reason.
  ///
  /// `any ExplainedError`. Has a message for the user.
  public let error: any ExplainedError
}
