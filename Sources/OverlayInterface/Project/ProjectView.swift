// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import SwiftUI

/// `ProjectView` is the content of a window.
///
/// ## Purpose
///
/// Shows the project that the user works on.
public struct ProjectView: View {
  /// `init()` creates the view.
  public init() {}

  /// `body` is a hint that there is no video.
  ///
  /// `some View`. Fills the window, which cannot be made smaller than this needs.
  public var body: some View {
    NoVideoView()
      .frame(minWidth: 640, maxWidth: .infinity, minHeight: 400, maxHeight: .infinity)
  }
}
